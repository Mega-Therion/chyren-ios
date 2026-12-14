# Changelog

All notable changes to the Chyren iOS client are recorded here. Entries describe source changes, not a claim that a version has been released.

## Unreleased

### Added
- Avatar-first SwiftUI experience with push-to-talk, persistent captions, typed-chat fallback, and explicit offline/paused states.
- Device-local memory ledger with opt-in consent, explicit saves, individual deletion, export, and opt-out purge.
- Protected local chat history, outbox, safety drafts, local conversation blocks, and clear-local-data flow.
- On-device privacy disclosures, AI-generated-content disclosure, and local reporting/blocking status explanations.
- Canonical Chyren visual assets and Stitch design reference for the 22-screen design system.
- CI coverage inventory of 37 portable, 11 mock-gateway integration, and 6 UI tests (54 total).

### Changed
- Memory toggle uses an explicit switch accessibility style.
- Saving or cancelling a memory entry returns to the Memory & Ledger view rather than dismissing the whole sheet.
- UI automation waits for the target navigation screens before asserting privacy and safety controls.
- Voice timing visualization uses actual cue timing and durations; it is not represented as proof of live facial lip-sync.

### Known limitations
- Local report drafts are not delivered to a service endpoint; local conversation blocks are device-only.
- Server-side content filtering, report handling, service-level blocking, remote ledger deletion, and device-token revocation are not verified.
- Production gateway hosting/authentication, privacy/support URLs, Apple signing, and physical-device QA remain release gates.
- Whole-MP4 Wav2Lip rendering is not streaming. The client must retain audio plus still-avatar fallback and must not claim live facial lip-sync.
- No TestFlight upload or App Store submission is recorded by this changelog.
