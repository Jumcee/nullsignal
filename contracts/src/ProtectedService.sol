// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { AbstractCallback } from "reactive-lib-omni/base/AbstractCallback.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";

/// @title ProtectedService
/// @notice Base Sepolia destination that can only be paused/resumed by the configured Reactive
///         contract through the verified callback proxy.
/// @dev Both `onlyServiceProvider` and `onlyCallbackSender` are required: the proxy must be the
///      caller, and the injected first payload argument must equal the configured Reactive address.
contract ProtectedService is AbstractCallback {
    /// @notice Thrown when the protected action is attempted while paused.
    error ServicePaused();

    /// @notice Thrown when a required constructor address is zero.
    error ZeroAddress();

    /// @notice Thrown when a callback sequence is not newer than the last applied sequence.
    /// @param sequence The rejected sequence.
    /// @param lastSequence The last sequence already applied.
    error StaleCallbackSequence(uint64 sequence, uint64 lastSequence);

    /// @notice Whether the service is currently paused.
    bool public paused;

    /// @notice Timestamp of the last pause/resume transition.
    uint256 public lastTransitionAt;

    /// @notice Number of successful protected action executions.
    uint256 public actionCount;

    /// @notice Highest callback sequence applied by this destination.
    uint64 public lastCallbackSequence;

    /// @notice Emitted when the service transitions to paused.
    event Paused(address indexed reactive, uint64 sequence, uint256 timestamp);

    /// @notice Emitted when the service transitions to healthy.
    event Resumed(address indexed reactive, uint64 sequence, uint256 timestamp);

    /// @notice Emitted when the protected action executes successfully.
    event ProtectedActionExecuted(address indexed caller, uint256 actionCount);

    /// @param callbackProxy_ The verified Base Sepolia callback proxy.
    /// @param callbackSender_ The NullSignalReactive address allowed to request transitions.
    constructor(IPayable callbackProxy_, address callbackSender_)
        payable
        AbstractCallback(callbackProxy_, callbackSender_)
    {
        if (address(callbackProxy_) == address(0) || callbackSender_ == address(0)) {
            revert ZeroAddress();
        }
    }

    /// @notice Pauses the service.
    /// @dev Idempotent for a newer sequence: a no-op while already paused, but the sequence is
    ///      still recorded. A sequence at or below the last applied sequence is rejected so a
    ///      delayed/duplicated pause cannot undo a newer resume.
    /// @param reactive_ The injected Reactive sender supplied by the bridge.
    /// @param sequence_ The monotonic callback sequence assigned by the Reactive contract.
    function pause(address reactive_, uint64 sequence_) external onlyServiceProvider onlyCallbackSender(reactive_) {
        if (sequence_ <= lastCallbackSequence) {
            revert StaleCallbackSequence(sequence_, lastCallbackSequence);
        }
        lastCallbackSequence = sequence_;

        if (paused) {
            return;
        }

        paused = true;
        lastTransitionAt = block.timestamp;
        emit Paused(reactive_, sequence_, block.timestamp);
    }

    /// @notice Resumes the service.
    /// @dev Idempotent for a newer sequence: a no-op while already healthy, but the sequence is
    ///      still recorded. A sequence at or below the last applied sequence is rejected.
    /// @param reactive_ The injected Reactive sender supplied by the bridge.
    /// @param sequence_ The monotonic callback sequence assigned by the Reactive contract.
    function resume(address reactive_, uint64 sequence_) external onlyServiceProvider onlyCallbackSender(reactive_) {
        if (sequence_ <= lastCallbackSequence) {
            revert StaleCallbackSequence(sequence_, lastCallbackSequence);
        }
        lastCallbackSequence = sequence_;

        if (!paused) {
            return;
        }

        paused = false;
        lastTransitionAt = block.timestamp;
        emit Resumed(reactive_, sequence_, block.timestamp);
    }

    /// @notice Protected business action. Reverts while the service is paused.
    /// @return The updated action count.
    function protectedAction() external returns (uint256) {
        if (paused) {
            revert ServicePaused();
        }

        actionCount += 1;
        emit ProtectedActionExecuted(msg.sender, actionCount);
        return actionCount;
    }
}
