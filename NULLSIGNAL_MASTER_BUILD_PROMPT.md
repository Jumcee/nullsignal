# NULLSIGNAL — Reactive Omni Buildathon Master Build Prompt

## Mission

You are the lead engineer for a solo submission to the Reactive Omni Buildathon. Build a complete, polished, verifiable dApp named **NullSignal** for the **Set It and Forget It** track.

**Deadline:** Saturday, 5 December 2026, 20:00 UTC (21:00 Africa/Lagos). Treat this as a hard deadline. Do not spend time on speculative features. Prioritize a real deployed origin-event → Reactive transaction → destination callback loop, then a good frontend, evidence, documentation, and demo.

**Track choice:** Set It and Forget It. It carries a $2,000 first prize, equal to Every Second Counts, but has a more achievable scope for a solo developer on this deadline. Do not switch tracks unless the owner explicitly instructs you.

## Product concept

**NullSignal — Silence is a security signal.**

NullSignal is an autonomous cross-chain liveness watchdog. A monitored service emits heartbeat events. A Reactive Contract observes those events and remembers the most recent heartbeat. Native scheduled CRON events on Reactive Network periodically check whether the heartbeat is stale. If it is stale, the Reactive Contract requests a callback to a protected destination contract, which pauses a protected operation. After a configured recovery condition (preferably two fresh consecutive heartbeats), the Reactive Contract requests an authenticated resume callback.

For the hackathon demo, the monitored service is a clearly labelled **simulated heartbeat emitter** on Base Sepolia. Do not claim that a live Chainlink oracle, production bridge, or real external service has been integrated. The product architecture should be presented as an adaptable liveness guard for oracle relays, bridge monitors, automation services, and other event-producing dependencies.

The differentiator is that NullSignal reacts to the *absence* of an expected event. Do not build an ordinary price stop-loss, take-profit, bridge exploit circuit breaker, generic multi-chain pause, or AI wrapper.

## Non-negotiable hackathon requirements

The official organiser checklist requires:
1. A public, open-source repository.
2. Deployed contract addresses on Reactive Mainnet or Lasna.
3. Transaction hashes showing the full loop from origin event through Reactive execution to destination callback.
4. A demo video under three minutes.
5. The work must be built during the event; prior work may be a dependency, not the submitted project itself.

The four judging dimensions are equally weighted: Execution, Integration, Usefulness, and Craft. Execution is a gate: entries without real on-chain reactive transactions and callbacks are not scored further.

## Current official technical facts to use (verify against docs before coding)

- Reactive Omni system contract: `0x8888888888888888888888888888888888888888`.
- Reactive Lasna chain ID: `5318007`.
- Lasna RPC: `https://lasna-rpc.rnk.dev/`.
- Lasna explorer: `https://lasna.reactscan.net/`.
- Base Sepolia chain ID: `84532`.
- Base Sepolia callback proxy: `0x476F44b11F5C942c58f4c8E3d0300E5710743585`.
- Reactive callback requests use `ISystemContract.requestCallbackV_1_0` and a typed `CallbackConfiguration_V_1_0`.
- The callback payload must reserve its first argument for `address(0)`; Reactive replaces that first 160-bit argument with the requesting Reactive Contract address.
- A destination callback contract should authenticate BOTH the callback proxy (`onlyServiceProvider`) and the specific Reactive Contract (`onlyCallbackSender(reactive_)`).
- A new Reactive Contract should inherit the current Omni `AbstractReactive` and protect `react(LogRecord memory)` with `onlySystem`.
- Current docs describe CRON events emitted by the legacy system-contract address `0x0000000000000000000000000000000000ffffff` on the Reactive chain. `Cron10` is approximately every 10 blocks / 10 seconds; topic0 is `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687`. `Cron100` is approximately 2 minutes. CRON subscriptions are billed each tick; `Cron10` is for the short demo and must be clearly described as a demo interval. Use a longer interval or make it configurable for production guidance.
- Base Sepolia and Lasna are both testnets. Do not mix testnet and mainnet.
- The Reactive Contract pays for its Reactive transactions in lREACT; the destination callback contract pays callback costs in Base Sepolia ETH. Fund both. A contract in debt will stop receiving/reacting to events.
- Recommended callback deployment sequence: deploy Reactive Contract; deploy destination callback contract with Base Sepolia callback proxy and Reactive Contract address; set callback recipient on Reactive Contract; fund both contracts.

Official docs (use current Omni docs, not legacy RVM instructions):
- Buildathon rules and tracks: https://blog.reactive.network/reactive-omni-buildathon-thirty-days-to-find-out-what-one-second-buys/
- Final checklist and judging: https://blog.reactive.network/reactive-omni-buildathon-last-push-before-the-finish-line/
- Getting started / Omni migration: https://dev.reactive.network/
- Reactive Contracts / CRON / callback API: https://dev.reactive.network/reactive-contracts
- Callback authentication: https://dev.reactive.network/callback-contracts
- Origin/destination chain IDs and callback proxies: https://dev.reactive.network/origins-and-destinations
- Lasna details and faucet: https://dev.reactive.network/reactive-mainnet
- Official Omni Solidity library: https://github.com/Reactive-Network/reactive-lib-omni

