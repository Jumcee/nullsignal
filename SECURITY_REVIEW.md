# NullSignal — Security Review

**Last updated:** 2026-12-04 (Phase 0)
**Status:** Planning only. No NullSignal source has been written or reviewed yet.

> This is not an audit. Phase 4 will perform an independent read-only review against the final source, tests, docs, and invariants. Do not claim a review passed until it is actually performed and recorded here.

---

## 1. Trust model

| Actor | Trust level | Capability |
|---|---|---|
| Reactive system contract (`0x8888…8888`) | Trusted infrastructure | Calls `react()`; charges the Reactive contract |
| Lasna CRON emitter (`0x…fffFfF`) | Trusted infrastructure | Emits `Cron1/10/100/…` events |
| Base Sepolia callback proxy (`0x476F…3585`) | Trusted infrastructure | Delivers callbacks; charges the destination |
| Reactive contract owner | Trusted for configuration | Sets callback recipient and timeout; cannot pause/resume directly |
| Heartbeat emitter owner | Trusted demo actor | Sends simulated heartbeats |
| External caller | Untrusted | May call public functions; must not be able to forge state transitions |
| Other Reactive contracts | Untrusted | May request callbacks; must not pass `onlyCallbackSender` |
| Other destination callers | Untrusted | May call destination functions directly; must not pass `onlyServiceProvider` |

---

## 2. Invariants

1. Only `SYSTEM` can call `NullSignalReactive.react()`.
2. Only a log with the exact Base Sepolia chain ID, emitter address, heartbeat topic0, and expected `opCode` can update heartbeat state.
3. A duplicate or older heartbeat nonce cannot update `lastHeartbeatAt`.
4. Staleness uses Reactive-side `block.timestamp`, not source-supplied time.
5. A stale episode requests exactly one pause callback.
6. Recovery requires exactly two distinct valid heartbeats after the pause.
7. A recovery episode requests exactly one resume callback.
8. Only the configured callback proxy can call `ProtectedService.pause()` / `resume()`.
9. Only the configured Reactive contract’s injected address can pass `onlyCallbackSender`.
10. Repeated pause/resume calls are idempotent and do not emit duplicate transition events.
11. `protectedAction()` reverts while paused and succeeds while healthy.
12. There is no public unauthenticated pause/unpause.
13. There are no arbitrary callback targets or payloads; the recipient is owner-configured and the payload is fixed.
14. The callback payload always reserves the first `address` slot with `address(0)`.
15. Callback gas limit is ≥ 100,000; planned 400,000.
16. Both contracts are funded; any debt blocks execution.
17. The CRON branch does not decode `data` or assume `opCode == 1`.

---

## 3. Threat model and mitigations

| Threat | Mitigation | Test |
|---|---|---|
| Forged `react()` caller | `onlySystem` | Forged caller reverts |
| Fabricated log record | `onlySystem` + origin/emitter/topic/opCode validation | Wrong chain/emitter/topic ignored |
| Replayed heartbeat | Monotonic nonce; ignore `nonce <= lastNonce` | Duplicate/older nonce ignored |
| Source timestamp manipulation | Use Reactive `block.timestamp` | Unit test with warped time |
| Unauthorized pause | `onlyServiceProvider` + `onlyCallbackSender` | Direct caller / wrong sender reverts |
| Unauthorized resume | Same as pause | Same |
| Callback from another Reactive contract | Immutable `_CALLBACK_SENDER` | Wrong injected sender reverts |
| Duplicate pause/resume | Idempotent state checks | Repeated calls no-op |
| Callback payload corruption | First arg `address(0)` placeholder | Payload encoding test |
| Callback gas too low | 400,000 gas limit (>100,000 minimum) | Live delivery |
| Insufficient funding | Fund both sides; monitor debt/reserves | Live balance check |
| CRON log shape mismatch | Route on `topic0`; ignore `data`/`opCode` | Mock log with `data=0x`, `opCode=2` |
| Unbounded loop / gas griefing | No loops over external data; fixed logic | Code review |
| Arbitrary external call | No arbitrary targets; fixed callback recipient | Code review |
| Owner key compromise | Owner-only config; no direct pause/resume; immutable callback sender | Code review |
| Timestamp manipulation by validators | Timeout >> block time; liveness only, not precise timing | Documented limitation |
| Callback proxy upgrade/config change | Re-query config; monitor | Pre-deployment check |
| Destination callback failure | Fund destination; verify both states; UI shows mismatch | Live test |
| Reentrancy | No external calls in pause/resume; state changes before events | Code review |

---

## 4. Phase 1 review checklist (to run after source exists)

### 4.1 `NullSignalReactive.sol`

