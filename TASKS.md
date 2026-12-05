# NullSignal — Tasks

**Last updated:** 2026-12-05 (final controlled live cycle completed)
**Current phase:** deployment and live-loop verification complete; submission preparation
**Track:** Set It and Forget It

---

## Legend

- `[x]` done and evidenced
- `[ ]` not done
- `[~]` in progress / partially evidenced
- `BLOCKED` requires owner action or external dependency

---

## P0 — Phase 0: feasibility (DONE)

- [x] Read `NULLSIGNAL_MASTER_BUILD_PROMPT.md`, `CODEX_RESUME_PROMPT.md`, `SUBMISSION_CHECKLIST.md` completely.
- [x] Inspect repository, branch, latest commit, and `.gitignore`.
- [x] Read current official Omni docs: reactive contracts, callback contracts, origins/destinations, economy, Lasna, debugging.
- [x] Inspect official `reactive-lib-omni` source and pin `v0.1.0` / commit `3ade0dc…`.
- [x] Inspect official `system-smart-contracts` source at commit `72710d2…`.
- [x] Verify Lasna chain ID, RPC, system contract code, and CRON emitter code live.
- [x] Verify `Cron10` is live and emitted at block `9941520`.
- [x] Verify a live third-party Omni contract subscribed to `Cron10` and received a Reactive tx at block `9941521`.
- [x] Verify the Reactive tx requested a Base Sepolia callback (`CallbackRequest`, chain `84532`, gas limit `400,000`).
- [x] Verify the Base Sepolia callback proxy delivered the callback at block `67371885`.
- [x] Verify callback payload sender injection and proxy internal call.
- [x] Verify Base Sepolia callback proxy address/config.
- [x] Verify Base Sepolia sub-second block time and Lasna ~1s block time.
- [x] Verify browser CORS on both RPCs.
- [x] Compile a local proof contract against current Omni + CRON + callback patterns (`forge build` exit 0).
- [x] Record observed CRON cost (`~0.0128801 lREACT` per minimal `Cron10` tick).
- [x] Write `PHASE0_FEASIBILITY_REPORT.md`.
- [x] Write `PROJECT_STATE.md`, `TASKS.md`, `DEPLOYMENTS.md`, `TEST_RESULTS.md`, `SECURITY_REVIEW.md`, `DEMO_SCRIPT.md`.
- [x] Add `.gitignore` for secrets and build outputs.
- [x] Commit Phase 0 docs (`61c04d5`).
- [x] Verify `git status` is clean after the final Phase 0 docs commit.
- [x] Owner reviews and approves Phase 0.

---

## P1 — Contracts and unit tests (DONE)

### Scaffold

- [x] Create `contracts/` Foundry project.
- [x] Pin `reactive-lib-omni` v0.1.0 (commit `3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8`).
- [x] Pin nested `forge-std`.
- [x] Add `foundry.toml` with `solc = "0.8.38"`, `evm_version = "cancun"`.
- [x] Add `remappings.txt`.
- [x] Remove the generated `Counter` scaffold.

### Contracts

- [x] `HeartbeatEmitter.sol`: owner-only `pulse()`, monotonic `uint64 nonce`, non-indexed
      `Heartbeat(uint64)`, checked increment.
- [x] `NullSignalReactive.sol`: `onlySystem` react, both subscriptions, strict heartbeat
      validation, verified Cron10 validation, Reactive-side timestamp staleness, one pause per
      stale episode, two-heartbeat recovery, one resume per episode, owner-only configuration,
      fixed callback payloads, `400,000` gas, callback sequence, and `reassertState()`.
- [x] `ProtectedService.sol`: `AbstractCallback`, both `onlyServiceProvider` and
      `onlyCallbackSender(reactive_)`, sequence ordering (`StaleCallbackSequence`), idempotent
      transitions, and `protectedAction()` reverting while paused.
- [x] Local mocks record subscriptions and callback requests at the fixed system address and
      reproduce the bridge/proxy sender-injection boundary.
- [x] Add full local loop tests (`NullSignalLoop.t.sol`).

### Tests

- [x] `forge build` passes (exit `0`).
- [x] `forge test` passes: **91 passed / 0 failed / 0 skipped** across 4 suites.
- [x] `forge fmt --check` passes.
- [x] Record exact commands/exit codes in `TEST_RESULTS.md`.
- [x] Write `PHASE1_IMPLEMENTATION_REPORT.md`.
- [x] Independent Phase 1 review completed; findings recorded in `PHASE1_INDEPENDENT_REVIEW.md`.
- [x] Remediate confirmed review findings: callback sequence ordering, reassert recovery,
      mock fidelity, and additional failure/rollback tests.
- [x] Owner reviews and approves the deployed design.

---

## P2 — Deployment and live loop (DONE)

### Pre-deployment

- [x] Owner confirms deployer address and networks.
- [x] Owner funds Base Sepolia ETH.
- [x] Owner obtains Lasna lREACT via faucet.
- [x] Re-query system/proxy config (`_extraGas`, `_maxChargeGas`, `_gasPriceCoeffPer1000`).
- [x] Final source review; owner approves constructor args.
- [x] Confirm no secrets in repo.

### Deploy

