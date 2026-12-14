# Round 5 — App Store, privacy and memory readiness

Last engineering review: 2026-12-13. This is an implementation/readiness record, not an App Store approval or legal opinion.

Status vocabulary:
- VERIFIED-IN-CODE: present in the current iOS source.
- OWNER-INPUT: requires confirmation or a decision from the publisher, privacy owner, gateway operator, or export-compliance reviewer.
- BLOCKED: a required service capability or release control is absent; do not describe this build as submission-ready.

## Release decision

BLOCKED — not ready for commercial App Store submission.

The client now has device-protected local data, immediate memory purge on opt-out, local report drafts, local conversation mute, AI disclosure, and a complete local-data deletion action. These are client-side improvements only. The paired gateway has no verified content filter, report delivery, service-level block, remote ledger deletion, or device-token revocation endpoint.

Apple's current App Review Guidelines 1.2 include AI content creation apps and require filtering objectionable material, reporting with timely responses, blocking abusive users, and public contact information. Guideline 4.7 separately applies filtering, reporting and blocking requirements to chatbot software. Local-only report/mute controls are not substitutes for these service capabilities.

Official sources:
- App Review Guidelines 1.2: https://developer.apple.com/app-store/review/guidelines/#user-generated-content
- App Review Guidelines 4.7: https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators
- App Privacy Details: https://developer.apple.com/app-store/app-privacy-details/
- Age-rating values and definitions: https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions
- Age-rating questionnaire update: https://developer.apple.com/news/?id=ks775ehf
- Privacy manifests: https://developer.apple.com/documentation/bundleresources/privacy-manifest-files

## Memory, retention and deletion

| Item | Current implementation | Status |
|---|---|---|
| Consent | Memory defaults off. It is not silently enabled. | VERIFIED-IN-CODE |
| Save policy | Only explicit note creation or explicit save-reply action writes memory. | VERIFIED-IN-CODE |
| Opt-out | Turning memory off immediately deletes all saved entries. Re-enabling requires a new explicit Toggle action. | VERIFIED-IN-CODE |
| Individual entries | View, edit, delete one entry, and delete all entries are available. | VERIFIED-IN-CODE |
| Retention | No automatic expiry. Entries remain until user deletes them, turns memory off, or clears local app data. Disclosed in UI. | VERIFIED-IN-CODE |
| Local stores | Memory, transcript history, active conversation id, gateway URL, outbox and report drafts use app-private files with iOS NSFileProtectionComplete. Legacy UserDefaults data migrates one-way and is removed after successful migration. | VERIFIED-IN-CODE |
| Paired token | Keychain generic-password item uses kSecAttrAccessibleWhenUnlockedThisDeviceOnly. | VERIFIED-IN-CODE |
| App-managed encryption | Not added. Uses iOS Data Protection for files and Keychain for secrets instead of introducing an app-managed cipher/key lifecycle. | VERIFIED-IN-CODE / OWNER-INPUT |
| Temporary audio | Protected M4A recording, deleted after transcription attempt, on interrupt, and by clear-local-data. | VERIFIED-IN-CODE |
| Temporary MP4 | Protected Wav2Lip video, deleted after playback, interrupt, media error, and clear-local-data. | VERIFIED-IN-CODE |
| Exports | User-initiated JSON/text share-sheet exports, written with complete file protection. May include chats, memory, outbox, report drafts and local block ids. Clear-local-data deletes export files. | VERIFIED-IN-CODE |
| URL/cache | Ephemeral URLSession with cache disabled; clear-local-data also clears URLCache.shared. | VERIFIED-IN-CODE |
| Local clear-all | Clears chat, memory, outbox, safety drafts, local blocks, cached responses, app-owned temporary audio/video/export files, saved gateway URL and paired-device token. It does not claim remote ledger deletion or server token revocation. | VERIFIED-IN-CODE |
| Remote retention | Gateway logs, server conversation ledger, backups, model providers, speech providers and retention periods are not known to this client. | OWNER-INPUT |
| Remote deletion/revocation | No verified gateway API for remote ledger deletion or paired token revocation. | BLOCKED |

### Why Data Protection rather than app-managed encryption?

App-owned files use NSFileProtectionComplete and the containing directory receives the complete protection class. The paired bearer token uses Keychain with device-only, when-unlocked accessibility. The local protected directory and every file are excluded from device backup. This uses iOS device-bound encryption and operating-system key lifecycle rather than storing an app-managed encryption key beside encrypted files or implementing custom cryptography. It is a stronger baseline than plaintext UserDefaults JSON, but it does not protect data while the device is unlocked and the app is authorized, nor does it delete gateway copies. Physical-device validation of AVAudioRecorder and AVPlayer file protection remains outstanding.

## App Store privacy nutrition label — working draft

