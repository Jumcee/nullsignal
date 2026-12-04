# NullSignal — Tasks

**Last updated:** 2026-12-04
**Current phase:** Phase 0 complete — awaiting owner approval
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
- [ ] Verify `git status` is clean after the final Phase 0 docs commit.
- [ ] Owner reviews and approves Phase 0.

---

## P1 — Contracts and unit tests (BLOCKED until owner approval)

### Scaffold

- [ ] Create `contracts/` Foundry project.
- [ ] Pin `reactive-lib-omni` v0.1.0 (commit `3ade0dc…`).
- [ ] Pin `forge-std` v1.16.1 (commit `620536f…`).
- [ ] Add `foundry.toml` with `solc = "0.8.38"` or compatible `^0.8.29`.
- [ ] Add `remappings.txt` if needed.

### Contracts

- [ ] `HeartbeatEmitter.sol`:
  - [ ] owner-only `pulse()`
  - [ ] monotonic `uint64 nonce`
  - [ ] `event Heartbeat(uint64 nonce)` (non-indexed)
  - [ ] zero-address / ownership checks as appropriate
- [ ] `NullSignalReactive.sol`:
  - [ ] inherit `AbstractReactive`
  - [ ] `react(LogRecord memory) external onlySystem`
  - [ ] subscribe to Base Sepolia `Heartbeat(uint64)` from exact emitter
  - [ ] subscribe to Lasna `Cron10` from `0x…fffFfF`
  - [ ] validate chain ID, emitter, topic0, `opCode` for heartbeat
  - [ ] ignore unrelated logs without reverting
  - [ ] record `lastHeartbeatAt = block.timestamp`
  - [ ] monotonic nonce check
  - [ ] stale timeout via `block.timestamp`
  - [ ] one pause callback per stale episode
  - [ ] two-heartbeat recovery
  - [ ] one resume callback per recovery
  - [ ] `requestCallbackV_1_0` with `address(0)` first arg
  - [ ] owner-only `setCallbackRecipient` (zero-check)
  - [ ] owner-only `setHeartbeatTimeout` (bounded)
  - [ ] informative events
  - [ ] no owner controls on `react`
- [ ] `ProtectedService.sol`:
  - [ ] inherit `AbstractCallback`
  - [ ] constructor `(IPayable callbackProxy_, address callbackSender_) payable`
  - [ ] `pause(address) external onlyServiceProvider onlyCallbackSender(reactive_)`
  - [ ] `resume(address) external onlyServiceProvider onlyCallbackSender(reactive_)`
  - [ ] idempotent transitions, no duplicate events
  - [ ] `protectedAction()` reverts while paused, succeeds while healthy
  - [ ] no public unauthenticated pause/unpause
  - [ ] payable for funding

### Tests

- [ ] `HeartbeatEmitter.t.sol`: owner-only pulse, nonce increments, event.
- [ ] `NullSignalReactive.t.sol`:
  - [ ] timeout → pause request once
  - [ ] repeated Cron10 while stale → no duplicate pause
  - [ ] two fresh heartbeats → resume request once
  - [ ] duplicate/older nonce ignored
  - [ ] wrong chain ignored
  - [ ] wrong emitter ignored
  - [ ] wrong topic ignored
  - [ ] forged `react` caller reverts
  - [ ] non-owner setter reverts
  - [ ] zero-address recipient reverts
  - [ ] timeout bounds revert
  - [ ] callback payload first arg is `address(0)`
  - [ ] CRON log shape (`data = 0x`, `opCode = 2`) handled
- [ ] `ProtectedService.t.sol`:
  - [ ] pause through proxy succeeds
  - [ ] pause direct caller reverts
  - [ ] pause with wrong injected sender reverts
  - [ ] resume through proxy succeeds
  - [ ] repeated pause/resume idempotent
  - [ ] `protectedAction()` reverts while paused
  - [ ] `protectedAction()` succeeds while healthy
- [ ] `forge build` passes.
- [ ] `forge test -vvv` passes.
- [ ] `forge fmt --check` passes (or `forge fmt` applied).
- [ ] Record exact commands/exit codes in `TEST_RESULTS.md`.

---

## P2 — Deployment and live loop (BLOCKED until P1 green + funding)

### Pre-deployment

- [ ] Owner confirms deployer address and networks.
- [ ] Owner funds Base Sepolia ETH.
- [ ] Owner obtains Lasna lREACT via faucet.
- [ ] Re-query system/proxy config (`_extraGas`, `_maxChargeGas`, `_gasPriceCoeffPer1000`).
- [ ] Final source review; owner approves constructor args.
- [ ] Confirm no secrets in repo.

### Deploy

