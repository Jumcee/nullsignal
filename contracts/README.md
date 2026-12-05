# NullSignal

NullSignal is a cross-chain liveness watchdog. It detects heartbeat silence on Base Sepolia,
asks a Reactive Network contract on Lasna to pause a protected service, and then **reads the
destination back** to check whether the pause actually happened.

> **Status:** local implementation and local tests only. No NullSignal contract has been
> deployed, no wallet has been connected, no transaction has been broadcast, and no testnet
> funds have been spent. This is a testnet MVP and has not been independently audited or
> production-hardened.

## Why silence matters

A monitor that only watches for errors cannot distinguish:

- a service that is healthy;
- a service that is down but has not produced an error; and
- a monitor that is itself broken.

NullSignal treats **silence** as the signal. If the heartbeat source goes quiet past a
threshold, the protected service is paused so a human can investigate instead of letting a
possibly compromised or wedged service keep serving traffic.

The most important claim is deliberately narrow:

> A callback request is not a confirmation. NullSignal compares the Reactive contract's
> intended action with the destination's observed `isPaused()` state and reports divergence.

Most monitors tell you that something went wrong. NullSignal also checks whether the
protective action actually happened.

## Architecture

| Component | Chain | Role |
|---|---|---|
| `HeartbeatEmitter` | Base Sepolia (84532) | Owner-triggered monotonic `Heartbeat(uint64)` source |
| `NullSignalReactive` | Lasna (5318007) | Watches heartbeats and Cron10; detects silence; requests authenticated callbacks |
| `ProtectedService` | Base Sepolia (84532) | Destination; only the verified callback path can pause/resume it |

```text
Base Sepolia                 Reactive Lasna                 Base Sepolia
HeartbeatEmitter  ────────▶  NullSignalReactive  ────────▶  ProtectedService
  Heartbeat(nonce)             stale / recovery             pause(address,uint64)
                               callbackSequence             resume(address,uint64)
                                                             paused / lastCallbackSequence

Dashboard ── reads all three ──▶ compares intended action with observed destination state
```

### State machine

```text
HEALTHY ── silence >= heartbeatTimeout ──▶ STALE
STALE   ── bridge/proxy delivers pause ──▶ PAUSED
STALE   ── two distinct newer heartbeats ──▶ HEALTHY + resume requested
PAUSED  ── resume request observed ──▶ HEALTHY
any     ── owner reassertState() ──▶ re-request matching current stale state (new sequence)
```

- A stale episode starts only when a callback recipient is configured, so there is always a
  destination to notify.
- Repeated Cron10 records during one episode do not queue duplicate pauses.
- Two **distinct, strictly increasing** valid heartbeats are required to leave a stale
  episode. One stray or replayed pulse is not enough.
- `reassertState()` is owner-only. It reuses the same internal callback path, issues a fresh
  sequence, and does **not** change the `stale` flag. It reverts if no recipient is set.

## Callback ordering and wire format

Every pause/resume request gets a monotonically increasing `uint64` sequence:

```solidity
payload = abi.encodeWithSelector(
    selector,          // pause(address,uint64) or resume(address,uint64)
    address(0),        // reserved first argument, injected by the Reactive bridge
    sequence           // consumed by ProtectedService for ordering
);
```

- The bridge/transport injects the Reactive sender into the reserved first argument.
- The callback proxy forwards the payload unchanged; it does not invent a sender.
- `ProtectedService` requires **both** the verified proxy caller (`onlyServiceProvider`) and
  the injected Reactive sender (`onlyCallbackSender`).
- `ProtectedService` rejects `sequence <= lastCallbackSequence` with
  `StaleCallbackSequence(sequence, lastSequence)`.
- `lastCallbackSequence` is updated only after the authorization and sequence checks pass.
- A delayed or duplicated old pause therefore cannot undo a newer resume.
- A newer duplicate transition is idempotent for state but still records the newer sequence,
  so the next request must be strictly newer.

| Call | Selector |
|---|---|
| `pause(address,uint64)` | `0xe87ed018` |
| `resume(address,uint64)` | `0x1f0ca4a6` |
| `reassertState()` | `0xb50b4251` |

## Repository layout

