# NullSignal — Security Review

**Last updated:** 2026-12-05 (live deployment verified)
**Status:** Phase 1 source and unit tests reviewed locally, confirmed review findings remediated,
and the deployed system exercised through a live pause → recovery → resume →
`protectedAction()` cycle. No independent audit. Testnet MVP, not production-ready.

> This is not an audit. Phase 4 will perform an independent read-only review against the
> final source, tests, docs, and live deployment. Do not claim a review passed until it is
> actually performed and recorded here. Do not claim the contracts are production-ready.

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
2. Only a log with the exact Base Sepolia chain ID, emitter address, heartbeat topic0, and
   `opCode == 1` can update heartbeat state.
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
13. There are no arbitrary callback targets or payloads; the recipient is owner-configured
    and the payload is fixed.
14. The callback payload always reserves the first `address` slot with `address(0)`.
15. Callback gas limit is `400,000`.
16. Both contracts are funded; any debt blocks execution.
17. The CRON branch does not decode `data` or assume `opCode == 1`.
18. The callback recipient cannot change during a stale episode.
19. The first recipient configuration starts the liveness clock; later changes do not reset it.

---

## 3. Threat model and mitigations

| Threat | Mitigation | Test |
|---|---|---|
| Forged `react()` caller | `onlySystem` | `test_OnlySystemCanReact` |
| Fabricated log record | `onlySystem` + origin/emitter/topic/opCode validation | `test_WrongChainIgnored`, `test_WrongEmitterIgnored`, `test_WrongTopicIgnored`, `test_WrongOpCodeIgnored` |
| Replayed heartbeat | Monotonic nonce; ignore `nonce <= lastNonce` | `test_DuplicateNonceIgnored`, `test_OlderNonceIgnored` |
| Source timestamp manipulation | Use Reactive `block.timestamp` | `test_ValidHeartbeatUpdatesState` |
| Malformed heartbeat data | Length check + uint256 range check; ignore | `test_MalformedHeartbeatDataIgnored`, `test_HeartbeatNonceAboveUint64Ignored` |
| Unauthorized pause | `onlyServiceProvider` + `onlyCallbackSender` | `test_DirectPauseReverts`, `test_PauseWithWrongInjectedSenderReverts` |
| Unauthorized resume | Same as pause | `test_DirectResumeReverts`, `test_ResumeWithWrongInjectedSenderReverts` |
| Callback from another Reactive contract | Immutable `_CALLBACK_SENDER` | `test_PauseWithWrongInjectedSenderReverts` |
| Duplicate pause/resume | Idempotent state checks | `test_RepeatedPauseIdempotent`, `test_RepeatedResumeIdempotent` |
| Callback payload corruption | First arg `address(0)` placeholder | `test_CallbackPayloadUsesAddressZeroPlaceholder` |
| Proxy ignores payload-supplied sender | Destination checks the injected arg | `test_ProxyOverwritesPayloadSender` |
| Callback gas too low | 400,000 gas limit | `test_CronAfterTimeoutRequestsPauseOnce` |
| Insufficient funding | Fund both sides; monitor debt/reserves | Phase 2 live check |
| CRON log shape mismatch | Route on `topic0`; ignore `data`/`opCode` | `test_CronLiveShapeDataEmptyOpCodeTwo`, `test_CronDoesNotDecodeDataOrRequireOpCodeOne` |
| Deployment-gap false pause | First recipient config resets liveness clock | `test_FirstRecipientConfigurationStartsLivenessClock` |
| Pause/resume target mismatch | Recipient locked while stale | `test_RecipientLockedWhileStale` |
| Unbounded loop / gas griefing | No loops over external data; fixed logic | Code review |
| Arbitrary external call | Only `SYSTEM`; fixed callback recipient | Code review |
| Owner key compromise | Owner-only config; no direct pause/resume; immutable callback sender | Code review |
| Timestamp manipulation by validators | Timeout >> block time; liveness only, not precise timing | Documented limitation |
| Callback proxy upgrade/config change | Re-query config; monitor | Phase 2 pre-deployment check |
| Destination callback failure | Fund destination; verify both states; UI shows mismatch | Phase 2 live test |
| Reentrancy | State updated before the external system call; trusted callee | Code review |

---

## 4. Phase 1 review checklist

### 4.1 `NullSignalReactive.sol`

