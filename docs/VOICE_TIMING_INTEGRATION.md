# Kokoro timing and phoneme graph integration

## Existing service contract

The iOS client follows the existing Chyren mobile gateway and speech service rather than inventing a new voice endpoint:

- `POST /speech/speak` accepts `{ "text": "..." }`.
- The response includes speakable `text`, `audioBase64`, `sampleRate`, `durationMs`, and `spans`.
- Each span carries `startMs`, `endMs`, `mouth`, `phoneme`, and `word`.
- The configured voice is the gateway's Kokoro `af_heart` voice.
- The server's viseme classes include `closed`, `ah`, `ee`, `oh`, `oo`, `fv`, `th`, and `teeth`.

The mobile app sends short text chunks because the gateway request schema caps a speech request at 1,200 UTF-16 characters. The first chunk is limited to 72 characters to reduce first-audio latency; subsequent chunks are capped at 140 characters. The app starts playback after the first response and synthesizes later chunks while audio is playing.

## Playback-clock mapping

For each returned segment:

1. Validate and sort the service spans.
2. Start an `AVAudioPlayer` for that segment.
3. Offset that segment's spans by the actual accumulated duration of prior `AVAudioPlayer` segments.
4. Poll `AVAudioPlayer.currentTime` every 25 ms.
5. Select the active half-open span `startMs <= playbackTime < endMs`.
6. Drive the visible phoneme/mouth strip and active-word caption from that span.

This is the same essential clock discipline as the existing web speech player: spans are relative to their corresponding audio buffer, and the client maps them onto the actual playback timeline. Segment offsets use the player's measured duration rather than assuming the requested duration is exact.

## What is and is not established

The existing `viseme.py` implementation documents relative-weight scheduling when the voice model does not provide native phoneme durations. Therefore the app treats returned spans as the service's mouth/phoneme schedule, not as ground-truth phonetic measurements. The canonical MP4 is looped as the live portrait; no per-phoneme face blendshape rig or validated video lip-sync asset is included in the canonical bundle.

Muse's referenced local file `chyren-voice-timing-bench-receipt.md` was not present in the repository or the accessible Library search results for this session. No benchmark latency, phoneme-accuracy, or lip-sync-quality numbers are asserted. The app wiring is verified against the gateway schema and tested clock-boundary logic; the specific benchmark verdict still requires that receipt.
