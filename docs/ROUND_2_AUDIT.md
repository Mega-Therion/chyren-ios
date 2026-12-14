# BLK-3131 — Round 2 implementation and evidence audit

**Audit boundary:** Mega-Therion/chyren-ios, PR branch safa/blk3131-avatar-first-ios. The initial screen/asset inventory was inspected at commit da2da721c88268ac0e21348a018053c303a5b3c9; Round 2 code changes extend that snapshot. Final CI evidence must be checked against the resulting PR head, not inferred from the baseline run.

## Executive verdict

- The app is a native SwiftUI client with client-side voice capture, gateway-backed transcription/chat/speech, local conversation/memory/outbox stores, Keychain pairing, and an avatar-first home view.
- The 22 Stitch exports are not 22 separate native SwiftUI screens. They map to 17 SwiftUI View types across six view source files. Several exports are state variants of AvatarView or the same chat sheet.
- No fabricated backend records or mock responses were found in the reviewed app path. Three exports are missing as native views, one Crew surface is intentionally a placeholder, and the Portal is a link-only native shell.
- The iOS source does not independently prove the deployed gateway is configured for Kokoro af_heart: the client posts text to /speech/speak and relies on the gateway's configured/default voice. Returned spans are consumed; they are not proof of phoneme ground truth or facial animation.
- The bundle identifier exists, but this repository does not contain a distribution signing identity, provisioning profile, Apple team setting, or entitlements file. CI builds with signing disabled.
- Chat history, saved memory, and the offline outbox are persisted as JSON data in UserDefaults; application-managed encryption at rest is not implemented. Treat the storage-security review as a release gate.
- Reporting/blocking and remote server-ledger deletion are missing. Physical-device QA, translation resources, screenshot parity, and App Store Connect setup are also outstanding.

## All 22 Stitch screens

