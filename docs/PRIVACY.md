# Chyren iOS privacy notes

Last reviewed: 2026-12-13.

## Data flow

1. The microphone is requested only after the user presses and holds the speak control. The Listening state and microphone indicator are visible during capture. Recording is foreground-only and capped at 90 seconds.
2. The app records a temporary M4A file and sends it to the paired gateway's `POST /speech/transcribe` endpoint for its configured Whisper service. The temporary file is deleted after the transcription attempt.
3. The resulting transcript is sent to the paired gateway's `POST /api/chat` endpoint. The gateway maintains its own conversation ledger.
4. The assistant response is sent to `POST /speech/speak` for the gateway's configured Kokoro `af_heart` voice. Returned audio is played locally; timing spans drive the on-screen phoneme timeline.
5. A separate device-local chat history is stored in UserDefaults.
6. A distinct local memory ledger is disabled by default; only notes the user explicitly adds or assistant replies the user explicitly saves enter it. Saved memory is not sent to the gateway by this client.
7. If the gateway is unreachable, typed messages are stored in a device-local outbox with the original gateway URL and sent after a later successful connection to that same gateway. They are never silently redirected to a newly configured gateway. Users can inspect, retry, or delete queued messages. Clearing chat history or forgetting the paired device also clears unsent outbox messages.
8. A JSON export includes local chat history, saved memory entries, and pending outbox messages. The user can delete saved memory and chat history/outbox separately. Neither local deletion action deletes the gateway's separate server-side ledger.

## Credentials and transport

- The paired-device token is stored in iOS Keychain with device-only accessibility.
- Provider credentials are not embedded in the app.
- HTTPS is required for non-local gateways. HTTP is permitted only for localhost development.
- The user chooses and pairs the gateway. Do not pair with a gateway you do not trust.

## Retention and deletion

Deleting saved memory removes only the explicit local ledger entries on this device. Clearing chat history removes only the separate local transcript cache. Neither action deletes the gateway's separate server-side conversation ledger. The gateway operator's retention and access policies apply to transcripts and chat requests. The iOS app does not currently expose a verified server-ledger deletion endpoint, so it does not claim remote deletion.

Audio is not stored as a local conversation attachment; the temporary recording file is deleted after the transcription attempt. This client does not independently verify the gateway's upstream logging or retention configuration.

## Permissions and tracking

- Microphone access is used for explicit push-to-talk only.
- No background listening or wake-word service is implemented.
- No advertising or analytics SDK is included.
- Notifications are not requested because this build does not implement a notification feature.
- Optional app locking uses the device's Face ID, Touch ID, or passcode policy through LocalAuthentication. The app does not access or store biometric templates.
- The app includes a first-run AI disclosure and a privacy link.

The privacy manifest declares voice/audio data, conversation content, and the paired-device identifier as linked to the paired device, used for app functionality, and not used for tracking. This matches the current client flow: the bearer device token identifies the paired gateway device and the gateway keeps a separate conversation ledger. Confirm the production gateway's actual logging and retention before submission. The App Store Connect privacy labels must match that deployed behavior; this document is not a substitute for that review.
