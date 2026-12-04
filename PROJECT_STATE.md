# NullSignal — Project State

**Last updated:** 2026-12-04 (Phase 0 completion)
**Authoritative state:** Phase 0 complete; **awaiting owner approval before Phase 1**
**Track:** Set It and Forget It
**Deadline:** 2026-12-05 20:00 UTC

---

## 1. Current phase and verdict

- **Phase:** 0 — feasibility only.
- **Verdict:** **FEASIBLE WITH CONDITIONS**.
- **Full report:** `PHASE0_FEASIBILITY_REPORT.md`.
- **No NullSignal contract has been deployed.**
- **No wallet has been connected or used.**
- **No transaction has been signed or broadcast.**
- **No testnet funds have been spent.**

Phase 1 must not start until the owner approves the report and confirms funding.

---

## 2. Repository state

| Item | Value |
|---|---|
| Working directory | `/mnt/d/Jumcee/Hackathons/nullsignal` |
| Branch | `main` |
| Latest commit at Phase 0 start | `10c057f chore: add NullSignal buildathon instructions` |
| Remote | `https://github.com/Jumcee/nullsignal.git` |
| Existing app code | None yet |
| Phase 0 files added | `PHASE0_FEASIBILITY_REPORT.md`, `PROJECT_STATE.md`, `TASKS.md`, `DEPLOYMENTS.md`, `TEST_RESULTS.md`, `SECURITY_REVIEW.md`, `DEMO_SCRIPT.md`, `.gitignore` |
| Secrets in repo | None observed; `.gitignore` added for `.env`, keystores, build outputs, `node_modules` |

> Phase 0 docs commit: `61c04d5 docs: add Phase 0 feasibility report and tracking files`; metadata follow-up: `c0251e7 docs: record Phase 0 commit hash`. Use `git log -1 --oneline` for the latest.

---

## 3. What is verified

### 3.1 Critical CRON path — PASS

- Lasna `Cron10` is live at `0x0000000000000000000000000000000000fffFfF`.
- `Cron10` topic0: `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687`.
- Live event at Lasna block `9941520`, tx `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7`.
- Live third-party subscription at block `9941438`, tx `0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07`.
- Live third-party Reactive tx at block `9941521`, tx `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e`, gas used `170,444`.
- Live `CallbackRequest` to Base Sepolia chain `84532`, recipient `0x89D6…C862`, gas limit `400,000`.
- Live Base Sepolia delivery tx `0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6`, status `0x1`, gas used `111,203`.
- End-to-end latency: about 2 seconds (`14:57:23` → `14:57:24` → `14:57:25`).

### 3.2 Current Omni API and compile proof — PASS

- `reactive-lib-omni` tag `v0.1.0`, commit `3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8`.
- `AbstractReactive`, `onlySystem`, `SYSTEM`, `subscribe`, `requestCallbackV_1_0`, `CallbackConfiguration_V_1_0`, `AbstractCallback`, `onlyServiceProvider`, `onlyCallbackSender` all compile.
- Local compile proof: Foundry `1.9.0`, solc `0.8.38`, `forge build` exit `0`.

### 3.3 Network / toolchain

- Lasna chain ID `5318007`, RPC `https://lasna-rpc.rnk.dev/`, explorer `https://lasna.reactscan.net/`.
- Base Sepolia chain ID `84532`, RPC `https://sepolia.base.org`, explorer `https://sepolia.basescan.org/`.
- Base Sepolia callback proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585`.
- Both RPCs allow browser CORS from `http://localhost:5173`.
- Foundry at `/home/jumcee/.foundry/bin` (not on `PATH` in a non-login shell).
- Windows Node `v20.17.0`; npm `10.8.3`; Linux Node missing.

### 3.4 Cost findings

- Observed minimal `Cron10` charge: about `0.0128801 lREACT` per tick.
- At 8,640 ticks/day, that is about **111 lREACT/day**.
- A two-callback Reactive tx cost about `0.022122 lREACT`.
- Base Sepolia callback actual fee: about `0.0012976 ETH` for the observed delivery.
- Recommendation: fund `20–50 lREACT` for the demo window; use `Cron100`/`Cron1000` for production.

---

## 4. What is not yet verified

These are Phase 1 gates, not architectural blockers:

1. Our own `HeartbeatEmitter` event reaching our own `NullSignalReactive.react()`.
2. Our own `ProtectedService` deployed with the real callback proxy and our own Reactive address.
3. Our own authenticated pause callback delivered on Base Sepolia.
4. Our own two-heartbeat recovery and authenticated resume callback.
5. `protectedAction()` reverting while paused and succeeding after resume.
6. The exact gas/cost of our final `react()` and destination functions.
7. Frontend build on the chosen Node toolchain.
8. Owner funding and wallet availability.

---

## 5. Blockers

