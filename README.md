<!-- implementation-plate: BLK-4312 -->
> **Implementation Plate — Chyren Native iOS Client (`Mega-Therion/chyren-ios`)**
> - **Implements:** Native SwiftUI avatar-first iOS client (`App/`, `Features/`, `Sources/`, `Tests/`) and static privacy/support pages (`site/`).
> - **Belongs to:** Chyren sovereign runtime ecosystem (mobile client implementation consuming the Chyren mobile gateway).
> - **Wiring Seam:** Connects to a reachable Chyren mobile gateway via pairing code (`CHYREN_GATEWAY_URL`, see `.env.example`); portable Swift core tested via `swift test`, iOS build via `xcodebuild`, static support pages validated by `.github/workflows/pages.yml`.
> - **Status:** Active (`site/` static pages validated; iOS simulator & UI tests run on `[self-hosted, macOS]` runner).
> - **Hero:** Intentionally omitted — native iOS app & static legal/support pages (per BLK-4312).
# Chyren for iOS

A native SwiftUI, avatar-first client for the existing Chyren gateway. The app uses the locked canonical portrait/video assets, a full-screen portrait experience, push-to-talk voice input, local Whisper transcription through the gateway, Chyren chat, and Kokoro `af_heart` speech output with a synchronized, duration-proportional phoneme timeline.

## Requirements

- macOS with Xcode 16 or later for the iOS app.
- iOS 17 or later.
- Swift 5.9 or later for the portable core package.
- A reachable Chyren mobile gateway and a one-time pairing code.

## Build

```bash
swift test
swift scripts/generate_app_icon.swift "$PWD"
xcodebuild -project Chyren.xcodeproj -scheme Chyren \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

Run the canonical portrait app-icon generator before opening/building the Xcode target (the CI workflow does this automatically). The icon is derived from `assets/canonical/Portrait_subject_looking_at_camera_33a59cd1_2K.jpg`; no substitute portrait is used.

## Pair the app

1. On the Chyren gateway, run the existing pairing-code command: `npm run pair`.
2. Open Chyren iOS → Settings → enter the gateway URL and one-time code → Pair with Chyren.
3. The device token is stored in the iOS Keychain. Provider credentials remain on the gateway.

No gateway address is preconfigured. Enter the HTTPS URL of a gateway you control in Settings before pairing. The app intentionally does not ship with the developer's private Tailscale hostname. HTTP is accepted only for localhost development.

## Voice flow

- Press and hold to record; the microphone indicator appears only while the visible state is **Listening**.
- Release to send. A recording is capped at 90 seconds and uploaded as M4A to `POST /speech/transcribe`.
- The transcript is sent to `POST /api/chat` with the existing voice style and thread ID.
- Kokoro speech is requested from `POST /speech/speak`. Short-first chunks let playback begin while later chunks are synthesized.
- Server-supplied word/phoneme spans are aligned to the actual `AVAudioPlayer` playback clock, including accumulated audio-chunk offsets. The graph preserves actual cue durations and silence gaps. The bundled video is a looped canonical portrait, not a per-phoneme face rig.

See [Architecture](docs/ARCHITECTURE.md), [Voice timing](docs/VOICE_TIMING.md), [Privacy](docs/PRIVACY.md), and [App Store readiness](docs/APP_STORE.md).

## Privacy boundaries

Voice capture is user-initiated and foreground-only. The app keeps separate device-local chat history, an opt-in memory ledger, and a typed-message outbox for temporary gateway outages. The memory ledger is off by default and stores only notes you explicitly add or replies you explicitly save. Export includes chat history, saved memory and pending messages; clearing chat history also clears unsent messages. Local deletion never erases the gateway's separate server-side ledger. Optional app locking uses device authentication. Pair only with a gateway you trust.

## Release status

The current PR head has passed a macOS 15 / Xcode 16.4 GitHub Actions iOS Simulator build, portable Swift core tests, canonical portrait app-icon generation, and the 22-screen Stitch source-archive check. Those checks do not replace physical-iPhone QA, visual screenshot parity, gateway privacy/reporting readiness, or a target-device voice timing benchmark. The PR remains draft/open/unmerged; no TestFlight upload or App Store submission has occurred. See the remaining release gates in [APP_STORE.md](docs/APP_STORE.md).

## Design, timing and release evidence

- [22-screen Stitch mapping](docs/DESIGN.md)
- [Voice timing receipts and mobile cue limitations](docs/VOICE_TIMING.md)
- [Privacy boundaries](docs/PRIVACY.md)
- [App Store release gates](docs/APP_STORE.md)
