# NullSignal — Phase 0 Feasibility Report

**Project:** NullSignal — “Silence is a security signal.”
**Track:** Set It and Forget It
**Date:** 2026-12-04 (UTC)
**Phase:** 0 — feasibility only
**Status:** **COMPLETE — AWAITING OWNER APPROVAL BEFORE PHASE 1**
**Verdict:** **FEASIBLE WITH CONDITIONS**

> This report is a feasibility assessment, not a deployment record. No NullSignal contract was deployed, no wallet was connected, no transaction was signed, and no testnet funds were spent in Phase 0. All on-chain evidence below belongs to external third-party activity observed read-only, unless explicitly labelled otherwise.

---

## 1. Executive verdict

The proposed architecture is technically feasible on the current Reactive Omni testnet stack:

1. Base Sepolia emits a simulated `Heartbeat(uint64)` event.
2. A current Omni Reactive Contract on Lasna subscribes to that event and to the live `Cron10` event.
3. A stale heartbeat causes an authenticated callback to a protected Base Sepolia contract.
4. Two fresh heartbeats cause an authenticated resume callback.

The critical risk — whether `Cron10` is actually live and consumable by a current Omni contract — is **verified**. A live third-party contract subscribed to `Cron10`, received a Reactive transaction one block later, and requested a Base Sepolia callback that was delivered successfully.

The remaining unproven items are implementation gates, not architectural blockers:

- Our own heartbeat event has not yet been observed reaching our own `react()`.
- Our own destination contract has not yet been deployed and exercised with the real callback proxy.
- Our own pause/recovery state machine has not yet been tested live.

The main non-technical risks are funding and time. `Cron10` is **not free**: at the observed Lasna base fee of 100 gwei, a minimal `Cron10` reactive transaction costs about **0.0129 lREACT**, or roughly **111 lREACT/day** if left running continuously. That is acceptable for a short demo window but not for a long-running production deployment. Production should use a longer CRON interval (`Cron100`/`Cron1000`) or make the interval configurable.

**Conditions for Phase 1 approval:**

| # | Condition | Owner / agent |
|---|---|---|
| C1 | Owner confirms a deployer address and funds it on Base Sepolia and Lasna. | Owner |
| C2 | Phase 1 proves our own Base Sepolia heartbeat → Lasna `react()` path. | Agent |
| C3 | Phase 1 proves our own authenticated pause callback and two-heartbeat resume callback. | Agent |
| C4 | Use `reactive-lib-omni` v0.1.0 and current Omni docs; do not copy legacy RVM/demo patterns. | Agent |
| C5 | Handle the live `Cron10` log shape correctly: route on `topic0`, ignore `data`. | Agent |
| C6 | Fund the Reactive contract for the `Cron10` demo window; use a longer interval for production. | Owner + agent |
| C7 | Use callback gas ≥ 100,000 (planned 400,000) and fund the destination contract. | Agent + owner |
| C8 | Do not mix mainnet and testnet. Base Sepolia + Lasna only. | Agent |
| C9 | Label the heartbeat source as simulated; make no production-oracle claim. | Agent |
| C10 | Resolve the frontend Node toolchain (Linux Node missing; Windows Node available). | Agent |

---

## 2. Scope, method, and evidence hierarchy

### 2.1 Phase 0 scope

Allowed and performed:

- Read the three project prompt files completely.
- Inspect the repository, Git status, branch, and latest commit.
- Read current official Reactive Omni docs and official source.
- Query Lasna and Base Sepolia RPC endpoints read-only.
- Inspect live third-party transactions, logs, and receipts on public explorers/RPC.
- Compile a local, undeployed proof contract against the current library.
- Write this report and the durable tracking files.

Explicitly not performed:

- No NullSignal contract deployment.
- No transaction signing or broadcasting.
- No wallet connection or credential request.
- No testnet fund spending.
- No frontend implementation.
- No claim that a NullSignal test passed.

### 2.2 Evidence hierarchy

When sources disagreed, live chain state and deployed source were treated as stronger evidence than prose documentation:

1. Live RPC receipts/logs and deployed source (strongest).
2. Official GitHub source at a pinned commit.
3. Official docs prose.
4. Legacy docs/demos (not used for new Omni contracts).

### 2.3 Environment

| Item | Value |
|---|---|
| Repository | `/mnt/d/Jumcee/Hackathons/nullsignal` |
| Branch | `main` |
| Latest commit at Phase 0 start | `10c057f chore: add NullSignal buildathon instructions` |
| Remote | `https://github.com/Jumcee/nullsignal.git` |
| Existing repo files | Three prompt files only; no app code; no `.gitignore` before this phase |
| Foundry | `forge 1.9.0`, commit `6056c5845d34205a83cf7108042adb137325c9df` |
| Solidity | `0.8.38+commit.1835d247` (auto-selected by Foundry; pragma `^0.8.29`) |
| Node (Windows) | `v20.17.0` at `/mnt/c/Program Files/nodejs/node.exe` |
| npm (Windows) | `10.8.3` |
| Node (Linux/WSL) | Not on `PATH` |
| Deadline | 2026-12-05 20:00 UTC (about 28 hours from Phase 0 completion) |

---

## 3. Architecture under test

```text
┌──────────────────────────────┐
│ Base Sepolia (chain 84532)   │
│                              │
│  HeartbeatEmitter            │
│    pulse() [owner only]      │
│    emits Heartbeat(uint64)   │
└──────────────┬───────────────┘
               │ event log (origin)
               ▼
┌──────────────────────────────────────────────┐
│ Reactive Lasna (chain 5318007)               │
│                                              │
│  NullSignalReactive : AbstractReactive       │
│    react(LogRecord) [onlySystem]             │
│      ├─ heartbeat branch: record Lasna time  │
│      └─ Cron10 branch: check staleness       │
│                                              │
│  Cron10 emitter: 0x…fffFfF (legacy system)   │
│    every 10 Lasna blocks (~10 s)             │
└──────────────┬───────────────────────────────┘
               │ requestCallbackV_1_0
               ▼
┌──────────────────────────────┐
│ Base Sepolia (chain 84532)   │
│                              │
│  CallbackProxy 0x476F…3585   │
│         │ deliverCallback    │
│         ▼                    │
│  ProtectedService            │
│    : AbstractCallback        │
│    pause(address)            │
│    resume(address)           │
│    protectedAction()         │
└──────────────────────────────┘
```

