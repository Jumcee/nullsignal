// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title MockCallbackProxy
/// @notice Local harness for the destination-side forwarding behavior of the Base Sepolia callback
///         proxy. The proxy itself does not inject or replace the sender: the Reactive bridge
///         supplies the sender in the reserved first payload argument, and this proxy forwards the
///         payload unchanged to the destination.
/// @dev Simplifications versus the live proxy: no operator allowlist, no debt/reserve accounting,
///      no gas overhead, and no fee charging. It does model the important production behavior that
///      a destination revert is reported with `CallbackFailure` instead of reverting the proxy call.
contract MockCallbackProxy {
    /// @notice Emitted after a callback is delivered successfully.
    event Delivered(address indexed target, bytes payload, bytes returnData);

    /// @notice Emitted when the destination rejects the callback (mirrors the live proxy).
    event CallbackFailure(address indexed target, bytes payload);

    /// @notice Forwards `payload_` to `target_` without modifying it.
    /// @param target_ The destination contract.
    /// @param payload_ The already-injected ABI-encoded callback.
    /// @return returnData The destination's return data (or its revert data on failure).
    function forward(address target_, bytes calldata payload_) external returns (bytes memory returnData) {
        (bool success, bytes memory result) = target_.call(payload_);
        if (!success) {
            emit CallbackFailure(target_, payload_);
            return result;
        }

        emit Delivered(target_, payload_, result);
        return result;
    }

    receive() external payable { }
}