Apple defines collection as transmission off-device in a way that allows the developer or third-party partner to access data longer than needed to service the request in real time. App Store Connect answers must include gateway and processor behavior; client source alone cannot prove it.

| Data type | Current code path | Collection / linkage / tracking draft | Purpose / status |
|---|---|---|---|
| Audio Data | Push-to-talk M4A sent to paired gateway speech/transcription endpoint. Temporary file deleted locally after attempt. | Sent off-device. Treat as collected if gateway or processors retain/access beyond real-time processing. Linked to paired-device request. No tracking code. | App functionality. Client flow VERIFIED-IN-CODE; gateway retention, Whisper provider, region, logs and deletion OWNER-INPUT. |
| Other User Content | Typed message or transcript sent to gateway chat endpoint; gateway maintains a separate conversation ledger. Local chat history is stored in protected files. | Outbox and transcript stay local until user sends/retries. Once sent, gateway has the message. Linked to paired-device request; no tracking code. | App functionality. Client flow VERIFIED-IN-CODE; remote processors, retention, backups and deletion OWNER-INPUT. |
| Device ID / paired-device identifier | Pairing supplies a device token; token is sent as Bearer auth and stored in Keychain. | Linked to paired device; no advertising/tracking use in code. | Authentication/app functionality. Implementation VERIFIED-IN-CODE; exact App Store category (Device ID vs User ID) and gateway retention OWNER-INPUT. |
| Saved local memory | User-selected notes stored only in protected local files; client does not send them to gateway automatically. | Not collected by client network path. | On-device functionality. VERIFIED-IN-CODE. User may choose to export/share. |
| Local report drafts / conversation blocks | Protected local safety store; not transmitted by current client. | Not collected by current client. | Local safety/privacy control. VERIFIED-IN-CODE; remote report endpoint BLOCKED. |
| Diagnostics | Voice timing logs include turn number, stage and elapsed ms only; no transcript, audio, prompt, gateway URL, token or payload. No analytics/crash SDK found in app target/package. | No telemetry intentionally sent by client. Gateway may log IP, time, status and server diagnostics. | Local diagnostics. Client VERIFIED-IN-CODE; gateway logs OWNER-INPUT. |
| Tracking / advertising | No ad SDK, analytics SDK, IDFA access or cross-app tracking purpose found. Manifest says tracking false. | No tracking declared. | None. VERIFIED-IN-CODE; any future gateway/portal SDKs OWNER-INPUT. |
| External portal | User opens existing portal by external HTTPS link. | Portal website has its own session/analytics practices. | Navigation. Portal operator privacy practices OWNER-INPUT. |

Provisional manifest mapping: AudioData, OtherUserContent and DeviceID, marked linked and not used for tracking, purpose AppFunctionality. UserDefaults required-reason declaration CA92.1 remains for app-only preferences (first-run disclosure, biometric-lock and memory-consent flags). The gateway operator must confirm actual collection/retention before final App Store Connect answers. The manifest and label must describe actual behavior, not just client intent.

## Privacy, transport and logs

- VERIFIED-IN-CODE: gateway URL moved from UserDefaults to protected files; paired token remains in device-only Keychain; no private IP, Tailscale or developer endpoint default is shipped.
- VERIFIED-IN-CODE: HTTPS-only validation. The localhost HTTP exception and NSAllowsLocalNetworking ATS override were removed.
- VERIFIED-IN-CODE: URLSession uses ephemeral configuration, with cache, cookies and credential storage disabled.
- VERIFIED-IN-CODE: microphone purpose string describes press-and-hold recording and transmission to the paired HTTPS gateway. Face ID purpose string describes optional app lock. There is no NSSpeechRecognitionUsageDescription because the app does not use Apple's Speech framework; transcription is performed by the paired gateway.
- VERIFIED-IN-CODE: app-switcher/background overlay covers transcript content while inactive; message and report text use privacySensitive.
- VERIFIED-IN-CODE: voice timing log contains no transcript/audio/prompt/endpoint/token/request body.
- OWNER-INPUT: gateway TLS termination, access logs, upstream processors, region, backups, retention and incident-response practice need operational review.
- OWNER-INPUT: final privacy policy must be a public stable policy written/approved by publisher and match real processors, retention, deletion and rights. The app deliberately shows an unconfigured owner input rather than treating this engineering note as legal policy.
- OWNER-INPUT: public monitored support contact (email or public contact page) must be supplied and included in app and App Store Connect.

## AI safety, reporting and blocking

### Current client controls

