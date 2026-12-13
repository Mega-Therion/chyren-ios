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
The speech service returns `durationMs` and phoneme spans in milliseconds on the returned audio buffer's clock ([speech server](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/speech_server.py)). Its `Voice.synth_marked` path uses Kokoro's timed output when available; otherwise it falls back to relative phoneme weights scaled across the generated buffer ([voice model](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/models.py), [viseme scheduler](https://github.com/Mega-Therion/Chyren/blob/main/engine/Codebase/services/kinetic-voice/kinetic/viseme.py)). The HTTP service rounds returned millisecond values to one decimal place.

A span is a time-coded speech/viseme cue. It is not automatically ground-truth phoneme alignment.

## iOS integration
- `SpeechSpan.startMs` and `endMs` are `Double`, preserving fractional millisecond boundaries.
- `SpeechClip.durationMs` and queued-segment fallback duration are also `Double`.
- The active cue is selected from `AVAudioPlayer.currentTime` plus the accumulated segment offset; the UI does not advance from an independent wall-clock estimate.
- The graph now maps each cue's actual start/end time onto a normalized audio-time axis. Segment widths are proportional to their returned durations; silence gaps remain visible; the active cue is highlighted by its exact span index. It no longer renders every cue as an equal-width bar or groups several cues into a visually misleading bucket.
- Timeline geometry is covered by core tests for unequal durations, silence gaps, invalid ranges, and out-of-range cues.
- The iOS live path calls audio-only `/speech/speak`; it deliberately does not call `/speech/speak_video`. The supplied receipts show video rendering taking 19.9 seconds for 2.26 seconds of audio and 103.9 seconds for 10.5 seconds of audio.
- The full-screen canonical Chyren video loops independently and remains muted. The phoneme cue timeline is an audio-synchronized companion visualization, not live facial lip-sync.

## Verdict and remaining evidence gate
The app consumes Kokoro `af_heart` audio and returned timed spans, synchronizes the active cue to the audio player's playback clock, and renders the graph proportionally to actual cue duration. It is not a verified real-time facial lip-sync implementation, and no p50/p95 latency, jitter, drift, or phoneme-ground-truth accuracy claim is made.

To close the missing benchmark gate, run the named timing bench on the target iPhone and attach its raw receipt. It should record device/model and OS, sample rate, audio duration, cue count, cue coverage, gaps/overlaps, playback-clock drift, interruption behavior, and repeated-run p50/p95 values. Muse can then verify the evidence before any TestFlight step.
## Build integration note

The first simulator build after introducing the proportional graph failed because the SwiftUI view imported `ChyrenCore` as a module. In the Xcode project, `Sources/ChyrenCore/*.swift` are compiled directly into the `Chyren` app target, not linked as a separate Swift package product. The unnecessary import was removed in commit `ac72acb9a82bf41390189b6211c96c3d8c4d8ee1`. The failed workflow [49167612417](https://github.com/Mega-Therion/chyren-ios/actions/runs/49167612417) therefore verifies the earlier pre-fix head, not the current source. A fresh exact-head simulator build remains required.
