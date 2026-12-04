# NullSignal — Demo Script

**Status:** Draft. Not recorded. Replace every `<pending>` with a real address/tx hash only after independent verification.
**Target length:** under 3 minutes (aim for ~2:30).
**Track:** Set It and Forget It.

> Do not claim a live oracle, production bridge, or real external service integration. The heartbeat source is a clearly labelled simulated emitter on Base Sepolia.

---

## 1. Pre-demo checklist

- [ ] Contracts deployed and verified (see `DEPLOYMENTS.md`).
- [ ] Reactive contract funded with lREACT; debt = 0.
- [ ] Destination contract funded with Base Sepolia ETH; debt = 0.
- [ ] Wallet connected to Base Sepolia; owner wallet can call `pulse()`.
- [ ] Dashboard reads both chains successfully.
- [ ] Timeout configured for the demo (e.g. 60 seconds).
- [ ] `Cron10` subscription active.
- [ ] A recent heartbeat has been sent so the dashboard starts HEALTHY.
- [ ] Explorer tabs pre-opened for the emitter, reactive, destination, and key txs.
- [ ] Screen recording at 1080p; microphone tested.
- [ ] No private keys, seed phrases, `.env` values, or wallet files visible on screen.

---

## 2. Demo timeline

### 0:00–0:15 — Hook

**Visual:** Dashboard hero: “NullSignal — Silence is a security signal.”

**Narration:**

> “Most monitors alert when something bad happens. NullSignal alerts when nothing happens. It is an autonomous cross-chain liveness watchdog: a Base Sepolia heartbeat, a Reactive contract on Lasna, and a protected service on Base Sepolia. The heartbeat source is simulated for this demo.”

### 0:15–0:35 — Show the healthy state

**Visual:** Dashboard shows:

- `HEALTHY`
- last heartbeat time / nonce
- countdown to stale threshold
- contract addresses and explorer links
- “Demo mode: simulated heartbeat source” banner

**Narration:**

> “The dashboard reads the emitter on Base Sepolia, the watcher on Lasna, and the protected service on Base Sepolia. Right now the service is healthy. The countdown is based on Lasna block timestamps, not on a browser timer.”

### 0:35–0:50 — Send a heartbeat

**Action:** Click “Send test heartbeat” (owner wallet). Approve the Base Sepolia transaction.

**Visual:** Nonce increments; last heartbeat updates; countdown resets; link to the Base Sepolia tx.

**Narration:**

> “A heartbeat is a normal Base Sepolia event. The Reactive contract observes it and records the time on Lasna. No backend, keeper, or browser tab is driving the automation.”

### 0:50–1:10 — Stop heartbeats and wait for staleness

**Action:** Do not send another heartbeat. Let the countdown reach zero.

**Visual:** Countdown reaches zero; state becomes `STALE`; Lasna `ServiceMarkedStale` / `PauseCallbackRequested` event appears; then the Base Sepolia pause callback tx appears; state becomes `PROTECTED`.

**Narration:**

> “Now the heartbeat stops. On the next Cron10 tick, the Reactive contract sees that the last heartbeat is older than the timeout. It requests an authenticated callback to Base Sepolia. The callback proxy delivers it, and the protected service pauses.”

**Expected evidence:**

- Lasna Reactive tx: `<pending>`
- Base Sepolia pause callback tx: `<pending>`
- Destination `Paused` event: `<pending>`

### 1:10–1:30 — Prove the protected action is blocked

**Action:** Click “Run protected action.”

**Visual:** The call reverts with `ServicePaused`; the dashboard shows the revert reason.

**Narration:**

> “This is the real application impact: while the heartbeat is silent, the protected action reverts. An attacker or a stalled dependency cannot use the service.”

### 1:30–1:50 — Recover with two heartbeats

**Action:** Click “Send test heartbeat” twice, approving each Base Sepolia transaction.

**Visual:** State becomes `RECOVERING` after the first heartbeat (`1 of 2`), then `HEALTHY` after the second; Lasna `RecoveryObserved` / `ResumeCallbackRequested` events appear; Base Sepolia resume callback tx appears.

**Narration:**

> “Recovery is deliberate: two fresh, monotonic heartbeats are required. After the second one, the Reactive contract requests an authenticated resume callback. The service returns to healthy.”

**Expected evidence:**

- Heartbeat tx 1: `<pending>`
- Heartbeat tx 2: `<pending>`
- Lasna resume Reactive tx: `<pending>`
- Base Sepolia resume callback tx: `<pending>`

### 1:50–2:10 — Prove the protected action works again

**Action:** Click “Run protected action.”

**Visual:** Success; the dashboard shows the result.

**Narration:**

> “The protected action succeeds again. The full loop is on-chain: origin event → Reactive transaction → authenticated callback → destination state change.”

### 2:10–2:30 — Close with scope and limitations

**Visual:** Architecture summary and explorer links.

**Narration:**

> “NullSignal is a hackathon prototype. The heartbeat is simulated, the deployment is on testnets, and Cron10 is a demo interval. For production, the interval should be longer and configurable, and the destination should acknowledge callbacks. But the core idea is proven: silence is a security signal.”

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

---

## 4. Fallback plan

If the live demo fails during recording:

1. Do not fake a transaction or edit the UI to show a false state.
2. Stop the recording; diagnose the exact failure (funding, debt, gas, RPC, callback auth).
3. Fix and rerun the loop; record the successful run.
4. If time is critical, use a screen recording of a previously verified successful run, and state clearly that it is a recording of the verified testnet loop.
5. Never present an external third-party tx as NullSignal evidence.

---

## 5. Post-demo

- [ ] Trim to under 3 minutes.
- [ ] Add captions for contract addresses/tx hashes where readable.
- [ ] Upload to a public video host.
- [ ] Add the video link to the README and DoraHacks submission.
- [ ] Verify the final video does not expose secrets or wallet files.