### 3.1 State machine

| State | Lasna `stale` | Base `paused` | Meaning |
|---|---|---|---|
| `HEALTHY` | false | false | Heartbeat is within the timeout. |
| `STALE` | true | false | Timeout detected; pause callback requested or in flight. |
| `PROTECTED` | true | true | Destination is paused. |
| `RECOVERING` | true | true | At least one fresh heartbeat observed after pause; waiting for the second. |
| `HEALTHY` again | false | false | Two fresh heartbeats observed; resume callback delivered. |

### 3.2 Why timestamps, not block counts

- Lasna blocks are ~1 second (`Cron10` ≈ 10 seconds).
- Base Sepolia blocks are sub-second in practice; observed consecutive block timestamps differed by 0–1 seconds across five blocks, i.e. several blocks can share a timestamp.
- Therefore heartbeat staleness must use Reactive-side `block.timestamp`, not source block numbers or source-supplied timestamps.

---

## 4. Verified findings

### 4.1 Current Omni API and official library

**Verified from official docs and source:**

- New Reactive contracts inherit `AbstractReactive` from `reactive-lib-omni`.
- `AbstractReactive` supplies:
  - `SYSTEM = 0x8888888888888888888888888888888888888888`
  - `REACTIVE_IGNORE`
  - `onlySystem` (which is `onlyServiceProvider` under a clearer name)
- `react(LogRecord memory log_)` must be guarded with `onlySystem`.
- Subscriptions use `SYSTEM.subscribe(chainId, contract, topic0, topic1, topic2, topic3)`.
- Callbacks use `SYSTEM.requestCallbackV_1_0(CallbackConfiguration_V_1_0)`.
- `CallbackConfiguration_V_1_0` fields: `uint256 chainId`, `address recipient`, `uint64 gasLimit`, `bytes payload`.
- The payload’s first argument must be an `address` placeholder passed as `address(0)`; Reactive overwrites the first 160 bits with the requesting Reactive contract address.
- Destination contracts inherit `AbstractCallback` and must use **both** `onlyServiceProvider` and `onlyCallbackSender(reactive_)`.
- `_CALLBACK_SENDER` is immutable; a wrong address requires redeployment.
- Deployment order: deploy Reactive first, deploy destination with proxy + Reactive address, set recipient on Reactive via an owner-only setter, fund both.
- Callback gas minimum is 100,000; requests below it are ignored.
- Reactive transaction gas cap is 900,000.
- A contract with any debt stops receiving Reactive transactions/callbacks.
- The fee formula is `p_base × C × (g_used + K)`, where `C = _gasPriceCoeffPer1000 / 1000` and `K = _extraGas`.

**Pinned library:**

| Item | Value |
|---|---|
| Repository | `https://github.com/Reactive-Network/reactive-lib-omni` |
| Tag | `v0.1.0` |
| Commit | `3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8` |
| Commit date | 2026-05-21 |
| npm package | None; use `forge install Reactive-Network/reactive-lib-omni` |
| `forge-std` | v1.16.1, commit `620536fa5277db4e3fd46772d5cbc1ea0696fb43` (as observed in the library’s own build) |

**Compile proof:**

- A local, undeployed proof contract was created at `/tmp/opencode/ns-compile-proof/src/NullSignalProof.sol`.
- It imports `AbstractReactive`, `ISystemContract`, `AbstractCallback`, and `IPayable`; subscribes to a Base Sepolia heartbeat and Lasna `Cron10`; requests a callback with `address(0)` as the first payload argument; and guards destination functions with both modifiers.
- `forge build` result: **exit 0**, “Compiler run successful”, solc 0.8.38.
- Warnings observed: missing zero-address check on the setter, and `block.timestamp` comparison. These are addressed in the Phase 1 design (zero-check) or accepted with rationale (timestamp is the intended liveness clock).

### 4.2 CRON compatibility — the critical finding

**Verdict: PASS.** `Cron10` is live on Lasna and consumable by a current Omni contract.

**Deployed source:**

- `LegacySystemContract` at `0x0000000000000000000000000000000000fffFfF` on Lasna.
- Sourcify runtime match: `exact_match`, solc `0.8.30+commit.73712a01`, chain ID `5318007`.
- Source defines:
  - `event Cron1(uint256 indexed number);`
  - `event Cron10(uint256 indexed number);`
  - `event Cron100(uint256 indexed number);`
  - `event Cron1000(uint256 indexed number);`
  - `event Cron10000(uint256 indexed number);`
- `_cron(number)` emits `Cron1` every block, `Cron10` when `number % 10 == 0`, `Cron100` when `% 100 == 0`, and so on.
- Because a single `cron()` call emits every interval the block number divides by, a contract subscribed to both `Cron1` and `Cron10` receives two separate reactive transactions on every tenth block and pays for both. NullSignal will subscribe only to `Cron10`.

**Live event observed:**

| Field | Value |
|---|---|
| Lasna block | `9941520` (`0x97b210`) |
| Block time | `2026-12-04T14:57:23Z` |
| Transaction | `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7` |
| Emitter | `0x0000000000000000000000000000000000fffFfF` |
| `Cron1` topic0 | `0xf02d6ea5c22a71cffe930a4523fcb4f129be6c804db50e4202fb4e0b07ccb514` |
| `Cron10` topic0 | `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687` |
| `Cron10` topics | `[topic0, 0x…0097b210]` |
| `Cron10` data | `0x` |
| `Cron10` `opCode` | `2` (LOG2) |

**Documentation discrepancy (important):**

