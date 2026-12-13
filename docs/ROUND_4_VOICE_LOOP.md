# Round 3/4 — Voice loop, timing and interruption

## Repository reconciliation

PR #1 in Mega-Therion/chyren-ios was still at 78eedbe117755cbddd83394fbb46f94248217606 at the start of Round 4. The compare from that commit to the PR head was identical: zero later commits. No Round 3 iOS AVPlayer migration, cue validation, video fallback or interrupt changes had landed in PR #1.

Seven commits existed on a different repository/branch, Mega-Therion/Chyren:safa/chyren-kokoro-explicit-voice-contract, head b2780c0d94201513d594e50c60846a5c770ef9cf. Those changes modify the gateway/speech service contract: explicit voice af_heart, canon metadata in replies, mismatch rejection, relay tests and documentation. They are not in PR #1 and do not prove that a deployed gateway has the new contract. They require a separate gateway PR and deployment.

## Verified source contract and asset findings

The Chyren identity canon specifies Kokoro, model kokoro-v1.0 (onnx, int8), voice af_heart, speed 0.95 and language en-us. The existing gateway source has strict request schemas for /speech/speak and /speech/speak_video; the pre-change schemas accept only {text}. The voice-aware gateway branch adds optional voice: af_heart and returns engine, model, voice fields. The client must reject a returned voice mismatch and treat missing metadata as unverified.

The nine unused iOS canonical JPEGs were inspected. They are portraits/crops/viewpoints/lighting variants, not a controlled viseme atlas or phoneme sequence. They must not be used to fake mouth animation. The Wav2Lip MP4 endpoint is the only source-verified generated lower-face motion path. Its base portrait/video source and Wav2Lip model live in the server deployment, not in the nine JPEGs.

## Whole-MP4 latency risk

The source-side measurement in the Chyren kinetic-voice README (2026-12-11) reports:
- 21-character utterance: 1.557 s audio, 1.182 s Kokoro synthesis, 15.104 s Wav2Lip render, 16.331 s end-to-end.
- 166-character utterance: 10.496 s audio, 7.076 s synthesis, 103.872 s render, 111.054 s end-to-end.

These are laptop measurements under shared CPU load, not CI or iPhone measurements. They show that a whole MP4 can delay first audible audio by tens of seconds. Current iOS integration uses a short video-first attempt with a deadline, verifies af_heart metadata when present, and falls back to the audio-only endpoint plus a frozen canonical portrait. The video path is sentence/chunk pipelined and requests the next bounded clip while the current clip plays. A gateway streaming contract is still required for responsive true lip-sync: synthesize Kokoro audio first, stream it immediately, then emit ordered timestamped Wav2Lip/video segments with the same turn ID and an interrupt/cancel endpoint. Current /speech/speak_video returns only after a complete MP4 has rendered; it does not stream the first frame.

## Targets (not device measurements)

| Stage | Target |
|---|---:|
| Press to mic recording active | 500 ms |
| STT partial | 1,000 ms — unsupported by current /speech/transcribe response |
| STT final after mic stop | 3,500 ms |
| Gateway first token | 1,500 ms — unsupported; /api/chat returns a complete answer, not token SSE |
| Complete gateway answer | 8,000 ms |
| First audio chunk after answer | 4,500 ms |
| Avatar first frame after player item ready | 1,000 ms |
| Player start to audible output | 500 ms |
| Total press-to-first-audio target | 15,000 ms |

Instrumentation logs only turn generation, stage identifier and elapsed milliseconds; no transcript, audio, text or request payload. CI can test generation gates, state transitions, cue validation and fallback policy. Only an iPhone plus the actual paired gateway can measure mic, STT, chat, audio route and display latencies.

## Interrupt and barge-in

Tap-to-interrupt is supported. The generation token is invalidated before asynchronous work is cancelled; every continuation must re-check it before enqueuing audio/video. Current mobile capture is push-to-talk and does not keep the microphone open during assistant playback, so voice barge-in is not supported. Add a server/client duplex or half-duplex wake detector before claiming that feature. Interruption notifications, route loss, app backgrounding and manual Stop must stop local playback and clear viseme state; remote server work may continue unless the gateway exposes cancellation.

## Remaining physical-iPhone checks

- Bluetooth headset speaker/mic routing, actual audible latency and route-loss interruption.
- Calls/Siri audio-session interruptions and resumption behavior.
- OS permission revocation while foregrounded.
- AVPlayer first decoded frame, audio/video sync, chunk boundary gaps and cancellation under real load.
- Thermal/battery degradation and memory pressure while Wav2Lip video clips are returned.
- VoiceOver, Reduce Motion and Dynamic Type while the speaking controls are active.