- First-run onboarding and typed-chat UI disclose AI-generated responses, likely inaccuracies, and that voice/chat goes to the paired gateway.
- Client recognizes gateway safety.disposition and withholds any explicit disposition other than allowed.
- Assistant-response context menu lets user create a local report draft, select category and enter optional detail.
- Conversation-level block prevents subsequent typed and voice turns from that conversation on this iPhone. User can unblock.
- Report drafts and local blocks use protected local storage, can be exported, and can be deleted.
- UI clearly says local report drafts have not been sent/acknowledged and local blocks do not block remote users or change gateway behavior.

These are client controls only. Current gateway does not return verified moderation metadata, stable server message id, or remote author/user id; it has no verified report endpoint, service-level block endpoint, moderation policy/version, durable report receipt or review workflow. No service-side report, remote block or content filter is claimed.

### Exact gateway work required

1. **Filter before release.** Gateway must apply a documented policy to user prompts and generated responses before returning/persisting deliverable content. It must return inline metadata:
   safety: { disposition: "allowed" | "blocked" | "review", reason, policyVersion }.
   The client withholds explicit non-allowed states. Missing metadata is not evidence that filtering occurred. Gateway owner supplies test corpus, false-positive/false-negative handling, escalation and policy-version process.
2. **Stable server ids.** Chat response must include canonical threadId, assistant messageId, and relevant source/actor id. Current local UUID is not a server message reference.
3. **Report endpoint.** Authenticated idempotent POST /v1/safety/reports. Proposed body:
   - clientReportId: stable client UUID/idempotency key
   - conversationId: gateway thread id
   - messageId: server-generated message id
   - sourceId: gateway actor/model source id
   - category, details, appVersion, clientCreatedAt
   Return only after durable acceptance, e.g. HTTP 201 with reportId, status "received", receivedAt and case reference. Client then marks that local draft delivered. On failure retain local draft and display "not submitted". Never fabricate a receipt. Operator defines response SLA and escalation owner.
4. **Service block.** Authenticated POST /v1/safety/blocks with targetUserId (or documented source id), conversationId, optional sourceMessageId, reason and scope. Return durable blockId and server state. Current app has no human-to-human account or author id; gateway owner must define target semantics. Local conversation mute is not equivalent.
5. **Remote deletion/revocation.** Provide authenticated idempotent device/account deletion that revokes token and removes or queues deletion of server ledger and processor copies. Proposed DELETE /v1/devices/{deviceId}/data returning durable deletion request id/status plus DELETE /v1/devices/{deviceId} to revoke the token. Define backups, retention exceptions and completion receipt. Current app deletes only the local token and local ledger.
6. **Operator commitments.** Supply moderation staffing/response SLA, privacy contact, processor list, regions, server/backup retention, deletion schedule and incident response owner.

Guideline gate: local report and mute do not satisfy service-side filtering, report handling/timely response or blocking requirements for chatbot/AI content apps. Do not submit until service-side controls are implemented and reviewed against App Review Guidelines 1.2 and 4.7.

## Account and deletion path

- VERIFIED-IN-CODE: no Chyren end-user account creation, email/password login, social login or user profile exists in the iOS client. Users pair the app with a gateway using a one-time device pairing code. PairGrant supplies a device identifier/token; token is in Keychain.
- VERIFIED-IN-CODE: Forget this device deletes local Keychain token and outbox and explains server revocation/remote deletion are not done.
- VERIFIED-IN-CODE: Delete all local data clears local stores, caches and owned temporary files.
- BLOCKED: gateway must add remote device-token revocation and server-ledger deletion if server retains device-associated conversations. If the business adds user accounts later, implement in-app account deletion and server deletion before claiming compliance.
- OWNER-INPUT: gateway owner confirms actual device identity lifecycle, remote ledger retention, token revocation and account model.

## Age-rating questionnaire — draft only

Apple's current age-rating questionnaire includes in-app controls and capabilities; developers must consider AI/chatbot output frequency when answering content descriptors. November 2026 questionnaire changes added Shared Location and Dating and Relationships descriptors. App Store Connect calculates the rating from submitted answers; this repo does not assign a final rating.

| Topic | Draft based on current code | Status |
|---|---|---|
| Messaging and chat | Yes — typed and voice chat with an AI assistant. | VERIFIED-IN-CODE |
| AI-generated content | Yes — open-ended model output via paired gateway. | VERIFIED-IN-CODE |
| Public social feed / user-to-user networking | No user discovery, public feed, likes, comments or user-to-user posting in iOS app. Review external portal separately. | VERIFIED-IN-CODE / OWNER-INPUT |
| Shared Location | No location permission or location sharing in client. | VERIFIED-IN-CODE |
| Dating and Relationships | No dating/matching feature in client. | VERIFIED-IN-CODE |
| Advertising / in-app purchases | No ads, purchase or subscription UI in this iOS client. Gateway/provider may have costs outside app. | VERIFIED-IN-CODE / OWNER-INPUT for portal |
| Parental controls / age assurance | None. Memory opt-in and local block are not parental controls or age verification. | VERIFIED-IN-CODE |
| User-generated content / moderation | AI-generated content and user prompts; service-side content filter, report handling and service block absent. | BLOCKED |
| Profanity, sexual content, violence, horror, substances, medical/wellness | Open-ended model can vary. No service moderation or frequency evidence. Do not answer "none" or guess frequencies. | BLOCKED / OWNER-INPUT |
| Final age rating / regional answers | Publisher must answer in App Store Connect using deployed moderation policy and actual content-frequency evidence. | OWNER-INPUT |

