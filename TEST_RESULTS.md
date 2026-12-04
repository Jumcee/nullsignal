# NullSignal — Test Results

**Last updated:** 2026-12-04 (Phase 0)
**Status:** Phase 0 evidence only. No NullSignal unit tests or deployments yet.

> Never claim a test passed unless the exact command was run and the result is recorded here. Include the command, exit code, and a short result summary.

---

## 1. Phase 0 commands and results

### 1.1 Repository inspection

```bash
cd /mnt/d/Jumcee/Hackathons/nullsignal
git status --short --branch
git log --oneline -3
ls -la
```

**Result (Phase 0 start):**

- Branch: `main...origin/main`
- Latest commit: `10c057f chore: add NullSignal buildathon instructions`
- Files: `CODEX_RESUME_PROMPT.md`, `NULLSIGNAL_MASTER_BUILD_PROMPT.md`, `SUBMISSION_CHECKLIST.md`
- No `.gitignore`, no app code, no existing tracking files.

**Exit code:** `0`

---

### 1.2 Toolchain versions

```bash
/home/jumcee/.foundry/bin/forge --version
```

**Result:**

```text
forge Version: 1.9.0
Commit SHA: 6056c5845d34205a83cf7108042adb137325c9df
Build Timestamp: 2026-11-02T20:28:32.434285913Z (1793651312)
Build Profile: dist
```

**Exit code:** `0`

```bash
/mnt/c/Program\ Files/nodejs/node.exe --version
cmd.exe /c npm --version
```

**Result:**

- Node: `v20.17.0`
- npm: `10.8.3`
- Linux `node`: not on `PATH`

---

### 1.3 Local compile proof

```bash
cd /tmp/opencode/ns-compile-proof
/home/jumcee/.foundry/bin/forge build
```

**Result:**

- Compiler: solc `0.8.38+commit.1835d247`
- “Compiler run successful!”
- Warnings: `missing-zero-check` on `setCallbackRecipient`; `block-timestamp` comparison in the timeout check.
- Exit code: `0`

**What this proves:** the current Omni interfaces (`AbstractReactive`, `ISystemContract`, `AbstractCallback`, `IPayable`) and the CRON + callback pattern compile together with Solidity 0.8.38.

**What this does not prove:** runtime behavior, deployment, or live callback delivery for NullSignal.

**Note:** the proof contract is at `/tmp/opencode/ns-compile-proof/src/NullSignalProof.sol` and is **not** part of the NullSignal repository. It is a compile-only artifact.

---

### 1.4 Lasna RPC checks

```bash
cast chain-id --rpc-url https://lasna-rpc.rnk.dev/
cast code 0x8888888888888888888888888888888888888888 --rpc-url https://lasna-rpc.rnk.dev/
cast code 0x0000000000000000000000000000000000fffFfF --rpc-url https://lasna-rpc.rnk.dev/
```

**Result:**

- Chain ID: `5318007`
- System contract code: present (non-empty)
- CRON emitter code: present (non-empty)
- Latest block observed during Phase 0: ~`9,944,208` (increasing)
- Block time: ~1 second

**Exit code:** `0`

---

### 1.5 Base Sepolia RPC checks

```bash
cast chain-id --rpc-url https://sepolia.base.org
cast code 0x476F44b11F5C942c58f4c8E3d0300E5710743585 --rpc-url https://sepolia.base.org
```

**Result:**

- Chain ID: `84532`
- Callback proxy code: present (non-empty)
- Block time: sub-second (observed consecutive timestamps 0–1 s apart)
- Gas price: `6 gwei` observed

**Exit code:** `0`

---

### 1.6 Live `Cron10` event verification

```bash
# Read-only RPC query
eth_getLogs({
  fromBlock: "0x97b210",
  toBlock: "0x97b210",
  address: "0x0000000000000000000000000000000000fffFfF"
})
```

**Result:**

- Block `9941520` (`0x97b210`)
- Tx `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7`
- `Cron1` topic0 `0xf02d6ea5…b514`
- `Cron10` topic0 `0x04463f7c…b687`
- `Cron10` topics `[topic0, 0x…0097b210]`
- `Cron10` data `0x`
- `Cron10` `opCode` `2`

**Conclusion:** `Cron10` is live, and its block number is **indexed** in `topic1`; `data` is empty. This contradicts the docs prose but matches the deployed source.

---

### 1.7 Live third-party subscription and Reactive tx

```bash
# Read-only RPC queries
eth_getLogs({ fromBlock: "0x97b1be", toBlock: "0x97b1be", address: "0x8888…8888" })
eth_getTransactionReceipt("0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e")
```

**Result:**