```text
contracts/
  src/
    HeartbeatEmitter.sol        Owner-only monotonic heartbeat source
    NullSignalReactive.sol      Staleness detector, sequence, reassert
    ProtectedService.sol        Authenticated sequence-ordered destination
  test/
    HeartbeatEmitter.t.sol
    NullSignalReactive.t.sol
    ProtectedService.t.sol
    NullSignalLoop.t.sol        Full local loop: request -> bridge -> proxy -> destination
    mocks/
      MockSystemContract.sol    Records subscriptions/callback requests at 0x8888...8888
      MockCallbackProxy.sol     Forwards unchanged and reports CallbackFailure
      MockBridge.sol            Injects the Reactive sender into the reserved argument
frontend/
  index.html                    Static, dependency-free dashboard
  styles.css
  app.js                        Direct JSON-RPC reads + injected-wallet reassert
```

## Toolchain

- Foundry `1.9.0`
- `solc 0.8.38`
- EVM target: `cancun`
- `reactive-lib-omni` `v0.1.0`, commit `3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8`
- `forge-std` `1.17.0`

The `lib/` directories are vendored in this working tree, so the contracts build without
network access. They are not git submodules.

## Build and test

```bash
cd contracts
export PATH=/home/jumcee/.foundry/bin:$PATH

forge build
forge test -vvv
forge fmt --check
```

Current local result (2026-12-05):

- `forge build`: exit `0`
- `forge test -vvv`: exit `0`, **91 passed / 0 failed / 0 skipped**
- `forge fmt --check`: exit `0`

The 91 local tests cover authorization, validation, state transitions, idempotency, payload
encoding, event shapes, sequence ordering, old-pause-after-newer-resume rejection, reassert
recovery, full local loop delivery, callback-method failure not counting as success, and
callback-request rollback. They do **not** prove live Reactive delivery, live proxy delivery,
live funding/gas/debt behavior, or live end-to-end timing.

## Run the dashboard

No build step and no npm install are required. From the repository root:

```bash
python3 -m http.server 8080 --directory frontend
```

Open `http://localhost:8080` and use **Settings** to enter:

- Lasna RPC (default `https://lasna-rpc.rnk.dev/`)
- Base Sepolia RPC (default `https://sepolia.base.org`)
- `NullSignalReactive` address
- `ProtectedService` address
- `HeartbeatEmitter` address (optional; used for timeline logs)
- Timeline lookback in blocks

Until addresses are saved, the dashboard shows an honest unconfigured state. It never invents
addresses, events, transaction hashes, balances, or callback confirmations.

The dashboard surfaces three separate facts:

1. **Liveness** on Base Sepolia (last heartbeat, age, timeout, nonce).
2. **Reactive intent** on Lasna (`stale`, callback sequence, recovery count, recipient).
3. **Actual destination state** on Base Sepolia (`isPaused()`, applied sequence, last
   transition, protected-action count).

It shows a divergence banner when `stale` and `isPaused()` disagree, and flags a newer requested
sequence that the destination has not applied yet. Timeline entries label intent and destination
events separately, with explorer transaction links when a real hash exists.

**Preview demo** is a clearly labelled simulated walkthrough. It is useful for screenshots and
UX review before deployment, but it is not chain data and it cannot send transactions.

### Owner reassert

The **Reassert state** button is enabled only when:

- the Reactive contract is readable;
- an injected wallet is connected; and
- the connected account equals `NullSignalReactive.owner()`.

The dashboard switches the wallet to Lasna (adding the chain if the wallet asks), then sends
`reassertState()` with no automatic signing. The UI labels the result as *submitted*, not
confirmed, and refreshes reads afterward. Check the destination state before and after.

## Deployment

Deployment is deliberately manual and owner-controlled. No deployment evidence is recorded in
this README until real transactions exist. See [`../DEPLOYMENTS.md`](../DEPLOYMENTS.md) for the
canonical address, funding, and evidence log.

Suggested order (review every constructor argument before signing):

1. Deploy `HeartbeatEmitter()` on Base Sepolia. The deployer becomes the immutable owner.
2. Deploy `NullSignalReactive(heartbeatEmitter, heartbeatTimeout)` on Lasna.
   Timeout bounds are `10` seconds to `30 days`.
3. Deploy `ProtectedService(callbackProxy, nullSignalReactive)` on Base Sepolia.
   Use the verified Base Sepolia callback proxy recorded in `DEPLOYMENTS.md`; re-verify it
   before use.