| Stitch export | SwiftUI implementation | Status | Data source: real/mock | Loading, error, empty handling or justified exception |
|---|---|---|---|---|
| meet_chyren | MeetChyrenView — App/ChyrenApp.swift | Real | Static first-run disclosure and privacy copy; no mock account data | Static onboarding; no asynchronous data load. Privacy sheet is available before continuing. |
| avatar_home_listening | AvatarView + AvatarVideoView — Features/Avatar/AvatarView.swift, Features/Avatar/AvatarVideoView.swift | Real | Real ChyrenModel recording state and iOS microphone permission | Visible Listening state and mic indicator; permission failure is routed to error/recovery UI. |
| avatar_thinking | AvatarView — Features/Avatar/AvatarView.swift; state in App/ChyrenModel.swift | Real | Real gateway /api/chat request state | Main caption rail says Thinking/processing; error falls back to offline/error state. No separate full-screen loader by design. |
| avatar_speaking | AvatarView + PhonemeTimelineView — Features/Avatar/AvatarView.swift, Features/Voice/PhonemeTimelineView.swift | Real | Real /speech/speak response audio and returned spans, played through AVAudioPlayer | Speaking status/captions; timing graph appears only during speech. Empty spans mean no timing segments to display. |
| avatar_paused_muted | AvatarView + AvatarVideoView | Real | Local paused state and iOS Reduce Motion setting | Paused status/caption. Video is muted; Reduce Motion uses the canonical still portrait. |
| avatar_offline_error | AvatarView — Features/Avatar/AvatarView.swift; refreshConnection() — App/ChyrenModel.swift | Real | Real gateway health/identity failure plus persisted local outbox | Offline label, retry/pair/type actions, visible error and outbox count. |
| voice | Push-to-talk control in AvatarView; AV capture and flow in App/ChyrenModel.swift | Real | Real iOS microphone/AVAudioRecorder, then gateway /speech/transcribe | Permission prompt/recovery and recording state; 90-second capture cap. |
| void_state | OutboxSheet — Features/Sheets/SecondarySheets.swift; App/OutboxStore.swift | Real | Real device-local queued messages (UserDefaults JSON), not sample records | Explicit “Outbox empty” state; retry spinner and per-message deletion when populated. |
| menu_sheet | MenuSheet — Features/Sheets/SecondarySheets.swift | Real | Static local navigation actions | Synchronous navigation only; no load/error/empty state required. |
| chat_home_sheet | ChatHomeSheet — Features/Chat/TypedChatSheet.swift | Real | Static prompt suggestions plus real local conversation history (ConversationStore) | “No chat history yet” empty state; prompt list is intentionally static UX content, not mock backend data. |
| chat_sheet | TypedChatSheet + ChatMessageBubble — Features/Chat/TypedChatSheet.swift | Real | Local conversation store plus real /api/chat network response | Empty introduction, visible busy/progress state, Stop action, gateway error text, and offline-queued notice. |
| typed_fallback_sheet | TypedChatSheet — Features/Chat/TypedChatSheet.swift | Real | Same local conversation and real gateway path as chat_sheet | Same empty, loading, error, and offline states; this is a presentation entry point, not another independent screen implementation. |
| memory_sheet | MemorySheet — Features/Sheets/SecondarySheets.swift | Real | Real opt-in local MemoryStore JSON in UserDefaults | “No saved memories yet” empty state; export/share and delete actions. No network loading. |
| ledger_entry | LedgerEntrySheet — Features/Sheets/SecondarySheets.swift | Real | User-created local note or selected MemoryStore entry | Save is disabled when memory is off or content is blank; deletion is confirmed. |
| crew_sheet | CrewSheet — Features/Sheets/SecondarySheets.swift | Stub | No crew-member data; static disclosure and external Notion/GitHub links | Explicit no-members state explains that the mobile gateway lacks a verified member/invite API. |
| crew_member_detail | No SwiftUI view or route in the app target | Missing | No verified member-detail API/data source | Not implemented; must not be represented as working. |
| portal_chyrho_sheet | PortalSheet — Features/Sheets/SecondarySheets.swift | Stub (link shell) | Static Portal URL plus live local gateway connection label | Static links; no embedded Portal data fetch or native Portal administration. |
| settings_sheet | SettingsSheet — Features/Sheets/SecondarySheets.swift | Real | UserDefaults gateway URL/preferences, Keychain pairing, and real gateway health/pair calls | Pairing ProgressView, connection status, and statusSection error text. No fake credentials. |
| privacy_and_permissions | PrivacyPermissionsSheet — Features/Sheets/SecondarySheets.swift | Real | Real iOS microphone permission and local memory preference; explanatory copy is static | Permission status and request/settings recovery; memory toggle. Remote deletion is not offered. |
| error_permission_state | Offline/error branch in AvatarView + PrivacyPermissionsSheet | Real | Real OS microphone permission, gateway errors, and local connection state | Error message with Pair/Retry/Privacy/Type recovery paths. |
| app_store_readiness | No SwiftUI view; checklist is docs/APP_STORE.md | Missing (docs only) | Static repository checklist, not app runtime data | Documentation-only disposition; no native screen or App Store Connect state. |
| commercial_release_repo | No SwiftUI view; build/release docs in README.md, docs/ARCHITECTURE.md, docs/APP_STORE.md | Missing (docs only) | Static repository metadata/instructions | Documentation-only disposition; no native commercial-release screen or signed release artifact. |

### Screen-count correction

The Stitch archive is a 22-export design source. It is not evidence of 22 independent native screens. At the initial audit boundary the app target had six SwiftUI view source files and 17 View types; state variants such as listening/thinking/speaking/paused/offline reuse the avatar home view, and the two chat exports reuse the typed-chat sheet.

## Canonical asset inventory

All listed files are present under assets/canonical/ and are included by the Xcode project as the canonical folder resource. Direct runtime use is deliberately limited to the locked video and fallback still portrait.