- Subscription tx `0xf16201c8…8cea07`, block `9941438`.
- Subscriber `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09`.
- Criteria: chain `5318007`, contract `0x…fffFfF`, topic0 `0x04463f7c…b687`, topics 1–3 `REACTIVE_IGNORE`.
- Reactive tx `0xf1c5a56e…4fe8e`, block `9941521`.
- Status `0x1`; gas used `170,444`; effective gas price `100 gwei`.
- `CallbackRequest` to chain `84532`, sender `0x3ec7…`, recipient `0x89D6…`, gas limit `400,000`.
- Payload first arg `0x3ec7…` (injected).
- Decoded tx input (`trigger(address,LogRecord)`): chain `5318007`, contract `0x…fffFfF`, topic0 `0x04463f7c…b687`, topic1/blockNumber `9941520`, `opCode = 2`, txHash `0x02ff…3ca7`, `logIndex = 1`.

**Conclusion:** the Reactive tx was triggered by the exact `Cron10` log at block `9941520`, and the third-party contract requested a Base Sepolia callback. Causation is proven by the decoded `LogRecord`, not inferred from timing.

---

### 1.8 Live Base Sepolia delivery

```bash
eth_getTransactionReceipt("0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6")
```

**Result:**

- Block `67371885`
- Status `0x1`
- From `0xF9F61C1D3325e2d4aBb55dd9e0Db84F7A0D914B0`
- To `0x476F44b11F5C942c58f4c8E3d0300E5710743585`
- Gas used `111,203`
- Effective gas price `6 gwei`
- Actual fee `0.001297634346335 ETH`
- Proxy internal call to `0x89D6…C862`: success
- Destination callback event emitted

**Conclusion:** the callback proxy delivered a real callback to a Base Sepolia destination and injected the requesting Reactive address.

---

### 1.9 CORS checks

```bash
curl -s -D - -o /dev/null -X POST https://lasna-rpc.rnk.dev/ \
  -H 'Content-Type: application/json' \
  -H 'Origin: http://localhost:5173' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}'
```

**Result:** HTTP 200; `access-control-allow-origin: http://localhost:5173`.

```bash
curl -s -D - -o /dev/null -X POST https://sepolia.base.org \
  -H 'Content-Type: application/json' \
  -H 'Origin: http://localhost:5173' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}'
```

**Result:** HTTP 200; `access-control-allow-origin: http://localhost:5173`.

**Conclusion:** a static Vite app can read both chains from the browser during local development.

---

### 1.10 CRON cost observation

```bash
cast call 0x8888…8888 "reserves(address)(uint256)" 0x3ec7…7c09 --rpc-url https://lasna-rpc.rnk.dev/ --block <block>
```

**Result:**

| Blocks | Reserves before | Reserves after | Delta |
|---|---:|---:|---:|
| `9941540` → `9941550` | `1.5318629 lREACT` | `1.5189828 lREACT` | `0.0128801 lREACT` |
| `9941550` → `9941560` | `1.5189828 lREACT` | `1.5061027 lREACT` | `0.0128801 lREACT` |
| `9941520` → `9941521` (two callbacks) | `1.5969049 lREACT` | `1.5747829 lREACT` | `0.0221220 lREACT` |

**Conclusion:** `Cron10` is billed per tick; a minimal tick costs about `0.0129 lREACT` at the observed base fee. Plan funding accordingly.

---

## 2. NullSignal unit tests

**Status:** Not written yet. Phase 1.

Planned command:

```bash
cd contracts
export PATH=/home/jumcee/.foundry/bin:$PATH
forge test -vvv
```

**Result:** Not run. Do not record a pass until it is actually run.

---

## 3. NullSignal deployment tests

**Status:** Not deployed yet. Phase 2.

Planned checks:

- [ ] Emitter `pulse()` emits `Heartbeat`.
- [ ] Reactive contract receives heartbeat and updates `lastNonce` / `lastHeartbeatAt`.
- [ ] Timeout causes pause callback.
- [ ] `protectedAction()` reverts while paused.
- [ ] Two heartbeats cause resume callback.
- [ ] `protectedAction()` succeeds after resume.
- [ ] Duplicate/replayed nonce ignored.
- [ ] Forged callers rejected.
- [ ] Debt/reserves checked.

---

## 4. Frontend build tests

**Status:** Not started. Phase 3.

Planned command:

```bash
cd frontend
npm run build
```

**Result:** Not run. Linux Node is missing; resolve toolchain first.

---

## 5. Evidence summary

| Evidence | Status |
|---|---|
| `forge build` compile proof | PASS (exit 0) |
| Lasna `Cron10` live event | PASS (verified) |
| Third-party `Cron10` → Reactive tx | PASS (verified) |
| Third-party `CallbackRequest` to Base Sepolia | PASS (verified) |
| Base Sepolia callback delivery | PASS (verified) |
| Callback sender injection | PASS (verified) |
| Base Sepolia proxy auth/config | PASS (verified) |
| RPC CORS | PASS (verified) |
| NullSignal unit tests | NOT RUN |
| NullSignal deployment | NOT DONE |
| NullSignal live loop | NOT DONE |
| Frontend build | NOT RUN |
