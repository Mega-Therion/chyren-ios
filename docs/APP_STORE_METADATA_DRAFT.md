# Chyren iOS — App Store listing metadata draft

**Status: DRAFT ONLY — NOT APPROVED FOR SUBMISSION.** This is publisher-facing copy based on the current client implementation. Confirm every statement against the deployed gateway and App Store Connect before use.

## Listing fields

- **App name:** Chyren
- **Subtitle:** A voice-first companion for your Chyren gateway
- **Promotional text (draft):** Speak with Chyren using push-to-talk, or switch to typed chat. Follow persistent captions and save only the notes you choose on this iPhone.
- **Primary category (proposal):** Utilities — publisher confirmation required.
- **Secondary category:** Not proposed; publisher to choose only if it accurately describes the released app.
- **Keywords (working draft):** voice, AI assistant, chat, captions, memory, speech, companion
- **Support URL:** NOT CONFIGURED. Publisher must supply a monitored public HTTPS support page or contact route.
- **Privacy policy URL:** NOT CONFIGURED. Publisher must supply an approved, public HTTPS privacy policy that accurately describes the gateway and all processors.
- **Marketing URL:** Not supplied; omit until publisher provides a genuine product page.
- **Copyright / seller / rights statements:** Publisher input required.

## Description (draft)

Chyren is a voice-first and typed iOS client for an AI assistant service that you pair with.

Press and hold to speak, follow persistent on-screen captions, or switch to typed chat whenever you prefer. The avatar-first interface shows when Chyren is listening, thinking, speaking, paused, or offline.

Local memory starts off. You choose whether to save a note or a reply to a separate ledger stored on this iPhone. Review, edit, export, or delete saved entries. Turning local memory off removes the saved entries from this device. Chat history and unsent messages are separate from the memory ledger.

Voice recordings and chat messages are sent to the Chyren gateway you pair with so it can process your request. The gateway operator controls its server-side processing, logging, retention, backups, and any upstream service providers. Review the publisher's final privacy policy before using the service.

AI-generated responses can be inaccurate, incomplete, biased, or unsuitable. Verify important information independently. Chyren is not an emergency service and should not be relied on for urgent help.

## Accuracy and submission gates

- The iOS client currently saves report drafts locally; it does not submit reports to a gateway endpoint or receive a service receipt.
- Local conversation blocks apply on this iPhone only; they are not service-level user blocks.
- Server-side content filtering, moderation policy/version, report processing, service-level blocks, remote conversation deletion, and token revocation are not verified in the current gateway.
- The metadata privacy statements and App Store privacy nutrition label cannot be finalized from client code alone. The gateway owner must confirm data collection, processors, regions, logs, backups, retention, deletion, and incident response.
- The current age-rating questionnaire and export-compliance declaration require publisher review and actual deployed-service evidence.
- Screenshots must be real current-build captures at the App Store Connect-required sizes. Do not use Stitch concept images as store screenshots.
- Verify field lengths and formatting in the current App Store Connect interface before saving. No character-limit claim is made by this draft.

## Related engineering record

See [APP_STORE.md](APP_STORE.md), [APP_STORE_READINESS.md](APP_STORE_READINESS.md), and [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md). Those records contain the privacy nutrition-label worksheet, age-rating questionnaire notes, review notes, export-compliance owner inputs, and release gates.