- Official docs prose says the CRON parameter “isn’t indexed, so it arrives in `log_.data` as a single `uint256`.”
- The deployed source says `event Cron10(uint256 indexed number)`.
- Live logs confirm the source: the block number is in **`topic1`**, and `data` is empty.
- **Implementation rule:** route CRON by `topic0`; do **not** decode `log_.data` for CRON and do **not** gate on `opCode == 1`. Use `topic0` (and optionally `topic1`) only. This is a critical correctness detail.

**Live third-party consumption proof:**

| Step | Evidence |
|---|---|
| Subscription | Lasna block `9941438` (`0x97b1be`), tx `0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07` |
| Subscriber | `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09` |
| Subscription criteria | chain `5318007`, contract `0x…fffFfF`, topic0 `0x04463f7c…b687`, topics 1–3 `REACTIVE_IGNORE` |
| Reactive transaction | Lasna block `9941521` (`0x97b211`), tx `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e` |
| Reactive tx sender | Validator `0x038e06667e42782e571eab20432b9237f9bd6b82` |
| Reactive tx target | System contract `0x8888…8888` |
| Reactive tx status | `0x1` (success) |
| Gas used / price | `170,444` gas at `100 gwei` |
| Callback request | `CallbackRequest` to chain `84532`, sender `0x3ec7…`, recipient `0x89d6…`, version `0`, gas limit `400,000` |
| Callback payload | selector `0x1de30ac8`; first argument `0x3ec7…` (injected); additional args `0xe0889…`, `1`, `500000` |
| Base Sepolia delivery | Block `67371885`, tx `0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6`, status `0x1` |
| Delivery block time | `2026-12-04T14:57:25Z` |
| Delivery gas / price | `111,203` gas at `6 gwei` |
| Delivery actual fee | `0.001297634346335 ETH` (Blockscout) |
| Proxy internal call | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` → `0x89D6efdf77FD1fE99091B896721a905e5493C862`, success |
| End-to-end latency | Cron10 `14:57:23` → Reactive `14:57:24` → Base delivery `14:57:25` (about 2 seconds) |

**Causation is proven, not inferred.** The Reactive transaction input is the system contract’s `trigger(address,LogRecord)` call. Decoding it gives the exact log record that caused the transaction:

| `LogRecord` field | Value |
|---|---|
| `chainId` | `5318007` (`0x512577`) |
| `contractAddress` | `0x0000000000000000000000000000000000fffFfF` |
| `topic0` | `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687` |
| `topic1` | `0x…0097b210` (block `9941520`) |
| `topic2` / `topic3` | `0` |
| `blockNumber` | `9941520` |
| `opCode` | `2` |
| `blockHash` | `0xcce9515691d896a3ddbd0aee046d0df6fc77832903a895c82b74f4673a7950e0` |
| `txHash` | `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7` |
| `logIndex` | `1` |

That is the `Cron10` log at block `9941520`, log index `1`, from tx `0x02ff…3ca7`. The Reactive transaction at block `9941521` was therefore triggered by `Cron10`, not by an unrelated event.

This proves the full mechanism with external third-party contracts. It does **not** prove our own contracts; that is the Phase 1 gate.

**CRON cost observed:**

- Minimal third-party `Cron10` reactive transaction: reserves fell by `0.0128801 lREACT` per tick in consecutive observations (e.g. blocks `9941540` → `9941550`).
- A transaction that requested two callbacks (the `0xf1c5…` tx): reserves fell by `0.022122 lREACT`.
- These are charges from the Reactive contract’s reserves, not the validator’s transaction fee. The validator is paid via the system contract’s kickback.
- At 8,640 `Cron10` ticks/day, a minimal `react()` costs roughly **111 lREACT/day**. This is a material economic constraint, not a rounding error.

**Cost planning table (observed Lasna base fee 100 gwei, ~0.0129 lREACT per minimal tick):**

| Interval | Ticks/day | Approx. lREACT/day | Approx. lREACT for 1 hour | Use |
|---|---:|---:|---:|---|
| `Cron10` | 8,640 | ~111 | ~4.6 | Short demo only |
| `Cron100` | 864 | ~11.1 | ~0.46 | Production-ish |
| `Cron1000` | 86.4 | ~1.11 | ~0.046 | Production |
| `Cron10000` | 8.64 | ~0.111 | ~0.0046 | Low-frequency production |

> These are planning estimates based on live observed charges. Actual cost depends on `react()` gas, the Lasna base fee, and the system contract’s current `_gasPriceCoeffPer1000` and `_extraGas`. Re-query before funding.

### 4.3 Heartbeat monitoring

**Verdict: SUPPORTED, NOT YET LIVE-PROVEN FOR NULLSIGNAL.**

Verified:

- Base Sepolia chain ID is `84532`; RPC `https://sepolia.base.org`; explorer `https://sepolia.basescan.org`.
- Base Sepolia is a supported Reactive origin/destination testnet, per the official origins/destinations table.
- Cross-chain Base Sepolia subscriptions are actively used on Lasna. In a recent 20,000-block window, 204 `Subscribe` events targeted chain `84532`; e.g. subscriber `0xf8b465960a6d916f6d979adb6812dd6777361913` subscribed to a Base Sepolia contract at Lasna block `9925741`.
- The proposed heartbeat event is under our control:
  - `event Heartbeat(uint64 nonce);` (non-indexed)
  - `topic0 = keccak256("Heartbeat(uint64)") = 0x8732f8fe59e53e862fe14f49bea4499988c10c30addd11b793006ffd438ce271`
  - expected log shape: `opCode = 1`, `data = abi.encode(nonce)`.
- Reactive-side `block.timestamp` is the correct staleness clock because Base Sepolia blocks are sub-second.

Not yet proven:

- Our own `HeartbeatEmitter` event reaching our own `NullSignalReactive.react()`.
- The exact `LogRecord` shape our subscription receives for the heartbeat.
- That our origin-chain/emitter/topic/opCode validation behaves correctly against a real log.

Phase 1 must prove this before any frontend polish.

### 4.4 Destination callback authentication

**Verdict: MECHANISM VERIFIED LIVE; OUR CONTRACT NOT YET DEPLOYED.**

Verified:

