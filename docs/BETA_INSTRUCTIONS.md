# Chyren iOS — internal beta instructions (draft)

**State: NOT READY TO DISTRIBUTE.** This document is a controlled checklist. It is not an invitation to install an unsigned or unreviewed build.

## 1. Release gates before an internal beta

Do not distribute until all of the following are true:

- [ ] iOS PR #1 is merged and the required CI workflows are green on the resulting main SHA.
- [ ] Gateway speech-contract PR #399 is merged, deployed to the intended environment, and verified with a recorded deployment SHA, health response, and speech response attesting the configured Kokoro engine/model/voice.
- [ ] The gateway owner supplies the real production or isolated beta HTTPS host, auth/pairing procedure, operator contact, and data-retention/processor inventory.
- [ ] The gateway's moderation, report receipt, service-level block, and operator escalation paths are implemented and tested before any external beta. Local-only iOS controls are not service moderation.
- [ ] Publisher supplies and approves public HTTPS privacy-policy and support URLs.
- [ ] Apple Developer team, App Store Connect app record, bundle identifier, API-key permissions, and signing access are confirmed by the owner.
- [ ] At least one physical iPhone completes the internal smoke matrix; record model, iOS version, build number, results, and defects.
- [ ] The 54-test CI inventory passes at the exact release candidate SHA. Do not waive, delete, quarantine, or weaken a failing test to make the build green.

## 2. Owner-configured signing inputs

The manual workflow .github/workflows/testflight.yml expects these GitHub Actions secrets:

- APPLE_TEAM_ID
- IOS_BUNDLE_IDENTIFIER
- ASC_APP_ID
- APP_STORE_CONNECT_API_KEY_ID
- APP_STORE_CONNECT_ISSUER_ID
- APP_STORE_CONNECT_API_PRIVATE_KEY

It expects these repository variables:

- PRIVACY_POLICY_URL
- SUPPORT_URL
- PRODUCTION_GATEWAY_URL

The workflow validates all values and fails closed when a value is missing or looks like a placeholder. The owner must enter credentials through GitHub's secret controls; never commit secrets, paste them into issue/PR text, or put them in this file.

## 3. Build-only workflow

1. Open GitHub Actions for this repository and select **Chyren iOS TestFlight (manual only)**.
2. Choose the release-candidate branch/commit that has passed review and exact-head CI.
3. Supply the publisher-approved marketing version.
4. Select **BUILD_ONLY**. This is the default and the only mode to use for initial archive/export verification.
5. Inspect the workflow result and archive/IPA artifact. BUILD_ONLY does not upload to App Store Connect.
6. Record the workflow URL, source SHA, marketing version, build number, signing team, and artifact SHA-256 in the release record. Do not copy credentials into the record.

The UPLOAD option is a separate explicit action. It may be selected only after the owner has reviewed the signed artifact and has given a separate release decision. This task has not dispatched either mode and has not uploaded a build.

## 4. Internal physical-device smoke matrix

Use a dedicated beta gateway and non-sensitive test data. Record pass/fail and attach concise evidence for each:

- [ ] Install, first launch, AI disclosure, and avatar-first landing.
- [ ] Pairing, invalid pairing, offline gateway, reconnect, and unconfigured gateway paths.
- [ ] Microphone permission not-yet-determined, granted, denied, and later changed in iOS Settings.
- [ ] Press-to-talk capture, stop/interrupt, typed fallback, and visible captions.
- [ ] Bluetooth route change, phone call/Siri interruption, app background/foreground, and playback recovery.
- [ ] Memory defaults off; explicit opt-in; create/edit/delete an entry; opt-out purges saved entries.
- [ ] Report draft states clearly that it is local and not submitted; service receipt is separately verified on the gateway before any claim of delivery.
- [ ] Local conversation block prevents new local turns; service-level block must be verified separately.
- [ ] Export, clear-local-data, forget-device, and re-pair behavior.
- [ ] VoiceOver, Dynamic Type, Reduce Motion, contrast, keyboard dismissal, and layout under larger text.
- [ ] Thermal/battery behavior and avatar fallback when whole-MP4 rendering is slow or fails.

## 5. TestFlight handoff and feedback

Only after the gates above pass and the owner explicitly selects upload:

- Verify App Store Connect shows the intended bundle ID, marketing version, and build number.
- Wait for Apple's processing result and record the build ID/status; this document does not claim an upload or approval.
- Invite only the approved internal testers and provide the beta gateway pairing instructions through an approved private channel.
- Give testers a monitored feedback/support route and a warning not to enter sensitive or emergency information.
- Review crash reports, gateway errors, and latency telemetry without collecting message text, audio, device tokens, or secrets in the release record.
- Keep a tested rollback/disable-pairing path and stop distribution on any unresolved data-loss, unauthorized-send, credential, or safety incident.

## 6. Latency and known behavior

The recorded whole-MP4 render measurements were 16–111 seconds. Do not promise immediate animated video or live lip-sync. The first visible experience must be the canonical still avatar; spoken audio must remain available independently. Record time-to-first-audio, time-to-first-usable-avatar-frame, and full-MP4 completion separately. The release checklist's quantitative beta thresholds remain binding.

## 7. Release record template

- Release candidate SHA:
- iOS CI run:
- Gateway deployment SHA and health receipt:
- Apple team/app record confirmed by:
- Device QA model / iOS version:
- BUILD_ONLY workflow URL:
- Archive / IPA artifact SHA-256:
- App Store Connect build ID (only after an approved UPLOAD):
- Known defects and accepted risks:
- Owner release decision:
