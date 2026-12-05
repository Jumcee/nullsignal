// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

/// @title HeartbeatEmitter
/// @notice Owner-controlled liveness heartbeat source deployed on Base Sepolia.
/// @dev The nonce is intentionally non-indexed so the Reactive contract can decode it from `data`.
contract HeartbeatEmitter {
    /// @notice Thrown when a non-owner calls an owner-only function.
    /// @param caller The unauthorized caller.
    error NotOwner(address caller);

    /// @notice Emitted for every successful pulse.
    /// @param nonce The emitted heartbeat nonce. Non-indexed by design.
    event Heartbeat(uint64 nonce);

    /// @notice Address allowed to call `pulse()`.
    address public immutable owner;

    /// @notice Last emitted heartbeat nonce.
    uint64 public nonce;

    modifier onlyOwner() {
        if (msg.sender != owner) {
            revert NotOwner(msg.sender);
        }
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Emits a new heartbeat with the next monotonic nonce.
    /// @dev Checked arithmetic prevents a `uint64` wrap-around from ever producing a lower nonce.
    /// @return newNonce The nonce that was emitted.
    function pulse() external onlyOwner returns (uint64 newNonce) {
        newNonce = ++nonce;
        emit Heartbeat(newNonce);
    }
}
