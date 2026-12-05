// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { AbstractReactive } from "reactive-lib-omni/base/AbstractReactive.sol";
import { ISystemContract } from "reactive-lib-omni/interfaces/ISystemContract.sol";
import { IReactive } from "reactive-lib-omni/interfaces/IReactive.sol";

/// @title NullSignalReactive
/// @notice Lasna Reactive contract that turns heartbeat silence into an authenticated pause callback.
/// @dev Phase 0 findings are encoded as explicit validation:
///      - Heartbeat logs must come from Base Sepolia (84532), the configured emitter, the
///        `Heartbeat(uint64)` topic, and `opCode == 1`. The nonce is decoded from `data`.
///      - Cron10 logs must come from the current Lasna chain, the legacy CRON emitter, and the
///        verified `Cron10(uint256 indexed number)` topic. `data` is never decoded and
///        `opCode` is not required to be `1` (the live log used `opCode == 2`).
contract NullSignalReactive is AbstractReactive {
    /// @notice Thrown when a non-owner calls an owner-only function.
    /// @param caller The unauthorized caller.
    error NotOwner(address caller);

    /// @notice Thrown when a required address is zero.
    error ZeroAddress();

    /// @notice Thrown when a heartbeat timeout is outside the allowed range.
    /// @param timeout The rejected timeout.
    error InvalidHeartbeatTimeout(uint256 timeout);

    /// @notice Thrown when the callback recipient is changed during a stale episode.
    error RecipientLockedWhileStale();

    /// @notice Thrown when a callback is requested before a recipient is configured.
    error RecipientNotConfigured();

    /// @notice Base Sepolia chain ID.
    uint256 public constant BASE_SEPOLIA_CHAIN_ID = 84532;

    /// @notice Legacy CRON emitter on Lasna.
    address public constant LEGACY_CRON_EMITTER = 0x0000000000000000000000000000000000fffFfF;

    /// @notice Verified topic0 of `Cron10(uint256 indexed number)`.
    uint256 public constant CRON10_TOPIC_0 = 0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687;

    /// @notice Topic0 of `Heartbeat(uint64)`.
    uint256 public constant HEARTBEAT_TOPIC_0 = uint256(keccak256("Heartbeat(uint64)"));

    /// @notice Gas limit requested for each destination callback.
    uint64 public constant CALLBACK_GAS_LIMIT = 400_000;

    /// @notice Number of distinct valid heartbeats required to resume after a pause.
    uint8 public constant HEARTBEATS_TO_RESUME = 2;

    /// @notice Minimum configurable heartbeat timeout.
    uint256 public constant MIN_HEARTBEAT_TIMEOUT = 10;

    /// @notice Maximum configurable heartbeat timeout.
    uint256 public constant MAX_HEARTBEAT_TIMEOUT = 30 days;

    /// @notice `pause(address,uint64)` selector.
    // The cast intentionally keeps the low 4 bytes of the keccak256 hash.
    // forge-lint: disable-next-line(unsafe-typecast)
    bytes4 public constant PAUSE_SELECTOR = bytes4(keccak256("pause(address,uint64)"));

    /// @notice `resume(address,uint64)` selector.
    // The cast intentionally keeps the low 4 bytes of the keccak256 hash.
    // forge-lint: disable-next-line(unsafe-typecast)
    bytes4 public constant RESUME_SELECTOR = bytes4(keccak256("resume(address,uint64)"));

    /// @notice Base Sepolia heartbeat emitter this contract watches.
    address public immutable heartbeatEmitter;

    /// @notice Contract owner allowed to configure the recipient and timeout.
    address public immutable owner;

    /// @notice Base Sepolia destination that receives pause/resume callbacks.
    address public callbackRecipient;

    /// @notice Silence duration, in seconds, that marks the heartbeat stale.
    uint256 public heartbeatTimeout;

    /// @notice Lasna timestamp of the last accepted heartbeat.
    uint256 public lastHeartbeatAt;

    /// @notice Highest accepted heartbeat nonce.
    uint64 public lastNonce;

    /// @notice Whether the heartbeat is currently considered stale.
    bool public stale;

    /// @notice Number of distinct valid heartbeats accepted during the current stale episode.
    uint8 public recoveryCount;

    /// @notice Monotonically increasing sequence attached to every callback request.
    uint64 public callbackSequence;

    /// @notice Emitted when a heartbeat is accepted while healthy.
    event HeartbeatReceived(uint64 indexed nonce, uint256 timestamp);

    /// @notice Emitted when silence is first detected.
    event StaleDetected(uint256 timestamp);

    /// @notice Emitted for each heartbeat accepted during a stale episode.
    event RecoveryHeartbeat(uint64 indexed nonce, uint8 recoveryCount);

    /// @notice Emitted when a stale episode ends and service is resumed.
    event Resumed(uint256 timestamp);

    /// @notice Emitted when a pause callback is requested.
    event PauseRequested(address indexed recipient, uint64 gasLimit, uint64 sequence);

    /// @notice Emitted when a resume callback is requested.
    event ResumeRequested(address indexed recipient, uint64 gasLimit, uint64 sequence);

    /// @notice Emitted when the owner reasserts the callback matching the current stale state.
    event StateReasserted(bool indexed stale, uint64 sequence);

    /// @notice Emitted when the callback recipient changes.
    event CallbackRecipientUpdated(address indexed previousRecipient, address indexed newRecipient);

    /// @notice Emitted when the heartbeat timeout changes.
    event HeartbeatTimeoutUpdated(uint256 previousTimeout, uint256 newTimeout);

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner(msg.sender);
        }
        _;
    }

    /// @param heartbeatEmitter_ Base Sepolia heartbeat emitter. Must be non-zero.
    /// @param heartbeatTimeout_ Silence duration before a pause. Must be within bounds.
    constructor(address heartbeatEmitter_, uint256 heartbeatTimeout_) payable {
        if (heartbeatEmitter_ == address(0)) {
            revert ZeroAddress();
        }
        if (heartbeatTimeout_ < MIN_HEARTBEAT_TIMEOUT || heartbeatTimeout_ > MAX_HEARTBEAT_TIMEOUT) {
            revert InvalidHeartbeatTimeout(heartbeatTimeout_);
        }

        heartbeatEmitter = heartbeatEmitter_;
        heartbeatTimeout = heartbeatTimeout_;
        owner = msg.sender;
        lastHeartbeatAt = block.timestamp;

        SYSTEM.subscribe(
            BASE_SEPOLIA_CHAIN_ID,
            heartbeatEmitter_,
            HEARTBEAT_TOPIC_0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );

        SYSTEM.subscribe(
            block.chainid, LEGACY_CRON_EMITTER, CRON10_TOPIC_0, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE
        );
    }

    /// @notice Handles a log record delivered by the Reactive system contract.
    /// @dev Unrelated or malformed records are ignored without reverting.
    /// @param log_ The log record supplied by the system contract.
    function react(IReactive.LogRecord calldata log_) external onlySystem {
        if (
            log_.chainId == BASE_SEPOLIA_CHAIN_ID && log_.contractAddress == heartbeatEmitter
                && log_.topic0 == HEARTBEAT_TOPIC_0 && log_.opCode == 1
        ) {
            _handleHeartbeat(log_);
            return;
        }

        if (
            log_.chainId == block.chainid && log_.contractAddress == LEGACY_CRON_EMITTER
                && log_.topic0 == CRON10_TOPIC_0
        ) {
            _handleCron();
        }
    }

    /// @notice Sets the Base Sepolia destination for pause/resume callbacks.
    /// @dev The recipient cannot be changed during a stale episode, which keeps pause and resume
    ///      pointed at the same destination.
    /// @param recipient_ The new callback recipient. Must be non-zero.
    function setCallbackRecipient(address recipient_) external onlyOwner {
        if (recipient_ == address(0)) {
            revert ZeroAddress();
        }
        if (stale) {
            revert RecipientLockedWhileStale();
        }

        address previousRecipient = callbackRecipient;
        callbackRecipient = recipient_;

        // Start the liveness clock when the recipient is first configured. The destination is
        // deployed after the Reactive contract, so this grace period prevents the deployment gap
        // from immediately triggering a false pause.
        if (previousRecipient == address(0)) {
            lastHeartbeatAt = block.timestamp;
        }

        emit CallbackRecipientUpdated(previousRecipient, recipient_);
    }

    /// @notice Sets the silence duration that marks the heartbeat stale.
    /// @param heartbeatTimeout_ The new timeout in seconds. Must be within bounds.
    function setHeartbeatTimeout(uint256 heartbeatTimeout_) external onlyOwner {
        if (heartbeatTimeout_ < MIN_HEARTBEAT_TIMEOUT || heartbeatTimeout_ > MAX_HEARTBEAT_TIMEOUT) {
            revert InvalidHeartbeatTimeout(heartbeatTimeout_);
        }

        uint256 previousTimeout = heartbeatTimeout;
        heartbeatTimeout = heartbeatTimeout_;
        emit HeartbeatTimeoutUpdated(previousTimeout, heartbeatTimeout_);
    }

    /// @notice Re-requests the callback matching the current stale state without changing it.
    /// @dev The owner uses this after checking the actual destination state when a previous
    ///      callback was missed, delayed, or failed. A fresh sequence is attached so the
    ///      destination applies it instead of treating it as a duplicate.
    function reassertState() external onlyOwner {
        if (callbackRecipient == address(0)) {
            revert RecipientNotConfigured();
        }

        bool isStale = stale;
        // Emitted before the external call so off-chain consumers see the intent in the same
        // order it is submitted; a reverted request rolls the event back with the whole call.
        emit StateReasserted(isStale, callbackSequence + 1);
        _requestCallback(isStale ? PAUSE_SELECTOR : RESUME_SELECTOR, !isStale);
    }

    /// @dev Accepts a heartbeat only if its data is exactly one ABI-encoded `uint64` and its nonce
    ///      is strictly greater than the last accepted nonce. Liveness is recorded using the
    ///      Reactive-side `block.timestamp`, never a source-supplied timestamp.
    function _handleHeartbeat(IReactive.LogRecord calldata log_) internal {
        bytes memory data = log_.data;
        if (data.length != 32) {
            return;
        }

        // Decode as uint256 and range-check so a 32-byte payload with out-of-range upper bits is
        // ignored instead of reverting inside `abi.decode(..., (uint64))`.
        uint256 rawNonce = abi.decode(data, (uint256));
        if (rawNonce > type(uint64).max) {
            return;
        }

        // The range check above guarantees this cast cannot truncate.
        // forge-lint: disable-next-line(unsafe-typecast)
        uint64 nonce = uint64(rawNonce);
        if (nonce <= lastNonce) {
            return;
        }
        lastNonce = nonce;
        lastHeartbeatAt = block.timestamp;

        if (!stale) {
            emit HeartbeatReceived(nonce, block.timestamp);
            return;
        }

        recoveryCount += 1;
        emit RecoveryHeartbeat(nonce, recoveryCount);

        if (recoveryCount >= HEARTBEATS_TO_RESUME) {
            stale = false;
            recoveryCount = 0;
            emit Resumed(block.timestamp);
            _requestCallback(RESUME_SELECTOR, true);
        }
    }

    /// @dev A stale episode starts only when a recipient is configured, so a pause callback can
    ///      actually be requested. Repeated Cron10 records during the episode are no-ops.
    function _handleCron() internal {
        if (stale || callbackRecipient == address(0)) {
            return;
        }

        // `lastHeartbeatAt` is set at construction and on every accepted heartbeat, so it can
        // never be greater than the current Reactive-side timestamp. Liveness intentionally uses
        // Reactive-side time; validators can only move it within bounds.
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp - lastHeartbeatAt < heartbeatTimeout) {
            return;
        }

        stale = true;
        recoveryCount = 0;
        emit StaleDetected(block.timestamp);
        _requestCallback(PAUSE_SELECTOR, false);
    }

    /// @dev Builds a fixed payload with `address(0)` reserved for the bridge/operator sender
    ///      injection. The sequence follows it and is consumed by the destination for ordering.
    ///      The destination and payload shape cannot be chosen by an external caller.
    function _requestCallback(bytes4 selector_, bool isResume) internal {
        callbackSequence += 1;
        uint64 sequence = callbackSequence;
        bytes memory payload = abi.encodeWithSelector(selector_, address(0), sequence);
        address recipient = callbackRecipient;

        if (isResume) {
            emit ResumeRequested(recipient, CALLBACK_GAS_LIMIT, sequence);
        } else {
            emit PauseRequested(recipient, CALLBACK_GAS_LIMIT, sequence);
        }

        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: BASE_SEPOLIA_CHAIN_ID, recipient: recipient, gasLimit: CALLBACK_GAS_LIMIT, payload: payload
            })
        );
    }
}
