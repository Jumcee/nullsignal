# NullSignal — Test Results

**Date:** December 5, 2026  
**Status:** Local tests and live testnet verification completed.

## 1. Local Smart Contract Tests

The Solidity contracts were compiled and tested using Foundry.

| Test | Result |
|---|---|
| Contract compilation (`forge build`) | PASS |
| Unit and integration tests (`forge test`) | **91 passed, 0 failed, 0 skipped** |
| Formatting check (`forge fmt --check`) | PASS |

The test suite covers heartbeat processing, stale detection, pause and recovery logic, callback authorization, sequence ordering, replay protection, and failure handling.

## 2. Live Testnet Verification

The deployed system completed the following end-to-end cycle:

1. A missing heartbeat was detected.
2. An authenticated callback paused the protected service on Base Sepolia.
3. `protectedAction()` reverted while the service was paused.
4. Two distinct, increasing recovery heartbeats were processed.
5. The resume callback was delivered successfully.
6. `protectedAction()` succeeded after recovery.

**Final verified state:**
- Service paused: `false`
- Last callback sequence: `6`
- Protected action count: `1`
- Recovery: successful

## 3. Deployment Networks

- **Base Sepolia:** Heartbeat emitter and protected service.
- **Reactive Lasna:** Cross-chain monitoring and automation.

Contract addresses and transaction evidence are provided in `DEPLOYMENTS.md`.

## 4. Limitations

- The heartbeat emitter is a simulated source, not a production oracle.
- The deployment uses testnets and is a hackathon prototype.
- No independent security audit has been performed.
- Reactive callback execution requires sufficient funding.