- [x] Deploy `HeartbeatEmitter` on Base Sepolia.
- [x] Deploy `NullSignalReactive` on Lasna with emitter address + timeout.
- [x] Deploy `ProtectedService` on Base Sepolia with proxy + reactive address.
- [x] Call `setCallbackRecipient` on reactive.
- [x] Fund reactive with lREACT via `SYSTEM.depositTo(address)`.
- [x] Fund destination with ETH via proxy `depositTo(address)`.
- [x] Record addresses, constructor args, deployment txs in `DEPLOYMENTS.md`.
- [~] Verify source on Sourcify/Basescan. Addresses and bytecode were read; explorer source
      verification was not separately recorded.

### Live loop

- [x] Send heartbeat → verify heartbeat-caused Reactive tx on Lasna; record hash.
- [x] Wait timeout → verify CRON-caused Reactive tx on Lasna; record hash.
- [x] Verify pause callback on Base Sepolia; record hash.
- [x] Verify `protectedAction()` reverts while paused (read-only `eth_call`, revert
      `0xd225998a`).
- [x] Send two heartbeats → verify recovery Reactive tx; record hash.
- [x] Verify resume callback on Base Sepolia; record hash.
- [x] Verify `protectedAction()` succeeds after resume; `actionCount = 1`.
- [x] Verify idempotency (extra Cron10 ticks / repeated heartbeats) in local tests and in the
      observed live sequence.
- [x] Record exact tx hashes and timestamps in `DEPLOYMENTS.md` and `TEST_RESULTS.md`.
- [x] Verify addresses/tx hashes independently on explorers (read via public RPCs and recorded).

---

## P3 — Frontend / dashboard (DONE, browser check optional)

- [x] Static, dependency-free dashboard in `frontend/` (`index.html`, `styles.css`, `app.js`).
- [x] Wallet connect (injected provider), show address and Base Sepolia network state.
- [x] Read Base Sepolia emitter nonce.
- [x] Read Lasna reactive state: `lastHeartbeatAt`, `lastNonce`, `heartbeatTimeout`, `stale`,
      `recoveryCount`, `callbackRecipient`, `callbackSequence`.
- [x] Read Base Sepolia destination state: `paused`, `lastCallbackSequence`,
      `actionCount`.
- [x] Show state: HEALTHY / STALE / PROTECTED / RECOVERING.
- [x] Show countdown to stale threshold.
- [x] "Send test heartbeat" / owner reassert handling (owner wallet only).
- [x] Explorer links for all contracts and txs.
- [x] Demo-mode banner: simulated heartbeat source, not a production oracle.
- [x] Responsive, professional visual identity ("silence is a security signal").
- [x] No backend; no client-side automation of pause/resume.
- [x] No npm build required (static files).
- [ ] Record a browser screenshot/video of the live dashboard for the submission.

---

## P4 — Security review (DONE; no independent audit)

- [x] Local read-only review against source, tests, docs, and invariants (Phase 1).
- [x] Check `onlySystem` on `react`.
- [x] Check origin chain/emitter/topic/opCode validation.
- [x] Check nonce replay protection.
- [x] Check timestamp staleness.
- [x] Check pause/resume callback auth (both modifiers).
- [x] Check idempotency and duplicate events.
- [x] Check no public pause/unpause.
- [x] Check no arbitrary targets/payloads/unbounded loops.
- [x] Check CRON log shape handling.
- [x] Fix confirmed local issues; rerun tests.
- [x] Independent Phase 1 review completed; confirmed findings remediated and re-tested.
- [x] Live loop re-verified after remediation.
- [x] Record findings/fixes in `SECURITY_REVIEW.md`.
- [ ] Independent audit / second review after deployment (not required for the hackathon, but
      do not claim one was performed).

---

## P5 — Submission (IN PROGRESS)

- [ ] Public GitHub repository with source, tests, setup, architecture, deployment evidence,
      security notes.
- [ ] README with architecture diagram, addresses, tx hashes, setup, demo instructions.
- [ ] `DEMO_SCRIPT.md` finalized.
- [ ] Demo video under 3 minutes.
- [ ] DoraHacks submission completed before 2026-12-05 20:00 UTC.
- [ ] Final `git status` clean; no secrets.

---

## Owner verification items

- [x] Confirm wallet account and networks before signing.
- [x] Obtain Base Sepolia ETH and Lasna lREACT.
- [x] Review deployment scripts and constructor arguments.
- [x] Personally verify deployed addresses and tx hashes on explorers.
- [x] Verify heartbeat → Reactive tx → callback → destination state change.
- [x] Verify timeout pause and two-heartbeat recovery.
- [x] Verify `protectedAction()` reverts while paused and succeeds after resume.
- [ ] Create/publish public repository; ensure no secrets.
- [ ] Record and submit demo before the deadline.

---

## Current blockers

1. **Submission packaging** — README, demo video, and DoraHacks entry are still pending.
2. **Time** — deadline 2026-12-05 20:00 UTC.
3. **Residual Reactive debt** — `0.0045509 lREACT`; only matters if another live cycle is
   requested.

---

## Next 3 actions

1. Stop live transactions; the requested cycle is complete.
2. Finalize the submission README and demo script using the recorded evidence.
3. Record the short demo video and submit before the deadline.