- Base Sepolia callback proxy: `0x476F44b11F5C942c58f4c8E3d0300E5710743585`.
- Proxy is an ERC1967 proxy; implementation `0x49E4AC6954E39c006B0a31955A26a9655c7CE059`; Sourcify match, solc `0.8.31+commit.fd3a2265`.
- Proxy live config (read at Phase 0):
  - `_gasPriceCoeffPer1000 = 1100`
  - `_extraGas = 80000`
  - `_maxChargeGas = 50000`
- A real callback was delivered through this proxy:
  - `CallbackRequest` on Lasna → Base Sepolia tx `0x161ae8…a34b6`.
  - The proxy’s internal call to the destination `0x89D6…C862` succeeded.
  - The destination emitted its callback-handled event.
  - The payload’s first 160 bits were the requesting Reactive contract `0x3ec7…7c09`, not `address(0)`; the proxy/system injected the sender as documented.
- The destination-side auth model is correct in the official library:
  - `onlyServiceProvider` checks `msg.sender == _SERVICE_PROVIDER` (the proxy).
  - `onlyCallbackSender(reactive_)` checks the injected first argument against the immutable `_CALLBACK_SENDER`.
  - Both are required; either one alone is insufficient.

Not yet proven:

- Our own `ProtectedService` deployed with the real proxy and our own Reactive address.
- Our own `pause`/`resume` callbacks delivered and authenticated on Base Sepolia.
- Our own `protectedAction()` reverting while paused and succeeding after resume.

### 4.5 Testnet execution and toolchain

| Item | Result |
|---|---|
| Lasna chain ID | `5318007` (`0x512577`), confirmed live |
| Lasna RPC | `https://lasna-rpc.rnk.dev/` responds |
| Lasna explorer | `https://lasna.reactscan.net/` |
| Lasna native currency | `lREACT` |
| Lasna system contract | `0x8888888888888888888888888888888888888888`; code present |
| Lasna CRON emitter | `0x0000000000000000000000000000000000fffFfF`; code present |
| Lasna block time | ~1 second (consecutive blocks differ by 1 s) |
| Lasna base fee | `100 gwei` observed; `eth_gasPrice` `112 gwei` |
| Base Sepolia chain ID | `84532` |
| Base Sepolia RPC | `https://sepolia.base.org` responds |
| Base Sepolia explorer | `https://sepolia.basescan.org/` |
| Base Sepolia block time | sub-second in practice (0–1 s across sampled blocks) |
| Base Sepolia gas price | `6 gwei` observed |
| Base Sepolia proxy | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` |
| RPC CORS | Both Lasna and Base Sepolia returned `access-control-allow-origin: http://localhost:5173` for browser-style POST requests |
| Foundry | `1.9.0` at `/home/jumcee/.foundry/bin` (not on `PATH` in a non-login shell) |
| Solc | `0.8.38` auto-downloaded by Foundry |
| Node (Linux) | Missing from `PATH` |
| Node (Windows) | `v20.17.0`; npm `10.8.3` |

### 4.6 Build feasibility

- Contracts: feasible now. Foundry compiles the current Omni + CRON + callback pattern successfully.
- Frontend: feasible, with a toolchain caveat. Vite/React/TypeScript needs a working Node/npm. Linux Node is missing; Windows Node works via `/mnt/c/Program Files/nodejs/node.exe` or `cmd.exe /c npm`. Recommended: install Node 20 LTS in WSL for a clean Vite build, or use Windows Node from WSL and verify path handling.
- No backend is required. Both RPCs allow browser CORS from `http://localhost:5173`, so a static Vite app can read Lasna and Base Sepolia directly.
- No npm package exists for `reactive-lib-omni`; contracts must use Foundry `forge install`/submodule pinning.
- Sourcify verification is available for both chains; Basescan verification is optional and may require an API key.

### 4.7 Operational notes and discrepancies

1. **CRON log shape:** docs say unindexed; source/live show `Cron10(uint256 indexed number)`. Route on `topic0`, ignore `data`.
2. **`getCallbacks` can lag or return empty** even when a `CallbackRequest` exists. Do not use it as the sole evidence of failure; cross-check the `CallbackRequest` log, the destination receipt, and internal calls.
3. **CRON address checksum:** Solidity requires `0x0000000000000000000000000000000000fffFfF` (mixed case). All-lowercase `0x…ffffff` fails compilation with a checksum error.
4. **Base Sepolia block time:** sub-second; block-count timers are unsuitable. Use `block.timestamp`.
5. **Callback proxy is upgradeable:** its implementation and config can change. Re-query `_extraGas`, `_maxChargeGas`, and `_gasPriceCoeffPer1000` before deployment/funding.
6. **Reactive contract cost is charged from reserves**, not from the validator’s transaction fee. The validator is reimbursed via kickback. Fund reserves with `depositTo(address)`.
7. **Any debt blocks execution.** A contract with debt > 0 receives nothing until the debt is cleared.
8. **Callback failure is still charged.** A reverting callback burns gas, emits `CallbackFailure`, and bills the recipient.
9. **Callback gas below 100,000 is ignored.** Plan 400,000.
10. **The official demos repo is legacy/outdated** (`vm`, `service`, `log.topic_0`, `AbstractPausableReactive`). Do not copy it for new Omni contracts.
11. **`reactive-lib-omni` has no npm package.** Use `forge install` and pin v0.1.0.
12. **Third-party evidence is not our code.** The live loop proves the mechanism; it does not prove our implementation or security.

---

## 5. Chain and contract configuration

### 5.1 Networks

| Network | Chain ID | RPC | Explorer | Native currency |
|---|---:|---|---|---|
| Reactive Lasna | `5318007` | `https://lasna-rpc.rnk.dev/` | `https://lasna.reactscan.net/` | `lREACT` |
| Base Sepolia | `84532` | `https://sepolia.base.org` | `https://sepolia.basescan.org/` | ETH |

### 5.2 Official addresses