- [ ] Deploy `HeartbeatEmitter` on Base Sepolia.
- [ ] Deploy `NullSignalReactive` on Lasna with emitter address + timeout.
- [ ] Deploy `ProtectedService` on Base Sepolia with proxy + reactive address.
- [ ] Call `setCallbackRecipient` on reactive.
- [ ] Fund reactive with lREACT via `SYSTEM.depositTo(address)`.
- [ ] Fund destination with ETH via proxy `depositTo(address)`.
- [ ] Verify source on Sourcify/Basescan.
- [ ] Record addresses, constructor args, deployment txs in `DEPLOYMENTS.md`.

### Live loop

- [ ] Send heartbeat → verify heartbeat-caused Reactive tx on Lasna; record hash.
- [ ] Wait timeout → verify CRON-caused Reactive tx on Lasna; record hash.
- [ ] Verify pause callback on Base Sepolia; record hash.
- [ ] Verify `protectedAction()` reverts while paused.
- [ ] Send two heartbeats → verify recovery Reactive tx; record hash.
- [ ] Verify resume callback on Base Sepolia; record hash.
- [ ] Verify `protectedAction()` succeeds after resume.
- [ ] Verify idempotency (extra Cron10 ticks / repeated heartbeats).
- [ ] Record exact tx hashes and timestamps in `DEPLOYMENTS.md` and `TEST_RESULTS.md`.
- [ ] Verify addresses/tx hashes independently on explorers.

---

## P3 — Frontend (can start after P1 interfaces are stable)

- [ ] Scaffold `frontend/` with Vite + React + TypeScript.
- [ ] Resolve Node toolchain (Linux Node 20 LTS or Windows Node).
- [ ] Wallet connect (injected provider), show address and Base Sepolia network state.
- [ ] Read Base Sepolia emitter nonce.
- [ ] Read Lasna reactive state: `lastHeartbeatAt`, `lastNonce`, `heartbeatTimeout`, `stale`, `recoveryCount`, `callbackRecipient`.
- [ ] Read Base Sepolia destination state: `paused`, `lastTransitionAt`, `lastReason`.
- [ ] Show state: HEALTHY / STALE / PROTECTED / RECOVERING.
- [ ] Show countdown to stale threshold.
- [ ] “Send test heartbeat” button (owner wallet only; handle revert).
- [ ] Explorer links for all contracts and txs.
- [ ] Demo-mode banner: simulated heartbeat source, not a production oracle.
- [ ] Responsive, professional visual identity (“silence is a security signal”).
- [ ] No backend; no client-side automation of pause/resume.
- [ ] `npm run build` passes.
- [ ] Record build command/exit code in `TEST_RESULTS.md`.

---

## P4 — Security review

- [ ] Independent read-only review against source, tests, docs, and invariants.
- [ ] Check `onlySystem` on `react`.
- [ ] Check origin chain/emitter/topic/opCode validation.
- [ ] Check nonce replay protection.
- [ ] Check timestamp staleness.
- [ ] Check pause/resume callback auth (both modifiers).
- [ ] Check idempotency and duplicate events.
- [ ] Check no public pause/unpause.
- [ ] Check no arbitrary targets/payloads/unbounded loops.
- [ ] Check funding/debt failure modes.
- [ ] Check CRON log shape handling.
- [ ] Fix confirmed issues; rerun tests and live loop.
- [ ] Record findings/fixes in `SECURITY_REVIEW.md`.

---

## P5 — Submission

- [ ] Public GitHub repository with source, tests, setup, architecture, deployment evidence, security notes.
- [ ] README with architecture diagram, addresses, tx hashes, setup, demo instructions.
- [ ] `DEMO_SCRIPT.md` finalized.
- [ ] Demo video under 3 minutes.
- [ ] DoraHacks submission completed before 2026-12-05 20:00 UTC.
- [ ] Final `git status` clean; no secrets.

---

## Owner verification items

- [ ] Confirm wallet account and networks before signing.
- [ ] Obtain Base Sepolia ETH and Lasna lREACT.
- [ ] Review deployment scripts and constructor arguments.
- [ ] Personally verify deployed addresses and tx hashes on explorers.
- [ ] Verify heartbeat → Reactive tx → callback → destination state change.
- [ ] Verify timeout pause and two-heartbeat recovery.
- [ ] Create/publish public repository; ensure no secrets.
- [ ] Record and submit demo before deadline.

---

## Current blockers

1. **Owner approval** of `PHASE0_FEASIBILITY_REPORT.md`.
2. **Owner funding**: Base Sepolia ETH + Lasna lREACT.
3. **Phase 1 implementation** not started.
4. **Frontend Node toolchain** not resolved.
5. **Time**: deadline 2026-12-05 20:00 UTC.

---

## Next 3 actions

1. Commit Phase 0 docs; run `git status` and ensure no secrets.
2. Owner reviews report and confirms deployer/funding.
3. Start Phase 1 scaffold and contracts; do not deploy until tests pass.
