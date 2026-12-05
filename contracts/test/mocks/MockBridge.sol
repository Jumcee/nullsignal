// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { MockCallbackProxy } from "./MockCallbackProxy.sol";

/// @title MockBridge
/// @notice Small local helper that represents the off-chain Reactive bridge/operator. It injects
///         the Reactive contract address into the reserved first payload argument and then asks
///         the callback proxy to forward the payload unchanged.
/// @dev This is the only place in the local test model that writes the sender. The on-chain proxy
///      never invents or replaces it.
contract MockBridge {
    /// @notice Emitted after the sender is injected, before forwarding.
    event SenderInjected(address indexed sender, bytes payload);

    /// @notice Injects `sender_` into the first argument of `payload_` and forwards it via `proxy_`.
    /// @param proxy_ The callback proxy that will call the destination.
    /// @param target_ The destination contract.
    /// @param payload_ ABI-encoded call with `address(0)` reserved as the first argument.
    /// @param sender_ The Reactive contract address to inject.
    /// @return returnData The destination's return data (or its revert data on failure).
    function deliver(address proxy_, address target_, bytes calldata payload_, address sender_)
        external
        returns (bytes memory returnData)
    {
        require(payload_.length >= 36, "MockBridge: payload too short");

        bytes memory injected = payload_;
        // Layout: [4-byte selector][32-byte first argument]. Overwrite the first argument only.
        assembly {
            mstore(add(injected, 36), sender_)
        }

        emit SenderInjected(sender_, injected);
        return MockCallbackProxy(payable(proxy_)).forward(target_, injected);
    }
}
