# Round 3/4 — Voice loop, timing and interruption

## Repository reconciliation

PR #1 in Mega-Therion/chyren-ios was still at 78eedbe117755cbddd83394fbb46f94248217606 at the start of Round 4. The compare from that commit to the PR head was identical: zero later commits. No Round 3 iOS AVPlayer migration, cue validation, video fallback or interrupt changes had landed in PR #1.

Seven commits existed on a different repository/branch, Mega-Therion/Chyren:safa/chyren-kokoro-explicit-voice-contract, head b2780c0d94201513d594e50c60846a5c770ef9cf. Those changes modify the gateway/speech service contract: explicit voice af_heart, canon metadata in replies, mismatch rejection, relay tests and documentation. They are not in PR #1 and do not prove that a deployed gateway has the new contract. A separate draft gateway PR now tracks them: https://github.com/Mega-Therion/Chyren/pull/399. Merge and deployment remain separate blockers.

## Verified source contract and asset findings

The Chyren identity canon specifies Kokoro, model kokoro-v1.0 (onnx, int8), voice af_heart, speed 0.95 and language en-us. The existing gateway source has strict request schemas for /speech/speak and /speech/speak_video; the pre-change schemas accept only {text}. The voice-aware gateway branch adds optional voice: af_heart and returns engine, model, voice fields. The client must reject a returned voice mismatch and treat missing metadata as unverified.

The nine unused iOS canonical JPEGs were inspected. They are portraits/crops/viewpoints/lighting variants, not a controlled viseme atlas or phoneme sequence. They must not be used to fake mouth animation. The Wav2Lip MP4 endpoint is the only source-verified generated lower-face motion path. Its base portrait/video source and Wav2Lip model live in the server deployment, not in the nine JPEGs.

## Whole-MP4 latency risk

The source-side measurement in the Chyren kinetic-voice README (2026-12-11) reports:
- 21-character utterance: 1.557 s audio, 1.182 s Kokoro synthesis, 15.104 s Wav2Lip render, 16.331 s end-to-end.
- 166-character utterance: 10.496 s audio, 7.076 s synthesis, 103.872 s render, 111.054 s end-to-end.

These are laptop measurements under shared CPU load, not CI or iPhone measurements. They show that a whole MP4 can delay first audible audio by tens of seconds. Current iOS integration limits its first whole-MP4 attempt to 2 seconds, verifies engine=kokoro, model=kokoro-v1.0 (onnx, int8) and voice=af_heart before playing a clip, and falls back to the audio-only endpoint plus a frozen canonical portrait. The paired MP4 response must also contain its audio bytes. If AVPlayer reports a decode failure after a successful response, the app switches to the canonical still portrait and plays the audio bytes returned with that same synthesis; it does not animate an uncalibrated JPEG. If a later video chunk times out, the currently queued clip finishes and remaining text continues through audio-only playback. The explicit-voice client retries a legacy {text}-only request only for audio-only compatibility, and labels that output voice-unattested; it will not display it as a verified af_heart avatar. The video path is sentence/chunk pipelined and requests the next bounded clip while the current clip plays. A gateway streaming contract is still required for responsive true lip-sync: synthesize Kokoro audio first, stream it immediately, then emit ordered timestamped Wav2Lip/video segments with the same turn ID and an interrupt/cancel endpoint. Current /speech/speak_video returns only after a complete MP4 has rendered; it does not stream the first frame.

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
| Total press-to-first-audio target | 20,000 ms |

Instrumentation logs only turn generation, stage identifier and elapsed milliseconds; no transcript, audio, text or request payload. CI can test generation gates, state transitions, cue validation and fallback policy. Only an iPhone plus the actual paired gateway can measure mic, STT, chat, audio route and display latencies.

## Interrupt and barge-in

Tap-to-interrupt is supported. The generation token is invalidated before asynchronous work is cancelled; every continuation checks it before enqueuing audio/video. Local AVAudioPlayer/AVQueuePlayer queues, queued temp files, cue state and current tasks are cleared. Calls/Siri audio-session interruption beginnings and output-route loss are observed and use the same interrupt path. Cancellation is local: the mobile gateway and kinetic-voice service currently expose no request ID/cancel endpoint, so a remote Wav2Lip render may continue after the client disconnects. Current mobile capture is push-to-talk and does not keep the microphone open during assistant playback, so voice barge-in is not supported. Add a server/client duplex or half-duplex wake detector before claiming that feature. Interruption notifications, route loss, app backgrounding and manual Stop must stop local playback and clear viseme state; remote server work may continue unless the gateway exposes cancellation.

## Remaining physical-iPhone checks

- Bluetooth headset speaker/mic routing, actual audible latency and route-loss interruption.
- Calls/Siri audio-session interruptions and resumption behavior.
- OS permission revocation while foregrounded.
- AVPlayer first decoded frame, audio/video sync, chunk boundary gaps and cancellation under real load.
- Thermal/battery degradation and memory pressure while Wav2Lip video clips are returned.
- VoiceOver, Reduce Motion and Dynamic Type while the speaking controls are active.

## Round 4 latency evidence classification

The app logs monotonic elapsed milliseconds by stage and turn generation only. No user text, audio, transcript, gateway URL, bearer token or request/response body is included. CI executes deterministic timing-ledger and deadline-policy tests; those are not physical timing measurements.

| Stage | Target | Measured in CI | Needs physical iPhone/live gateway |
|---|---:|---|---|
| Press to recording active | 500 ms | Not measured; code path compiles/tests only | Yes |
| STT partial | 1,000 ms | Not available; endpoint returns final only | Gateway streaming API + device |
| STT final after release | 3,500 ms | Not measured; timeout is 20 s | Yes |
| Gateway first token | 1,500 ms | Not available; current chat returns complete answer/ticket | Gateway SSE + device |
| Complete gateway answer | 8,000 ms | Not measured; client deadline 45 s | Yes |
| First video response attempt | 2,000 ms max before fallback | Deadline logic compiled; no production service latency measured | Yes |
| First audio response fallback | 12,000 ms max | Deadline logic compiled; no production service latency measured | Yes |
| Next video chunk | 25,000 ms per chunk | Deadline logic compiled; no production service latency measured | Yes |
| Speech-audio chunk synthesis | 15,000 ms per chunk | Deadline logic compiled; no production service latency measured | Yes |
| Avatar first decoded frame | 1,000 ms target | Not measured by simulator test; KVO mark is instrumented | Yes |
| Playback start / acoustic audible | 500 ms target | Not acoustically measurable in CI; AVPlayer/AVAudioPlayer start is instrumented as a proxy | Yes |
| Stop-to-silence | 100 ms engineering target | State/generation cancellation tests only; no audio hardware timing | Yes |

The only numerical end-to-end timings available are the source-side laptop measurements above (16.331 s for a short clip; 111.054 s for the longer probe), not an iPhone or CI result. With a 2-second whole-video deadline, slow renders deliberately degrade to audio-only plus the canonical still portrait instead of making the user wait for a long MP4. The 20 s end-to-end target is a product objective (500 ms recording start + 3.5 s final STT + 8 s chat reply + 4.5 s first audio budget, rounded for scheduling); configured stage timeouts are failure ceilings, not expected timings.
