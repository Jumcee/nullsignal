# NullSignal — Deployments

**Last updated:** 2026-12-05 (final controlled live cycle completed)
**Status:** All three contracts are deployed, configured, and funded on the public testnets. A
controlled **timeout → pause → two-heartbeat recovery → resume → `protectedAction()`** cycle
completed and is recorded below. `heartbeatTimeout` is now `300` seconds. The final cycle
consumed the Reactive system reserve and left a small system debt, so another cycle requires
funding first.

> This file records only independently verified addresses and transactions. Do not add
> guessed addresses or tx hashes. Do not add private keys, seed phrases, `.env` values, or
> API secrets.

---

## 1. NullSignal deployments

| Contract | Chain | Address | Deployment tx | Constructor args | Verified | Funded |
|---|---|---|---|---|---|---|
| `HeartbeatEmitter` | Base Sepolia (84532) | `0x359451AC3C73827A7653C0Ab7D30243844a55447` | `0xb215776fc901bebe18dfe5c1e96075d3f573631d24f8145659a7872e9072bbbb` | none | bytecode, `owner`, and live nonce read | yes |
| `NullSignalReactive` | Lasna (5318007) | `0x2Fad953E1F524e6590EdF50BDA6FCB391Dd4Fd96` | `0x35f1606f96151f29a1249adf27d263788c2f9ec07ce2951149298f5e7e14557c` | (`0x359451AC3C73827A7653C0Ab7D30243844a55447`, `60`) | bytecode, configuration, and live cycle read | yes |
| `ProtectedService` | Base Sepolia (84532) | `0x069F92465a8795a06A28B1e85f320D57CE29Bc8F` | `0x1424925367ae88340b150ddaf125461aaa79107cbbb61b7bd509395194f8e8f1` | (`0x476F44b11F5C942c58f4c8E3d0300E5710743585`, `0x2Fad953E1F524e6590EdF50BDA6FCB391Dd4Fd96`) | bytecode, authorization, and live callbacks read | yes |

The Reactive contract was deployed with a `60`-second timeout for the demo and later raised to
`300` seconds with `setHeartbeatTimeout(300)` in Lasna tx
`0x7eb4336c2cb700321ce4df33d222176d708ff698654fe17a959aadd11ecca78e`. Raising the timeout
does **not** reset `lastHeartbeatAt`, `stale`, `recoveryCount`, or `callbackSequence`.

**Callback recipient configuration:** `NullSignalReactive.setCallbackRecipient(0x069F92465a8795a06A28B1e85f320D57CE29Bc8F)` succeeded on Lasna in
`0x727b189a884ce2094c4a7d746c5a6a006e8ae2b5eb299b918f7a97431225710f`.

**Read-back verification:** `HeartbeatEmitter.owner()` is
`0xF78391F0992E80959fe3Fe55340270D26C56E3Ae`; the Reactive emitter, owner, timeout, and
callback recipient match the table; the destination's callback sender and service provider
match the Reactive and verified proxy respectively.

### 1.1 Current live snapshot

Read on 2026-12-05 after the final cycle (about 15:13 UTC) and re-checked at 15:31 UTC with
the same result. Direct balances, system reserves, and system debts are deliberately listed as
separate accounting categories.

| Item | Value |
|---|---:|
| `HeartbeatEmitter.nonce()` | `9` |
| `NullSignalReactive.heartbeatTimeout()` | `300` seconds |
| `NullSignalReactive.lastHeartbeatAt()` | `1796483394` (2026-12-05 15:09:54 UTC) |
| `NullSignalReactive.lastNonce()` | `9` |
| `NullSignalReactive.recoveryCount()` | `0` |
| `NullSignalReactive.stale()` | `false` |
| `NullSignalReactive.callbackSequence()` | `6` |
| Reactive direct lREACT balance | `0.001718 lREACT` |
| Reactive SYSTEM reserve | `0 lREACT` |
| Reactive SYSTEM debt | `0.0045509 lREACT` |
| `ProtectedService.paused()` | `false` |
| `ProtectedService.lastCallbackSequence()` | `6` |
| `ProtectedService.actionCount()` | `1` |
| ProtectedService direct ETH balance | `0.0049954395848 ETH` |
| ProtectedService proxy reserve | `0 lREACT` |
| ProtectedService proxy debt | `0 lREACT` |
| Owner Lasna balance | `0.533045184 lREACT` |
| Owner Base Sepolia balance | `0.006587185273668007 ETH` |

The remaining system debt means the Reactive contract cannot process another callback request
until it is funded again. The destination is healthy and already funded.

