# NullSignal
### Silence Is the Signal.

NullSignal is a cross-chain liveness watchdog built with Reactive Network. It detects missing heartbeat signals and automatically pauses a protected service when its expected activity stops.

Unlike ordinary monitoring systems that depend on receiving events, NullSignal treats the absence of an expected event as a signal requiring action.

## How It Works

1. **Heartbeat:** A heartbeat emitter on Base Sepolia produces sequential heartbeat events.
2. **Monitoring:** A Reactive contract on Lasna monitors heartbeat events and periodically checks for missed signals.
3. **Automatic protection:** When the heartbeat becomes stale, Reactive requests an authenticated callback to pause the protected service on Base Sepolia.
4. **Recovery:** Two distinct, increasing heartbeats are required before a resume callback is requested.
5. **Replay protection:** The destination contract uses increasing callback sequence numbers to reject stale or replayed callbacks.

## Deployed Contracts

| Component | Network | Address |
|---|---|---|
| HeartbeatEmitter | Base Sepolia | `0x359451AC3C73827A7653C0Ab7D30243844a55447` |
| NullSignalReactive | Reactive Lasna | `0x2Fad953E1F524e6590EdF50BDA6FCB391Dd4Fd96` |
| ProtectedService | Base Sepolia | `0x069F92465a8795a06A28B1e85f320D57CE29Bc8F` |

## Verified Results

- Successfully detected a missed heartbeat and paused the protected service.
- Confirmed that the protected action was blocked while paused.
- Processed two recovery heartbeats and delivered the resume callback.
- Confirmed that the protected service resumed.
- Successfully executed the protected action after recovery.
- Foundry test suite: **91 passed, 0 failed**.

See [deployment.md](deployment.md), [test_results.md](test_results.md), and [demo_script.md](demo_script.md) for further evidence.

## Technology

- Solidity
- Foundry
- Reactive Network
- Base Sepolia
- Reactive Lasna

## Limitations

This is a testnet hackathon prototype, not a production-audited system. The heartbeat emitter is simulated and owner-triggered rather than connected to an independent production oracle. Callback execution depends on available network fees and reserves.

## Project

**NullSignal — Silence Is the Signal.**