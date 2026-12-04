# Codex Resume Prompt — NullSignal

You are taking over an in-progress Reactive Omni Buildathon submission. The deadline is **5 December 2026 at 20:00 UTC (21:00 Africa/Lagos)**. The project is **NullSignal**, for the **Set It and Forget It** track.

## Mandatory first actions

1. Read `NULLSIGNAL_MASTER_BUILD_PROMPT.md` (or its copy in the project root), `PROJECT_STATE.md`, `TASKS.md`, `DEPLOYMENTS.md`, `TEST_RESULTS.md`, `SECURITY_REVIEW.md`, and `DEMO_SCRIPT.md` if present.
2. Run `pwd`, `git status --short --branch`, `git log -5 --oneline`, inspect the current tree, and inspect `.gitignore` for secrets.
3. Do not assume the previous agent's claims are true. Match every “done” item to files, command output, test output, deployed code, or explorer evidence.
4. Do not restart, scaffold over, rename, or rewrite completed components. Continue from the actual repository state.
5. Identify the single highest-priority next task from `PROJECT_STATE.md`, verify that it is still the right next task, and perform it.

## Product and architecture

NullSignal detects missing heartbeat events. Base Sepolia has a simulated `HeartbeatEmitter` and protected destination contract. A current Omni Reactive Contract on Lasna subscribes to the Base Sepolia heartbeat event and Lasna's documented CRON10 event. A stale heartbeat causes an authenticated callback that pauses the destination contract; two successive fresh heartbeats after the pause cause a resume callback. The frontend is a React + TypeScript + Vite dashboard. The heartbeat source must be labelled simulated; do not claim a production oracle integration.

Use the current Omni docs/library, not legacy RVM examples. Important addresses:
- System contract: `0x8888888888888888888888888888888888888888`
- Lasna chain ID: `5318007`, RPC `https://lasna-rpc.rnk.dev/`
- Base Sepolia chain ID: `84532`
- Base Sepolia callback proxy: `0x476F44b11F5C942c58f4c8E3d0300E5710743585`
- CRON emitter: `0x0000000000000000000000000000000000ffffff`
- CRON10 topic0: `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687`

Official sources:
- https://dev.reactive.network/reactive-contracts
- https://dev.reactive.network/callback-contracts
- https://dev.reactive.network/origins-and-destinations
- https://dev.reactive.network/reactive-mainnet
- https://github.com/Reactive-Network/reactive-lib-omni

## Safety and correctness

Never request or expose private keys, seed phrases, `.env` values, wallet files, or API secrets. Do not commit secrets. Never invent deployed addresses, tx hashes, successful tests, or demo evidence. Authenticate `react()` with `onlySystem`; authenticate the destination callback with both `onlyServiceProvider` and `onlyCallbackSender(reactive_)`; verify origin chain, emitter address, topic and log shape; use a monotonic nonce; use Reactive-side `block.timestamp`; make destination transitions idempotent.

## Work protocol

- Continue implementation and run the relevant tests.
- Preserve user-facing work already completed.
- Do not feature-creep. The first priority is a real, verified event → Reactive transaction → callback → destination state change loop.
- Before deployment, list the exact command, network, constructor args, and human approvals needed. Do not sign or deploy with an unreviewed key.
- Save exact command results and exit codes in `TEST_RESULTS.md`.
- Save actual addresses/tx hashes in `DEPLOYMENTS.md` only after independently checking them.
- Save review findings in `SECURITY_REVIEW.md` with exact file/line references and reproducible tests.
- Update `PROJECT_STATE.md` and `TASKS.md` at every meaningful checkpoint. Commit after each green milestone.
- If you must stop, write a complete continuation note: current commit, completed items, exact touched files, commands/tests and exit codes, deployment evidence, blockers, next 3 actions, exact next command, and human actions required.

Start by auditing the actual repository state, not by regenerating the project.
