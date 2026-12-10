# Native vintage processing

The shared `SpeakerrAudio` implementation is a procedural creative model, not a measured reconstruction of historical equipment. No external Audio Units, impulse responses or additional drivers are used. BlackHole remains the system-audio input.

## Architecture and signal flow

`VintageEffectConfiguration` is a Codable value containing units and sanitization limits; missing fields decode to disabled defaults. `VintagePreset` supplies seven independent configurations. EQModel persists vintage state separately from corrective EQ in presets, device profiles, settings and comparison snapshots. AutoEQ remains corrective EQ.

The single-output engine inserts `VintageAudioProcessor` before output gain and safety limiting. The persistent two-speaker session processes the shared programme signal after master EQ, before per-route correction, volume, delay and final protection. Calibration uses a separate render mode and never calls vintage processing. Stochastic effects therefore remain coherent between speakers. Sample-rate rebuilds prepare buffers outside rendering.

Audio bypass disables processing; EQ bypass affects corrective filters independently of vintage coloration. Vintage bypass leaves corrective EQ enabled. Flat and Reset clear vintage state. The graph includes the analytical vintage filter response; nonlinear dynamics, delay interference and generated noise cannot be represented by a static EQ curve.

## Models and units

- Width uses mid/side scaling: M=(L+R)/2 and S=(L-R)/2; width zero removes S.
- Bandwidth uses cascaded high/low-pass biquads, shelves and six horn resonance/antiresonance peaks. Fourth-order filters use Butterworth Q pairs, with additional horn cutoff resonance.
- Wow/flutter use continuous shared phase and cubic Hermite fractional delay. For modulation rate f and cents C, excursion A=(2^(C/1200)-1)/(2*pi*f) seconds. Irregular motion uses a bounded mean-reverting stochastic oscillator; delay cannot accumulate indefinitely.
- Surface texture combines filtered stochastic components; transient events use exponentially distributed inter-arrival samples, shaped voices and clusters. Scratches follow continuous rotational phase (RPM/60), with up to four positions.
- Rumble includes filtered noise and rotation; optional hum has independently controlled harmonics. Acoustic presets disable hum.
- Saturation uses asymmetric tanh shaping, frequency tilt, 2x allpass oversampling and DC removal. Compression has threshold dB, ratio, attack/release milliseconds and makeup dB, separate from output protection.
- Noise gating follows programme activity with hold and gradual release. Always-active noise is optional. Stopping the engine stops rendering.

See configuration declarations and `sanitize()` for authoritative parameter bounds. Noise levels are dB amplitude controls, event rates are per second, pitch depths are cents, filter/rate frequencies are Hz, and width/mixes are fractions. Main controls cover 0–100% intensity; the existing preset intensity control additionally permits 200% exaggeration.

## Presets

| Preset | Character |
| --- | --- |
| 1900s Wax Cylinder | Mono, 360–2450 Hz, strong mechanics and irregular pitch |
| 1920s Acoustic Gramophone | Mono, 300–3500 Hz, strong horn, worn shellac |
| 1930s Shellac Record | Wider mono shellac, reduced horn coloration |
| 1940s AM Radio | Mono bandwidth, static and broadcast compression |
| 1950s Jukebox | Warm cabinet resonance and moderate surface wear |
| 1970s Vinyl | Broad stereo, mild saturation and imperfections |
| 1980s Cassette | Stereo hiss, tape saturation and pitch instability |

Gramophone defaults include 1500 Hz horn center (amount 0.90), 19-cent wow at 1.3 Hz, 5.5-cent flutter at 8.8 Hz, 78.26 RPM, two scratches, surface level -25.5 dB, 58 crackles/s, 6.5 dust events/s, 9 dB drive, 90% saturation mix, and 3.6:1 compression above -19 dB. Condition changes affect wear rather than replacing the historical medium. Extend `VintagePreset` for future technologies using the same processor.

## Real-time behavior and latency

Buffers and state are allocated before rendering. A single atomic ownership attempt copies configuration; if a control writer owns the snapshot, rendering uses its previous copy. Only control threads may wait. This replaces the original unprotected ring slots, which could be overwritten during a reader copy. Filter updates follow a 32-sample cadence. DSP state persists across blocks.

Pitch modulation adds a parameter-dependent center delay: the sum of wow, flutter and irregular excursions plus three samples, smoothed over 35 ms. Gramophone defaults give approximately 2.7 ms center delay at 48 kHz, plus varying modulation and frequency-dependent oversampling/filter delay. This is a formula estimate, not a measured end-to-end latency. Delay storage supports 180 ms. Both speakers receive identical programme latency; acoustic calibration bypasses these effects.

## Verification and limitations

On 10 December 2026, the macOS Debug application built and 149 XCTest tests passed. Six added vintage tests cover legacy empty JSON, all preset round trips, gramophone response, deterministic callback-size independence at 44.1/48/88.2/96 kHz, mono coherence, silence/bypass and concurrent configuration handoff. Existing calibration/session tests also pass. This is not exhaustive perceptual or hardware validation.

The `speakerr-test vintage-render` command takes preset index 0–6, input WAV/AIFF path or generated signal name, and output WAV path. Generated signals: sine, sweep, impulse, silence, multitone and pink (approximate low-frequency-weighted diagnostic noise). It renders ten seconds at 48 kHz; files retain input sample rate. Use mono or stereo input. Rendered sine and silence successfully using preset 1. Output is development audio without the physical-output limiter; use conservative listening levels.

No subjective audition, live Spotify test, two-speaker hardware recheck, CPU benchmark, measured alias-rejection figure or end-to-end latency measurement was performed. Independent tests of pitch accuracy, noise spectra, scratch timing, saturation harmonics and compressor transfer remain to be added. The current oversampling wet/dry mixture and enable transitions may have phase coloration; exact latency compensation and high-drive alias rejection need further analysis. Abrupt individual parameter edits are not all independently smoothed. Treat these as remaining production-hardening work rather than verified acceptance criteria.
