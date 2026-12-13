# Chyren iOS release checklist

No item is complete from a local compile alone. Attach the named evidence to the release record.

## Internal TestFlight

- [ ] Draft PR #1 independently reviewed and merged by an authorized maintainer.
- [ ] Gateway PR #399 reviewed, merged and deployed to the intended gateway; exact deploy SHA and health response recorded.
- [ ] Owner confirms Apple Developer Team ID, App Store Connect app ID, bundle ID and API-key permissions.
- [ ] Owner supplies approved public privacy-policy URL, monitored support URL and production HTTPS gateway URL.
- [ ] Owner confirms signing access. Xcode automatic App Store signing uses the App Store Connect API key and manages the distribution certificate/profile under the owner's Apple team. No certificate or private key is stored in Git.
- [ ] Manual TestFlight workflow BUILD_ONLY completes: archive, export and signed IPA artifact are inspectable; build number is unique.
- [ ] Physical iPhone smoke covers install, first-run disclosure, gateway pairing, microphone grant/deny, typed chat, voice capture, interrupt, background/foreground, memory opt-in/purge, local report/block and deletion.
- [ ] Internal TestFlight upload is deliberately selected by the owner; record the App Store Connect build ID and processing result.
- [ ] Internal testers receive the known limitations and a working feedback/crash-report route.

## External TestFlight

- [ ] Internal-beta gates pass for at least 20 real device sessions across at least two supported iPhone models or OS versions.
- [ ] Latency report includes at least 50 voice turns and p50/p95 from recording release to first audible audio; separately report time to first usable avatar frame and complete MP4 render.
- [ ] p50 time-to-first-audio <= 8 s; p95 <= 20 s. Canonical still avatar visible <= 1 s p50 / <= 2 s p95. Whole-MP4 failure must fall back to audio plus still portrait within the 2 s first-video deadline; do not claim live lip-sync when video is not delivered.
- [ ] Crash-free sessions >= 99.5% over >= 100 beta sessions, with no unresolved crash affecting pairing, recording, playback, memory or deletion.
- [ ] Automated test pass rate 100%; no ignored failing tests; latest merged commit CI is green.
- [ ] Service moderation policy/version is applied before content delivery; server-side report and block endpoints return durable receipts/IDs and have an accountable human escalation process and response SLA.
- [ ] Accessibility review covers VoiceOver navigation, Dynamic Type, Reduce Motion, contrast and keyboard dismissal.
- [ ] Privacy data inventory, processors, regions, logs, backups and retention are owner-confirmed; privacy and support URLs are live and monitored.
- [ ] Unused canonical assets are classified as catalog-only; rights/consent are documented and unused media is not shipped in runtime bundles without approval.

## App Store submission

- [ ] External beta meets the same latency and crash gates for 7 consecutive days, with no unresolved P0/P1 defects.
- [ ] Crash-free sessions >= 99.8% over >= 500 sessions, or an explicit low-volume exception is approved by the owner and recorded.
- [ ] App Review guideline 1.2 controls are operational: filter, report, block and response workflow verified end to end. Current local-only controls are insufficient.
- [ ] Remote device-token revocation and server-side data deletion/retention behavior have a documented, tested, owner-approved policy.
- [ ] Final privacy nutrition labels, age rating, export-compliance answers, screenshots, metadata, asset rights and review demo credentials are approved by the owner.
- [ ] Physical-device test, TestFlight crash review, accessibility and release rollback are rehearsed.
- [ ] Owner gives explicit release decision; Apple review outcome is recorded separately.

## Signing and build-number policy

- Signing strategy: Xcode automatic App Store distribution signing, authenticated by an App Store Connect API key. Xcode manages the distribution certificate/profile under the owner's Developer account. No .p12, provisioning profile or credential is committed.
- GitHub Actions secret names only: APPLE_TEAM_ID, IOS_BUNDLE_IDENTIFIER, ASC_APP_ID, APP_STORE_CONNECT_API_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_API_PRIVATE_KEY.
- Repository variable names: PRIVACY_POLICY_URL, SUPPORT_URL, PRODUCTION_GATEWAY_URL.
- Build number: github.run_id is supplied as CURRENT_PROJECT_VERSION. It is repository-unique and increases across workflow runs. Marketing version is an owner-entered workflow_dispatch input.
- BUILD_ONLY archives/exports but does not upload. Only a manual workflow dispatch explicitly selecting UPLOAD reaches the upload step. This task has not dispatched the release workflow.

## Owner must-provide list

1. Apple Developer Team ID (10-character team identifier).
2. Final App Store bundle identifier; current source default is com.megatherion.chyren.
3. Numeric App Store Connect app ID and confirmation the app record matches the bundle ID.
4. App Store Connect API key ID, issuer ID and private .p8 key, with permissions for Xcode automatic signing and TestFlight upload.
5. Approved public privacy-policy URL and monitored support URL/contact.
6. Production HTTPS gateway URL, operator, processor/retention inventory, reviewer-safe environment and pairing lifecycle.
7. Confirmation of signing ownership and image rights/consent, including the nine unused canonical catalog assets.

Never paste secret values into Git, PR comments or chat. Add them to GitHub Actions Secrets only after owner review.
