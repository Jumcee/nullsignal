# NullSignal — Deployments

**Last updated:** 2026-12-05 (Phase 1 complete)
**Status:** **No NullSignal contract has been deployed.** Phase 1 was local implementation
and testing only. All deployment fields remain pending.

> This file records only independently verified addresses and transactions. Do not add
> guessed addresses or tx hashes. Do not add private keys, seed phrases, `.env` values, or
> API secrets.

---

## 1. NullSignal deployments

| Contract | Chain | Address | Deployment tx | Constructor args | Verified | Funded |
|---|---|---|---|---|---|---|
| `HeartbeatEmitter` | Base Sepolia (84532) | — | — | none | — | — |
| `NullSignalReactive` | Lasna (5318007) | — | — | `(heartbeatEmitter, heartbeatTimeout)` | — | — |
| `ProtectedService` | Base Sepolia (84532) | — | — | `(0x476F44b11F5C942c58f4c8E3d0300E5710743585, nullSignalReactive)` | — | — |

**Status:** Not deployed. Phase 1 local tests pass; Phase 2 requires explicit owner
approval and funding.

**Confirmation:** No wallet was connected, no private key was used, no transaction was
signed or broadcast, and no testnet funds were spent during Phase 1.

---

## 2. Official infrastructure (verified external, not NullSignal deployments)

| Contract | Chain | Address | Notes |
|---|---|---|---|
| Reactive system contract | Lasna (5318007) | `0x8888888888888888888888888888888888888888` | Code present; `SYSTEM` in `AbstractReactive` |
| Legacy CRON emitter | Lasna (5318007) | `0x0000000000000000000000000000000000fffFfF` | `LegacySystemContract`; Sourcify exact match; solc 0.8.30 |
| Base Sepolia callback proxy | Base Sepolia (84532) | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` | ERC1967 proxy; implementation `0x49E4AC6954E39c006B0a31955A26a9655c7CE059` |
| Base Sepolia faucet (for lREACT) | Base Sepolia (84532) | `0x2afaFD298b23b62760711756088F75B7409f5967` | `request(address)`; 1 ETH → 100 lREACT; max 5 ETH/tx |

### Live proxy configuration (read 2026-12-04)

| Parameter | Value |
|---|---:|
| `_gasPriceCoeffPer1000` | `1100` |
| `_extraGas` | `80000` |
| `_maxChargeGas` | `50000` |

### Live system configuration (read 2026-12-04)

| Parameter | Value |
|---|---:|
| `_gasPriceCoeffPer1000` | `1000` |
| `_extraGas` | `100000` |
| `_maxChargeGas` | `50000` |

> These values can change. Re-query before deployment and funding.

---

## 3. External evidence used in Phase 0 (not NullSignal)

These are third-party contracts/transactions observed read-only to prove the mechanism.
They are **not** part of NullSignal and must not be presented as NullSignal deployments.

| Item | Chain | Address / tx |
|---|---|---|
| Third-party Reactive contract | Lasna | `0x3ec7cdcbae8ea67e0224543ced65bdfcfcfb7c09` |
| Third-party subscription tx | Lasna | `0xf16201c8ababeb135a338cc2924a831014d565cad341dcdf5b988115fc8cea07` |
| `Cron10` event tx | Lasna | `0x02ff23b24f5afc26072b78d28d9f9b47a8aab6d32bbbe05728239119f9bd3ca7` |
| Third-party Reactive tx | Lasna | `0xf1c5a56e31afdedc1b1b37272a9144e25bdbd9466c516c8695d6495e5cf4fe8e` |
| Third-party destination | Base Sepolia | `0x89D6efdf77FD1fE99091B896721a905e5493C862` |
| Base Sepolia delivery tx | Base Sepolia | `0x161ae81874a816906d7b14672fd77a74fff0c1ab532d4fa96f24ff91af2a34b6` |

---

## 4. Deployment readiness (Phase 2)

### Constructor arguments to review

1. **`HeartbeatEmitter()`** on Base Sepolia — no arguments. The deployer becomes the
   immutable owner.
2. **`NullSignalReactive(address heartbeatEmitter_, uint256 heartbeatTimeout_)`** on Lasna
   — the deployed emitter address and the chosen timeout (bounds `10` seconds to `30 days`).
3. **`ProtectedService(IPayable callbackProxy_, address callbackSender_)`** on Base Sepolia
   — the verified proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585` and the deployed
   Reactive address.

### Deployment order

1. Deploy `HeartbeatEmitter` on Base Sepolia.
2. Deploy `NullSignalReactive` on Lasna with the emitter address + timeout.
3. Deploy `ProtectedService` on Base Sepolia with the proxy + reactive address.
4. Call `setCallbackRecipient` on the reactive (this starts the liveness clock).
5. Fund the reactive via `SYSTEM.depositTo(address)`.
6. Fund the destination via the proxy's `depositTo(address)`.
7. Verify source on Sourcify/Basescan.
8. Record addresses/txs here.

### Pre-deployment checklist

- [ ] Owner confirms deployer address.
- [ ] Owner funds Base Sepolia ETH (0.25–0.5 ETH recommended).
- [ ] Owner obtains Lasna lREACT (20–50 lREACT recommended).
- [ ] Final source review and constructor args approved.
- [ ] Re-query system/proxy config.
- [ ] Confirm `.env`/keystore is gitignored; no secrets in repo.
- [ ] Explicit Phase 2 approval recorded.

### Post-deployment verification

- [ ] `HeartbeatEmitter.nonce()` readable.
- [ ] `NullSignalReactive.heartbeatEmitter()` matches emitter.
- [ ] `NullSignalReactive.callbackRecipient()` matches destination.
- [ ] `ProtectedService._CALLBACK_SENDER()` matches reactive.
- [ ] `ProtectedService._SERVICE_PROVIDER()` matches proxy.
- [ ] Reactive reserves > 0; debt = 0.
- [ ] Destination reserves > 0; debt = 0.
- [ ] Heartbeat → heartbeat-caused Reactive tx observed and recorded.
- [ ] Timeout → CRON-caused Reactive tx observed and recorded.
- [ ] Pause callback tx observed and recorded.
- [ ] Two heartbeats → recovery Reactive tx observed and recorded.
- [ ] Resume callback tx observed and recorded.
- [ ] `protectedAction()` behavior verified.

---

## 5. Funding log

| Date | Chain | Target | Amount | Tx | Notes |
|---|---|---|---:|---|---|
| — | Base Sepolia | — | — | — | Not funded yet |
| — | Lasna | — | — | — | Not funded yet |

> Do not record private keys or seed phrases. Only public addresses and tx hashes.

---

## 6. Explorer links

- Lasna: https://lasna.reactscan.net/
- Base Sepolia: https://sepolia.basescan.org/
- Reactive system contract: https://lasna.reactscan.net/address/0x8888888888888888888888888888888888888888
- CRON emitter: https://lasna.reactscan.net/address/0x0000000000000000000000000000000000fffFfF
- Base Sepolia proxy: https://sepolia.basescan.org/address/0x476F44b11F5C942c58f4c8E3d0300E5710743585
