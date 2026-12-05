// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";
import { AbstractCallback } from "reactive-lib-omni/base/AbstractCallback.sol";
import { AbstractPayer } from "reactive-lib-omni/base/AbstractPayer.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";
import { ProtectedService } from "../src/ProtectedService.sol";
import { MockCallbackProxy } from "./mocks/MockCallbackProxy.sol";
import { MockBridge } from "./mocks/MockBridge.sol";

/// @notice Unit tests for the Base Sepolia destination contract.
/// @dev The bridge and proxy are modeled separately: the bridge injects the Reactive sender into
///      the reserved first argument, and the proxy forwards the payload unchanged. The proxy also
///      mirrors the live behavior of reporting a destination revert via `CallbackFailure` instead
///      of reverting. These tests do not prove live proxy or Reactive delivery.
contract ProtectedServiceTest is Test {
    event Paused(address indexed reactive, uint64 sequence, uint256 timestamp);
    event Resumed(address indexed reactive, uint64 sequence, uint256 timestamp);
    event ProtectedActionExecuted(address indexed caller, uint256 actionCount);
    event CallbackFailure(address indexed target, bytes payload);

    MockCallbackProxy internal proxy;
    MockBridge internal bridge;
    ProtectedService internal service;
    address internal reactiveAddress;
    address internal alice;

    function setUp() public {
        proxy = new MockCallbackProxy();
        bridge = new MockBridge();
        reactiveAddress = makeAddr("reactive");
        alice = makeAddr("alice");
        service = new ProtectedService(IPayable(payable(address(proxy))), reactiveAddress);
    }

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------

    function _deliverPause(address sender_, uint64 sequence_) internal {
        bridge.deliver(
            address(proxy),
            address(service),
            abi.encodeWithSelector(ProtectedService.pause.selector, address(0), sequence_),
            sender_
        );
    }

    function _deliverResume(address sender_, uint64 sequence_) internal {
        bridge.deliver(
            address(proxy),
            address(service),
            abi.encodeWithSelector(ProtectedService.resume.selector, address(0), sequence_),
            sender_
        );
    }

    function _assertNoServiceEvents(Vm.Log[] memory logs_) internal view {
        for (uint256 i = 0; i < logs_.length; i++) {
            assertTrue(logs_[i].emitter != address(service));
        }
    }

    // -------------------------------------------------------------------------
    // Construction and configuration
    // -------------------------------------------------------------------------

    function test_ConstructorConfig() public view {
        assertEq(address(service._SERVICE_PROVIDER()), address(proxy));
        assertEq(service._CALLBACK_SENDER(), reactiveAddress);
        assertFalse(service.paused());
        assertEq(service.lastTransitionAt(), 0);
        assertEq(service.actionCount(), 0);
        assertEq(service.lastCallbackSequence(), 0);
    }

    function test_ConstructorRejectsZeroProxy() public {
        vm.expectRevert(ProtectedService.ZeroAddress.selector);
        new ProtectedService(IPayable(payable(address(0))), reactiveAddress);
    }

    function test_ConstructorRejectsZeroSender() public {
        vm.expectRevert(ProtectedService.ZeroAddress.selector);
        new ProtectedService(IPayable(payable(address(proxy))), address(0));
    }

    // -------------------------------------------------------------------------
    // Authentication and sender injection
    // -------------------------------------------------------------------------

    function test_PauseViaProxy() public {
        vm.warp(100);

        vm.expectEmit(true, false, false, true, address(service));
        emit Paused(reactiveAddress, 1, 100);
        _deliverPause(reactiveAddress, 1);

        assertTrue(service.paused());
        assertEq(service.lastTransitionAt(), 100);
        assertEq(service.lastCallbackSequence(), 1);
    }

    function test_ResumeViaProxy() public {
        vm.warp(100);
        _deliverPause(reactiveAddress, 1);

        vm.warp(200);
        vm.expectEmit(true, false, false, true, address(service));
        emit Resumed(reactiveAddress, 2, 200);
        _deliverResume(reactiveAddress, 2);

        assertFalse(service.paused());
        assertEq(service.lastTransitionAt(), 200);
        assertEq(service.lastCallbackSequence(), 2);
    }

    function test_DirectPauseReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, alice, address(proxy)));
        service.pause(reactiveAddress, 1);
    }

    function test_DirectResumeReverts() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, alice, address(proxy)));
        service.resume(reactiveAddress, 1);
    }

    function test_PauseWithWrongInjectedSenderIsRejected() public {
        // The proxy reports the destination revert instead of bubbling it, matching live behavior.
        vm.expectEmit(true, false, false, false, address(proxy));
        emit CallbackFailure(address(service), "");
        _deliverPause(alice, 1);

        assertFalse(service.paused());
        assertEq(service.lastCallbackSequence(), 0);
    }

    function test_ResumeWithWrongInjectedSenderIsRejected() public {
        _deliverPause(reactiveAddress, 1);

        vm.expectEmit(true, false, false, false, address(proxy));
        emit CallbackFailure(address(service), "");
        _deliverResume(alice, 2);

        assertTrue(service.paused());
        assertEq(service.lastCallbackSequence(), 1);
    }

    function test_BridgeInjectsSenderIntoReservedArgument() public {
        // The payload tries to spoof `alice`; the bridge overwrites the first argument.
        bytes memory spoofed = abi.encodeWithSelector(ProtectedService.pause.selector, alice, uint64(1));
        bridge.deliver(address(proxy), address(service), spoofed, reactiveAddress);

        assertTrue(service.paused());
        assertEq(service.lastCallbackSequence(), 1);
    }

    function test_SequenceIsNotUpdatedWhenAuthorizationFails() public {
        vm.expectEmit(true, false, false, false, address(proxy));
        emit CallbackFailure(address(service), "");
        _deliverPause(alice, 99);

        assertEq(service.lastCallbackSequence(), 0);
        assertFalse(service.paused());

        _deliverPause(reactiveAddress, 1);
        assertEq(service.lastCallbackSequence(), 1);
        assertTrue(service.paused());
    }

    // -------------------------------------------------------------------------
    // Idempotency and ordering
    // -------------------------------------------------------------------------

    function test_RepeatedPauseIdempotent() public {
        vm.warp(100);
        _deliverPause(reactiveAddress, 1);
        uint256 firstTransition = service.lastTransitionAt();

        vm.warp(200);
        vm.recordLogs();
        _deliverPause(reactiveAddress, 2);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertTrue(service.paused());
        assertEq(service.lastTransitionAt(), firstTransition);
        assertEq(service.lastCallbackSequence(), 2);
        _assertNoServiceEvents(logs);
    }

    function test_RepeatedResumeIdempotent() public {
        vm.warp(100);
        _deliverPause(reactiveAddress, 1);
        vm.warp(200);
        _deliverResume(reactiveAddress, 2);
        uint256 firstTransition = service.lastTransitionAt();

        vm.warp(300);
        vm.recordLogs();
        _deliverResume(reactiveAddress, 3);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertFalse(service.paused());
        assertEq(service.lastTransitionAt(), firstTransition);
        assertEq(service.lastCallbackSequence(), 3);
        _assertNoServiceEvents(logs);
    }

    function test_PauseThenResumeThenPause() public {
        vm.warp(100);
        _deliverPause(reactiveAddress, 1);
        vm.warp(200);
        _deliverResume(reactiveAddress, 2);
        vm.warp(300);
        _deliverPause(reactiveAddress, 3);

        assertTrue(service.paused());
        assertEq(service.lastTransitionAt(), 300);
        assertEq(service.lastCallbackSequence(), 3);
    }

    function test_OldPauseAfterNewerResumeIsRejected() public {
        vm.warp(100);
        _deliverPause(reactiveAddress, 1);
        vm.warp(200);
        _deliverResume(reactiveAddress, 2);
        uint256 resumeTransition = service.lastTransitionAt();

        // A delayed/duplicated pause with the old sequence must not undo the resume.
        vm.expectEmit(true, false, false, false, address(proxy));
        emit CallbackFailure(address(service), "");
        _deliverPause(reactiveAddress, 1);

        assertFalse(service.paused());
        assertEq(service.lastCallbackSequence(), 2);
        assertEq(service.lastTransitionAt(), resumeTransition);
    }

    function test_EqualSequenceIsRejected() public {
        _deliverPause(reactiveAddress, 1);

        vm.expectEmit(true, false, false, false, address(proxy));
        emit CallbackFailure(address(service), "");
        _deliverResume(reactiveAddress, 1);

        assertTrue(service.paused());
        assertEq(service.lastCallbackSequence(), 1);
    }

    // -------------------------------------------------------------------------
    // Protected action
    // -------------------------------------------------------------------------

    function test_ProtectedActionSucceedsWhileHealthy() public {
        vm.expectEmit(true, false, false, true, address(service));
        emit ProtectedActionExecuted(alice, 1);

        vm.prank(alice);
        uint256 count = service.protectedAction();

        assertEq(count, 1);
        assertEq(service.actionCount(), 1);
    }

    function test_ProtectedActionRevertsWhilePaused() public {
        _deliverPause(reactiveAddress, 1);

        vm.prank(alice);
        vm.expectRevert(ProtectedService.ServicePaused.selector);
        service.protectedAction();
    }

    function test_ProtectedActionAfterResume() public {
        _deliverPause(reactiveAddress, 1);

        vm.prank(alice);
        vm.expectRevert(ProtectedService.ServicePaused.selector);
        service.protectedAction();

        _deliverResume(reactiveAddress, 2);

        vm.prank(alice);
        uint256 count = service.protectedAction();
        assertEq(count, 1);
        assertEq(service.actionCount(), 1);
    }

    // -------------------------------------------------------------------------
    // Funding and charging
    // -------------------------------------------------------------------------

    function test_ServiceAcceptsFunding() public {
        vm.deal(alice, 1 ether);

        vm.prank(alice);
        (bool success,) = address(service).call{ value: 1 ether }("");

        assertTrue(success);
        assertEq(address(service).balance, 1 ether);
    }

    function test_PayOnlyFromProxy() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, alice, address(proxy)));
        service.pay(1);
    }

    function test_PayInsufficientFundsReverts() public {
        vm.prank(address(proxy));
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.InsufficientFunds.selector, uint256(1 ether), uint256(0)));
        service.pay(1 ether);
    }

    function test_PayFromProxyTransfersBalance() public {
        vm.deal(address(service), 1 ether);
        uint256 proxyBefore = address(proxy).balance;

        vm.prank(address(proxy));
        service.pay(1 ether);

        assertEq(address(proxy).balance, proxyBefore + 1 ether);
        assertEq(address(service).balance, 0);
    }
}