Do not declare the app suitable for children or select a low age rating without a dedicated product/legal review and working content controls. Apple assigns the rating from the questionnaire and regional requirements.

## App Review notes — draft

Chyren is a voice-first and typed AI assistant client for a user-paired HTTPS gateway. It does not create a separate Chyren end-user account. Review requires a review-only gateway URL and a one-time pairing code supplied securely in App Store Connect Review Notes. No production review gateway or reviewer pairing credentials have been supplied.

On first launch the app displays an AI disclosure. Microphone access is requested only after press-and-hold. Typed chat is available as an alternative. Local memory is off by default; disabling it deletes saved memory entries. Current reports and blocks are local-only; they are not submitted or represented as service-side moderation. Gateway moderation/report/block controls are absent, so this build is not ready for review submission.

There are no user accounts or in-app purchases in this client. Gateway retention and deletion are controlled by its operator. Do not enter personal or sensitive information into the demo environment.

OWNER INPUT before use: public HTTPS review gateway, isolated demo dataset, short-lived pairing code, reset procedure, gateway escalation contact and written review steps. Never put production credentials in the repository.

## Export compliance — draft

- VERIFIED-IN-CODE: app implements no custom cipher or app-managed key lifecycle. HTTPS uses URLSession/TLS; local files use iOS Data Protection; paired token uses Keychain.
- OWNER-INPUT: Info.plist currently sets ITSAppUsesNonExemptEncryption=false. Publisher/export reviewer must validate against all shipped components, frameworks, SDKs and storefronts and complete App Store Connect export-compliance questions. Do not treat this plist value alone as an export determination.

## Screenshots and metadata checklist

| Item | Work | Status |
|---|---|---|
| Icon / bundle id | Icon generated by CI; bundle id com.megatherion.chyren. | VERIFIED-IN-CODE; OWNER-INPUT rights approval |
| iPhone screenshots | Capture actual app at current App Store Connect required sizes; show avatar, typed chat, memory controls, AI disclosure; no fabricated backend receipts. | OWNER-INPUT |
| Name / subtitle / description / keywords | Draft copy in docs/APP_STORE.md; publisher approval required. | OWNER-INPUT |
| Primary/secondary category | Utilities is a candidate, not final. | OWNER-INPUT |
| Age rating | Complete questionnaire using deployed content moderation and actual frequency evidence. | BLOCKED / OWNER-INPUT |
| Privacy policy URL | Public stable policy in app and App Store Connect. App currently shows unconfigured owner state. | OWNER-INPUT |
| Support URL/contact | Public monitored contact supplied by publisher. App currently shows unconfigured owner state. | OWNER-INPUT |
| Privacy Nutrition Label | Confirm data categories, linkage, tracking, purpose, gateway retention and third-party processors. | OWNER-INPUT |
| Review access | Provide demo HTTPS gateway and one-time pairing code securely in Review Notes. | OWNER-INPUT |
| Moderation / reports / blocks | Service filter, durable report delivery + timely response, service-level block and policy. | BLOCKED |
| Remote deletion / revocation | Gateway token revocation and server-ledger deletion/retention process. | BLOCKED |
| Export compliance | Legal/publisher confirmation of encryption declaration. | OWNER-INPUT |
| Signing / archive / device QA | Apple Team, signing certificate, provisioning, archive, physical-device, Bluetooth and permission-denial validation. | OWNER-INPUT |
| Accessibility/localization | Verify VoiceOver, Dynamic Type, captions, permission denial, localization and screenshot fit. | OWNER-INPUT |

## Owner decisions required

1. Public privacy-policy URL, legal owner and approval date.
2. Public monitored support email/contact page and response workflow.
3. Gateway operator, production HTTPS URL, demo environment and pairing-code lifecycle.
4. Speech/chat model processors, regions, logs, backups, access and retention.
5. Moderation/report owner, policy, response SLA, block semantics and server deletion/revocation.
6. App Store Connect account holder to finalize privacy labels, age questionnaire, content rights, territories, export compliance, category, screenshots and metadata.
7. Approval of physical-device QA, Apple Team/signing configuration and release candidate.

No submission, TestFlight upload, paid activation or purchase was performed or authorized.