| Exact filename | Use in code |
|---|---|
| f4cc7ee72d6556fb962579dca49325e349c0e17241f50a139ba96ffb720dbaf2.mp4 | Loaded by Features/Avatar/AvatarVideoView.swift through Bundle.main.url(forResource:withExtension:subdirectory:); looped through AVQueuePlayer / AVPlayerLooper. |
| Portrait_subject_looking_at_camera_33a59cd1_2K.jpg | Loaded by Features/Avatar/AvatarVideoView.swift as the Reduce Motion / video-failure still fallback; also the source file in scripts/generate_app_icon.swift for the 1024×1024 app icon. |
| Fashion_portrait_of_serious_subject_f6a5d894_2K.jpg | Bundled canonical reference asset; no direct runtime Bundle lookup or image display reference found in the reviewed Swift sources. |
| Portrait_subject_looking_at_camera_7b989f57.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_3d1093ab-506751ca.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_62be2056.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_8b40cbc6-19b03458.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_94c2d481.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_99ea6ed-a09fb33a.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_9d4a2a78-06c79c08.jpg | Bundled canonical reference asset; no direct runtime lookup found. |
| image_9ebd4de6.jpg | Bundled canonical reference asset; no direct runtime lookup found. |

assets/canonical/CANONICAL.md defines the locked identity rule. ChyrenMark.svg under Assets.xcassets/ChyrenMark.imageset/ is a separate brand mark, not one of the canonical avatar images; Image("ChyrenMark") is used by AppLockView and MeetChyrenView in App/ChyrenApp.swift.

## Runtime capability audit