| Contract | Chain | Address |
|---|---|---|
| Reactive system contract | Lasna + Reactive mainnet | `0x8888888888888888888888888888888888888888` |
| Legacy CRON emitter | Lasna | `0x0000000000000000000000000000000000fffFfF` |
| Base Sepolia callback proxy | Base Sepolia | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` |
| Base Sepolia callback proxy implementation | Base Sepolia | `0x49E4AC6954E39c006B0a31955A26a9655c7CE059` |
| Lasna faucet contract | Base Sepolia | `0x2afaFD298b23b62760711756088F75B7409f5967` |
| Ethereum Sepolia faucet contract | Ethereum Sepolia | `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434` |

### 5.3 Event topics

| Event | Topic0 |
|---|---|
| `Cron1(uint256 indexed number)` | `0xf02d6ea5c22a71cffe930a4523fcb4f129be6c804db50e4202fb4e0b07ccb514` |
| `Cron10(uint256 indexed number)` | `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687` |
| `Cron100(uint256 indexed number)` | `0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70` |
| `Cron1000(uint256 indexed number)` | `0xe20b31294d84c3661ddc8f423abb9c70310d0cf172aa2714ead78029b325e3f4` |
| `Cron10000(uint256 indexed number)` | `0xd214e1d84db704ed42d37f538ea9bf71e44ba28bc1cc088b2f5deca654677a56` |
| `Heartbeat(uint64)` (proposed) | `0x8732f8fe59e53e862fe14f49bea4499988c10c30addd11b793006ffd438ce271` |
| `Subscribe(address,uint256,address,uint256,uint256,uint256,uint256)` | `0xe9b38458922e1af481b2244c7c2bb32e465e90c352946042d2a09472fad6c246` |
| `CallbackRequest(uint256,address,address,uint8,bytes)` | `0xef94dbc611c4b95bf4b8ba34b413972180c2faf26fbb480befacedd83e07b133` |

### 5.4 Key interfaces

```solidity
// reactive-lib-omni/src/base/AbstractReactive.sol
abstract contract AbstractReactive is AbstractPayer, IReactive {
    ISystemContract internal constant SYSTEM =
        ISystemContract(payable(0x8888888888888888888888888888888888888888));
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    modifier onlySystem() {
        _onlyServiceProvider();
        _;
    }
}

// reactive-lib-omni/src/base/AbstractCallback.sol
abstract contract AbstractCallback is AbstractPayer {
    address public immutable _CALLBACK_SENDER;

    constructor(IPayable callbackProxy_, address callbackSender_)
        AbstractPayer(callbackProxy_)
    {
        _CALLBACK_SENDER = callbackSender_;
    }

    modifier onlyCallbackSender(address callbackSender_) {
        _onlyCallbackSender(callbackSender_);
        _;
    }
}

// reactive-lib-omni/src/interfaces/ISystemContract.sol
struct CallbackConfiguration_V_1_0 {
    uint256 chainId;
    address recipient;
    uint64 gasLimit;
    bytes payload;
}
function requestCallbackV_1_0(CallbackConfiguration_V_1_0 memory config_) external;
```

---

## 6. Proposed Phase 1 contract interfaces

These are proposed interfaces for owner review. They are not yet implemented or deployed.

### 6.1 `HeartbeatEmitter.sol` (Base Sepolia)

```solidity
contract HeartbeatEmitter {
    address public immutable owner;
    uint64 public nonce;

    event Heartbeat(uint64 nonce);

    constructor() {
        owner = msg.sender;
    }

    function pulse() external onlyOwner {
        nonce += 1;
        emit Heartbeat(nonce);
    }
}
```

- `pulse()` is owner-only, per the master prompt.
- `Heartbeat(uint64)` is non-indexed: `opCode = 1`, `data = abi.encode(nonce)`.
- The UI’s “Send test heartbeat” button requires the connected wallet to be the emitter owner.

### 6.2 `NullSignalReactive.sol` (Lasna)

Proposed constructor:

```solidity
constructor(address heartbeatEmitter_, uint256 heartbeatTimeout_) payable
```

Proposed state:

```solidity
address public immutable owner;
address public immutable heartbeatEmitter;
address public callbackRecipient;
uint256 public heartbeatTimeout;
uint256 public lastHeartbeatAt;
uint64 public lastNonce;
bool public stale;
uint8 public recoveryCount;
```

Proposed behavior:

- Constructor:
  - `owner = msg.sender`
  - reject zero emitter and unreasonable timeout
  - `lastHeartbeatAt = block.timestamp` (grace period at deployment)
  - subscribe to Base Sepolia heartbeat
  - subscribe to Lasna `Cron10`
- `setCallbackRecipient(address)` — owner-only, reject zero, emit event.
- `setHeartbeatTimeout(uint256)` — owner-only, bounded, emit event.
- `react(LogRecord memory log_)` — `onlySystem`:
  - **Heartbeat branch:** require `chainId == 84532`, `contractAddress == heartbeatEmitter`, `topic0 == HEARTBEAT_TOPIC_0`, `opCode == 1`; decode `uint64 nonce`; ignore `nonce <= lastNonce`; set `lastNonce`, `lastHeartbeatAt = block.timestamp`; if `stale`, increment `recoveryCount`, and at 2 request resume and clear stale; if not stale, reset recovery count.
  - **Cron10 branch:** require `chainId == block.chainid`, `contractAddress == LEGACY_CRON_EMITTER`, `topic0 == CRON10_TOPIC_0`; ignore `data`/`opCode`; if `!stale && callbackRecipient != address(0) && block.timestamp - lastHeartbeatAt >= heartbeatTimeout`, set `stale = true`, request pause.
  - **All other logs:** return without reverting.
- `_requestCallback(bytes memory payload)`:
  - `SYSTEM.requestCallbackV_1_0` with `chainId = 84532`, `recipient = callbackRecipient`, `gasLimit = 400_000`, `payload`.
  - pause payload: `abi.encodeWithSignature("pause(address)", address(0))`.
  - resume payload: `abi.encodeWithSignature("resume(address)", address(0))`.
- Events:
  - `HeartbeatObserved(uint64 nonce, uint256 timestamp)`
  - `ServiceMarkedStale(uint256 timestamp)`
  - `PauseCallbackRequested(address recipient)`
  - `RecoveryObserved(uint8 count)`
  - `ResumeCallbackRequested(address recipient)`
  - `CallbackRecipientUpdated(address recipient)`
  - `HeartbeatTimeoutUpdated(uint256 timeout)`

### 6.3 `ProtectedService.sol` (Base Sepolia)

Proposed constructor:

```solidity
constructor(IPayable callbackProxy_, address callbackSender_)
    payable
    AbstractCallback(callbackProxy_, callbackSender_)
{}
```

Proposed behavior:

- `pause(address reactive_)` — `onlyServiceProvider onlyCallbackSender(reactive_)`; if already paused, return without emitting; otherwise set paused, record timestamp/reason, emit `Paused`.
- `resume(address reactive_)` — `onlyServiceProvider onlyCallbackSender(reactive_)`; if not paused, return without emitting; otherwise clear paused, record timestamp/reason, emit `Resumed`.
- `protectedAction()` — reverts with `ServicePaused()` while paused; returns success while healthy.
- No public unauthenticated pause/unpause.
- No owner functions needed for MVP; minimize attack surface.
- Fund via payable constructor and/or `depositTo(address)` on the callback proxy.

### 6.4 Deployment order

1. Deploy `HeartbeatEmitter` on Base Sepolia.
2. Deploy `NullSignalReactive` on Lasna with the emitter address and timeout.
3. Deploy `ProtectedService` on Base Sepolia with the callback proxy and Reactive address.
4. Call `setCallbackRecipient` on the Reactive contract (owner-only).
5. Fund the Reactive contract in lREACT via `SYSTEM.depositTo(address)`.
6. Fund `ProtectedService` in Base Sepolia ETH via the callback proxy’s `depositTo(address)`.
7. Send a heartbeat; wait for timeout; verify pause; send two heartbeats; verify resume.

### 6.5 Exact deployment commands (for owner review; not executed)

```bash
# Contracts
mkdir -p contracts
cd contracts
forge init --no-git --force
forge install --no-git Reactive-Network/reactive-lib-omni@v0.1.0
forge build
forge test -vvv

