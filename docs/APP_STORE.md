# App Store release status

**Current state: NOT SUBMISSION-READY.** This repository contains a release-readiness draft, but gateway moderation, report delivery, service-level block, remote ledger deletion and device-token revocation are not implemented/verified. Public privacy/support contacts, gateway processor and retention details, age-rating answers, export-compliance review, screenshots, signing and physical-device QA remain owner inputs.

## Metadata working draft

- Name: Chyren
- Subtitle: A voice-first companion for your Chyren gateway
- Description: A voice-first and typed iOS client for a user-paired Chyren assistant. Use push-to-talk, persistent captions, typed chat, a device-local memory ledger that is off by default, and protected local conversation history.
- Primary category: Utilities (publisher confirmation required).
- Support URL: NOT CONFIGURED — publisher must supply a monitored public contact page or support email.
- Privacy policy URL: NOT CONFIGURED — publisher must supply an approved public policy URL. The in-repository engineering record is not the final legal policy.
- In-app purchases/subscriptions: None implemented in the iOS client. Gateway/model provider costs may be outside the app.
- User account: No Chyren end-user account creation/login in this client. Device pairing only.

## Release checklist

The detailed matrix, privacy nutrition label working draft, age-rating questionnaire draft, review notes, encryption/export compliance, exact gateway endpoints and owner inputs are in [APP_STORE_READINESS.md](APP_STORE_READINESS.md).

- [ ] Implement/verify gateway-side content filtering for prompts and generated outputs.
- [ ] Implement authenticated report endpoint, durable receipt, review SLA and support response process.
- [ ] Implement service-level block semantics or establish an App Review-approved equivalent for the AI-only service. Local mute is device-only.
- [ ] Implement remote device token revocation and server-ledger deletion/retention workflow.
- [ ] Publish legal privacy policy and monitored support contact.
- [ ] Confirm gateway/model/speech processors, regions, access logs, backup and data retention.
- [ ] Complete App Store Connect privacy labels against deployed service behavior.
- [ ] Complete the current age-rating questionnaire using actual AI output policy and frequency evidence.
- [ ] Confirm encryption/export compliance declaration with the publisher's export reviewer.
- [ ] Supply a reviewer-safe HTTPS gateway, isolated dataset and short-lived pairing code through Review Notes.
- [ ] Capture real screenshots at current App Store Connect-required sizes and finalize metadata/category.
- [ ] Verify Apple Team, signing, archive, physical iPhone microphone/Bluetooth/interruption/accessibility/thermal QA.

No TestFlight upload, App Store submission, paid activation or purchases have been performed or authorized.