- [ ] `react()` is `external onlySystem`.
- [ ] Heartbeat branch checks `chainId == 84532`.
- [ ] Heartbeat branch checks `contractAddress == heartbeatEmitter`.
- [ ] Heartbeat branch checks `topic0 == HEARTBEAT_TOPIC_0`.
- [ ] Heartbeat branch checks `opCode == 1` (or the exact expected shape).
- [ ] Heartbeat branch decodes `uint64` from `data` safely.
- [ ] Nonce monotonic check rejects `<= lastNonce`.
- [ ] `lastHeartbeatAt = block.timestamp` on valid heartbeat.
- [ ] Unrelated logs fall through without reverting.
- [ ] Cron branch checks `chainId == block.chainid`.
- [ ] Cron branch checks `contractAddress == LEGACY_CRON_EMITTER`.
- [ ] Cron branch checks `topic0 == CRON10_TOPIC_0`.
- [ ] Cron branch does not decode `data`.
- [ ] Stale transition is one-shot (`stale` flag).
- [ ] Recovery requires two distinct valid heartbeats.
- [ ] Resume transition is one-shot.
- [ ] `callbackRecipient` setter is owner-only and rejects zero.
- [ ] `heartbeatTimeout` setter is owner-only and bounded.
- [ ] No owner-only controls on `react`.
- [ ] Callback payload first arg is `address(0)`.
- [ ] Callback gas limit is 400,000.
- [ ] Events are emitted for all transitions.
- [ ] No unbounded loops or arbitrary targets.
- [ ] No `delegatecall`/`selfdestruct`.
- [ ] Integer arithmetic cannot underflow (`block.timestamp - lastHeartbeatAt` guarded by initialization).
- [ ] Contract can receive funds (payable constructor / `receive`).

### 4.2 `ProtectedService.sol`

- [ ] Inherits `AbstractCallback` with correct proxy and reactive address.
- [ ] `pause` has both `onlyServiceProvider` and `onlyCallbackSender(reactive_)`.
- [ ] `resume` has both modifiers.
- [ ] `pause` is idempotent.
- [ ] `resume` is idempotent.
- [ ] No duplicate events on repeated calls.
- [ ] `protectedAction()` reverts while paused.
- [ ] `protectedAction()` succeeds while healthy.
- [ ] No public unauthenticated pause/unpause.
- [ ] No arbitrary external calls.
- [ ] No owner key required for normal operation.
- [ ] Contract can receive funds (payable constructor / `receive`).

### 4.3 `HeartbeatEmitter.sol`

- [ ] `pulse()` is owner-only.
- [ ] Nonce increments monotonically.
- [ ] `Heartbeat(uint64)` is emitted with the expected non-indexed shape.
- [ ] No overflow risk for `uint64` in practice (or checked arithmetic).
- [ ] No unrelated state changes.

### 4.4 Tests

- [ ] All tests in `PHASE0_FEASIBILITY_REPORT.md` section 7.2 exist and pass.
- [ ] Tests use `vm.prank(SYSTEM)` to simulate system calls.
- [ ] Tests use `vm.prank(proxy)` to simulate callback delivery.
- [ ] Tests use `vm.warp` for timeout/recovery.
- [ ] Tests assert revert reasons/errors.
- [ ] Tests assert no duplicate events.
- [ ] Tests assert payload encoding.

---

## 5. Known issues from Phase 0 compile proof

These are from the temporary compile proof, not final source:

1. **`missing-zero-check`** on `setCallbackRecipient(address)`. Final source must reject `address(0)`.
2. **`block-timestamp`** warning on `block.timestamp - lastHeartbeatAt >= heartbeatTimeout`. This is intentional: liveness uses timestamps. Document the rationale and choose a timeout much larger than block time. Validators can manipulate timestamps within bounds; this is acceptable for a watchdog, not for precise scheduling.
3. **All-lowercase CRON address** failed compilation due to checksum. Use `0x0000000000000000000000000000000000fffFfF`.
4. **CRON log shape** differs from docs. Final source must not decode `data` for CRON.

---

## 6. Phase 4 independent review protocol

1. Reviewer reads the final source, tests, docs, and invariants.
2. Reviewer attempts to break each invariant with concrete scenarios.
3. Reviewer records findings with exact file/line references and reproduction steps.
4. Coordinator fixes only confirmed issues.
5. Rerun `forge build`, `forge test -vvv`, and the live loop.
6. Record findings, fixes, and retest results here.
7. Do not claim “audited” or “production-ready”; this is a hackathon review.

---

## 7. Status

| Item | Status |
|---|---|
| Source written | No |
| Unit tests written | No |
| Independent review | Not started |
| Findings | None yet |
| Live loop verified | No |

**Next:** Phase 1 implementation, then this checklist becomes actionable.