## Architecture (keep it minimal)

Use one origin/destination EVM testnet and Reactive Lasna as the automation layer:

1. **Base Sepolia — HeartbeatEmitter**
   - Demo source that emits `Heartbeat(uint64 nonce)`.
   - Owner-only `pulse()` increments a monotonic nonce and emits the event.
   - The UI has a clearly labelled “Send test heartbeat” button.

2. **Lasna — NullSignalReactive**
   - Inherit current `AbstractReactive` from `reactive-lib-omni`.
   - Subscribe to `Heartbeat(uint64)` from the exact Base Sepolia HeartbeatEmitter address.
   - Subscribe to `Cron10` from the documented legacy CRON emitter on Lasna.
   - In `react`, first enforce `onlySystem`, then route using chain ID + contract address + topic0 + opCode/log shape. Ignore unrelated logs without reverting.
   - On a valid heartbeat, record `lastHeartbeatAt = block.timestamp` on Lasna (do not trust an arbitrary timestamp passed by the emitter), update nonce, and reset/increment recovery tracking.
   - On Cron10, if `block.timestamp - lastHeartbeatAt >= heartbeatTimeout`, and not already marked stale, request the pause callback.
   - Once the service is paused, require two consecutive valid fresh heartbeat events before requesting the resume callback.
   - Callback payload must begin with `address(0)` as the placeholder first argument. Use `requestCallbackV_1_0`.
   - Use an owner-only setter to configure callback recipient after destination deployment. Do not put owner-only admin controls on public `react`.
   - Emit informative events for HeartbeatObserved, ServiceMarkedStale, PauseCallbackRequested, RecoveryObserved, ResumeCallbackRequested.

3. **Base Sepolia — ProtectedService / destination callback**
   - Inherit current `AbstractCallback` from `reactive-lib-omni`.
   - Constructor receives the official Base Sepolia callback proxy and the deployed NullSignalReactive address.
   - Callback entrypoint must use BOTH `onlyServiceProvider` and `onlyCallbackSender(reactive_)`.
   - Store `paused` and last protection reason/time. The transition must be idempotent: do not emit duplicate transition events if already in the requested state.
   - Include a simple `protectedAction()` that reverts while paused and succeeds while healthy, so the demo proves real application impact.
   - Do not include a public unauthenticated pause/unpause method.

4. **Frontend — React + TypeScript + Vite**
   - A professional, responsive dashboard with a memorable “silence is a security signal” visual identity.
   - Connect injected wallet; show connected address and Base Sepolia network state.
   - Read source heartbeat nonce, Reactive watcher state on Lasna, and destination pause state on Base Sepolia.
   - Button to send a test heartbeat (wallet transaction), visual countdown / stale threshold, current state (HEALTHY / STALE / PROTECTED / RECOVERING), last heartbeat, observed nonce, and links to actual explorers.
   - Clearly indicate demo mode and simulated heartbeat source.
   - The frontend may refresh read-only state periodically for display; the *automation decision and callback must be performed by Reactive Contracts*, not a backend, cron service, keeper, browser tab, or client-side timer.
   - No backend is required for MVP. Do not add one unless there is a concrete requirement.

## First-hour proof-of-feasibility gate (must happen before extensive UI work)

1. Read the current official Omni docs and official `reactive-lib-omni` source. Do not use legacy `vm`, legacy RVM callback events, or old system addresses for new contracts.
2. Verify the current Lasna RPC responds and wallet/toolchain can connect.
3. Verify the current Lasna CRON10 source is actually emitting events and that a current Omni Reactive Contract can subscribe to it. Do not assume documentation alone proves live testnet behavior.
4. Build the smallest proof that receives a CRON10 reactive transaction on Lasna. Then prove a heartbeat event can reach `react()`.
5. Prove at least one authenticated callback from Lasna to a Base Sepolia destination contract.
6. Record actual transaction hashes and addresses.

If CRON10 is not live or cannot be consumed on Lasna, stop and report the exact failure immediately. Do not silently replace it with an off-chain bot. Propose the simplest compliant fallback and seek owner approval before changing the core concept.

## Security / correctness requirements

- No private keys in source, prompts, commits, frontend, or logs. Use local `.env` or a Foundry keystore; ensure `.env` is gitignored. Never ask the owner to paste a private key into chat.
- Do not commit `.env`, seed phrases, API secrets, or wallet files.
- Pin and record dependency versions/commits.
- Enforce `onlySystem` on `react`.
- Validate origin chain ID, emitter contract address, event topic, and expected log shape before decoding.
- Check monotonic heartbeat nonce to ignore duplicate/replayed older heartbeats.
- Use Reactive-side `block.timestamp`, not untrusted source-supplied time.
- Callback must authenticate both the proxy and the configured Reactive sender.
- Destination state transitions must be idempotent.
- Prevent unauthenticated pause/resume.
- Avoid unlimited external calls, arbitrary callback targets, arbitrary callback payloads, and unbounded loops.
- Test no-heartbeat timeout, fresh heartbeat recovery, duplicate/replayed nonce, wrong origin chain, wrong emitter, wrong topic, forged `react` caller, forged callback caller, wrong injected Reactive sender, repeated pause, repeated resume, and pause gating of `protectedAction`.
- Do not claim production readiness or a live oracle integration. Label this a hackathon prototype with a simulated heartbeat source.