At 15:31 UTC the state was re-read and was unchanged: `stale = false`, `paused = false`,
`callbackSequence = 6`, `actionCount = 1`. The 300-second timeout has elapsed since the last
heartbeat, but no new stale transition was observed because the Reactive reserve is `0`; the
system cannot charge for further reactions until it is funded. This is an accounting/liveness
observation, not a failed transition.

---

## 2. Official infrastructure (verified external, not NullSignal deployments)

| Contract | Chain | Address | Notes |
|---|---|---|---|
| Reactive system contract | Lasna (5318007) | `0x8888888888888888888888888888888888888888` | Code present; `SYSTEM` in `AbstractReactive` |
| Legacy CRON emitter | Lasna (5318007) | `0x0000000000000000000000000000000000fffFfF` | `LegacySystemContract`; Sourcify exact match; solc 0.8.30 |
| Base Sepolia callback proxy | Base Sepolia (84532) | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` | ERC1967 proxy; implementation `0x49E4AC6954E39c006B0a31955A26a9655c7CE059` |
| Base Sepolia faucet (for lREACT) | Base Sepolia (84532) | `0x2afaFD298b23b62760711756088F75B7409f5967` | `request(address)`; 1 ETH → 100 lREACT; max 5 ETH/tx |

### Live proxy configuration (read 2026-12-04)

| Parameter | Value |
|---|---:|
| `_gasPriceCoeffPer1000` | `1100` |
| `_extraGas` | `80000` |
| `_maxChargeGas` | `50000` |

### Live system configuration (read 2026-12-04)

| Parameter | Value |
|---|---:|
| `_gasPriceCoeffPer1000` | `1000` |
| `_extraGas` | `100000` |
| `_maxChargeGas` | `50000` |

> These values can change. Re-query before funding or running another cycle.

---

## 3. External evidence used in Phase 0 (not NullSignal)

These are third-party contracts/transactions observed read-only to prove the mechanism.
They are **not** part of NullSignal and must not be presented as NullSignal deployments.

| Item | Chain | Address / tx |
|---|---|---|
| Third-party Reactive contract | Lasna | `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09` |
| Third-party subscription tx | Lasna | `0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07` |
| `Cron10` event tx | Lasna | `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7` |
| Third-party Reactive tx | Lasna | `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e` |
| Third-party destination | Base Sepolia | `0x89D6efdf77FD1fE99091B896721a905e5493C862` |
| Base Sepolia delivery tx | Base Sepolia | `0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6` |

---

## 4. Deployment record (completed)

1. `HeartbeatEmitter()` deployed on Base Sepolia. The deployer became the immutable owner.
2. `NullSignalReactive(emitter, 60)` deployed on Lasna.
3. `ProtectedService(proxy, reactive)` deployed on Base Sepolia with the verified proxy and the
   deployed Reactive address.
4. `setCallbackRecipient(destination)` called on the Reactive contract; this started the
   liveness clock.
5. The Reactive was funded via `SYSTEM.depositTo(address)` and the destination via the proxy's
   `depositTo(address)`.
6. The timeout was raised to `300` seconds before the final cycle.
7. The live loop was exercised end-to-end; see sections 7 and 8.

### Post-deployment verification

- [x] `HeartbeatEmitter.nonce()` readable.
- [x] `NullSignalReactive.heartbeatEmitter()` matches emitter.
- [x] `NullSignalReactive.callbackRecipient()` matches destination.
- [x] `ProtectedService._CALLBACK_SENDER()` matches reactive.
- [x] `ProtectedService._SERVICE_PROVIDER()` matches proxy.
- [x] Heartbeat → heartbeat-caused Reactive tx observed and recorded.
- [x] Timeout → CRON-caused Reactive tx observed and recorded.
- [x] Pause callback tx observed and recorded.
- [x] `protectedAction()` reverts while paused (read-only `eth_call`).
- [x] Two heartbeats → recovery Reactive tx observed and recorded.
- [x] Resume callback tx observed and recorded.
- [x] `protectedAction()` succeeds after resume.
- [ ] Reactive reserve > 0 and debt = 0 at the end of the cycle. **Not currently true**; see
      section 1.1. This is an accounting state, not a failed transition.
- [ ] Destination reserves > 0 and debt = 0. Destination reserve is `0`, debt is `0`; the
      contract itself holds `0.0049954395848 ETH` and callback delivery succeeded.

---

## 5. Funding log

| Date | Chain | Target | Amount | Tx | Notes |
|---|---|---|---:|---|---|
| 2026-12-05 | Base Sepolia | `ProtectedService` | `0.005 ETH` | `0x5a6d8ad1e63d22f33b7f4115c5d0f11cef60fea54ef8522cc0cbc9e3afa00ea0` | Confirmed direct contract balance; proxy debt `0` after pause delivery |
| 2026-12-05 | Lasna | `NullSignalReactive` | `0.25 lREACT` | `0x6b273b80f1747629991ac7fe11476b204e7ee774cd058efeffe4e24f78dceee6` | Confirmed direct contract balance; does not itself settle system debt |
| 2026-12-05 | Lasna system reserves for `NullSignalReactive` | `0.25 lREACT` | `0x571c1be4f9eb318e92b1572e9fe3cb221b9f6f3b6001197f153295b4c0e98e04` | Confirmed `depositTo`; cleared debt and left `0.1556025 lREACT` reserve |
| 2026-12-05 | Base Sepolia | Base Sepolia faucet for owner | `0.01 ETH` | `0xdb5cf97acae417c044fec720aa4eb7869f88714a875557e27e3ba4c33dda145d` | `request(owner)`; owner Lasna balance increased by `1 lREACT` |
| 2026-12-05 | Lasna system reserves for `NullSignalReactive` | `0.5 lREACT` | `0x61f456363a2443d57a61be94b120984919a1935a706cdc66d3961532b90c3b42` | Confirmed `depositTo`; debt paid first, reserve `0.4603504 lREACT` |
| 2026-12-05 | Lasna system reserves for `NullSignalReactive` | `0.3 lREACT` | `0x84a9544b0cd3119f23b4dab1b727a62e0001087574c089dd030b648c748fccce` | Confirmed `depositTo`; debt paid first, reserve `0.2109533 lREACT` |
| 2026-12-05 | Lasna system reserves for `NullSignalReactive` | `0.5 lREACT` | `0x0655a112248e1ba39bef73a72a943868d5a907df3efad67b41e9a92c5c51cb6e` | Final cycle deposit; debt cleared, reserve `0.417547 lREACT` |

> Do not record private keys or seed phrases. Only public addresses and tx hashes.

---

## 6. Explorer links

- Lasna: https://lasna.reactscan.net/
- Base Sepolia: https://sepolia.basescan.org/
- Reactive system contract: https://lasna.reactscan.net/address/0x8888888888888888888888888888888888888888
- CRON emitter: https://lasna.reactscan.net/address/0x0000000000000000000000000000000000fffFfF
- Base Sepolia proxy: https://sepolia.basescan.org/address/0x476F44b11F5C942c58f4c8E3d0300E5710743585

---

## 7. Final controlled live cycle (2026-12-05)

This is the authoritative live evidence for the final demo cycle. The timeout was `300`
seconds throughout this cycle.

| Step | Evidence | Result |
|---|---|---|
| Timeout configured | Lasna tx `0x7eb4336c2cb700321ce4df33d222176d708ff698654fe17a959aadd11ecca78e` | `heartbeatTimeout = 300`; stale clock not reset |
| Reserve funded | Lasna tx `0x84a9544b0cd3119f23b4dab1b727a62e0001087574c089dd030b648c748fccce` | Debt `0`; reserve `0.2109533 lREACT` before the first recovery pulse |
| Recovery heartbeat 1 | Base tx `0xb49aad545c7c9fccdf3be8ed2024edf05ad10354897ef38f3dfa1ab0728ddecf`; Lasna tx `0x9c66deb8b153d2bcadc2503cc3092d72ba85d99946801642e8ad4ea9fa95086e` | Emitter nonce `7`; `RecoveryHeartbeat(7, 1)`; `lastNonce = 7`, `recoveryCount = 1`, `stale = true` |
| Intermediate pulse | Base tx `0xa35bd2978f9f1393ab16050b924ebcf88a2a616f8defde7292c30168d43eba4e` | Emitter nonce `8`; **not processed** because the reserve was exhausted before the reaction |
| Reserve re-funded | Base faucet tx `0xdb5cf97acae417c044fec720aa4eb7869f88714a875557e27e3ba4c33dda145d`; Lasna deposit tx `0x0655a112248e1ba39bef73a72a943868d5a907df3efad67b41e9a92c5c51cb6e` | Owner received `1 lREACT`; deposit cleared debt and restored the reserve |
| Recovery heartbeat 2 | Base tx `0xf8f4018810b43ec496c9afe56efc3470f4ab23520d47bbec05d130b0d6760095`; Lasna tx `0x0a712e680e6edd5cffab4e0d5c5930ad64b68f5221756aa612d925c73458c78b` | Emitter nonce `9`; `RecoveryHeartbeat(9, 2)`, `Resumed`, `ResumeRequested(recipient, 400000, 6)`; `stale = false`, `callbackSequence = 6` |
| Resume delivered | Base tx `0x30322288730a56b74ce101b620c2f65c9a0212ecf12ce625dfa5f25352d2743e` at block `67807635` | `Resumed(reactive, 6, 1796483395)`; destination `paused = false`, `lastCallbackSequence = 6` |
| Protected action | Base tx `0x8a6b896761899dcd1f6c3bd538a63854652780d0a18ef1fd35142c5823c9a6c7` at block `67808622` | `ProtectedActionExecuted(owner, 1)`; `actionCount = 1` |

The nonce gap (`7` then `9`) is expected: nonce `8` was emitted by the emitter but the Reactive
contract had no reserve at that moment, so it was skipped. Recovery requires two **processed**
distinct increasing heartbeats, not two consecutive emitter nonces.

The paused state that this cycle recovered from was delivered in the preceding attempt recorded
in section 8.2: pause request sequence `5` on Lasna and `Paused(reactive, 5, ...)` on Base
Sepolia. The final cycle covers the recovery, resume, and protected-action steps; the pause path
itself is recorded in sections 8.1–8.2.

---

## 8. Retry history and troubleshooting evidence

These earlier attempts are preserved because they explain the final design choices and the
funding state. They are not the final demo evidence.

### 8.1 First 60-second cycle (succeeded, then re-paused)

| Step | Evidence | Result |
|---|---|---|
| Timeout detected | Lasna tx `0xf9d5b7e5e5d88017f865848945b3d7b77967a11bc8363a2b8e8f3a12459a3f6a` | `StaleDetected`; pause request sequence `1` |
| Pause delivered | destination state read | `paused = true`, sequence `1` |
| First recovery heartbeat | Base tx `0xc87d4a37062bd70bc6609a96d8c6ec598e6f3a364d63d9cd272ff38aefdc056e`; Lasna tx `0x3d338c283506eb1f4b6764167246544720be3e9e4ffa11891e14f39e9eb9d23f` | emitter nonce `1`; `RecoveryHeartbeat` |
| Second recovery heartbeat and resume | Base tx `0x157e29c0a117a20f365246530aad46d2f3ef47bdee7ae65a4933f5b9063f187c`; Lasna tx `0xa277a5383c9b763bc183a693aa1b43f32acad2e5bbf1b66f17f775d6211d688e` | emitter nonce `2`; `RecoveryHeartbeat`, `Resumed`, resume sequence `2` |
| Resume delivered | Base tx `0xff65ebaa0ac031d8e4211cb06738f7cf93e88eee1489e1fef76a47053adf9b2a` | `Resumed(reactive, 2, ...)` |
| Next expected timeout | Lasna tx `0x87dc25b4c517e234b27c6522a0a7119fd9b1b2277778e083e1d43837726127a5` | `StaleDetected`; pause sequence `3` because the 60-second window elapsed |

### 8.2 Second attempt (recovery succeeded, then re-paused)

| Step | Evidence | Result |
|---|---|---|
| Recovery heartbeat 1 | Lasna tx `0xe763141becbe936eeb434b4a2ea4a2766198621df792e3d03782be909ddfd4f7` | nonce `5`, `RecoveryHeartbeat(5, 1)` |
| Recovery heartbeat 2 and resume | Lasna tx `0x3f74e7510102521ca86bf8e71577239e6f99c323c1bc1dd9a5324bffb209743b` | nonce `6`, `RecoveryHeartbeat(6, 2)`, `Resumed`, resume sequence `4` |
| Resume delivered | Base tx `0xb539a9d3b64bed090497cc219e188c9e2d6bad186a47e62964f7afcb6399739f` at block `67796623` | `Resumed(reactive, 4, ...)` |
| 60-second re-pause | Lasna tx `0x68ab943cfa262519b6cf84f0d3ed05bec54e32d04937769c90efa3b85e0367c7`; Base tx `0xff103889580af4404c5daa5b5793b6c8bf65d66a1aa7319a5e34ee4c7b348acb` | pause request sequence `5`; `Paused(reactive, 5, ...)` |

This is why the final cycle uses a `300`-second timeout: it gives five minutes after resume to
call `protectedAction()` instead of sixty seconds.

### 8.3 Reserve-exhaustion lesson

The Reactive system reserve is consumed by Cron10 ticks and by callback reactions. In earlier
attempts the reserve dropped from `0.4603504` to `0` while heartbeats were being sent, leaving a
new debt (`0.0103478`, then `0.0037541`) and causing later pulses to be skipped. The reliable
procedure is:

1. Fund the reserve, then verify **debt = 0** before the first pulse.
2. Send the two recovery pulses promptly; do not wait between them.
3. Re-check the reserve before each pulse.
4. Keep enough reserve for the Cron10 ticks that occur while waiting.
5. Verify the destination `paused = false` and then call `protectedAction()` immediately.

Do not represent the skipped pulses or the residual debt as a failed contract transition. The
pause, recovery, resume, and protected-action paths all executed successfully when funded.
