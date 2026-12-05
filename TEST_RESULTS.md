# NullSignal — Test Results

**Last updated:** 2026-12-05 (final controlled live cycle completed)
**Status:** Phase 0 live evidence, Phase 1 local unit tests, and the NullSignal live deployment
cycle are recorded below. The controlled timeout → pause → recovery → resume →
`protectedAction()` cycle passed.

> Never claim a test passed unless the exact command was run and the result is recorded here.
> Include the command, exit code, and a short result summary.

---

## 1. Phase 0 evidence (summary)

The full Phase 0 evidence is in `PHASE0_FEASIBILITY_REPORT.md`. Key verified results:

| Evidence | Result |
|---|---|
| Foundry compile proof | PASS (exit `0`, solc `0.8.38`) |
| Lasna `Cron10` live event | PASS |
| Third-party `Cron10` → Reactive tx | PASS |
| Third-party `CallbackRequest` to Base Sepolia | PASS |
| Base Sepolia callback delivery | PASS |
| Callback sender injection | PASS |
| Base Sepolia proxy auth/config | PASS |
| RPC CORS | PASS |

Toolchain: Foundry `1.9.0`; Lasna chain ID `5318007`; Base Sepolia chain ID `84532`;
Base Sepolia callback proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585`.

---

## 2. Phase 1 local unit tests

### 2.1 Environment

```bash
cd /mnt/d/Jumcee/Hackathons/nullsignal/contracts
export PATH=/home/jumcee/.foundry/bin:$PATH
forge --version
```

**Result:** Foundry `1.9.0`.

Dependencies:

- `reactive-lib-omni` `v0.1.0`, commit `3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8`.
- `forge-std` pinned nested submodule.
- `solc 0.8.38`, EVM target `cancun`.

---

### 2.2 `forge build`

```bash
forge build
```

**Result (final run, 2026-12-05):**

```text
Compiling 37 files with Solc 0.8.38
Solc 0.8.38 finished in 30.85s
Compiler run successful!
```

**Exit code:** `0`

---

### 2.3 `forge test`

```bash
forge test
```

**Result (final run, 2026-12-05):**

```text
Ran 4 test suites in 170.76ms (252.51ms CPU time): 91 tests passed, 0 failed, 0 skipped (91 total tests)
```

**Exit code:** `0`

Suite-level results:

- `HeartbeatEmitterTest`: 8 passed.
- `NullSignalLoopTest`: 5 passed.
- `NullSignalReactiveTest`: 55 passed.
- `ProtectedServiceTest`: 23 passed.

The current suite includes the sequence-ordered callback design, old-pause-after-newer-resume
rejection, `reassertState()` recovery, full local loop delivery, callback-method failure not
counting as success, and callback-request rollback. The earlier 69-test list is superseded; the
final count is 91.

---

### 2.4 `forge fmt --check`

```bash
forge fmt --check
```

**Result:** no output; no formatting diff observed.

**Exit code:** `0`

---

### 2.5 Failures encountered and fixes (local)

These were genuine local failures, not suppressed tests.

1. **Build failure: `@inheritdoc` referenced interfaces not directly imported.**
   - Errors: `Documentation tag @inheritdoc references inexistent contract "ISubscriptionService"` and `"IPayable"`.
   - Fix: replaced the `@inheritdoc` tags in the mock with plain NatSpec comments.

2. **Build failure: non-payable `address` converted to a contract with a payable receive.**
   - Errors on `MockSystemContract(SYSTEM_ADDRESS)` and `IPayable(address(...))`.
   - Fix: used `payable(...)` in the test conversions.

3. **ProtectedService tests failed because the mock proxy overwrote the function selector.**
   - Symptom: the destination received selector `0x00000000` and reverted.
   - Cause: the mock injected the sender at byte offset `32` (start of data), clobbering the 4-byte selector.
   - Fix: inject at byte offset `36` (first argument after the 4-byte selector) and require a payload length of at least 36.

4. **Hardening after review: malformed 32-byte heartbeat data could revert.**
   - `abi.decode(data, (uint64))` reverts if the upper 24 bytes are non-zero.
   - Fix: decode as `uint256`, range-check against `type(uint64).max`, and ignore out-of-range values.

5. **Hardening after review: deployment gap could cause an immediate false pause.**
   - Fix: the first recipient configuration resets `lastHeartbeatAt` to the current Reactive timestamp.

6. **Hardening after review: pause/resume target mismatch.**
   - Fix: reject recipient changes while `stale` is true.

7. **Independent review finding: replayed/out-of-order pause could re-pause after resume.**
   - Fix: add a monotonically increasing `callbackSequence` and reject
     `sequence <= lastCallbackSequence` on the destination; add `reassertState()` for recovery.
   - Tests: sequence ordering, old-pause-after-newer-resume rejection, reassert recovery.

8. **Independent review finding: mock collapsed the bridge/proxy trust boundary.**
   - Fix: split the local bridge sender injection from the proxy forwarding behavior and add
     full local loop tests.

---

## 3. NullSignal live deployment tests

**Status:** PASS. Deployed addresses and full evidence are in `DEPLOYMENTS.md`.

### 3.1 Configuration and wiring

| Check | Result | Evidence |
|---|---|---|
| Emitter deployed | PASS | `0x359451AC3C73827A7653C0Ab7D30243844a55447` |
| Reactive deployed | PASS | `0x2Fad953E1F524e6590EdF50BDA6FCB391Dd4Fd96` |
| Destination deployed | PASS | `0x069F92465a8795a06A28B1e85f320D57CE29Bc8F` |
| Callback recipient set | PASS | Lasna tx `0x727b189a884ce2094c4a7d746c5a6a006e8ae2b5eb299b918f7a97431225710f` |
| Timeout set to `300` | PASS | Lasna tx `0x7eb4336c2cb700321ce4df33d222176d708ff698654fe17a959aadd11ecca78e` |
| Reactive reserve funded | PASS | Lasna tx `0x0655a112248e1ba39bef73a72a943868d5a907df3efad67b41e9a92c5c51cb6e`; debt `0` before the cycle |
| Destination funded | PASS | Base tx `0x5a6d8ad1e63d22f33b7f4115c5d0f11cef60fea54ef8522cc0cbc9e3afa00ea0` |

### 3.2 Pause path

| Check | Result | Evidence |
|---|---|---|
| Timeout → `StaleDetected` | PASS | Lasna tx `0xf9d5b7e5e5d88017f865848945b3d7b77967a11bc8363a2b8e8f3a12459a3f6a` (first 60 s cycle) |
| Pause callback delivered | PASS | Destination `paused = true`, sequence `1` (first cycle) |
| `protectedAction()` reverts while paused | PASS | Read-only `eth_call`; revert data `0xd225998a` (`ServicePaused()`) |
| Re-pause after a later timeout | PASS | Lasna tx `0x68ab943cfa262519b6cf84f0d3ed05bec54e32d04937769c90efa3b85e0367c7`; Base tx `0xff103889580af4404c5daa5b5793b6c8bf65d66a1aa7319a5e34ee4c7b348acb`; sequence `5` |

### 3.3 Recovery and resume path (final controlled cycle)

| Check | Result | Evidence |
|---|---|---|
| Recovery heartbeat 1 | PASS | Base tx `0xb49aad545c7c9fccdf3be8ed2024edf05ad10354897ef38f3dfa1ab0728ddecf`; Lasna tx `0x9c66deb8b153d2bcadc2503cc3092d72ba85d99946801642e8ad4ea9fa95086e`; `RecoveryHeartbeat(7, 1)` |
| Intermediate pulse skipped | EXPECTED | Base tx `0xa35bd2978f9f1393ab16050b924ebcf88a2a616f8defde7292c30168d43eba4e`; nonce `8` not processed because the reserve was exhausted |
| Reserve re-funded | PASS | Base faucet tx `0xdb5cf97acae417c044fec720aa4eb7869f88714a875557e27e3ba4c33dda145d`; Lasna deposit tx `0x0655a112248e1ba39bef73a72a943868d5a907df3efad67b41e9a92c5c51cb6e` |
| Recovery heartbeat 2 and resume | PASS | Base tx `0xf8f4018810b43ec496c9afe56efc3470f4ab23520d47bbec05d130b0d6760095`; Lasna tx `0x0a712e680e6edd5cffab4e0d5c5930ad64b68f5221756aa612d925c73458c78b`; `RecoveryHeartbeat(9, 2)`, `Resumed`, `ResumeRequested(recipient, 400000, 6)` |
| Resume delivered | PASS | Base tx `0x30322288730a56b74ce101b620c2f65c9a0212ecf12ce625dfa5f25352d2743e` at block `67807635`; `Resumed(reactive, 6, 1796483395)`; destination `paused = false`, `lastCallbackSequence = 6` |
| `protectedAction()` succeeds after resume | PASS | Base tx `0x8a6b896761899dcd1f6c3bd538a63854652780d0a18ef1fd35142c5823c9a6c7` at block `67808622`; `ProtectedActionExecuted(owner, 1)`; `actionCount = 1` |

### 3.4 Final accounting snapshot

| Item | Value |
|---|---:|
| Reactive direct lREACT | `0.001718` |
| Reactive SYSTEM reserve | `0` |
| Reactive SYSTEM debt | `0.0045509` |
| Destination `paused` | `false` |
| Destination `lastCallbackSequence` | `6` |
| Destination `actionCount` | `1` |
| Service direct ETH | `0.0049954395848` |
| Proxy reserve | `0` |
| Proxy debt | `0` |

The residual debt is recorded honestly. It does not invalidate the completed cycle; it only
means another callback request needs funding first.

---

## 4. Frontend / dashboard tests

**Status:** static dashboard present; no npm build required.

`frontend/` contains `index.html`, `styles.css`, and `app.js`. It is served directly, for
example:

```bash
python3 -m http.server 8080 --directory frontend
```

No `npm run build` step exists for the current static dashboard. The dashboard's browser
rendering and screenshots were not independently verified in this session.

---

## 5. Evidence summary

| Evidence | Status |
|---|---|
| Phase 0 compile proof | PASS (exit `0`) |
| Phase 0 live `Cron10` → Reactive tx | PASS (verified) |
| Phase 0 Base Sepolia callback delivery | PASS (verified) |
| Phase 1 `forge build` | PASS (exit `0`) |
| Phase 1 `forge test` | PASS (91/91, exit `0`) |
| Phase 1 `forge fmt --check` | PASS |
| NullSignal deployment | PASS (three contracts) |
| Live pause path | PASS |
| `protectedAction()` reverts while paused | PASS (`ServicePaused`, `0xd225998a`) |
| Live two-heartbeat recovery | PASS |
| Live resume callback | PASS |
| `protectedAction()` succeeds after resume | PASS (`actionCount = 1`) |
| Frontend static dashboard | PRESENT (browser check optional) |
| Independent audit | NOT PERFORMED |