- [x] `react()` is `external onlySystem`.
- [x] Heartbeat branch checks `chainId == 84532`.
- [x] Heartbeat branch checks `contractAddress == heartbeatEmitter`.
- [x] Heartbeat branch checks `topic0 == HEARTBEAT_TOPIC_0`.
- [x] Heartbeat branch checks `opCode == 1`.
- [x] Heartbeat branch requires exactly 32 bytes of `data`.
- [x] Heartbeat branch decodes a `uint256` and range-checks it to `uint64`.
- [x] Nonce monotonic check rejects `<= lastNonce`.
- [x] `lastHeartbeatAt = block.timestamp` on valid heartbeat.
- [x] Unrelated logs fall through without reverting.
- [x] Cron branch checks `chainId == block.chainid`.
- [x] Cron branch checks `contractAddress == LEGACY_CRON_EMITTER`.
- [x] Cron branch checks `topic0 == CRON10_TOPIC_0`.
- [x] Cron branch does not decode `data`.
- [x] Cron branch does not require `opCode == 1`.
- [x] Stale transition is one-shot (`stale` flag).
- [x] Recovery requires two distinct valid heartbeats.
- [x] Resume transition is one-shot.
- [x] `callbackRecipient` setter is owner-only and rejects zero.
- [x] `callbackRecipient` cannot change while stale.
- [x] First recipient configuration resets `lastHeartbeatAt`.
- [x] `heartbeatTimeout` setter is owner-only and bounded.
- [x] No owner-only controls on `react`.
- [x] Callback payload first arg is `address(0)`.
- [x] Callback gas limit is `400,000`.
- [x] Events are emitted for all transitions.
- [x] No unbounded loops or arbitrary targets.
- [x] No `delegatecall`/`selfdestruct`.
- [x] Integer arithmetic cannot underflow (`lastHeartbeatAt <= block.timestamp`).
- [x] Contract can receive funds (payable constructor / inherited `receive`).

### 4.2 `ProtectedService.sol`

- [x] Inherits `AbstractCallback` with correct proxy and reactive address.
- [x] `pause` has both `onlyServiceProvider` and `onlyCallbackSender(reactive_)`.
- [x] `resume` has both modifiers.
- [x] `pause` is idempotent.
- [x] `resume` is idempotent.
- [x] No duplicate events on repeated calls.
- [x] `protectedAction()` reverts while paused.
- [x] `protectedAction()` succeeds while healthy.
- [x] No public unauthenticated pause/unpause.
- [x] No arbitrary external calls.
- [x] No owner key required for normal operation.
- [x] Contract can receive funds (payable constructor / inherited `receive`).

### 4.3 `HeartbeatEmitter.sol`

- [x] `pulse()` is owner-only.
- [x] Nonce increments monotonically.
- [x] `Heartbeat(uint64)` is emitted with the expected non-indexed shape.
- [x] Checked arithmetic prevents `uint64` wrap-around.
- [x] No unrelated state changes.

### 4.4 Tests

- [x] All tests in `PHASE0_FEASIBILITY_REPORT.md` section 7.2 exist and pass.
- [x] Tests use `vm.prank(SYSTEM_ADDRESS)` to simulate system calls.
- [x] Tests use the mock proxy to simulate callback delivery.
- [x] Tests use `vm.warp` for timeout/recovery.
- [x] Tests assert revert reasons/errors.
- [x] Tests assert no duplicate events.
- [x] Tests assert payload encoding.
- [x] `forge build`, `forge test -vvv`, `forge fmt --check` pass.

---

## 5. Phase 1 findings and hardening

These are local review findings, fixed before the final test run.

1. **Malformed 32-byte heartbeat data could revert.**
   - `abi.decode(data, (uint64))` reverts when the upper 24 bytes are non-zero.
   - Fix: decode as `uint256`, range-check `<= type(uint64).max`, and ignore out-of-range
     values. This keeps unrelated/malformed records from reverting `react()`.
   - Test: `test_HeartbeatNonceAboveUint64Ignored`.

2. **Deployment gap could cause an immediate false pause.**
   - The destination is deployed after the Reactive contract. If the gap exceeded
     `heartbeatTimeout`, the first Cron10 after `setCallbackRecipient` would pause
     immediately.
   - Fix: the first recipient configuration resets `lastHeartbeatAt = block.timestamp`.
     Later recipient changes do not reset the clock.
   - Tests: `test_FirstRecipientConfigurationStartsLivenessClock`,
     `test_RecipientChangeWhileHealthyDoesNotResetLivenessClock`.

3. **Recipient change during a stale episode could split pause and resume targets.**
   - Fix: `setCallbackRecipient` reverts with `RecipientLockedWhileStale` while `stale`.
   - Test: `test_RecipientLockedWhileStale`.

4. **Mock proxy injection offset was wrong.**
   - The test harness initially overwrote the first 32 bytes of the payload, clobbering the
     4-byte selector. Fixed to overwrite the first argument at offset 4 (byte 36 of the
     payload) and require at least 36 bytes.
   - This was a test-harness bug; the production destination always relies on the proxy's
     injected first argument.

### 5.1 Independent review remediation