| Capability | Verdict | File evidence and precise boundary |
|---|---|---|
| Speech-to-text | REAL | App/ChyrenModel.swift records M4A with AVAudioRecorder, then calls GatewayClient.transcribe; App/GatewayClient.swift posts audioBase64 and mimeType to /speech/transcribe. Depends on a reachable configured gateway. |
| Chat response | REAL | App/GatewayClient.swift posts to /api/chat, uses the returned answer/response, and polls /tickets/{id} for pending turns. |
| Text-to-speech | REAL client integration | App/GatewayClient.swift posts text to /speech/speak, decodes returned base64 audio and timing spans; App/ChyrenModel.swift plays chunks with AVAudioPlayer and advances spans on the playback clock. The iOS request body does not include a voice field. af_heart therefore depends on the deployed gateway's default/configuration; this repository alone cannot prove that runtime configuration. |
| Interrupt | REAL locally; server cancellation MISSING | ChyrenModel.interrupt() cancels client tasks, stops AVAudioPlayer/AVAudioRecorder, clears queued audio and removes an unfinished local recording. No server-side cancel endpoint is implemented; cancellation of client work does not prove the gateway stopped computing a request already received. |
| Conversation persistence | REAL local | App/ConversationStore.swift persists JSON-encoded conversations in UserDefaults; no remote read/write API is used for the device-local history view. |
| Memory persistence | REAL local, opt-in | App/MemoryStore.swift persists explicit entries in UserDefaults; ChyrenModel.memoryEnabled defaults false. It is not the gateway's server ledger. |
| Outbox persistence | REAL local | App/OutboxStore.swift persists typed messages in UserDefaults with their original gateway URL; retry checks the URL before sending. |
| Local deletion/export | REAL local only | ConversationStore.exportURL, MemoryStore.deleteAll, ConversationStore.deleteAll, and OutboxStore.clear. docs/PRIVACY.md correctly states this does not delete the gateway's remote ledger. |
| Networking/backend | REAL client calls; production deployment NOT VERIFIED | App/GatewayClient.swift uses URLSession against /health, /pair/claim, /me, /speech/transcribe, /api/chat, /tickets/{id}, and /speech/speak. Repository CI does not prove the production gateway is reachable or correctly configured. |
| Authentication | REAL pairing/token client | POST /pair/claim stores the returned device token via App/KeychainStore.swift with kSecAttrAccessibleWhenUnlockedThisDeviceOnly; authenticated requests use Bearer token; 401 deletes the local token. No end-user account, token-refresh, or server-side token-revocation flow is implemented in this client. |
| App lock | REAL optional OS authentication | App/ChyrenApp.swift uses LocalAuthentication with .deviceOwnerAuthentication. This gates the app UI; it is not a replacement for data-at-rest protection. |
| Reporting/blocking | MISSING | No native report/block view or verified report/block endpoint is implemented in the inspected mobile contract. Do not label a normal ticket/status object as a moderation report. |
| Remote ledger deletion | MISSING | No verified remote deletion endpoint or client operation is present. Local deletion is not remote deletion. |
| Signing / bundle / entitlements | PARTIAL; distribution signing BLOCKED | Chyren.xcodeproj/project.pbxproj sets bundle identifier com.megatherion.chyren, iOS 17 deployment, and CODE_SIGN_STYLE = Automatic; Info.plist has microphone purpose text and display name. The tree has no .entitlements file, no DEVELOPMENT_TEAM or provisioning profile; .github/workflows/ios.yml builds with CODE_SIGNING_ALLOWED=NO. A simulator compile is not a signed archive. |
| Privacy manifest | REAL file; production disclosure NOT VERIFIED | PrivacyInfo.xcprivacy declares audio, other user content, device ID and UserDefaults API use. Actual App Store Connect privacy labels must be reconciled with the deployed gateway's retention/logging. |
| Localization | NOT READY | Project developmentRegion = en / knownRegions = (en, Base); no .xcstrings or Localizable.strings resource exists in the audited tree. Current UX copy is English. |
| Dynamic Type / VoiceOver / Reduce Motion | IMPLEMENTED, device QA NOT VERIFIED | Views use scalable custom fonts with relativeTo, VoiceOver labels/actions and a still-image Reduce Motion fallback. Large-content layout and accessibility on physical devices still need testing. |
| Onyx/gold/void tokens | PARTIAL single source | App/DesignSystem.swift centralizes brand hex values (#060605, #F5B700, #22D3EE, surfaces/text). Some native List/Form text uses system .primary / .secondary semantics, so the entire UI is not exclusively token-driven. |
| Dependency injection | IMPROVED in Round 2 | GatewayServicing and the injected ChyrenModel initializer create a test seam for gateway and stores; ChyrenApp.init(model:) is the composition-root seam. An app-target XCTest suite and concrete mock/test doubles are still absent. |

## Architecture defects addressed in Round 2

1. Removed the developer-specific Tailscale URL as the fresh-install default. The gateway must be explicitly configured by the customer. refreshConnection() now distinguishes a reachable-but-not-paired gateway from a successfully authenticated paired device.
2. Added GatewayServicing and an explicit ChyrenModel dependency initializer for gateway, conversation store, outbox store, and memory store. The app root accepts an injected model.
3. Kept initial connection/reconnect lifecycle at the app root by removing the duplicate connection refresh task from AvatarView.
4. Typed chat now presents visible thinking/speaking progress and a Stop action even before the first assistant reply; it surfaces pending offline messages and disables Send during active microphone recording, preventing the UI from clearing a text entry that the model rejects.
5. The push-to-talk accessibility element now advertises button semantics while retaining the explicit Start/Stop VoiceOver actions.

## Remaining release blockers

- Physical iPhone QA: microphone permission/recording, Bluetooth routing, incoming-call/audio interruption, background/foreground, VoiceOver, Dynamic Type and Reduce Motion.
- Verify live gateway pairing/STT/chat/TTS in the intended production environment; confirm af_heart as the deployed /speech/speak default and retain a runtime receipt.
- Decide and implement reporting/blocking, and verify the gateway's server-ledger deletion/retention contract.
- Replace or explicitly approve the current UserDefaults persistence approach for potentially sensitive conversation/memory/outbox text; application-managed at-rest encryption is not present.
- Add localization resources or explicitly limit the first release to English.
- Set up Apple Developer Team signing, distribution certificate/profile, required entitlements (if any), App Store Connect records, privacy labels, category/age rating, genuine screenshots and support/review pairing.
- Run actual xcodebuild test against app-target tests (the current scheme has no test bundle) and complete physical-device QA.
- Compare simulator/device screenshots against all 22 Stitch exports. The audit maps the design references; it does not claim pixel parity.
- Keep PR draft/open/unmerged until release owner closes these gates. Do not upload TestFlight or submit to App Store without that approval.
