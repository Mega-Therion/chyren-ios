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


## Design-source verification boundary

The 22-screen Stitch export referenced in the dispatch was not attached to this conversation, found in the accessible Library, or present in the repository tree. The main avatar screen and the available secondary-sheet requirements were implemented from the Block dispatch and the canonical asset guide; screen-by-screen parity with the complete Stitch export remains unverified until that archive is supplied.
