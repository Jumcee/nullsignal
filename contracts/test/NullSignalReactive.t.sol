// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";
import { AbstractPayer } from "reactive-lib-omni/base/AbstractPayer.sol";
import { IReactive } from "reactive-lib-omni/interfaces/IReactive.sol";
import { NullSignalReactive } from "../src/NullSignalReactive.sol";
import { MockSystemContract } from "./mocks/MockSystemContract.sol";

/// @notice Unit tests for the Lasna Reactive contract.
/// @dev The system contract is mocked at the fixed `0x8888...8888` address. These tests prove
///      local validation, state transitions, and callback wire format; they do not prove live
///      Reactive Network delivery.
contract NullSignalReactiveTest is Test {
    event HeartbeatReceived(uint64 indexed nonce, uint256 timestamp);
    event StaleDetected(uint256 timestamp);
    event RecoveryHeartbeat(uint64 indexed nonce, uint8 recoveryCount);
    event Resumed(uint256 timestamp);
    event PauseRequested(address indexed recipient, uint64 gasLimit, uint64 sequence);
    event ResumeRequested(address indexed recipient, uint64 gasLimit, uint64 sequence);
    event StateReasserted(bool indexed stale, uint64 sequence);
    event CallbackRecipientUpdated(address indexed previousRecipient, address indexed newRecipient);
    event HeartbeatTimeoutUpdated(uint256 previousTimeout, uint256 newTimeout);

    address internal constant SYSTEM_ADDRESS = 0x8888888888888888888888888888888888888888;
    uint256 internal constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    uint256 internal constant TIMEOUT = 60;

    MockSystemContract internal system;
    NullSignalReactive internal reactive;
    address internal heartbeatEmitter;
    address internal destination;
    address internal alice;

    function setUp() public {
        MockSystemContract mock = new MockSystemContract();
        vm.etch(SYSTEM_ADDRESS, address(mock).code);
        system = MockSystemContract(payable(SYSTEM_ADDRESS));

        heartbeatEmitter = makeAddr("heartbeatEmitter");
        destination = makeAddr("destination");
        alice = makeAddr("alice");

        reactive = new NullSignalReactive(heartbeatEmitter, TIMEOUT);
    }

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------

    function _configureRecipient() internal {
        reactive.setCallbackRecipient(destination);
    }

    function _pausePayload(uint64 sequence_) internal view returns (bytes memory) {
        return abi.encodeWithSelector(reactive.PAUSE_SELECTOR(), address(0), sequence_);
    }

    function _resumePayload(uint64 sequence_) internal view returns (bytes memory) {
        return abi.encodeWithSelector(reactive.RESUME_SELECTOR(), address(0), sequence_);
    }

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
            topic1: 12_345, // Cron10 block number is indexed in topic1.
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

    function _makeStale() internal {
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());
        assertTrue(reactive.stale());
    }

    function _callbackRequestFailure() internal pure returns (bytes memory) {
        return abi.encodeWithSelector(
            MockSystemContract.CallbackRequestReverted.selector, "simulated callback request failure"
        );
    }

    /// @dev Accepts a known good heartbeat at t=500, then warps to t=900 and delivers an invalid
    ///      log. The accepted timestamp must not move, proving the log was ignored rather than
    ///      silently stamped with the current time.
    function _assertHeartbeatIgnored(IReactive.LogRecord memory log_) internal {
        vm.warp(500);
        _send(_heartbeatLog(10));
        assertEq(reactive.lastHeartbeatAt(), 500);
        assertEq(uint256(reactive.lastNonce()), 10);

        vm.warp(900);
        _send(log_);

        assertEq(reactive.lastHeartbeatAt(), 500, "invalid log changed last heartbeat");
        assertEq(uint256(reactive.lastNonce()), 10, "invalid log changed last nonce");
    }

    // -------------------------------------------------------------------------
    // Constants and construction
    // -------------------------------------------------------------------------

    function test_ConstantsMatchPhase0() public view {
        assertEq(reactive.BASE_SEPOLIA_CHAIN_ID(), 84532);
        assertEq(reactive.LEGACY_CRON_EMITTER(), 0x0000000000000000000000000000000000fffFfF);
        assertEq(reactive.CRON10_TOPIC_0(), 0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687);
        assertEq(reactive.HEARTBEAT_TOPIC_0(), 0x8732f8fe59e53e862fe14f49bea4499988c10c30addd11b793006ffd438ce271);
        assertEq(uint256(reactive.CALLBACK_GAS_LIMIT()), 400_000);
        assertEq(uint256(reactive.HEARTBEATS_TO_RESUME()), 2);
        assertEq(bytes32(reactive.PAUSE_SELECTOR()), bytes32(bytes4(keccak256("pause(address,uint64)"))));
        assertEq(bytes32(reactive.RESUME_SELECTOR()), bytes32(bytes4(keccak256("resume(address,uint64)"))));
    }

    function test_ConstructorSetsInitialState() public view {
        assertEq(reactive.owner(), address(this));
        assertEq(reactive.heartbeatEmitter(), heartbeatEmitter);
        assertEq(reactive.heartbeatTimeout(), TIMEOUT);
        assertEq(reactive.lastHeartbeatAt(), block.timestamp);
        assertEq(uint256(reactive.lastNonce()), 0);
        assertFalse(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 0);
        assertEq(reactive.callbackRecipient(), address(0));
        assertEq(uint256(reactive.callbackSequence()), 0);
    }

    function test_ConstructorSubscriptions() public view {
        assertEq(system.subscriptionCount(), 2);

        (
            uint256 heartbeatChainId,
            address heartbeatContract,
            uint256 heartbeatTopic0,
            uint256 heartbeatTopic1,
            uint256 heartbeatTopic2,
            uint256 heartbeatTopic3
        ) = system.subscriptions(0);
        assertEq(heartbeatChainId, 84532);
        assertEq(heartbeatContract, heartbeatEmitter);
        assertEq(heartbeatTopic0, reactive.HEARTBEAT_TOPIC_0());
        assertEq(heartbeatTopic1, REACTIVE_IGNORE);
        assertEq(heartbeatTopic2, REACTIVE_IGNORE);
        assertEq(heartbeatTopic3, REACTIVE_IGNORE);

        (
            uint256 cronChainId,
            address cronContract,
            uint256 cronTopic0,
            uint256 cronTopic1,
            uint256 cronTopic2,
            uint256 cronTopic3
        ) = system.subscriptions(1);
        assertEq(cronChainId, block.chainid);
        assertEq(cronContract, reactive.LEGACY_CRON_EMITTER());
        assertEq(cronTopic0, reactive.CRON10_TOPIC_0());
        assertEq(cronTopic1, REACTIVE_IGNORE);
        assertEq(cronTopic2, REACTIVE_IGNORE);
        assertEq(cronTopic3, REACTIVE_IGNORE);
    }

    function test_ConstructorRejectsZeroEmitter() public {
        vm.expectRevert(NullSignalReactive.ZeroAddress.selector);
        new NullSignalReactive(address(0), TIMEOUT);
    }

    function test_ConstructorRejectsInvalidTimeout() public {
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.InvalidHeartbeatTimeout.selector, uint256(9)));
        new NullSignalReactive(heartbeatEmitter, 9);

        uint256 tooLarge = reactive.MAX_HEARTBEAT_TIMEOUT() + 1;
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.InvalidHeartbeatTimeout.selector, tooLarge));
        new NullSignalReactive(heartbeatEmitter, tooLarge);
    }

    function test_ConstructorAcceptsTimeoutBounds() public {
        NullSignalReactive lower = new NullSignalReactive(heartbeatEmitter, reactive.MIN_HEARTBEAT_TIMEOUT());
        assertEq(lower.heartbeatTimeout(), 10);

        NullSignalReactive upper = new NullSignalReactive(heartbeatEmitter, reactive.MAX_HEARTBEAT_TIMEOUT());
        assertEq(upper.heartbeatTimeout(), 30 days);
    }

    // -------------------------------------------------------------------------
    // System authentication and heartbeat validation
    // -------------------------------------------------------------------------

    function test_OnlySystemCanReact() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, alice, SYSTEM_ADDRESS));
        reactive.react(log_);
    }

    function test_ValidHeartbeatUpdatesState() public {
        vm.warp(1_000);

        vm.expectEmit(true, false, false, true, address(reactive));
        emit HeartbeatReceived(1, 1_000);
        _send(_heartbeatLog(1));

        assertEq(uint256(reactive.lastNonce()), 1);
        assertEq(reactive.lastHeartbeatAt(), 1_000);
        assertFalse(reactive.stale());
    }

    function test_MaxUint64NonceAccepted() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(0);
        log_.data = abi.encode(type(uint64).max);

        _send(log_);

        assertEq(uint256(reactive.lastNonce()), type(uint64).max);
    }

    function test_DuplicateNonceIgnored() public {
        vm.warp(1_000);
        _send(_heartbeatLog(5));
        uint256 acceptedAt = reactive.lastHeartbeatAt();

        vm.warp(2_000);
        _send(_heartbeatLog(5));

        assertEq(reactive.lastHeartbeatAt(), acceptedAt);
        assertEq(uint256(reactive.lastNonce()), 5);
    }

    function test_OlderNonceIgnored() public {
        vm.warp(1_000);
        _send(_heartbeatLog(5));
        uint256 acceptedAt = reactive.lastHeartbeatAt();

        vm.warp(2_000);
        _send(_heartbeatLog(4));

        assertEq(reactive.lastHeartbeatAt(), acceptedAt);
        assertEq(uint256(reactive.lastNonce()), 5);
    }

    function test_WrongChainIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.chainId = 1;

        _assertHeartbeatIgnored(log_);

        assertFalse(reactive.stale());
    }

    function test_WrongEmitterIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.contractAddress = alice;

        _assertHeartbeatIgnored(log_);

        assertFalse(reactive.stale());
    }

    function test_WrongTopicIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.topic0 = uint256(keccak256("Other(uint64)"));

        _assertHeartbeatIgnored(log_);

        assertFalse(reactive.stale());
    }

    function test_WrongOpCodeIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.opCode = 2;

        _assertHeartbeatIgnored(log_);

        assertFalse(reactive.stale());
    }

    function test_MalformedHeartbeatDataIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.data = hex"1234";

        _assertHeartbeatIgnored(log_);
    }

    /// @dev `type(uint64).max + 6` truncates to 6, a value that would otherwise be accepted. The
    ///      contract must reject it by range-checking the full uint256 instead of truncating.
    function test_HeartbeatNonceAboveUint64IgnoredDoesNotTruncate() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(0);
        log_.data = abi.encode(uint256(type(uint64).max) + 6);

        _assertHeartbeatIgnored(log_);
    }

    function test_UnrelatedLogIgnored() public {
        IReactive.LogRecord memory log_ = _heartbeatLog(11);
        log_.chainId = 1;
        log_.contractAddress = alice;
        log_.topic0 = 0;

        _assertHeartbeatIgnored(log_);

        assertFalse(reactive.stale());
    }

    function test_HealthyHeartbeatsDoNotIncrementRecovery() public {
        _send(_heartbeatLog(1));
        _send(_heartbeatLog(2));

        assertEq(uint256(reactive.recoveryCount()), 0);
        assertFalse(reactive.stale());
    }

    // -------------------------------------------------------------------------
    // Cron10 validation and stale detection
    // -------------------------------------------------------------------------

    function test_CronBeforeTimeoutDoesNothing() public {
        _configureRecipient();
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout() - 1);

        _send(_cronLog());

        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);
        assertEq(uint256(reactive.callbackSequence()), 0);
    }

    function test_CronAfterTimeoutRequestsPauseOnce() public {
        _configureRecipient();
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        vm.expectEmit(false, false, false, true, address(reactive));
        emit StaleDetected(block.timestamp);
        vm.expectEmit(true, false, false, true, address(reactive));
        emit PauseRequested(destination, 400_000, 1);
        _send(_cronLog());

        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 0);
        assertEq(uint256(reactive.callbackSequence()), 1);
        assertEq(system.callbackRequestCount(), 1);

        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = system.callbackRequests(0);
        assertEq(chainId, 84532);
        assertEq(recipient, destination);
        assertEq(uint256(gasLimit), 400_000);
        assertEq(payload, _pausePayload(1));
    }

    function test_RepeatedCronWhileStaleDoesNotRequestAnotherPause() public {
        _configureRecipient();
        _makeStale();

        vm.warp(vm.getBlockTimestamp() + 1_000);
        _send(_cronLog());
        _send(_cronLog());

        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 1);
        assertEq(uint256(reactive.callbackSequence()), 1);
    }

    function test_WrongCronChainIgnored() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        log_.chainId = 1;
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        _send(log_);

        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);
    }

    function test_WrongCronEmitterIgnored() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        log_.contractAddress = alice;
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        _send(log_);

        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);
    }

    function test_WrongCronTopicIgnored() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        log_.topic0 = uint256(keccak256("Cron1(uint256)"));
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        _send(log_);

        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);
    }

    function test_CronLiveShapeDataEmptyOpCodeTwo() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        assertEq(log_.data.length, 0);
        assertEq(log_.opCode, 2);
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        _send(log_);

        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 1);
    }

    function test_CronDoesNotDecodeDataOrRequireOpCodeOne() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        log_.data = hex"deadbeef";
        log_.opCode = 0;
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        _send(log_);

        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 1);
    }

    // -------------------------------------------------------------------------
    // Recovery
    // -------------------------------------------------------------------------

    function test_FirstRecoveryHeartbeatDoesNotResume() public {
        _configureRecipient();
        _makeStale();

        vm.warp(vm.getBlockTimestamp() + 10);
        vm.expectEmit(true, false, false, true, address(reactive));
        emit RecoveryHeartbeat(2, 1);
        _send(_heartbeatLog(2));

        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertEq(system.callbackRequestCount(), 1);
        assertEq(uint256(reactive.callbackSequence()), 1);
    }

    function test_SecondDistinctHeartbeatResumesOnce() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));
        assertEq(uint256(reactive.recoveryCount()), 1);

        vm.warp(vm.getBlockTimestamp() + 10);
        vm.expectEmit(false, false, false, true, address(reactive));
        emit Resumed(block.timestamp);
        vm.expectEmit(true, false, false, true, address(reactive));
        emit ResumeRequested(destination, 400_000, 2);
        _send(_heartbeatLog(3));

        assertFalse(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 0);
        assertEq(system.callbackRequestCount(), 2);
        assertEq(uint256(reactive.callbackSequence()), 2);

        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = system.callbackRequests(1);
        assertEq(chainId, 84532);
        assertEq(recipient, destination);
        assertEq(uint256(gasLimit), 400_000);
        assertEq(payload, _resumePayload(2));

        // Further healthy heartbeats do not request another resume.
        _send(_heartbeatLog(4));
        assertEq(system.callbackRequestCount(), 2);
        assertEq(uint256(reactive.callbackSequence()), 2);
    }

    function test_DuplicateHeartbeatDuringRecoveryDoesNotCount() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));
        assertEq(uint256(reactive.recoveryCount()), 1);

        _send(_heartbeatLog(2));
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertTrue(reactive.stale());

        _send(_heartbeatLog(3));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 2);
    }

    function test_OlderHeartbeatDuringRecoveryDoesNotCount() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(5));
        assertEq(uint256(reactive.recoveryCount()), 1);

        _send(_heartbeatLog(4));
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertTrue(reactive.stale());

        _send(_heartbeatLog(6));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 2);
    }

    function test_CronWhileRecoveringDoesNotDuplicatePauseOrResetRecovery() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));
        assertEq(uint256(reactive.recoveryCount()), 1);

        vm.warp(vm.getBlockTimestamp() + 1_000);
        _send(_cronLog());

        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertEq(system.callbackRequestCount(), 1);

        _send(_heartbeatLog(3));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 2);
    }

    function test_OneRecoveryHeartbeatThenSilenceKeepsStaleWithoutDuplicatePause() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));

        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());

        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertEq(system.callbackRequestCount(), 1);

        _send(_heartbeatLog(3));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 2);
    }

    function test_SecondStaleEpisodeRequestsSecondPauseAndResume() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));
        _send(_heartbeatLog(3));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 2);

        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());
        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 3);

        _send(_heartbeatLog(4));
        _send(_heartbeatLog(5));
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 4);

        (,,, bytes memory firstPause) = system.callbackRequests(0);
        (,,, bytes memory firstResume) = system.callbackRequests(1);
        (,,, bytes memory secondPause) = system.callbackRequests(2);
        (,,, bytes memory secondResume) = system.callbackRequests(3);
        assertEq(firstPause, _pausePayload(1));
        assertEq(firstResume, _resumePayload(2));
        assertEq(secondPause, _pausePayload(3));
        assertEq(secondResume, _resumePayload(4));
        assertEq(uint256(reactive.callbackSequence()), 4);
    }

    // -------------------------------------------------------------------------
    // Owner reassert
    // -------------------------------------------------------------------------

    function test_ReassertStateOnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.NotOwner.selector, alice));
        reactive.reassertState();
    }

    function test_ReassertWithoutRecipientReverts() public {
        vm.expectRevert(NullSignalReactive.RecipientNotConfigured.selector);
        reactive.reassertState();
    }

    function test_ReassertWhileHealthyRequestsResumeWithoutChangingState() public {
        _configureRecipient();
        uint256 liveness = reactive.lastHeartbeatAt();

        vm.expectEmit(true, false, false, true, address(reactive));
        emit StateReasserted(false, 1);
        vm.expectEmit(true, false, false, true, address(reactive));
        emit ResumeRequested(destination, 400_000, 1);
        reactive.reassertState();

        assertFalse(reactive.stale());
        assertEq(reactive.lastHeartbeatAt(), liveness);
        assertEq(uint256(reactive.recoveryCount()), 0);
        assertEq(uint256(reactive.callbackSequence()), 1);
        assertEq(system.callbackRequestCount(), 1);

        (,,, bytes memory payload) = system.callbackRequests(0);
        assertEq(payload, _resumePayload(1));
    }

    function test_ReassertWhileStaleRequestsPauseWithoutChangingState() public {
        _configureRecipient();
        _makeStale();
        uint256 liveness = reactive.lastHeartbeatAt();
        uint256 recovery = reactive.recoveryCount();
        uint256 lastNonce = reactive.lastNonce();

        vm.expectEmit(true, false, false, true, address(reactive));
        emit StateReasserted(true, 2);
        vm.expectEmit(true, false, false, true, address(reactive));
        emit PauseRequested(destination, 400_000, 2);
        reactive.reassertState();

        assertTrue(reactive.stale());
        assertEq(reactive.lastHeartbeatAt(), liveness);
        assertEq(uint256(reactive.recoveryCount()), recovery);
        assertEq(uint256(reactive.lastNonce()), lastNonce);
        assertEq(uint256(reactive.callbackSequence()), 2);
        assertEq(system.callbackRequestCount(), 2);

        (,,, bytes memory payload) = system.callbackRequests(1);
        assertEq(payload, _pausePayload(2));
    }

    function test_ReassertAfterMissedCallbackUsesFreshSequence() public {
        _configureRecipient();
        _makeStale(); // pause seq 1

        // Simulate a destination that never saw the first callback, then recover by reasserting.
        vm.expectEmit(true, false, false, true, address(reactive));
        emit StateReasserted(true, 2);
        reactive.reassertState();

        (,,, bytes memory first) = system.callbackRequests(0);
        (,,, bytes memory second) = system.callbackRequests(1);
        assertEq(first, _pausePayload(1));
        assertEq(second, _pausePayload(2));
        assertTrue(reactive.stale());
    }

    // -------------------------------------------------------------------------
    // Callback-request failure rollback
    // -------------------------------------------------------------------------

    function test_PauseRequestRevertRollsBackStaleAndSequence() public {
        _configureRecipient();
        IReactive.LogRecord memory log_ = _cronLog();
        system.setRevertCallbacks(true);
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());

        vm.expectRevert(_callbackRequestFailure());
        _send(log_);

        assertFalse(reactive.stale());
        assertEq(uint256(reactive.callbackSequence()), 0);
        assertEq(system.callbackRequestCount(), 0);
        assertEq(uint256(reactive.recoveryCount()), 0);
    }

    function test_ResumeRequestRevertRollsBackHeartbeatState() public {
        _configureRecipient();
        _makeStale();
        _send(_heartbeatLog(2));
        assertEq(uint256(reactive.recoveryCount()), 1);

        IReactive.LogRecord memory log_ = _heartbeatLog(3);
        system.setRevertCallbacks(true);

        vm.expectRevert(_callbackRequestFailure());
        _send(log_);

        // The whole heartbeat is rolled back: no partial recovery/resume state.
        assertTrue(reactive.stale());
        assertEq(uint256(reactive.recoveryCount()), 1);
        assertEq(uint256(reactive.lastNonce()), 2);
        assertEq(uint256(reactive.callbackSequence()), 1);
        assertEq(system.callbackRequestCount(), 1);
    }

    function test_ReassertRequestRevertRollsBackSequence() public {
        _configureRecipient();
        _makeStale();
        system.setRevertCallbacks(true);

        vm.expectRevert(_callbackRequestFailure());
        reactive.reassertState();

        assertTrue(reactive.stale());
        assertEq(uint256(reactive.callbackSequence()), 1);
        assertEq(system.callbackRequestCount(), 1);
    }

    // -------------------------------------------------------------------------
    // Configuration
    // -------------------------------------------------------------------------

    function test_NoRecipientPreventsPauseUntilConfigured() public {
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());

        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);

        _configureRecipient();
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());

        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 1);
    }

    function test_FirstRecipientConfigurationStartsLivenessClock() public {
        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout() + 1_000);

        _configureRecipient();
        assertEq(reactive.lastHeartbeatAt(), block.timestamp);

        _send(_cronLog());
        assertFalse(reactive.stale());
        assertEq(system.callbackRequestCount(), 0);

        vm.warp(reactive.lastHeartbeatAt() + reactive.heartbeatTimeout());
        _send(_cronLog());
        assertTrue(reactive.stale());
        assertEq(system.callbackRequestCount(), 1);
    }

    function test_RecipientChangeWhileHealthyDoesNotResetLivenessClock() public {
        _configureRecipient();
        vm.warp(1_000);
        _send(_heartbeatLog(1));
        uint256 acceptedAt = reactive.lastHeartbeatAt();

        vm.warp(acceptedAt + 30);
        reactive.setCallbackRecipient(alice);
        assertEq(reactive.lastHeartbeatAt(), acceptedAt);

        vm.warp(acceptedAt + reactive.heartbeatTimeout() - 1);
        _send(_cronLog());
        assertFalse(reactive.stale());

        vm.warp(acceptedAt + reactive.heartbeatTimeout());
        _send(_cronLog());
        assertTrue(reactive.stale());
    }

    function test_RecipientLockedWhileStale() public {
        _configureRecipient();
        _makeStale();

        vm.expectRevert(NullSignalReactive.RecipientLockedWhileStale.selector);
        reactive.setCallbackRecipient(alice);
    }

    function test_SetCallbackRecipientOnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.NotOwner.selector, alice));
        reactive.setCallbackRecipient(destination);
    }

    function test_SetCallbackRecipientRejectsZero() public {
        vm.expectRevert(NullSignalReactive.ZeroAddress.selector);
        reactive.setCallbackRecipient(address(0));
    }

    function test_SetCallbackRecipientEmitsEvent() public {
        vm.expectEmit(true, true, false, true, address(reactive));
        emit CallbackRecipientUpdated(address(0), destination);
        reactive.setCallbackRecipient(destination);

        assertEq(reactive.callbackRecipient(), destination);
    }

    function test_SetHeartbeatTimeoutOnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.NotOwner.selector, alice));
        reactive.setHeartbeatTimeout(120);
    }

    function test_SetHeartbeatTimeoutBounds() public {
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.InvalidHeartbeatTimeout.selector, uint256(9)));
        reactive.setHeartbeatTimeout(9);

        uint256 tooLarge = reactive.MAX_HEARTBEAT_TIMEOUT() + 1;
        vm.expectRevert(abi.encodeWithSelector(NullSignalReactive.InvalidHeartbeatTimeout.selector, tooLarge));
        reactive.setHeartbeatTimeout(tooLarge);
    }

    function test_SetHeartbeatTimeoutAcceptsBounds() public {
        reactive.setHeartbeatTimeout(10);
        assertEq(reactive.heartbeatTimeout(), 10);

        reactive.setHeartbeatTimeout(30 days);
        assertEq(reactive.heartbeatTimeout(), 30 days);
    }

    function test_SetHeartbeatTimeoutEmitsEvent() public {
        vm.expectEmit(false, false, false, true, address(reactive));
        emit HeartbeatTimeoutUpdated(TIMEOUT, 120);
        reactive.setHeartbeatTimeout(120);

        assertEq(reactive.heartbeatTimeout(), 120);
    }

    // -------------------------------------------------------------------------
    // Wire format and funding
    // -------------------------------------------------------------------------

    function test_CallbackPayloadUsesAddressZeroThenSequence() public {
        _configureRecipient();
        _makeStale();

        (,,, bytes memory payload) = system.callbackRequests(0);
        assertEq(payload.length, 68);
        assertEq(payload, _pausePayload(1));

        bytes memory firstArgument = new bytes(32);
        bytes memory secondArgument = new bytes(32);
        for (uint256 i = 0; i < 32; i++) {
            firstArgument[i] = payload[4 + i];
            secondArgument[i] = payload[36 + i];
        }
        assertEq(abi.decode(firstArgument, (address)), address(0));
        assertEq(abi.decode(secondArgument, (uint64)), 1);
    }

    function test_ReactiveAcceptsFunding() public {
        vm.deal(alice, 1 ether);

        vm.prank(alice);
        (bool success,) = address(reactive).call{ value: 1 ether }("");

        assertTrue(success);
        assertEq(address(reactive).balance, 1 ether);
    }
}