| Blocker | Owner action required |
|---|---|
| No funded deployer | Confirm deployer address; fund Base Sepolia ETH and Lasna lREACT |
| No owner approval | Review `PHASE0_FEASIBILITY_REPORT.md` and approve Phase 1 |
| No live NullSignal loop | Phase 1 implementation + deployment + verification |
| Frontend Node toolchain | Install Node 20 LTS in WSL or use Windows Node |
| Cron10 cost | Fund 20–50 lREACT for the demo; use longer interval for production |

### Exact funding recommendation

- **Base Sepolia:** 0.25–0.5 ETH total.
  - 0.2–0.45 ETH to the Lasna faucet (`0x2afaFD298b23b62760711756088F75B7409f5967`) to receive 20–45 lREACT.
  - 0.05 ETH for Base Sepolia deployment gas and callback funding.
- **Lasna:** 20–50 lREACT.
  - 20 lREACT ≈ 4.3 hours of continuous `Cron10`.
  - 50 lREACT ≈ 10.8 hours of continuous `Cron10`.
- **Never share a private key or seed phrase.** The owner only needs to confirm the public deployer address and fund it.

---

## 6. Exact next task

**Task:** Owner review and approval of Phase 0, followed by Phase 1 contract implementation.

**Exact next command after approval:**

```bash
cd /mnt/d/Jumcee/Hackathons/nullsignal
mkdir -p contracts
cd contracts
forge init --no-git --force
forge install --no-git Reactive-Network/reactive-lib-omni@v0.1.0
```

Then implement:

1. `src/HeartbeatEmitter.sol`
2. `src/NullSignalReactive.sol`
3. `src/ProtectedService.sol`
4. `test/HeartbeatEmitter.t.sol`
5. `test/NullSignalReactive.t.sol`
6. `test/ProtectedService.t.sol`

**Exact first verification command:**

```bash
export PATH=/home/jumcee/.foundry/bin:$PATH
forge build
forge test -vvv
```

Do not deploy until `forge build` and all unit tests pass.

---

## 7. Phase 1 implementation plan (after approval)

1. Scaffold Foundry project; pin `reactive-lib-omni` v0.1.0.
2. Implement `HeartbeatEmitter` (Base Sepolia): owner-only `pulse()`, `Heartbeat(uint64)`.
3. Implement `NullSignalReactive` (Lasna): `onlySystem` `react()`, heartbeat + `Cron10` subscriptions, timestamp staleness, pause/resume callbacks, two-heartbeat recovery, owner-only setters, events.
4. Implement `ProtectedService` (Base Sepolia): `AbstractCallback`, both auth modifiers, idempotent pause/resume, `protectedAction()`.
5. Write unit tests for the full matrix in `PHASE0_FEASIBILITY_REPORT.md` section 7.2.
6. Run `forge build`, `forge test -vvv`, `forge fmt --check`.
7. Deploy in the order: emitter → reactive → destination → set recipient → fund both.
8. Verify the live loop: heartbeat → reactive tx; timeout → pause; two heartbeats → resume; `protectedAction()` behavior.
9. Record exact addresses/tx hashes in `DEPLOYMENTS.md` and `TEST_RESULTS.md`.
10. Build the frontend; verify production build.
11. Run the independent security review; fix confirmed issues; retest.
12. Prepare README, architecture diagram, demo script, video, and DoraHacks submission.

---

## 8. Human approval checklist

- [ ] I have read `PHASE0_FEASIBILITY_REPORT.md`.
- [ ] I approve the architecture: Base Sepolia heartbeat → Lasna Reactive + Cron10 → Base Sepolia authenticated callback.
- [ ] I confirm the deployer address: `__________________________`.
- [ ] I have funded the deployer with Base Sepolia ETH and Lasna lREACT.
- [ ] I understand `Cron10` is a demo interval and costs about 111 lREACT/day if left running.
- [ ] I approve the proposed contract interfaces and constructor arguments (subject to final source review).
- [ ] I understand no private key should be shared in chat or committed.
- [ ] I authorize Phase 1 implementation (not deployment) to begin.

**Owner signature / approval:** `__________________________` **Date:** `__________`

---

## 9. Continuation note

If the session ends here, the next agent should:

1. Read `PHASE0_FEASIBILITY_REPORT.md`, `PROJECT_STATE.md`, `TASKS.md`, and the three prompt files.
2. Check `git status`, `git log -5 --oneline`, and `.gitignore`.
3. Confirm owner approval and funding.
4. Start Phase 1 at `contracts/` with the Foundry scaffold.
5. Do not deploy until `forge build` and all unit tests pass.
6. Do not fabricate addresses, tx hashes, or test results.

**Current commit:** see `git log -1 --oneline` (Phase 0 docs + metadata); baseline `10c057f`.
**Next command:** see section 6.