# Base Sepolia — emitter
forge create --rpc-url https://sepolia.base.org \
  --account <keystore-name> --broadcast --verify --verifier sourcify \
  src/HeartbeatEmitter.sol:HeartbeatEmitter

# Lasna — reactive
forge create --rpc-url https://lasna-rpc.rnk.dev/ \
  --account <keystore-name> --broadcast --verify --verifier sourcify \
  src/NullSignalReactive.sol:NullSignalReactive \
  --constructor-args <heartbeatEmitterAddress> <heartbeatTimeoutSeconds>

# Base Sepolia — protected destination
forge create --rpc-url https://sepolia.base.org \
  --account <keystore-name> --broadcast --verify --verifier sourcify \
  src/ProtectedService.sol:ProtectedService \
  --constructor-args 0x476F44b11F5C942c58f4c8E3d0300E5710743585 <nullSignalReactiveAddress>
```

> Do not run these until the owner has reviewed the final source, constructor arguments, network, and funding. Use a Foundry keystore or hardware wallet; never put a private key in a command that will be committed or shared.

---

## 7. Security requirements and test matrix

### 7.1 Invariants

1. Only the system contract can call `react()`.
2. Only the configured origin chain, emitter, and topic can update heartbeat state.
3. A duplicate or older nonce cannot update `lastHeartbeatAt`.
4. Staleness uses Reactive-side `block.timestamp`.
5. A stale episode requests exactly one pause callback.
6. Recovery requires exactly two distinct valid heartbeats after the pause.
7. A recovery episode requests exactly one resume callback.
8. Only the callback proxy can call `pause`/`resume`.
9. Only the configured Reactive contract’s injected address can pass `onlyCallbackSender`.
10. Repeated pause/resume calls are idempotent and do not emit duplicate transition events.
11. `protectedAction()` reverts while paused and succeeds while healthy.
12. No public unauthenticated pause/unpause.
13. No arbitrary callback target or payload; the recipient is owner-configured and the payload is fixed.
14. The callback payload always reserves the first `address` slot with `address(0)`.
15. Callback gas limit is ≥ 100,000; planned 400,000.
16. Both contracts are funded; debt blocks execution.
17. The CRON branch does not decode `data` or assume `opCode == 1`.

### 7.2 Required tests before deployment

| # | Test | Expected |
|---|---|---|
| 1 | No heartbeat, timeout elapsed, Cron10 arrives | One pause callback request; `stale = true` |
| 2 | Another Cron10 while stale | No duplicate pause callback |
| 3 | Two fresh heartbeats while stale | One resume callback after the second; `stale = false` |
| 4 | Duplicate/older nonce | Ignored; no state change |
| 5 | Wrong origin chain | Ignored |
| 6 | Wrong emitter | Ignored |
| 7 | Wrong topic | Ignored |
| 8 | Forged `react()` caller | Reverts `NotAuthorized` |
| 9 | Forged callback caller (not proxy) | Reverts `NotAuthorized` |
| 10 | Wrong injected Reactive sender | Reverts `CallbackNotAuthorized` |
| 11 | Repeated pause callback | Idempotent; no duplicate event |
| 12 | Repeated resume callback | Idempotent; no duplicate event |
| 13 | `protectedAction()` while paused | Reverts `ServicePaused` |
| 14 | `protectedAction()` while healthy | Succeeds |
| 15 | Non-owner calls setter | Reverts |
| 16 | Zero-address recipient setter | Reverts |
| 17 | Timeout bounds | Reverts outside allowed range |
| 18 | Callback payload encoding | First arg is `address(0)` at request; proxy injects Reactive address |
| 19 | Gas limit | ≥ 100,000; planned 400,000 |
| 20 | CRON log shape | `topic0` route works with `data = 0x`, `opCode = 2` |

### 7.3 Known limitations / non-claims

- The heartbeat source is simulated. This is not a live oracle, bridge, or production service integration.
- Testnet only. No mainnet deployment or mainnet funds.
- `Cron10` is a demo interval. Production should use `Cron100`/`Cron1000` or a configurable interval.
- There is no delivery acknowledgment from the destination back to Lasna. Lasna state is optimistic; if a callback fails, the destination may not match. Mitigation: fund the destination, verify both states on explorers, and show both in the UI. A production version should add acknowledgment/retry.
- No independent security audit. Phase 4 is a review, not an audit.
- The callback proxy is upgradeable; its implementation/config can change.
- Timestamp manipulation by validators is possible; acceptable for liveness with a reasonable timeout, not for precise timing.
- The live third-party loop proves the mechanism, not our code.

---

## 8. Blockers and owner actions

### 8.1 Blockers

| Blocker | Impact | Resolution |
|---|---|---|
| No funded deployer | Cannot deploy or run the live loop | Owner funds a deployer on Base Sepolia + Lasna |
| No owner approval | Phase 1 cannot start | Owner reviews this report and approves |
| No NullSignal live heartbeat proof | Execution gate remains open | Phase 1 deploy + test |
| No NullSignal live callback proof | Execution gate remains open | Phase 1 deploy + test |
| Frontend Node toolchain | Frontend build may be delayed | Install Node 20 LTS in WSL or use Windows Node |
| Cron10 cost | Continuous operation is expensive | Fund for the demo window; use longer interval for production |

### 8.2 Owner actions (exact)

1. **Confirm the deployer address** (public address only; never share a private key or seed phrase).
2. **Fund the deployer on Base Sepolia** with enough ETH for:
   - Base Sepolia deployment gas;
   - callback funding for `ProtectedService`;
   - the Lasna faucet exchange.
   - Recommended: **0.25–0.5 ETH total** (e.g. 0.2–0.45 ETH to the Lasna faucet, 0.05 ETH for Base deployment/callbacks).
3. **Obtain lREACT on Lasna** by sending Base Sepolia ETH to the faucet contract `0x2afaFD298b23b62760711756088F75B7409f5967` with `request(address)`:
   - Rate: 1 ETH → 100 lREACT.
   - Max 5 ETH per transaction; excess is lost.
   - Recommended: **20–50 lREACT** for the demo window. 20 lREACT ≈ 4.3 hours of continuous `Cron10`; 50 lREACT ≈ 10.8 hours.
   - If the contract will sit idle for many hours before recording, either fund more or switch to `Cron100` until the demo.
4. **Approve the final contract source and constructor arguments** before any deployment.
5. **Confirm the public repository** and that no secrets are committed.
6. **After Phase 1**, independently verify the deployed addresses and transaction hashes on the explorers.
7. **Provide a Base Sepolia wallet for the frontend demo** (injected wallet; the owner wallet must be the emitter owner to send test heartbeats).
8. **Record the demo video under 3 minutes** and submit via DoraHacks before 2026-12-05 20:00 UTC.

### 8.3 What the agent will do immediately after approval

1. Scaffold the Foundry project and pin `reactive-lib-omni` v0.1.0.
2. Implement the three contracts and the unit tests in section 7.2.
3. Run `forge build`, `forge test`, and `forge fmt --check`.
4. Deploy to Base Sepolia + Lasna with the owner-approved keystore.
5. Verify the live loop and record exact tx hashes.
6. Build the frontend.
7. Run the security review and prepare the submission.

---

## 9. Implementation sequence and time plan

| Phase | Work | Target | Gate |
|---|---|---|---|
| Phase 1 | Contracts + tests + local compile | 2–3 hours | `forge build` and all unit tests pass |
| Phase 2 | Deploy + live loop (heartbeat, timeout pause, two-heartbeat resume) | 3–4 hours | Real tx hashes for all three transitions |
| Phase 3 | Frontend dashboard + wallet + reads + heartbeat button | 4–5 hours | Production build passes; live reads work |
| Phase 4 | Independent read-only security review + fixes + retest | 2–3 hours | No unresolved critical/high findings |
| Phase 5 | README, architecture, addresses, demo script, video, DoraHacks | 3–4 hours | Submission complete before deadline |

**Critical path:** Phase 1 → Phase 2. Do not polish the UI before the live loop works.

**Time-boxing rule:** If the live loop is not working by roughly 12 hours before the deadline, freeze features, document the exact blocker, and prioritize a truthful submission with the evidence that exists. Do not fabricate transactions or claim an unverified loop.

---

## 10. Verified vs unverified

### 10.1 Verified

- Current Omni API, library v0.1.0, and compile compatibility.
- Lasna chain ID, system contract, CRON emitter, and live `Cron10` events.
- `Cron10` is consumable by a live third-party Reactive contract.
- A live third-party Reactive transaction requested a Base Sepolia callback.
- The Base Sepolia callback proxy delivered the callback and injected the Reactive sender address.
- The callback proxy address/config and the official auth modifiers.
- Base Sepolia chain ID, sub-second blocks, and RPC CORS.
- Lasna block time, base fee, and observed CRON cost.
- Foundry/solc compile proof and local toolchain status.

### 10.2 Unverified / assumptions

- Our own heartbeat → `react()` path.
- Our own callback authentication and pause/resume delivery.
- Our own two-heartbeat recovery semantics against live events.
- The exact gas/cost of our final `react()` and destination functions.
- The owner’s funding and wallet availability.
- The frontend build on the chosen Node toolchain.
- The final contract source and constructor arguments (proposed, not approved).
- The third-party contracts’ source/security (observed behavior only; not our code).

---

## 11. Official sources

### Reactive Omni docs

- Getting started: https://dev.reactive.network/
- Reactive contracts: https://dev.reactive.network/reactive-contracts
- Callback contracts: https://dev.reactive.network/callback-contracts
- Origins & destinations: https://dev.reactive.network/origins-and-destinations
- Economy & system interactions: https://dev.reactive.network/economy
- Reactive mainnet / Lasna: https://dev.reactive.network/reactive-mainnet
- Debugging: https://dev.reactive.network/debugging

### Official source

- `reactive-lib-omni` v0.1.0: https://github.com/Reactive-Network/reactive-lib-omni/tree/v0.1.0
- `reactive-lib-omni` commit: https://github.com/Reactive-Network/reactive-lib-omni/commit/3ade0dcf1d27e67e5783ef807e73a1b9e0c0cce8
- `system-smart-contracts` commit: https://github.com/Reactive-Network/system-smart-contracts/commit/72710d2b5f4e15e445da782aaef9f8bae59f4af9
- Legacy demos repo (reference only; not for new Omni contracts): https://github.com/Reactive-Network/reactive-smart-contract-demos

### Buildathon

- Rules/tracks: https://blog.reactive.network/reactive-omni-buildathon-thirty-days-to-find-out-what-one-second-buys/
- Final checklist/judging: https://blog.reactive.network/reactive-omni-buildathon-last-push-before-the-finish-line/

### Explorers

- Lasna: https://lasna.reactscan.net/
- Base Sepolia: https://sepolia.basescan.org/

---

## Appendix A — Evidence ledger

### A.1 Lasna CRON10 event

- Block: `9941520` (`0x97b210`)
- Time: `2026-12-04T14:57:23Z`
- Tx: `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7`
- Emitter: `0x0000000000000000000000000000000000fffFfF`
- `Cron10` topic0: `0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687`
- Topics: `[topic0, 0x…0097b210]`
- Data: `0x`
- Explorer: https://lasna.reactscan.net/tx/0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7

### A.2 Third-party subscription

- Block: `9941438` (`0x97b1be`)
- Time: `2026-12-04T14:55:55Z`
- Tx: `0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07`
- Subscriber: `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09`
- Criteria: chain `5318007`, contract `0x…fffFfF`, topic0 `0x04463f7c…b687`, topics 1–3 `REACTIVE_IGNORE`
- Explorer: https://lasna.reactscan.net/tx/0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07

### A.3 Third-party Reactive transaction

- Block: `9941521` (`0x97b211`)
- Time: `2026-12-04T14:57:24Z`
- Tx: `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e`
- Sender: `0x038e06667e42782e571eab20432b9237f9bd6b82`
- Target: `0x8888888888888888888888888888888888888888`
- Status: `0x1`
- Gas used: `170,444`
- Effective gas price: `100 gwei`
- Input: `trigger(address,LogRecord)` with the exact `Cron10` log record:
  - `chainId = 5318007`
  - `contractAddress = 0x0000000000000000000000000000000000fffFfF`
  - `topic0 = 0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687`
  - `topic1 = 0x…0097b210` (block `9941520`)
  - `blockNumber = 9941520`
  - `opCode = 2`
  - `blockHash = 0xcce9515691d896a3ddbd0aee046d0df6fc77832903a895c82b74f4673a7950e0`
  - `txHash = 0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7`
  - `logIndex = 1`
- Explorer: https://lasna.reactscan.net/tx/0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e

### A.4 CallbackRequest to Base Sepolia

- Emitted in tx `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e`
- Event: `CallbackRequest`
- Chain ID: `84532` (`0x14a34`)
- Sender: `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09`
- Recipient: `0x89D6efdf77FD1fE99091B896721a905e5493C862`
- Version: `0`
- Gas limit: `400,000` (`0x61a80`)
- Payload selector: `0x1de30ac8`
- Payload first argument: `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09` (injected)
- Additional args: `0xe0889a717231f733358e2ef1df9baa99fc9680726189a0748bd575319a4ff28a`, `1`, `500000`

### A.5 Base Sepolia delivery

- Block: `67371885` (`0x404036d`)
- Time: `2026-12-04T14:57:25Z`
- Tx: `0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6`
- From: `0xF9F61C1D3325e2d4aBb55dd9e0Db84F7A0D914B0` (operator)
- To: `0x476F44b11F5C942c58f4c8E3d0300E5710743585` (proxy)
- Status: `0x1`
- Gas used: `111,203`
- Effective gas price: `6 gwei`
- Actual fee: `0.001297634346335 ETH`
- Proxy internal call: `0x476F…3585` → `0x89D6…C862`, success
- Explorer: https://sepolia.basescan.org/tx/0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6

### A.6 Observed CRON cost samples

| Blocks | Reserves before | Reserves after | Delta |
|---|---:|---:|---:|
| `9941540` → `9941550` | `1.5318629 lREACT` | `1.5189828 lREACT` | `0.0128801 lREACT` |
| `9941550` → `9941560` | `1.5189828 lREACT` | `1.5061027 lREACT` | `0.0128801 lREACT` |
| `9941520` → `9941521` (two-callback tx) | `1.5969049 lREACT` | `1.5747829 lREACT` | `0.0221220 lREACT` |

> Reserves were read from the Lasna system contract for the third-party Reactive contract `0x3ec7…7c09`. These are external observations, not NullSignal costs.

### A.7 Commands used for the compile proof

```bash
cd /tmp/opencode/ns-compile-proof
/home/jumcee/.foundry/bin/forge --version
/home/jumcee/.foundry/bin/forge build
```

Result: `forge 1.9.0`; `Compiler run successful!`; solc `0.8.38`; exit `0`.

### A.8 RPC / CORS checks

```bash
curl -s -D - -o /dev/null -X POST https://lasna-rpc.rnk.dev/ \
  -H 'Content-Type: application/json' \
  -H 'Origin: http://localhost:5173' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}'

curl -s -D - -o /dev/null -X POST https://sepolia.base.org \
  -H 'Content-Type: application/json' \
  -H 'Origin: http://localhost:5173' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}'
```

Both returned HTTP 200 and `access-control-allow-origin: http://localhost:5173`.

---

## Appendix B — Phase 0 stop point

Phase 0 ends here. No NullSignal contract has been deployed, no wallet has been used, and no testnet funds have been spent.

**Next action:** owner reviews this report, confirms the deployer/funding, and approves Phase 1. The agent then starts with the Foundry scaffold and the three contracts, and does not proceed to deployment until the local build and unit tests pass.
