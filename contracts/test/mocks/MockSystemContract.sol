// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "reactive-lib-omni/interfaces/ISystemContract.sol";

/// @title MockSystemContract
/// @notice Local test harness for the Reactive system contract at `0x8888...8888`.
/// @dev Tests deploy this contract and `vm.etch` its runtime code to the fixed system address.
///      It records subscriptions and callback requests so tests can assert exact wire values.
///      This is a mock: it does not prove live system-contract behavior.
contract MockSystemContract is ISystemContract {
    /// @notice Thrown when a test asks the mock to simulate a failed callback request.
    /// @param reason The simulated failure reason.
    error CallbackRequestReverted(string reason);

    /// @notice When true, `requestCallbackV_1_0` reverts. The test clears it explicitly because
    ///         a revert rolls back this flag as well.
    bool public revertCallbacks;

    /// @notice Simulated outstanding debt returned by `debt`.
    uint256 public debtOverride;

    /// @notice A recorded event subscription.
    struct Subscription {
        uint256 chainId;
        address contractAddress;
        uint256 topic0;
        uint256 topic1;
        uint256 topic2;
        uint256 topic3;
    }

    /// @notice A recorded callback request.
    struct CallbackRequestRecord {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    /// @notice All subscriptions recorded in order.
    Subscription[] public subscriptions;

    /// @notice All callback requests recorded in order.
    CallbackRequestRecord[] public callbackRequests;

    /// @notice Emitted when a subscription is recorded.
    event Subscribed(
        uint256 chainId, address contractAddress, uint256 topic0, uint256 topic1, uint256 topic2, uint256 topic3
    );

    /// @notice Emitted when a callback request is recorded.
    event CallbackRequested(uint256 chainId, address recipient, uint64 gasLimit, bytes payload);

    /// @notice Records an event subscription.
    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external override {
        subscriptions.push(Subscription(chainId_, contract_, topic0_, topic1_, topic2_, topic3_));
        emit Subscribed(chainId_, contract_, topic0_, topic1_, topic2_, topic3_);
    }

    /// @notice Unused by NullSignal; kept to satisfy the interface.
    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external pure override {
        revert("MockSystemContract: unsubscribe not implemented");
    }

    /// @inheritdoc ISystemContract
    function requestCallback(CallbackVersion, bytes memory) external pure override {
        revert("MockSystemContract: requestCallback not implemented");
    }

    /// @inheritdoc ISystemContract
    function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external override {
        if (revertCallbacks) {
            revert CallbackRequestReverted("simulated callback request failure");
        }

        callbackRequests.push(
            CallbackRequestRecord(config_.chainId, config_.recipient, config_.gasLimit, config_.payload)
        );
        emit CallbackRequested(config_.chainId, config_.recipient, config_.gasLimit, config_.payload);
    }

    /// @notice Toggles simulated callback-request failure.
    /// @param value True to make the next (and subsequent) requests revert.
    function setRevertCallbacks(bool value) external {
        revertCallbacks = value;
    }

    /// @notice Sets the simulated outstanding debt.
    /// @param value The value returned by `debt`.
    function setDebt(uint256 value) external {
        debtOverride = value;
    }

    /// @notice Reports the configured simulated debt for local tests.
    function debt(address) external view override returns (uint256) {
        return debtOverride;
    }

    /// @notice Number of recorded subscriptions.
    function subscriptionCount() external view returns (uint256) {
        return subscriptions.length;
    }

    /// @notice Number of recorded callback requests.
    function callbackRequestCount() external view returns (uint256) {
        return callbackRequests.length;
    }

    receive() external payable override { }
}
