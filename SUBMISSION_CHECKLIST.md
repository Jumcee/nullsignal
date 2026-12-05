# NullSignal — Submission Checklist

**Status:** contracts deployed and live-verified on Base Sepolia + Lasna; local tests and static
dashboard complete. A controlled timeout → pause → recovery → resume → `protectedAction()` cycle
passed. Submission packaging (README, video, DoraHacks) is still in progress.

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
- [x] `cd contracts && forge test` — exit `0`, **91 passed / 0 failed / 0 skipped**.
- [x] `cd contracts && forge fmt --check` — exit `0`.
- [x] `frontend/app.js` syntax check with Node — exit `0`.
- [x] Frontend DOM/RPC smoke harness (temporary, not committed) rendered live and preview states.
- [ ] Manual browser QA on a clean machine with a real injected wallet.
- [ ] `git diff --check` clean after the final diff review.

## Deployment preconditions (completed)

- [x] Confirm the correct owner/deployer account; never paste a private key or seed phrase.
- [x] Confirm Base Sepolia (`84532`) for the emitter and destination deployments.
- [x] Confirm Lasna (`5318007`) for the Reactive deployment.
- [x] Obtain Base Sepolia ETH for deployment, destination funding, and callback fees.
- [x] Obtain Lasna lREACT for Reactive funding.
- [x] Re-query the live system/proxy gas and debt configuration.
- [x] Re-verify the Base Sepolia callback proxy address in `DEPLOYMENTS.md`.
- [x] Review all constructor arguments before signing.
- [x] Confirm `.env`, keystores, seed phrases, and wallet files are gitignored.

## Deployment evidence (verified)

- [x] `HeartbeatEmitter` deployed on Base Sepolia; address and deployment tx recorded.
- [x] `NullSignalReactive` deployed on Lasna; address and deployment tx recorded.
- [x] `ProtectedService` deployed on Base Sepolia; address and deployment tx recorded.
- [x] `setCallbackRecipient(destination)` transaction recorded.
- [x] Reactive funding transactions recorded. **Final reserve is `0` with `0.0045509 lREACT`
      debt**; another cycle needs funding.
- [x] Destination/proxy funding transaction recorded. Destination holds `0.0049954395848 ETH`;
      proxy reserve is `0`, proxy debt is `0`.
- [ ] Source verification completed. Addresses and bytecode were read; explorer source
      verification was not separately recorded.
- [x] Heartbeat transaction hash recorded.
- [x] Reactive transaction caused by the heartbeat recorded.
- [x] CRON-triggered stale-detection transaction recorded.
- [x] Pause request and destination pause callback transactions recorded.
- [x] `paused = true` and `protectedAction()` revert verified (`ServicePaused`, `0xd225998a`).
- [x] Two fresh heartbeat transactions recorded.
- [x] Resume request and destination resume callback transactions recorded.
- [x] `paused = false` and `protectedAction()` success verified (`actionCount = 1`).
- [x] Old-pause-after-newer-resume rejection verified in local tests.
- [x] `reassertState()` recovery verified in local tests.
- [ ] `reassertState()` observed on the live path (not exercised live; local tests only).
- [ ] Dashboard populated with the real addresses, chain reads, and transaction links in a
      browser session (static dashboard is present; browser QA pending).

## Repository and demo

- [ ] GitHub repository is public and open-source.
- [ ] No `.env`, private keys, seed phrases, wallet files, or API keys are committed.
- [ ] README covers problem, architecture, state machine, demo source, request-vs-observed
      distinction, tests, frontend, deployment, and operational notes.
- [x] README deployment section links to real evidence.
- [x] Demo script has exact steps and explorer links.
- [ ] Demo video is under 3 minutes.
- [x] HeartbeatEmitter is clearly labelled as a simulated source in the README and demo.
- [x] Dashboard shows divergence honestly and never marks a request as a confirmed callback.

## DoraHacks submission

- [ ] Registered and selected **Set It and Forget It**.
- [ ] Public repository URL included.
- [ ] Deployed addresses included.
- [ ] Full-loop transaction hashes included.
- [ ] Demo video link included.
- [ ] Submission saved and visible before **5 Dec 2026, 20:00 UTC (21:00 Nigeria time)**.
