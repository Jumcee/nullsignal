# NullSignal — Demo Script

**Status:** Live testnet cycle completed; this script now uses the recorded evidence. The video
itself is **not recorded yet**.
**Target length:** under 3 minutes (aim for ~2:30).
**Track:** Set It and Forget It.

> Do not claim a live oracle, production bridge, or real external service integration. The
> heartbeat source is a clearly labelled simulated emitter on Base Sepolia. Do not claim an
> independent audit or production readiness.

---

## 1. Pre-demo checklist

- [x] Contracts deployed (see `DEPLOYMENTS.md`).
- [x] A full live cycle completed: pause → `protectedAction()` revert → two-heartbeat recovery →
      resume → `protectedAction()` success.
- [ ] For a **new** live run, fund the Reactive reserve and verify `debt = 0` first. The current
      reserve is `0` with `0.0045509 lREACT` debt.
- [ ] For a **new** live run, confirm the destination is funded. It currently holds
      `0.0049954395848 ETH`; proxy debt is `0`.
- [ ] Wallet connected to Base Sepolia; owner wallet can call `pulse()`.
- [ ] Dashboard reads both chains successfully.
- [x] Timeout is `300` seconds. The verified cycle used this value.
- [x] `Cron10` subscription active.
- [ ] A recent heartbeat has been sent so the dashboard starts HEALTHY.
- [ ] Explorer tabs pre-opened for the emitter, reactive, destination, and key txs.
- [ ] Screen recording at 1080p; microphone tested.
- [ ] No private keys, seed phrases, `.env` values, or wallet files visible on screen.

> Because the timeout is `300` seconds, a new live recording either waits five minutes (trim the
> wait in editing) or uses a screen recording of the already-verified cycle. Do not shorten the
> timeout or send extra transactions without explicit owner approval and funding.

---

## 2. Demo timeline

### 0:00–0:15 — Hook

**Visual:** Dashboard hero: “NullSignal — Silence is a security signal.”

**Narration:**

> “Most monitors alert when something bad happens. NullSignal alerts when nothing happens. It is
> an autonomous cross-chain liveness watchdog: a Base Sepolia heartbeat, a Reactive contract on
> Lasna, and a protected service on Base Sepolia. The heartbeat source is simulated for this
> demo.”

### 0:15–0:35 — Show the healthy state

**Visual:** Dashboard shows:

- `HEALTHY`
- last heartbeat time / nonce
- countdown to stale threshold
- contract addresses and explorer links
- “Demo mode: simulated heartbeat source” banner

**Narration:**

> “The dashboard reads the emitter on Base Sepolia, the watcher on Lasna, and the protected
> service on Base Sepolia. Right now the service is healthy. The countdown is based on Lasna
> block timestamps, not on a browser timer.”

### 0:35–0:50 — Send a heartbeat

**Action:** Click “Send test heartbeat” (owner wallet). Approve the Base Sepolia transaction.

**Visual:** Nonce increments; last heartbeat updates; countdown resets; link to the Base Sepolia
tx.

**Narration:**

> “A heartbeat is a normal Base Sepolia event. The Reactive contract observes it and records the
> time on Lasna. No backend, keeper, or browser tab is driving the automation.”

### 0:50–1:10 — Stop heartbeats and wait for staleness

**Action:** Do not send another heartbeat. Let the countdown reach zero. With the current
`300`-second timeout this takes five minutes; trim the wait in editing.

**Visual:** Countdown reaches zero; state becomes `STALE`; Lasna `StaleDetected` /
`PauseRequested` events appear; then the Base Sepolia pause callback tx appears; state becomes
`PROTECTED`.

**Narration:**

> “Now the heartbeat stops. On the next Cron10 tick, the Reactive contract sees that the last
> heartbeat is older than the timeout. It requests an authenticated callback to Base Sepolia.
> The callback proxy delivers it, and the protected service pauses.”

**Recorded evidence:**

- Lasna pause request: `0x68ab943cfa262519b6cf84f0d3ed05bec54e32d04937769c90efa3b85e0367c7`
  (`StaleDetected`, `PauseRequested`, sequence `5`)
- Base Sepolia pause delivery:
  `0xff103889580af4404c5daa5b5793b6c8bf65d66a1aa7319a5e34ee4c7b348acb`
  (`Paused(reactive, 5, ...)`)
- Destination read: `paused = true`, `lastCallbackSequence = 5`

### 1:10–1:30 — Prove the protected action is blocked

**Action:** Attempt `ProtectedService.protectedAction()`.

**Visual:** The call reverts with `ServicePaused` (revert data `0xd225998a`); the dashboard shows
the revert reason.

**Narration:**

> “This is the real application impact: while the heartbeat is silent, the protected action
> reverts. An attacker or a stalled dependency cannot use the service.”

