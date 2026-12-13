# Chyren iOS visual system

The avatar is the primary interface. The canonical MP4 is full-screen and the canonical portrait JPG is the Reduce Motion fallback and app-icon source. No stock or substitute avatar art is used.

## Tokens

- Onyx background: `#060605`
- Gold primary accent: `#F5B700`
- Cyan accent: `#22D3EE`, reserved for active voice/listening and live phoneme activity
- Surfaces: near-black translucent panels
- Display type: Archivo variable font
- Interface/body type: Geist variable font
- Font files and SIL Open Font Licenses are bundled under `assets/fonts/`

## Primary interaction

- Tap the portrait to interrupt active output or thinking.
- Press and hold to speak; release sends the turn.
- The microphone glyph is visible only in the Listening state.
- Captions remain visible on the main screen.
- Swipe up opens the typed fallback sheet.
- Swipe down closes the active sheet/returns to the paused avatar.
- Memory/Ledger, Crew/Block, Portal, and Settings/Privacy are secondary sheets.

## Accessibility

- Dynamic Type is used for primary text styles through scalable Archivo/Geist fonts.
- The canonical still portrait replaces video when Reduce Motion is enabled.
- VoiceOver labels describe state, captions, navigation, recording actions, and the active phoneme cue.
- The app is portrait-first and uses system audio routing for speaker/Bluetooth output.


## 22-screen Stitch review

The archive at `design/stitch_chyren_sovereign_companion_ui.zip` contains 22 screen exports. The native implementation maps them as follows:

| Stitch screen | Native implementation / disposition |
|---|---|
| `meet_chyren` | First-run Meet Chyren onboarding and AI disclosure |
| `avatar_home_listening` | Full-screen canonical avatar with live Listening state |
| `avatar_thinking` | Thinking state and caption rail |
| `avatar_speaking` | Speaking state, captions and phoneme timeline |
| `avatar_paused_muted` | Paused state and canonical still under Reduce Motion |
| `avatar_offline_error` | Offline state, local outbox and recovery actions |
| `voice` | Push-to-talk voice flow; canonical portrait/video replaces the illustrative orb image |
| `void_state` | Persistent typed-message outbox, retry and local deletion |
| `menu_sheet` | Native menu sheet |
| `chat_home_sheet` | Prompt suggestions and recent conversations |
| `chat_sheet` | Typed chat, transcript bubbles, stop and explicit Save to memory |
| `typed_fallback_sheet` | Swipe-up typed fallback |
| `memory_sheet` | Separate opt-in local memory ledger |
| `ledger_entry` | Add/edit/share/delete a user-approved local memory entry |
| `crew_sheet` | Crew/Block links and an honest no-members state |
| `crew_member_detail` | Not implemented: the current mobile gateway exposes no verified crew invite/member API |
| `portal_chyrho_sheet` | Native Portal hub with links to the existing web portal and companion sheets |
| `settings_sheet` | Gateway, local data, voice, accessibility and support settings |
| `privacy_and_permissions` | Microphone permission and opt-in local-memory controls |
| `error_permission_state` | Permission recovery, Privacy & Permissions, and typed fallback actions |
| `app_store_readiness` | Release checklist in [APP_STORE.md](APP_STORE.md) |
| `commercial_release_repo` | Repository/build/release instructions in this README and the docs |

## Parity and implementation boundaries

The HTML exports are visual references; the iOS app is native SwiftUI. The supplied canonical portrait/video assets take precedence over illustrative imagery embedded in Stitch screens. The design system's Onyx, raised-surface, gold, cyan, and typography tokens are applied, and frosted-glass blur treatments were removed.

Crew member administration remains blocked until the gateway exposes a real invite/member contract. The client does not fake collaborator state or report/block success. The phoneme strip follows server-provided spans on the actual audio clock, but it is not a face-blendshape rig and does not claim phoneme-ground-truth accuracy.