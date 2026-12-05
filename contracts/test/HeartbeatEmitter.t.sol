// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { stdError } from "forge-std/StdError.sol";
import { Vm } from "forge-std/Vm.sol";
import { HeartbeatEmitter } from "../src/HeartbeatEmitter.sol";

/// @notice Unit tests for the Base Sepolia heartbeat source.
contract HeartbeatEmitterTest is Test {
    event Heartbeat(uint64 nonce);

    HeartbeatEmitter internal emitter;
    address internal alice;

    function setUp() public {
        emitter = new HeartbeatEmitter();
        alice = makeAddr("alice");
    }

    function test_OwnerIsDeployer() public view {
        assertEq(emitter.owner(), address(this));
    }

    function test_InitialNonceIsZero() public view {
        assertEq(emitter.nonce(), 0);
    }

    function test_OwnerCanPulseAndNonceIncrements() public {
        assertEq(emitter.pulse(), 1);
        assertEq(emitter.nonce(), 1);

        assertEq(emitter.pulse(), 2);
        assertEq(emitter.nonce(), 2);
    }

    function test_NonOwnerCannotPulse() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(HeartbeatEmitter.NotOwner.selector, alice));
        emitter.pulse();
    }

    function test_PulseEmitsEvent() public {
        vm.expectEmit(false, false, false, true, address(emitter));
        emit Heartbeat(1);
        emitter.pulse();
    }

    function test_HeartbeatNonceIsNonIndexed() public {
        vm.recordLogs();
        emitter.pulse();
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertEq(logs.length, 1);
        assertEq(logs[0].emitter, address(emitter));
        // A non-indexed single-argument event has exactly one topic: topic0.
        assertEq(logs[0].topics.length, 1);
        assertEq(logs[0].topics[0], keccak256("Heartbeat(uint64)"));
        assertEq(logs[0].data, abi.encode(uint64(1)));
    }

    function test_NonceProgressionOverManyPulses() public {
        for (uint64 i = 1; i <= 10; i++) {
            assertEq(emitter.pulse(), i);
        }
        assertEq(emitter.nonce(), 10);
    }

    function test_NonceOverflowReverts() public {
        // `owner` is immutable and does not occupy storage, so `nonce` is slot 0.
        vm.store(address(emitter), bytes32(uint256(0)), bytes32(uint256(type(uint64).max)));
        assertEq(emitter.nonce(), type(uint64).max);

        vm.expectRevert(stdError.arithmeticError);
        emitter.pulse();
    }
}