## Build order and stopping rules

**P0 — Execution first:** prove CRON10 → react and heartbeat → react → Lasna callback → Base Sepolia state transition. If this fails, do not polish UI.

**P1 — Contracts:** complete source, reactive, destination contracts; run `forge build`, unit tests, formatter, static checks where practical. Save logs and exact commands.

**P2 — Deployment:** deploy on Lasna and Base Sepolia, verify addresses and code, configure callbacks, fund both contracts, execute and verify full loop. Never fabricate or guess tx hashes.

**P3 — Frontend:** dashboard, wallet, read state, send heartbeat, explorer links.

**P4 — Security review:** run an independent read-only review (GLM) against source, tests, docs and invariants. Fix only confirmed issues; rerun all tests and the live loop.

**P5 — Submission:** public repository, README, architecture diagram, addresses, tx hashes, setup guide, demo script, demo video <3 min, DoraHacks submission. Submit early; do not wait until the final minute.

Feature freeze: no new product features after a complete live loop works. Polish only.

## Multi-agent policy

Use one coordinator (DeepSeek/OpenCode) as the single source of truth. At most two parallel workers:
- Contract worker: only `contracts/`, `script/`, `test/`, Solidity-related deployment scripts.
- Frontend worker: only `frontend/`; consume the agreed ABI and addresses; do not edit Solidity or deployment files.
- GLM reviewer: read-only independent security and requirement review; return findings with exact file/line and reproduction evidence; do not rewrite code.

Do not let agents edit the same files. Do not launch many agents just to appear parallel. The coordinator owns integration, command execution, state files, deployment records, and final acceptance.

## Mandatory durable handoff files

Maintain these in the repo from the beginning:
- `PROJECT_STATE.md` — authoritative current state; update after every meaningful milestone.
- `TASKS.md` — ordered TODOs, done items, blockers, owner verification items.
- `DEPLOYMENTS.md` — chain IDs, deployed addresses, constructor args, deployment txs, callback txs, funding status; no secrets.
- `TEST_RESULTS.md` — exact command, exit code, result, failing output summary.
- `SECURITY_REVIEW.md` — invariants, reviewer findings, fixes and retest results.
- `DEMO_SCRIPT.md` — exact demo actions and expected on-chain evidence.

After every green milestone:
1. Update these files.
2. Run `git status` and ensure no secrets.
3. Commit the working state with a clear message.
4. In `PROJECT_STATE.md`, write the exact next task and exact command to resume.

If nearing context/token/session limits, STOP coding and first produce a complete handoff in `PROJECT_STATE.md` with: completed work, exact files touched, current git commit, tests/exit codes, deployed addresses/tx hashes, current blocker, next 3 steps, exact next command, and owner actions still required.

## Owner verification tasks (the agent must clearly identify these)

- Confirm the wallet account and correct networks before signing.
- Obtain Base Sepolia ETH and Lasna lREACT as required; keep enough Base Sepolia ETH in the destination callback contract for callback fees and enough lREACT in the Reactive contract for reactive transactions.
- Review each deployment script and constructor arguments before authorizing deployment.
- Personally verify the deployed contract addresses and transaction hashes on official explorers.
- Verify the heartbeat → Reactive tx → callback → destination state change loop; also verify the timeout pause and two-heartbeat recovery paths.
- Create/publish the public GitHub repository; ensure no secrets are committed.
- Record a demo under three minutes and submit it through DoraHacks before the deadline.

## Final acceptance checklist

Do not say “complete” unless each applicable item is evidenced:
- [ ] `forge build` passes.
- [ ] Unit tests pass and test report is saved.
- [ ] Frontend production build passes.
- [ ] Source heartbeat emitter is deployed on Base Sepolia.
- [ ] Reactive watcher is deployed on Lasna.
- [ ] Destination protected contract is deployed on Base Sepolia.
- [ ] Current Lasna CRON subscription exists and produced reactive txs.
- [ ] Heartbeat event produces a Reactive transaction.
- [ ] Stale heartbeat produces Reactive tx and authenticated pause callback.
- [ ] Two fresh heartbeats produce authenticated resume callback.
- [ ] Destination `protectedAction()` fails when paused and succeeds when resumed.
- [ ] Addresses and transaction hashes are independently verifiable.
- [ ] Public repository contains source, tests, setup, architecture, deployment evidence and security notes.
- [ ] Demo video is under 3 minutes.
- [ ] DoraHacks submission is completed before 5 Dec 2026 20:00 UTC.

Begin now with repository/environment inspection and the P0 proof-of-feasibility gate. Do not ask broad questions. If a required credential or human approval is missing, continue everything else and give the owner one precise action to perform.
