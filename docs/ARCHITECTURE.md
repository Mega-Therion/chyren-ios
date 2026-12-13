# iOS architecture

## Runtime

- `ChyrenApp` owns one `ChyrenModel`, presents Meet Chyren onboarding/AI disclosure, and optionally locks on background using Face ID, Touch ID or device passcode.
- `AvatarView` is the full-screen portrait/video home. Menu, Chat Home, Memory/Ledger, Crew/Block, Portal, Settings/Privacy, Outbox, and typed fallback are secondary sheets.
- `AvatarVideoView` loops the canonical MP4 and switches to the canonical still portrait when Reduce Motion is enabled.
- `ChyrenModel` owns recording, turn cancellation, chat state, the typed-message outbox/drain, TTS queue, audio playback, and phoneme-clock synchronization.
- `GatewayClient` speaks only the existing mobile-gateway contract. It stores no provider keys.
- `SecureTokenStore` stores the paired-device token in Keychain.
- `ConversationStore` keeps device-local chat history in UserDefaults; `MemoryStore` keeps a separate opt-in ledger containing only explicitly saved notes/replies. The client never automatically copies conversation turns into saved memory.
- `OutboxStore` persists typed messages with their original gateway URL while the gateway is unreachable. A foreground-only 30-second reconnect monitor and app-activation check retry delivery; queued messages drain only when the paired gateway is reachable and the URL still matches. Changing gateways cannot silently redirect queued user text.
- The combined JSON export includes chat history, saved memory and pending outbox messages; the user can delete saved memory and chat history/outbox separately.
- `ChyrenCore` contains platform-independent speech chunking and phoneme timeline logic, covered by Swift Package tests.

## Verified gateway contract used

| Operation | Request | Response used |
|---|---|---|
| Health | `GET /health` | `ok` |
| Pair | `POST /pair/claim` with `code` | `deviceId`, `label`, `token` |
| Identity | `GET /me` with Bearer token | `deviceId`, `label` |
| Transcribe | `POST /speech/transcribe` with `audioBase64`, `mimeType` | `text` |
| Chat | `POST /api/chat` with `message`, `threadId`, `sources`, `style: voice` | `answer` or `response` |
| Speak | `POST /speech/speak` with `text` | `text`, `audioBase64`, `sampleRate`, `durationMs`, `spans` |

The app does not call an invented endpoint for remote deletion or reporting.

## Voice state machine

`Paused → Listening → Thinking → Speaking → Paused`

- Listening is entered only after microphone permission and a successful recorder start.
- A release or 90-second cap finalizes the M4A file.
- The gateway transcribes the recording; the transcript is appended to local history and sent to chat.
- The first short Kokoro chunk is synthesized and played immediately. Remaining chunks are synthesized while the current chunk plays.
- Each segment's returned phoneme spans are offset by the actual preceding `AVAudioPlayer.duration`. A 25 ms playback-clock poll selects the active half-open interval.
- Tap-to-interrupt cancels network/TTS work, stops audio, discards an unfinished recording, and returns to Paused/Offline.

## Build and verification

- `swift test` runs the platform-independent core tests on Linux or macOS.
- `xcodebuild -project Chyren.xcodeproj -scheme Chyren -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build` builds the iOS target on macOS.
- The build pre-step generates the 1024×1024 app icon from the canonical portrait before asset compilation; the CI workflow runs this pre-step automatically.
- GitHub Actions runs portable Swift tests, stages the Stitch source archive for review, and builds the iOS target on a macOS runner. The workflow runs on PRs targeting `main` and pushes to `main`, using the confirmed macOS 15 Xcode runner for the simulator build. A shared ref concurrency key cancels superseded runs.

## Explicit boundaries

- Voice is push-to-talk, not always-on or wake-word.
- The canonical MP4 is looped full-screen. The phoneme timeline is synchronized to returned speech spans; no per-phoneme face blendshape rig is present in the supplied assets.
- The gateway's viseme scheduler can use relative mouth weights when native phoneme durations are unavailable. The app displays the server-provided schedule and does not claim phoneme-ground-truth accuracy.
- Local memory deletion does not erase the remote gateway ledger.