The independent Phase 1 review in `PHASE1_INDEPENDENT_REVIEW.md` confirmed additional issues
against the earlier 69-test revision. The deployed revision addresses them:

1. **Replayed/out-of-order pause after resume** — added a monotonically increasing
   `callbackSequence`; `ProtectedService.pause`/`resume` reject
   `sequence <= lastCallbackSequence` with `StaleCallbackSequence`. An old pause can no longer
   undo a newer resume.
2. **No recovery after a missed delivery** — added owner-only `NullSignalReactive.reassertState()`
   to re-request the matching pause/resume with a fresh sequence without changing `stale`.
3. **Mock fidelity** — split the local bridge sender injection from the proxy forwarding
   behavior and added a full local loop test suite.
4. **Missing failure/rollback tests** — added callback-method failure, callback-request
   rollback, sequence ordering, old-pause rejection, and reassert tests.

Final local result: `forge build` exit `0`; `forge test` **91 passed / 0 failed / 0 skipped**;
`forge fmt --check` clean.

### 5.2 Live verification

The deployed revision completed a controlled cycle on the public testnets:

- timeout → `StaleDetected` → pause delivered;
- `protectedAction()` reverted while paused with `ServicePaused()` (`0xd225998a`);
- two distinct processed heartbeats produced `RecoveryHeartbeat`, `Resumed`, and a resume
  request;
- the resume was delivered and the destination reported `paused = false`;
- `protectedAction()` succeeded and `actionCount` incremented to `1`.

Exact addresses and tx hashes are in `DEPLOYMENTS.md`. The live run also confirmed the
operational limitation below: the Reactive reserve is consumed by Cron10 ticks and callback
reactions, and an unfunded reserve causes later heartbeat reactions to be skipped.

---

## 6. What the local tests prove and do not prove

### Prove locally

- Access control on `react`, `pause`, and `resume`.
- Origin chain, emitter, topic, `opCode`, data-length, and nonce validation.
- Reactive-side timestamp staleness.
- One pause per stale episode and one resume per recovery.
- Two distinct increasing heartbeats are required to resume.
- Idempotent destination transitions.
- Fixed callback destination/payload/gas encoding.
- Destination rejection of direct callers and wrong injected senders.
- `protectedAction()` behavior while paused and healthy.

### Local tests do not prove

- Live Reactive Network subscription delivery.
- Live callback-proxy delivery on Base Sepolia.
- Live funding, debt, gas, or latency.
- Behavior of the real system contract or real proxy beyond their documented interfaces.
- Resistance to validator timestamp manipulation beyond the documented liveness assumption.
- Production readiness or audit status.

These live behaviors were separately exercised in the deployment cycle recorded in
`DEPLOYMENTS.md`; the live run proves the tested paths, not the absence of other failures.

---

## 7. Known limitations / non-claims

- The heartbeat source is simulated. This is not a live oracle, bridge, or production
  service integration.
- Testnet only. No mainnet deployment or mainnet funds.
- `Cron10` is a demo interval. Production should use `Cron100`/`Cron1000` or a configurable
  interval.
- There is no delivery acknowledgment from the destination back to Lasna. Lasna state is
  optimistic; if a callback fails, the destination may not match. Mitigation: fund the
  destination, verify both states on explorers, and show both in the UI. A production
  version should add acknowledgment/retry.
- The callback proxy is upgradeable; its implementation/config can change.
- Timestamp manipulation by validators is possible; acceptable for liveness with a
  reasonable timeout, not for precise timing.
- The owner is trusted for configuration. A compromised owner key can change the recipient
  or timeout but cannot directly pause/resume the destination.
- No independent security audit. Phase 4 is a review, not an audit.

---

## 8. Phase 4 independent review protocol

1. Reviewer reads the final source, tests, docs, invariants, and live deployment records.
2. Reviewer attempts to break each invariant with concrete scenarios.
3. Reviewer records findings with exact file/line references and reproduction steps.
4. Coordinator fixes only confirmed issues.
5. Rerun `forge build`, `forge test -vvv`, and the live loop.
6. Record findings, fixes, and retest results here.
7. Do not claim “audited” or “production-ready”; this is a hackathon review.

---

## 9. Status

| Item | Status |
|---|---|
| Source written | Yes |
| Unit tests written | Yes (91 tests) |
| Local build/test/format | PASS |
| Local security review | Done (this document) |
| Independent review | Done (`PHASE1_INDEPENDENT_REVIEW.md`); confirmed findings remediated |
| Deployment | Done (Base Sepolia + Lasna) |
| Live pause path verified | Yes |
| Live recovery/resume verified | Yes |
| `protectedAction()` live behavior | Yes (reverts while paused, succeeds after resume) |
| Independent audit | Not performed |
| Findings | 4 local findings + independent review findings; remediated and re-tested |
