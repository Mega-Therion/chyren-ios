# Voice timing evidence and mobile playback policy

## Scope

The requested local file `~/workspace/your_files/chyren-voice-timing-bench-receipt.md` was not present in the accessible Library or in the Chyren iOS, Chyren, or The Hood repository trees. Do not treat the related receipts below as that missing benchmark.

## Related verified receipts

- [Devin live-speak receipt](https://github.com/Mega-Therion/The-Hood/blob/main/artifacts/2026-12-11__devin_cli__voice-cleanup-blk2743/live-speak-receipt.json): 24 kHz audio, 2,261.3 ms duration, 38 spans, first span begins at 0 ms and final span ends at 2,261.3 ms. The receipt records 1,740 ms synthesis, 19,912 ms video rendering, and 21,718 ms client time.
- [Devin live endpoint receipt](https://github.com/Mega-Therion/The-Hood/blob/main/artifacts/2026-12-11__devin_cli__chyren-speak-video-production-deploy/live-endpoint-receipt.json): HTTP 200, 24 kHz audio, 1,557.3 ms duration, 25 spans, 2,468 ms synthesis, 33,350 ms rendering, 35,897.916 ms client total.
- [Devin long-video receipt](https://github.com/Mega-Therion/The-Hood/blob/main/artifacts/2026-12-11__devin__chyren-speak-video-rig/long-receipt.json): 10,496 ms audio, 7,076 ms synthesis, 103,872 ms video rendering, 111,054 ms client time.
- [Muse speak-rig receipt](https://github.com/Mega-Therion/The-Hood/blob/main/artifacts/2026-12-11__muse__chyren-speak-rig-v1/RIG-RECEIPT.md): earlier CPU-only Piper/Rhubarb timings and explicit warning that long video rendering exceeded the short-reply target.

These are useful integration receipts, not a target-iPhone timing benchmark.

## Backend timing semantics

The speech service returns `durationMs` and phoneme spans in milliseconds on the returned audio buffer's clock ([speech server](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/speech_server.py)). Its `Voice.synth_marked` path uses Kokoro's timed output when available; otherwise it falls back to relative phoneme weights scaled across the generated buffer ([voice model](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/models.py), [viseme scheduler](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/viseme.py)). The HTTP service rounds the returned millisecond values to one decimal place.

Consequently, a span is a time-coded speech/viseme cue. It is not automatically ground-truth phoneme alignment. The exact requested benchmark receipt would be needed to establish the benchmark verdict and accuracy bounds.

## iOS integration

- `SpeechSpan.startMs` and `endMs` are `Double`, preserving fractional millisecond boundaries.
- `SpeechClip.durationMs` and the queued segment fallback duration are also `Double`. This matters because the verified service receipts return values such as `2261.3`; decoding them as integers would fail.
- The active cue is selected from `AVAudioPlayer.currentTime` plus the accumulated segment offset. The UI does not advance from an independent wall-clock estimate.
- The timeline visualizes the returned cues and current word/phoneme. It does not drive facial blendshapes and does not claim measured mouth-motion accuracy.
- The iOS live path calls the audio-only `/speech/speak` endpoint. It deliberately does not call `/speech/speak_video`: the receipts show video rendering taking 19.9 seconds for 2.26 seconds of audio and 103.9 seconds for 10.5 seconds of audio. That is unsuitable for interactive live playback.
- The full-screen canonical Chyren video loops independently and remains muted; the phoneme cue timeline is an audio-synchronized companion visualization, not live lip-sync.

## Verdict and remaining evidence gate

The current implementation is suitable for displaying server-provided, audio-clock-synchronized phoneme cues while Kokoro audio plays. It is **not** a verified real-time lip-sync implementation, and no p50/p95 latency, jitter, drift, or phoneme-ground-truth accuracy claim is made.

To close the missing benchmark gate, run the named timing bench on the target iPhone and attach its raw receipt. It should record device/model and OS, sample rate, audio duration, cue count, cue coverage, gaps/overlaps, playback-clock drift, interruption behavior, and repeated-run p50/p95 values. Muse can then verify the evidence before any TestFlight step.