**Recorded evidence:** read-only `eth_call`; no transaction was sent.

### 1:30–1:50 — Recover with two heartbeats

**Action:** Send two distinct heartbeats, approving each Base Sepolia transaction. The second
pulse must be processed by the Reactive contract; a pulse emitted while the reserve is empty is
skipped.

**Visual:** State becomes `RECOVERING` after the first processed heartbeat (`1 of 2`), then
`HEALTHY` after the second; Lasna `RecoveryHeartbeat` / `Resumed` / `ResumeRequested` events
appear; Base Sepolia resume callback tx appears.

**Narration:**

> “Recovery is deliberate: two fresh, monotonic heartbeats are required. After the second one,
> the Reactive contract requests an authenticated resume callback. The service returns to
> healthy.”

**Recorded evidence (final controlled cycle):**

- Heartbeat tx 1 (nonce `7`):
  `0xb49aad545c7c9fccdf3be8ed2024edf05ad10354897ef38f3dfa1ab0728ddecf`; Lasna
  `0x9c66deb8b153d2bcadc2503cc3092d72ba85d99946801642e8ad4ea9fa95086e`
  (`RecoveryHeartbeat(7, 1)`)
- Heartbeat tx 2 (nonce `9`):
  `0xf8f4018810b43ec496c9afe56efc3470f4ab23520d47bbec05d130b0d6760095`; Lasna
  `0x0a712e680e6edd5cffab4e0d5c5930ad64b68f5221756aa612d925c73458c78b`
  (`RecoveryHeartbeat(9, 2)`, `Resumed`, `ResumeRequested(recipient, 400000, 6)`)
- Base Sepolia resume delivery:
  `0x30322288730a56b74ce101b620c2f65c9a0212ecf12ce625dfa5f25352d2743e`
  (`Resumed(reactive, 6, ...)`)
- Destination read: `paused = false`, `lastCallbackSequence = 6`

> Nonce `8` was emitted but skipped because the reserve ran out before the reaction. The
> recovery used nonces `7` and `9`. This is an honest operational detail, not a hidden failure.

### 1:50–2:10 — Prove the protected action works again

**Action:** Call `ProtectedService.protectedAction()` again.

**Visual:** Success; the dashboard shows `actionCount = 1`.

**Narration:**

> “The protected action succeeds again. The full loop is on-chain: origin event → Reactive
> transaction → authenticated callback → destination state change.”

**Recorded evidence:**

- Base Sepolia tx:
  `0x8a6b896761899dcd1f6c3bd538a63854652780d0a18ef1fd35142c5823c9a6c7`
- `ProtectedActionExecuted(owner, 1)`; `actionCount = 1`

### 2:10–2:30 — Close with scope and limitations

**Visual:** Architecture summary and explorer links.

**Narration:**

> “NullSignal is a hackathon prototype. The heartbeat is simulated, the deployment is on
> testnets, and Cron10 is a demo interval. For production, the interval should be longer and
> configurable, and the destination should acknowledge callbacks. But the core idea is proven:
> silence is a security signal.”

---

## 3. Evidence to show on screen

| Evidence | Where |
|---|---|
| Heartbeat emitter address | Base Sepolia explorer |
| Heartbeat tx | Base Sepolia explorer |
| Reactive contract address | Lasna explorer |
| Reactive tx (heartbeat observed) | Lasna explorer |
| Reactive tx (stale / pause request) | Lasna explorer |
| Base Sepolia pause callback tx | Base Sepolia explorer |
| `ProtectedService.paused() == true` | Base Sepolia read call |
| `protectedAction()` revert | Dashboard / explorer call |
| Two heartbeat txs | Base Sepolia explorer |
| Reactive tx (resume request) | Lasna explorer |
| Base Sepolia resume callback tx | Base Sepolia explorer |
| `ProtectedService.paused() == false` | Base Sepolia read call |
| `protectedAction()` success | Dashboard / explorer call |

Use the exact addresses and hashes from `DEPLOYMENTS.md`. Do not invent or substitute
third-party transactions.

---

## 4. Fallback plan

If a new live demo fails during recording:

1. Do not fake a transaction or edit the UI to show a false state.
2. Stop the recording; diagnose the exact failure (funding, debt, gas, RPC, callback auth).
3. Fix and rerun the loop; record the successful run.
4. If time is critical, use a screen recording of the already-verified successful run, and state
   clearly that it is a recording of the verified testnet loop.
5. Never present an external third-party tx as NullSignal evidence.

---

## 5. Post-demo

- [ ] Trim to under 3 minutes.
- [ ] Add captions for contract addresses/tx hashes where readable.
- [ ] Upload to a public video host.
- [ ] Add the video link to the README and DoraHacks submission.
- [ ] Verify the final video does not expose secrets or wallet files.
