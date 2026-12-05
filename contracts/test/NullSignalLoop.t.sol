// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";
import { IReactive } from "reactive-lib-omni/interfaces/IReactive.sol";
import { NullSignalReactive } from "../src/NullSignalReactive.sol";
import { ProtectedService } from "../src/ProtectedService.sol";
import { MockBridge } from "./mocks/MockBridge.sol";
import { MockCallbackProxy } from "./mocks/MockCallbackProxy.sol";
import { MockSystemContract } from "./mocks/MockSystemContract.sol";

/// @notice End-to-end local loop: Reactive request -> bridge sender injection -> proxy forwarding
///         -> ProtectedService destination state.
/// @dev The "bridge" step is a local contract reading the recorded request, standing in for the
///      off-chain Reactive transport. This proves the contracts' shared wire format and ordering
///      logic; it does not prove live Reactive delivery or the live proxy's fee/gas behavior.
contract NullSignalLoopTest is Test {
    event Paused(address indexed reactive, uint64 sequence, uint256 timestamp);
    event Resumed(address indexed reactive, uint64 sequence, uint256 timestamp);

    address internal constant SYSTEM_ADDRESS = 0x8888888888888888888888888888888888888888;

    MockSystemContract internal system;
    MockCallbackProxy internal proxy;
    MockBridge internal bridge;
    NullSignalReactive internal reactive;
    ProtectedService internal service;

    address internal heartbeatEmitter;
    address internal destination;

    function setUp() public {
        MockSystemContract systemMock = new MockSystemContract();
        vm.etch(SYSTEM_ADDRESS, address(systemMock).code);
        system = MockSystemContract(payable(SYSTEM_ADDRESS));

        proxy = new MockCallbackProxy();
        bridge = new MockBridge();

        heartbeatEmitter = makeAddr("heartbeatEmitter");
        destination = makeAddr("destination");

        reactive = new NullSignalReactive(heartbeatEmitter, 60);
        service = new ProtectedService(IPayable(payable(address(proxy))), address(reactive));
        reactive.setCallbackRecipient(address(service));

        assertEq(reactive.callbackRecipient(), address(service));
        assertEq(service._CALLBACK_SENDER(), address(reactive));
    }

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------

    function _heartbeatLog(uint64 nonce_) internal view returns (IReactive.LogRecord memory log_) {
        log_ = IReactive.LogRecord({
            chainId: reactive.BASE_SEPOLIA_CHAIN_ID(),
            contractAddress: heartbeatEmitter,
            topic0: reactive.HEARTBEAT_TOPIC_0(),
            topic1: 0,
            topic2: 0,
            topic3: 0,
            data: abi.encode(nonce_),
            blockNumber: 1,
            opCode: 1,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
    }

    function _cronLog() internal view returns (IReactive.LogRecord memory log_) {
        log_ = IReactive.LogRecord({
            chainId: block.chainid,
            contractAddress: reactive.LEGACY_CRON_EMITTER(),
            topic0: reactive.CRON10_TOPIC_0(),
            topic1: 12_345,
            topic2: 0,
            topic3: 0,
            data: "",
            blockNumber: 12_345,
            opCode: 2,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
    }

    function _send(IReactive.LogRecord memory log_) internal {
        vm.prank(SYSTEM_ADDRESS);
        reactive.react(log_);
    }

    function _deliver(uint256 requestIndex_) internal returns (bytes memory) {
        (,,, bytes memory payload) = system.callbackRequests(requestIndex_);
        return bridge.deliver(address(proxy), address(service), payload, address(reactive));
    }

    function _stale() internal {
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());
        assertTrue(reactive.stale());
    }

    // -------------------------------------------------------------------------
    // Full loop
    // -------------------------------------------------------------------------

    function test_FullPauseAndResumeLoop() public {
        // Silence is detected on Lasna and a pause is requested.
        vm.warp(100);
        _stale();
        assertEq(uint256(reactive.callbackSequence()), 1);

        // The bridge injects the Reactive sender and the proxy forwards to the destination.
        _deliver(0);
        assertTrue(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 1);

        // Two distinct recovery heartbeats are required before a resume is requested.
        vm.warp(110);
        _send(_heartbeatLog(1));
        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertEq(system.callbackRequestCount(), 1);

        vm.warp(120);
        _send(_heartbeatLog(2));
        assertFalse(reactive.stale());
        assertEq(uint256(reactive.callbackSequence()), 2);
        assertEq(system.callbackRequestCount(), 2);

        _deliver(1);
        assertFalse(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);
    }

    function test_LocalPathUsesInjectedSenderNotProxyIdentity() public {
        _stale();
        _deliver(0);

        assertTrue(service.paused());
        // The proxy is the caller but the injected sender authorized the transition.
        assertEq(address(service._SERVICE_PROVIDER()), address(proxy));
        assertEq(service._CALLBACK_SENDER(), address(reactive));
        assertEq(uint256(service.lastCallbackSequence()), 1);
    }

    function test_OldPauseCannotUndoNewerResume() public {
        vm.warp(100);
        _stale();
        _deliver(0);
        assertTrue(service.paused());

        vm.warp(110);
        _send(_heartbeatLog(1));
        vm.warp(120);
        _send(_heartbeatLog(2));
        _deliver(1);
        assertFalse(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);

        // Replay the original pause payload. It is a destination revert, reported by the proxy as
        // CallbackFailure, and must not re-pause the service or move the sequence backwards.
        vm.recordLogs();
        bytes memory result = _deliver(0);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertGt(result.length, 0);
        assertFalse(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);

        bool sawFailure;
        bytes32 failureTopic = keccak256("CallbackFailure(address,bytes)");
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == address(proxy) && logs[i].topics[0] == failureTopic) {
                sawFailure = true;
            }
        }
        assertTrue(sawFailure, "proxy did not report the rejected callback");
    }

    function test_MissedCallbackRecoveredByOwnerReassert() public {
        // First stale episode: request a pause but do not deliver it (simulated transport loss).
        vm.warp(100);
        _stale();
        assertEq(uint256(reactive.callbackSequence()), 1);
        assertFalse(service.paused());

        // Owner inspects the destination, sees it is not paused, and reasserts the stale state.
        reactive.reassertState();
        assertEq(uint256(reactive.callbackSequence()), 2);
        assertTrue(reactive.stale());

        // Only the fresh request is delivered; the destination applies sequence 2.
        _deliver(1);
        assertTrue(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);
    }

    function test_FailedCallbackIsNotCountedAsSuccess() public {
        vm.warp(100);
        _stale();
        _deliver(0);
        assertTrue(service.paused());

        vm.warp(110);
        _send(_heartbeatLog(1));
        vm.warp(120);
        _send(_heartbeatLog(2));
        _deliver(1);
        assertFalse(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);

        // Deliver a stale pause again. The destination reverts and its state/sequence stay put.
        vm.recordLogs();
        _deliver(0);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertFalse(service.paused());
        assertEq(uint256(service.lastCallbackSequence()), 2);

        bool serviceEmitted;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == address(service)) {
                serviceEmitted = true;
            }
        }
        assertFalse(serviceEmitted, "destination emitted a transition for a failed callback");
    }
}
