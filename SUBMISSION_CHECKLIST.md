# NullSignal — Submission Checklist

**Status:** local implementation, local tests, and static dashboard complete. Nothing has been
deployed, broadcast, signed, or funded. Deployment evidence stays unchecked until real
transactions exist.

## Technical gates

- [x] Callback ordering uses a monotonic `uint64` sequence on every pause/resume request.
- [x] Reserved first callback argument remains `address(0)`; sequence is encoded after it.
- [x] `ProtectedService.pause/resume(address,uint64)` keep both proxy and injected-sender checks.
- [x] `ProtectedService` rejects `sequence <= lastCallbackSequence` and updates only after checks.
- [x] Owner-only `reassertState()` reuses the internal callback path and does not change `stale`.
- [x] Old pause after a newer resume is rejected by the destination sequence check.
- [x] Mock model separates bridge sender injection from proxy forwarding.
- [x] Full local loop (`NullSignalLoop.t.sol`) reaches `ProtectedService` with the injected sender.
- [x] Callback-method failure does not count as a successful destination transition.
- [x] Reverted callback request leaves no partial Reactive state or sequence.
- [x] Overflow test uses a value above `type(uint64).max` that would not truncate to zero.
- [x] Invalid heartbeat logs are tested after warping time and do not move `lastHeartbeatAt`.
- [x] Two distinct recovery heartbeats are required before resume.
- [x] Dashboard shows liveness, intended action, observed destination state, and divergence.
- [x] Dashboard labels the heartbeat emitter as an MVP simulated source.
- [x] Dashboard preview mode is clearly labelled as simulated, not chain data.
- [x] Owner reassert is enabled only for the readable contract owner.

## Local verification (2026-12-05)

- [x] `cd contracts && forge build` — exit `0`.
- [x] `cd contracts && forge test -vvv` — exit `0`, **91 passed / 0 failed / 0 skipped**.
- [x] `cd contracts && forge fmt --check` — exit `0`.
- [x] `frontend/app.js` syntax check with Node — exit `0`.
- [x] Frontend DOM/RPC smoke harness (temporary, not committed) rendered live and preview states.
- [ ] Manual browser QA on a clean machine with a real injected wallet.
- [ ] `git diff --check` clean after the final diff review.

## Before deployment

- [ ] Confirm the correct owner/deployer account; never paste a private key or seed phrase.
- [ ] Confirm Base Sepolia (`84532`) for the emitter and destination deployments.
- [ ] Confirm Lasna (`5318007`) for the Reactive deployment.
- [ ] Obtain Base Sepolia ETH for deployment, destination funding, and callback fees.
- [ ] Obtain Lasna lREACT for Reactive funding.
- [ ] Re-query the live system/proxy gas and debt configuration.
- [ ] Re-verify the Base Sepolia callback proxy address in `DEPLOYMENTS.md`.
- [ ] Review all constructor arguments before signing.
- [ ] Confirm `.env`, keystores, seed phrases, and wallet files are gitignored.

## Deployment evidence (pending until real transactions exist)

- [ ] `HeartbeatEmitter` deployed on Base Sepolia; address and deployment tx recorded.
- [ ] `NullSignalReactive` deployed on Lasna; address and deployment tx recorded.
- [ ] `ProtectedService` deployed on Base Sepolia; address and deployment tx recorded.
- [ ] `setCallbackRecipient(destination)` transaction recorded.
- [ ] Reactive funding transaction recorded; reserve > 0 and debt = 0.
- [ ] Destination/proxy funding transaction recorded; reserve > 0 and debt = 0.
- [ ] Source verification completed.
- [ ] Heartbeat transaction hash recorded.
- [ ] Reactive transaction caused by the heartbeat recorded.
- [ ] CRON-triggered stale-detection transaction recorded.
- [ ] Pause request and destination pause callback transactions recorded.
- [ ] `isPaused() = true` and `protectedAction()` revert verified.
- [ ] Two fresh heartbeat transactions recorded.
- [ ] Resume request and destination resume callback transactions recorded.
- [ ] `isPaused() = false` and `protectedAction()` success verified.
- [ ] Old-pause-after-newer-resume rejection observed on the live path.
- [ ] `reassertState()` recovery observed after a missed/failed callback.
- [ ] Dashboard populated with the real addresses, chain reads, and transaction links.

## Repository and demo

- [ ] GitHub repository is public and open-source.
- [ ] No `.env`, private keys, seed phrases, wallet files, or API keys are committed.
- [ ] README covers problem, architecture, state machine, demo source, request-vs-observed
      distinction, tests, frontend, deployment, and operational notes.
- [ ] README deployment section links to real evidence only after it exists.
- [ ] Demo script has exact steps and explorer links.
- [ ] Demo video is under 3 minutes.
- [ ] HeartbeatEmitter is clearly labelled as a simulated source in the README and demo.
- [ ] Dashboard shows divergence honestly and never marks a request as a confirmed callback.

## DoraHacks submission

- [ ] Registered and selected **Set It and Forget It**.
- [ ] Public repository URL included.
- [ ] Deployed addresses included (only after deployment).
- [ ] Full-loop transaction hashes included (only after the loop runs).
- [ ] Demo video link included.
- [ ] Submission saved and visible before **5 Dec 2026, 20:00 UTC (21:00 Nigeria time)**.