4. Call `setCallbackRecipient(destination)` on the Reactive contract. This starts the liveness
   clock, so the deployment gap does not immediately trigger a false pause.
5. Fund the Reactive contract for callback requests and fund the destination/proxy for
   callback delivery. Re-query the live system/proxy configuration before funding.
6. Verify the source and record addresses, deployment transactions, and funding in
   `DEPLOYMENTS.md`.
7. Record the actual heartbeat, stale detection, pause callback, two recovery heartbeats, and
   resume callback transactions. Leave them marked pending until they exist.

**Deployment blockers until the owner acts:** the three contract addresses, a funded Base
Sepolia deployer, Lasna lREACT for the Reactive contract, Base Sepolia ETH for the destination
and callback fees, and the verified callback proxy address. No keys or seed phrases should be
pasted into commands, chat, or the repository.

## Demo flow

1. Show the dashboard unconfigured or live, and point out the three facts.
2. Pulse `HeartbeatEmitter.pulse()` on Base Sepolia.
3. Wait past `heartbeatTimeout` for the Cron10-driven stale detection, or use the local tests
   to show the same transition.
4. Observe the pause request on Lasna and the destination `isPaused() = true` read on Base.
5. Attempt `ProtectedService.protectedAction()`; it must revert with `ServicePaused()`.
6. Send two distinct heartbeats. Show `recoveryCount` going `1/2`, then the resume request.
7. Read the destination back: `isPaused() = false` and the applied sequence advanced.
8. Optional divergence demo: request a pause but do not deliver it; the dashboard shows
   **pause requested, destination still live**. Then call `reassertState()` and deliver the
   fresh sequence.

The heartbeat emitter is an **owner-triggered simulated source**, not a production oracle.
Silence is only as trustworthy as the source that is supposed to break it.

## Operational notes

- **Callback failure:** the live proxy reports a destination revert through `CallbackFailure`
  rather than bubbling it. A request event is not proof of delivery. Read `isPaused()` and
  `lastCallbackSequence()` on the destination.
- **Destination debt:** the live proxy and system contract account for fees and debt. The local
  mocks simplify this. If the destination or Reactive contract is underfunded, callbacks may not
  be delivered even though the request was recorded. Check reserves/debt and fund deliberately.
- **Gas limits:** callbacks request `400_000` gas. The live proxy adds overhead
  (`_extraGas`, `_maxChargeGas`, gas-price coefficient). Re-query these values before relying on
  a fixed budget.
- **Reassert after a miss:** check the actual destination state first. `reassertState()` does not
  change `stale`; it only re-requests the matching pause or resume with a fresh sequence. If the
  destination is already in the intended state, a transition no-op still advances the sequence.
- **Sequence rule:** never reuse or lower a sequence. The destination rejects anything at or
  below `lastCallbackSequence`.
- **Recipient changes:** the recipient cannot change during a stale episode, but a change made
  while a callback is in flight can still orphan the old destination. Wait for delivery
  confirmation before changing it.
- **Owner key:** the owner can change the recipient and timeout and call `reassertState()`.
  Ownership is immutable (there is no transfer function). Use a deliberate deployer key or a
  multisig where possible; owner-key compromise is an accepted testnet risk.
- **Timeout choice:** the `10` second minimum is a demo value. Choose a production timeout that
  reflects the real heartbeat cadence and acceptable detection latency.
- **Proxy upgrades:** the Base Sepolia callback proxy is upgradeable. Re-verify its
  implementation and fee configuration after any upgrade.

## Mock simplifications

The local tests keep production semantics that NullSignal depends on, but do not reproduce the
entire live system:

- `MockBridge` is the only local component that injects the Reactive sender. The proxy forwards
  the payload unchanged.
- `MockCallbackProxy` emits `CallbackFailure` on a destination revert, mirroring the live proxy,
  but does not implement the operator allowlist, debt/reserve accounting, gas overhead, or fee
  charging.
- `MockSystemContract` records subscriptions and callback requests at `0x8888...8888`. Its
  `revertCallbacks` and `debtOverride` controls are test-only.

## Limitations

- No live deployment or live end-to-end proof exists yet.
- The project has not been independently audited and is not production-ready.
- The testnet heartbeat source is simulated and owner-triggered.
- Reactive-side liveness uses Reactive `block.timestamp`; validators can move it within bounds.
- The dashboard depends on the configured public RPCs and their CORS/log-range behavior.
