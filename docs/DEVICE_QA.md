# Chyren iOS — device QA plan

BLK-3153.7. Covers microphone capture, barge-in/interruption, and thermal behavior.
Every step lists its lane: **SIM** (runs in simulator or CI today), **DEVICE**
(needs a physical iPhone — exact steps for RY or the beta tester), or
**GATEWAY** (needs the production gateway reachable).

Nothing here claims a pass that has not been observed. Record results in the
"Results" table at the bottom with date, device, iOS version, and outcome.

## 1. Microphone

| # | Step | Lane | Expected |
|---|------|------|----------|
| 1.1 | Fresh install → first launch → grant microphone only after pressing and holding the speak control | SIM + DEVICE | System prompt appears on hold, not on launch; denial path shows typed chat still works |
| 1.2 | Hold speak, speak a sentence, release | SIM + DEVICE | Recording stops at release; transcript returns; assistant reply plays |
| 1.3 | Hold speak for >90 s | DEVICE | Recording auto-stops at the 90 s cap; partial audio is still transcribed or cleanly discarded — no hang |
| 1.4 | Deny microphone permission, then try voice | SIM + DEVICE | Graceful error, no crash, typed path unaffected; re-enable via Settings works |
| 1.5 | Bluetooth headset: pair AirPods, hold speak, speak | DEVICE | Audio routes to headset mic; no route-flip crash on connect/disconnect mid-recording |
| 1.6 | Record in a noisy room (~70 dB) | DEVICE | STT still returns usable transcript or an honest failure — no silent empty turn |
| 1.7 | Enable VoiceOver, hold speak, navigate by touch | DEVICE | Recording control is reachable and labeled; state changes are announced |

## 2. Barge-in / interruption

| # | Step | Lane | Expected |
|---|------|------|----------|
| 2.1 | Assistant speaking → tap speak control mid-reply | SIM + DEVICE | Playback stops, new turn starts; no overlapping audio |
| 2.2 | Assistant speaking → phone call arrives | DEVICE | `AVAudioSession` interruption notification fires; `interrupt()` runs; call audio wins; after call, app does not auto-resume into a dead session |
| 2.3 | Assistant speaking → Siri invoked | DEVICE | Same interruption path as 2.2 |
| 2.4 | Assistant speaking → background the app, return | SIM + DEVICE | Playback halts in background; returning shows consistent state, no zombie audio |
| 2.5 | Rapid tap speak/stop 10× | DEVICE | No leaked `AVAudioEngine`/player instances; memory stable (watch Xcode gauge) |
| 2.6 | Network drop mid-reply (airplane mode toggle) | DEVICE | Turn fails honestly; no partial MP4 left playing; outbox behavior per spec for typed messages |

## 3. Thermal / sustained use

| # | Step | Lane | Expected |
|---|------|------|----------|
| 3.1 | 15-minute continuous voice conversation loop | DEVICE | No thermal throttle kill, no memory growth trend in Xcode gauge; frame rate of avatar/captions stays usable |
| 3.2 | Long Wav2Lip render wait (16–111 s class) while chatting | DEVICE + GATEWAY | UI stays responsive; stage timeouts fire per `VoiceStageDeadline`; no watchdog kill |
| 3.3 | Device hot (after gaming) → cold launch → voice turn | DEVICE | First turn may be slower; must complete or fail cleanly, never wedge |
| 3.4 | Low Power Mode on → voice turn | DEVICE | Turn completes; if the OS throttles, failure is clean and typed path unaffected |
| 3.5 | 20 rapid typed messages | SIM | Outbox/queue does not grow unbounded; UI remains responsive |

## 4. Simulator-runnable now

- `xcodebuild test -scheme Chyren -destination 'platform=iOS Simulator,name=iPhone 16'`
  — covers UI tests including memory toggle and privacy report/block flows.
- Mock-gateway UI suite already runs in CI (`ios.yml`).
- Audio-session interruption paths (2.2/2.3) cannot be simulated faithfully —
  DEVICE only.

## Results

| Date | Device / iOS | Tester | Items run | Outcome | Notes |
|------|--------------|--------|-----------|---------|-------|
|      |              |        |           |         |       |
