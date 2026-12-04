# NullSignal — Owner Submission Checklist

## Before deployment
- [ ] Confirm the correct wallet account; never paste private key or seed phrase into chat.
- [ ] Ensure Base Sepolia is selected for origin/destination deployments.
- [ ] Ensure Lasna is selected for Reactive deployment.
- [ ] Obtain Base Sepolia ETH and Lasna lREACT.
- [ ] Check Reactive contract funding and destination callback contract funding.
- [ ] Review constructor args and deployment commands before signing.

## On-chain proof
- [ ] Verify HeartbeatEmitter address on Base Sepolia explorer.
- [ ] Verify ProtectedService address on Base Sepolia explorer.
- [ ] Verify NullSignalReactive address on Lasna explorer.
- [ ] Record heartbeat transaction hash.
- [ ] Record Reactive transaction hash caused by heartbeat.
- [ ] Record CRON-triggered Reactive transaction hash.
- [ ] Record destination pause callback transaction hash.
- [ ] Verify paused state and `protectedAction()` rejection.
- [ ] Send two fresh heartbeats.
- [ ] Record destination resume callback transaction hash.
- [ ] Verify unpaused state and `protectedAction()` success.

## Repository and demo
- [ ] GitHub repository is public and open-source.
- [ ] No `.env`, private keys, seed phrases, wallet files, or API keys are committed.
- [ ] README has architecture, setup, network details, deployment addresses, evidence, limitations, and test instructions.
- [ ] Demo script has exact steps and explorer links.
- [ ] Demo video is under 3 minutes.
- [ ] Clearly label HeartbeatEmitter as a simulated source.

## DoraHacks submission
- [ ] Registered and selected **Set It and Forget It**.
- [ ] Public repository URL included.
- [ ] Deployed addresses included.
- [ ] Full-loop transaction hashes included.
- [ ] Demo video link included.
- [ ] Submission saved and visible before **5 Dec 2026, 20:00 UTC (21:00 Nigeria time)**.
