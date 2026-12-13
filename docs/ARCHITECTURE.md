# iOS architecture

## Runtime

- `ChyrenApp` owns one `ChyrenModel` and presents a first-run AI disclosure.
- `AvatarView` is the full-screen portrait/video home. Memory, Crew/Block, Portal, Settings/Privacy, and typed fallback are sheets.
- `AvatarVideoView` loops the canonical MP4 and switches to the canonical still portrait when Reduce Motion is enabled.
- `ChyrenModel` owns recording, turn cancellation, chat state, TTS queue, audio playback, and phoneme-clock synchronization.
- `GatewayClient` speaks only the existing mobile-gateway contract. It stores no provider keys.
- `SecureTokenStore` stores the paired-device token in Keychain.
- `ConversationStore` keeps device-local chat history in UserDefaults; `MemoryStore` keeps a separate opt-in ledger containing only explicitly saved notes/replies. The client never automatically copies conversation turns into saved memory.
- The combined JSON export includes both stores; the user can delete saved memory and chat history separately.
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
- GitHub Actions runs both test/build jobs for pull requests and pushes.

## Explicit boundaries

- Voice is push-to-talk, not always-on or wake-word.
- The canonical MP4 is looped full-screen. The phoneme timeline is synchronized to returned speech spans; no per-phoneme face blendshape rig is present in the supplied assets.
- The gateway's viseme scheduler can use relative mouth weights when native phoneme durations are unavailable. The app displays the server-provided schedule and does not claim phoneme-ground-truth accuracy.
- Local memory deletion does not erase the remote gateway ledger.
