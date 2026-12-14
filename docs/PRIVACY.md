# Chyren iOS — privacy and data handling record

Last source audit: 2026-12-13. This engineering record describes the current client and known gateway boundaries. It is not a substitute for the publisher's final public legal privacy policy.

## Data flow

1. **Microphone:** Chyren requests microphone permission only when the user presses and holds the speak control. Recording is foreground-only, visibly indicated, and limited to 90 seconds. The temporary M4A file is created with iOS complete file protection.
2. **Speech transcription:** The M4A recording is sent over HTTPS to the user-paired gateway's /speech/transcribe endpoint, which uses the gateway's configured speech-to-text processor. The local M4A file is deleted after the transcription attempt, including on error/cancellation paths.
3. **Chat:** The transcript or typed message is sent over HTTPS to the paired gateway's /api/chat endpoint. The gateway maintains a separate server-side conversation ledger. The client keeps a distinct protected local chat history.
4. **Speech output:** Assistant text is sent to /speech/speak or /speech/speak_video. Returned audio/video is played locally. Wav2Lip MP4 files are created with iOS complete file protection and deleted when played, interrupted, failed, or when local data is cleared.
5. **Local memory:** Memory defaults off. The user can explicitly save a note or assistant reply. Disabling memory immediately deletes all saved entries. Saved memory is not automatically sent to the gateway. There is no automatic expiry; entries remain until the user deletes them, disables memory, or clears local data.
6. **Offline outbox:** If the gateway is unreachable, typed messages are queued in protected local storage with the original gateway URL and conversation id. They are sent only to that same gateway after reconnection. They are never silently redirected to a newly configured host. Users can inspect or delete queue entries.
7. **Safety reports / local blocks:** The client can save a report draft in protected local storage and locally mute a conversation. These actions are device-local only. There is no verified remote reporting or service-level block API, and the app explicitly tells the user that no report was submitted or acknowledged.
8. **Export:** User-initiated JSON and text exports can include local chat history, saved memory, queued messages, local report drafts and local block ids. Export files are created with complete file protection in the temporary directory and shared only when the user chooses a destination in the iOS share sheet.
9. **Deletion:** The local clear-all action stops active capture/playback, deletes local conversations, memory, outbox, reports, local blocks, app-owned temporary M4A/MP4/export files, cached responses, saved gateway URL and paired-device Keychain token. It does not delete the gateway's separate server ledger, revoke the server-side device token, delete backups or remove processor copies.

## Storage and security

- **Paired-device token:** iOS Keychain generic-password item with kSecAttrAccessibleWhenUnlockedThisDeviceOnly.
- **Local data files:** app-private Application Support files with NSFileProtectionComplete. iOS Data Protection provides file encryption and device-bound key management. This is used instead of app-managed encryption/key wrapping.
- **Temporary media and exports:** NSFileProtectionComplete on app-owned temporary recording, Wav2Lip video and export files.
- **Migration:** old local JSON from UserDefaults migrates to protected files on first access. The old UserDefaults value is removed only after a successful protected-file write.
- **Gateway URL:** protected local file, not UserDefaults. The client ships no private gateway default.
- **Transport:** GatewayClient accepts HTTPS only. No localhost HTTP exception or ATS local networking exception is enabled. URLSession uses ephemeral configuration with URL cache, cookie storage and URL credential storage disabled.
- **Logging:** voice latency logs contain a per-turn number, stage id and elapsed/target milliseconds only. No transcript, prompt, audio, report details, gateway URL, bearer token or response payload is included.
- **Screenshots/app switcher:** transcript bubbles use privacySensitive and an opaque cover is shown while the app is inactive/backgrounded. The app cannot prevent a user from taking a screenshot while actively using the app.
- **Biometrics:** optional device-owner authentication is mediated by LocalAuthentication. Chyren does not access biometric templates.

## Data retention

| Data | Local retention | Remote retention |
|---|---|---|
| M4A microphone recording | Temporary; deleted after transcription attempt or interrupt | Gateway/STT processor retention is controlled by the gateway operator and processor; not verified by this client |
| Chat transcript and assistant replies | Protected local history until user deletes it or clears all local data | Gateway maintains a separate server conversation ledger; retention duration unknown to client |
| Saved memory | Until individually deleted, memory is disabled (which purges all entries), or clear-all; no automatic expiry | Not sent by current client unless user manually exports/shares |
| Offline typed outbox | Until sent or user deletes it/clears local data | Once sent, becomes part of gateway chat request/ledger |
| Wav2Lip MP4 / audio buffers | Temporary protected video files deleted after playback/interrupt/error; audio data otherwise held in memory | Gateway render service may continue a render after client cancellation; no remote render cancellation endpoint verified |
| Export | Protected temporary file until app clear-all or OS cleanup | Any destination chosen by the user in the iOS share sheet controls its subsequent handling |
| Local report draft | Until user deletes draft or clear-all | Not transmitted; no server report receipt exists |
| Local conversation block | Until unblocked or clear-all | No server-side user block exists |

## Permissions and tracking

- Microphone is used for explicit push-to-talk only; no background listening or wake word.
- No Apple Speech framework is used. Speech recognition is performed by the user-paired gateway, so the app does not request NSSpeechRecognitionUsageDescription.
- No notifications are requested or used by this build.
- No ad SDK, analytics SDK, IDFA access, public social feed or user-to-user chat was found in the iOS target/package.
- Privacy manifest currently declares AudioData, OtherUserContent and DeviceID, linked to the paired device, AppFunctionality purpose, not tracking; UserDefaults required-reason API CA92.1 remains for app-only preferences.
- App Store Connect nutrition labels must be reconciled against the actual production gateway/portal and all third-party processors. The gateway owner must supply logging, retention, data processor and region details.

## AI and safety

- First-run onboarding and the typed chat disclose that responses are AI-generated, can be inaccurate, and that voice/chat are sent to the gateway.
- If the gateway supplies a safety disposition, the client withholds explicit dispositions other than allowed.
- Current gateway code/deployment has not been verified to apply a server-side moderation filter or to return that disposition.
- The client report queue and conversation mute are local-only. The gateway has no verified report endpoint, durable report receipt, timely-response workflow, or service-level user block endpoint.
- Do not tell users a report has been sent or a user has been blocked at service level.
- No Chyren end-user account exists in the current iOS client. The pairing token identifies a paired device; the service-side device/token lifecycle is controlled by the gateway operator.

## Owner and gateway blockers

The publisher must supply an approved public privacy policy URL and public monitored support contact. The gateway operator must confirm model/speech processors, regions, retention, logs, backups, remote deletion, token revocation, moderation/filter policy, report response SLA and block semantics. These are not knowable from the iOS client code alone.

See docs/APP_STORE_READINESS.md for the nutrition-label working draft, age-rating questionnaire draft, review-note draft, export-compliance owner inputs, and exact server API proposals.
