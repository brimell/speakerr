import Foundation
import Synchronization
import os

// MARK: - Deterministic Real-Time PRNG

/// Allocation-free, deterministic pseudorandom generator suitable for real-time audio threads and repeatable tests.
public struct VintagePRNG: Sendable {
    private var state: UInt64

    public init(seed: UInt64 = 0x5350_4541_4B45_5252) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    @inline(__always)
    public mutating func nextUInt64() -> UInt64 {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        return state &* 0x2545_F491_4F6C_DD1D
    }

    /// Strictly open interval (1e-7, 1.0 - 1e-7), safe for `-logf(u)` in Poisson inter-arrival sampling.
    @inline(__always)
    public mutating func nextUniformOpen01() -> Float {
        let bits = UInt32(truncatingIfNeeded: nextUInt64() >> 40) // 24 bits
        let normalized = (Float(bits) + 1.0) / 16_777_218.0
        return min(max(normalized, 1e-7), 0.999_999_9)
    }

    /// Uniform random float in [-1.0, 1.0].
    @inline(__always)
    public mutating func nextBipolar() -> Float {
        let bits = UInt32(truncatingIfNeeded: nextUInt64() >> 40)
        return (Float(bits) / 8_388_607.5) - 1.0
    }

    /// Zero-mean, unit-variance approximate Gaussian via 3-sample Irwin-Hall sum.
    @inline(__always)
    public mutating func nextGaussianApprox() -> Float {
        (nextBipolar() + nextBipolar() + nextBipolar()) * 0.57735027
    }
}

// MARK: - Lock-Free Configuration Transfer

/// Bounded, nonblocking render-thread snapshot handoff. Only control writers wait.
final class VintageConfigTransferBox: @unchecked Sendable {
    private let occupied = Atomic<Bool>(false)
    private var configuration: VintageEffectConfiguration
    private var writerLock = os_unfair_lock_s()

    init(initial: VintageEffectConfiguration = .disabled) {
        configuration = initial
    }

    func store(_ value: VintageEffectConfiguration) {
        var sanitized = value
        sanitized.sanitize()
        os_unfair_lock_lock(&writerLock)
        while !occupied.compareExchange(expected: false, desired: true,
                                        ordering: .acquiring).exchanged {
            Thread.sleep(forTimeInterval: 0.00001)
        }
        configuration = sanitized
        occupied.store(false, ordering: .releasing)
        os_unfair_lock_unlock(&writerLock)
    }

    /// One atomic attempt; the render thread retains its previous snapshot on contention.
    func tryLoad() -> VintageEffectConfiguration? {
        guard occupied.compareExchange(expected: false, desired: true,
                                       ordering: .acquiring).exchanged else { return nil }
        let snapshot = configuration
        occupied.store(false, ordering: .releasing)
        return snapshot
    }

    /// Control-thread accessor; never called by the render callback.
    func load() -> VintageEffectConfiguration {
        while true {
            if let snapshot = tryLoad() { return snapshot }
            Thread.sleep(forTimeInterval: 0.00001)
        }
    }
}

// MARK: - Inline Real-Time Biquad Section

struct InlineStereoBiquad: Sendable {
    var b0: Float = 1.0
    var b1: Float = 0.0
    var b2: Float = 0.0
    var a1: Float = 0.0
    var a2: Float = 0.0

    // Direct Form II Transposed states (well-behaved under smooth time-varying coefficient updates)
    var z1L: Float = 0.0
    var z2L: Float = 0.0
    var z1R: Float = 0.0
    var z2R: Float = 0.0

    @inline(__always)
    mutating func resetState() {
        z1L = 0.0
        z2L = 0.0
        z1R = 0.0
        z2R = 0.0
    }

    @inline(__always)
    mutating func setIdentity() {
        b0 = 1.0
        b1 = 0.0
        b2 = 0.0
        a1 = 0.0
        a2 = 0.0
    }

    @inline(__always)
    mutating func setCoefficients(_ c: (b0: Float, b1: Float, b2: Float, a1: Float, a2: Float)) {
        b0 = c.b0
        b1 = c.b1
        b2 = c.b2
        a1 = c.a1
        a2 = c.a2
    }

    @inline(__always)
    mutating func smoothTowards(_ c: (b0: Float, b1: Float, b2: Float, a1: Float, a2: Float), alpha: Float) {
        b0 += alpha * (c.b0 - b0)
        b1 += alpha * (c.b1 - b1)
        b2 += alpha * (c.b2 - b2)
        a1 += alpha * (c.a1 - a1)
        a2 += alpha * (c.a2 - a2)
    }

    @inline(__always)
    mutating func process(left: Float, right: Float) -> (Float, Float) {
        let outL = (b0 * left) + z1L
        z1L = (b1 * left) - (a1 * outL) + z2L
        z2L = (b2 * left) - (a2 * outL)

        let outR = (b0 * right) + z1R
        z1R = (b1 * right) - (a1 * outR) + z2R
        z2R = (b2 * right) - (a2 * outR)

        return (outL, outR)
    }

    @inline(__always)
    mutating func processMono(_ x: Float) -> Float {
        let out = (b0 * x) + z1L
        z1L = (b1 * x) - (a1 * out) + z2L
        z2L = (b2 * x) - (a2 * out)
        return out
    }
}

// MARK: - 1. Silence & Programme Activity Envelope

struct VintageNoiseEnvelope {
    private var signalDetector: Float = 0.0
    private(set) var gateGain: Float = 0.0
    private var holdSamplesRemaining: Int = 0

    mutating func reset(behaviour: VintageNoiseBehaviour) {
        signalDetector = 0.0
        gateGain = (behaviour == .alwaysActive) ? 1.0 : 0.0
        holdSamplesRemaining = 0
    }

    @inline(__always)
    mutating func process(
        inputLeft: Float,
        inputRight: Float,
        behaviour: VintageNoiseBehaviour,
        thresholdLinear: Float,
        holdSamples: Int,
        attackCoeff: Float,
        releaseCoeff: Float,
        detectorAttackCoeff: Float,
        detectorReleaseCoeff: Float
    ) -> Float {
        if behaviour == .alwaysActive {
            gateGain += attackCoeff * (1.0 - gateGain)
            return gateGain
        }

        let peak = max(abs(inputLeft), abs(inputRight))
        if peak > signalDetector {
            signalDetector += detectorAttackCoeff * (peak - signalDetector)
        } else {
            signalDetector += detectorReleaseCoeff * (peak - signalDetector)
        }

        if signalDetector >= thresholdLinear {
            holdSamplesRemaining = holdSamples
            gateGain += attackCoeff * (1.0 - gateGain)
        } else if holdSamplesRemaining > 0 {
            holdSamplesRemaining -= 1
            gateGain += attackCoeff * (1.0 - gateGain)
        } else {
            gateGain += releaseCoeff * (0.0 - gateGain)
            if gateGain < 1e-6 {
                gateGain = 0.0
            }
        }
        return gateGain
    }
}

// MARK: - 2. Wow, Flutter & Irregular Speed Pitch Modulator

/// Modulated stereo fractional-delay pitch processor using 4-point cubic Hermite interpolation.
/// Distinguishes delay excursion (seconds) from true pitch deviation (cents) via `A = (2^(C/1200) - 1) / (2 * pi * f_m)`
/// and uses a mean-reverting 2nd-order Ornstein-Uhlenbeck process for zero-drift irregular speed fluctuations.
final class VintagePitchModulator: @unchecked Sendable {
    private static let maxDelaySeconds: Double = 0.180
    private var capacity: Int
    private var leftBuffer: UnsafeMutablePointer<Float>
    private var rightBuffer: UnsafeMutablePointer<Float>
    private var writeIndex: Int = 0

    private var wowPhase: Double = 0.0
    private var flutterPhase: Double = 0.0
    private var flutterSecondaryPhase: Double = 0.27

    // Bounded zero-mean 2nd-order Ornstein-Uhlenbeck irregular delay state (in seconds)
    private var ouPosition: Float = 0.0
    private var ouVelocity: Float = 0.0

    private var smoothedNominalDelaySamples: Double = 0.0
    private var previousDelaySamples: Double = 0.0

    init(maxSampleRate: Double = 192_000.0) {
        let cap = max(512, Int(ceil(maxSampleRate * Self.maxDelaySeconds)) + 16)
        self.capacity = cap
        self.leftBuffer = .allocate(capacity: cap)
        self.rightBuffer = .allocate(capacity: cap)
        self.leftBuffer.initialize(repeating: 0.0, count: cap)
        self.rightBuffer.initialize(repeating: 0.0, count: cap)
    }

    deinit {
        leftBuffer.deinitialize(count: capacity)
        rightBuffer.deinitialize(count: capacity)
        leftBuffer.deallocate()
        rightBuffer.deallocate()
    }

    func ensureCapacity(forSampleRate sampleRate: Double) {
        let required = max(512, Int(ceil(sampleRate * Self.maxDelaySeconds)) + 16)
        guard required > capacity else { return }
        leftBuffer.deinitialize(count: capacity)
        rightBuffer.deinitialize(count: capacity)
        leftBuffer.deallocate()
        rightBuffer.deallocate()

        capacity = required
        leftBuffer = .allocate(capacity: required)
        rightBuffer = .allocate(capacity: required)
        leftBuffer.initialize(repeating: 0.0, count: required)
        rightBuffer.initialize(repeating: 0.0, count: required)
        reset()
    }

    func reset() {
        leftBuffer.update(repeating: 0.0, count: capacity)
        rightBuffer.update(repeating: 0.0, count: capacity)
        writeIndex = 0
        wowPhase = 0.0
        flutterPhase = 0.0
        flutterSecondaryPhase = 0.27
        ouPosition = 0.0
        ouVelocity = 0.0
        smoothedNominalDelaySamples = 0.0
        previousDelaySamples = 0.0
    }

    @inline(__always)
    func processSample(
        left: Float,
        right: Float,
        sampleRate: Float,
        wowRateHz: Float,
        wowDepthCents: Float,
        flutterRateHz: Float,
        flutterDepthCents: Float,
        irregularDepth: Float,
        rng: inout VintagePRNG
    ) -> (left: Float, right: Float, speedRatio: Float) {
        leftBuffer[writeIndex] = left
        rightBuffer[writeIndex] = right

        let fs = Double(sampleRate)
        let dt = 1.0 / fs

        // Exact delay excursion in seconds required to achieve target peak pitch deviation in cents:
        // Peak speed ratio deviation deltaR = 2^(cents / 1200) - 1 = 2 * pi * f_mod * A_delay
        let safeWowRate = max(0.08, wowRateHz)
        let wowDeltaR = powf(2.0, wowDepthCents / 1200.0) - 1.0
        let wowAmpSeconds = Double(wowDeltaR / (2.0 * Float.pi * safeWowRate))

        let safeFlutterRate = max(1.5, flutterRateHz)
        let flutterDeltaR = powf(2.0, flutterDepthCents / 1200.0) - 1.0
        let flutterAmpSeconds = Double(flutterDeltaR / (2.0 * Float.pi * safeFlutterRate))

        // Irregular speed variation: bounded mean-reverting damped harmonic oscillator driven by Gaussian noise.
        // Characteristic angular frequency omega_0 ~ 2.2 rad/s (~0.35 Hz) so d(tau)/dt produces smooth slow speed wander
        // while mean-reverting strictly around 0 (zero unbounded timing drift!).
        let baseCentsForIrregular = max(wowDepthCents * 0.65, irregularDepth * 18.0)
        let irrDeltaR = (powf(2.0, (baseCentsForIrregular * irregularDepth) / 1200.0) - 1.0)
        let irrMaxSeconds = Double(irrDeltaR / (2.0 * Float.pi * 0.45))

        if irregularDepth > 0.0005 {
            let omega0: Float = 2.6
            let damping: Float = 3.4
            let fdt = Float(dt)
            let noise = rng.nextGaussianApprox()
            // Scale excitation by sqrt(dt) so stationary variance is sample-rate independent
            let excitation = noise * sqrtf(2.0 * damping * fdt) * omega0
            ouVelocity += (-(omega0 * omega0 * ouPosition) - (damping * ouVelocity)) * fdt + excitation
            ouPosition += ouVelocity * fdt
        } else {
            ouPosition *= 0.999
            ouVelocity *= 0.999
        }
        let boundedOU = Double(tanhf(ouPosition * 0.85))

        // Advance continuous modulation phases in [0, 1)
        wowPhase += Double(safeWowRate) * dt
        if wowPhase >= 1.0 { wowPhase -= floor(wowPhase) }

        flutterPhase += Double(safeFlutterRate) * dt
        if flutterPhase >= 1.0 { flutterPhase -= floor(flutterPhase) }

        flutterSecondaryPhase += Double(safeFlutterRate * 1.618034) * dt
        if flutterSecondaryPhase >= 1.0 { flutterSecondaryPhase -= floor(flutterSecondaryPhase) }

        let wowMod = sin(2.0 * Double.pi * wowPhase)
        // Two incommensurate flutter components prevent mechanical flutter from sounding like a pure synth vibrato
        let flutterMod = 0.72 * sin(2.0 * Double.pi * flutterPhase) + 0.28 * sin(2.0 * Double.pi * flutterSecondaryPhase)

        let totalExcursionSamples = (wowAmpSeconds + flutterAmpSeconds + irrMaxSeconds) * fs
        let targetNominalSamples: Double
        if totalExcursionSamples < 1e-4 {
            targetNominalSamples = 0.0
        } else {
            // Margin >= 2.5 samples ensures 4-point Catmull-Rom [i-1, i, i+1, i+2] is strictly causal
            targetNominalSamples = totalExcursionSamples + 3.0
        }

        // Smooth center delay changes (~35 ms time constant) to prevent pitch chirps during UI slider drags
        let smoothCoeff = 1.0 - exp(-dt / 0.035)
        smoothedNominalDelaySamples += smoothCoeff * (targetNominalSamples - smoothedNominalDelaySamples)

        let modOffsetSamples = ((wowAmpSeconds * wowMod) + (flutterAmpSeconds * flutterMod) + (irrMaxSeconds * boundedOU)) * fs
        let maxAllowedSamples = Double(capacity - 6)
        var delaySamples = smoothedNominalDelaySamples + modOffsetSamples
        if delaySamples < 0.0 { delaySamples = 0.0 }
        if delaySamples > maxAllowedSamples { delaySamples = maxAllowedSamples }

        let speedRatio = Float(1.0 - (delaySamples - previousDelaySamples))
        previousDelaySamples = delaySamples

        let outL: Float
        let outR: Float

        if delaySamples < 1e-4 {
            outL = left
            outR = right
        } else if delaySamples < 2.0 {
            // Linear interpolation near zero delay during smooth fade-in/out from 0% intensity
            var readPos = Double(writeIndex) - delaySamples
            if readPos < 0.0 { readPos += Double(capacity) }
            let i0 = Int(floor(readPos)) % capacity
            let i1 = (i0 + 1) % capacity
            let frac = Float(readPos - floor(readPos))
            outL = leftBuffer[i0] + frac * (leftBuffer[i1] - leftBuffer[i0])
            outR = rightBuffer[i0] + frac * (rightBuffer[i1] - rightBuffer[i0])
        } else {
            // 4-point Cubic Hermite (Catmull-Rom) fractional interpolation
            var readPos = Double(writeIndex) - delaySamples
            while readPos < 0.0 { readPos += Double(capacity) }
            let baseFloored = floor(readPos)
            let frac = Float(readPos - baseFloored)
            let i1 = Int(baseFloored) % capacity
            let i0 = (i1 - 1 + capacity) % capacity
            let i2 = (i1 + 1) % capacity
            let i3 = (i1 + 2) % capacity

            outL = Self.hermite4(frac, leftBuffer[i0], leftBuffer[i1], leftBuffer[i2], leftBuffer[i3])
            outR = Self.hermite4(frac, rightBuffer[i0], rightBuffer[i1], rightBuffer[i2], rightBuffer[i3])
        }

        writeIndex += 1
        if writeIndex >= capacity {
            writeIndex = 0
        }

        return (outL, outR, speedRatio)
    }

    @inline(__always)
    private static func hermite4(_ t: Float, _ y0: Float, _ y1: Float, _ y2: Float, _ y3: Float) -> Float {
        let c0 = y1
        let c1 = 0.5 * (y2 - y0)
        let c2 = y0 - (2.5 * y1) + (2.0 * y2) - (0.5 * y3)
        let c3 = (0.5 * (y3 - y0)) + (1.5 * (y1 - y2))
        return (((c3 * t + c2) * t + c1) * t) + c0
    }
}

// MARK: - 3. Rotational Phase & Periodic Scratches

struct ScratchVoice {
    var active: Bool = false
    var ageSamples: Int = 0
    var durationSamples: Int = 1
    var amplitude: Float = 0.0
    var thumpPhase: Float = 0.0
    var thumpPhaseInc: Float = 0.0
    var scrapeBPState1: Float = 0.0
    var scrapeBPState2: Float = 0.0
    var scrapeFreqCoeff: Float = 0.3
}

struct VintageScratchGenerator {
    private static let maxScratches = 4
    // Fixed angular positions on the simulated disc (in revolutions [0, 1))
    private let baseAngles: (Float, Float, Float, Float) = (0.14, 0.43, 0.71, 0.88)
    private(set) var rotationalPhase: Float = 0.0
    private var voice0 = ScratchVoice()
    private var voice1 = ScratchVoice()
    private var voice2 = ScratchVoice()
    private var voice3 = ScratchVoice()

    mutating func reset() {
        rotationalPhase = 0.0
        voice0 = ScratchVoice()
        voice1 = ScratchVoice()
        voice2 = ScratchVoice()
        voice3 = ScratchVoice()
    }

    @inline(__always)
    private func angle(at index: Int) -> Float {
        switch index {
        case 0: return baseAngles.0
        case 1: return baseAngles.1
        case 2: return baseAngles.2
        default: return baseAngles.3
        }
    }

    @inline(__always)
    mutating func processSample(
        sampleRate: Float,
        rpm: Float,
        speedRatio: Float,
        scratchCount: Int,
        scratchLinearGain: Float,
        rng: inout VintagePRNG
    ) -> (sample: Float, phase: Float) {
        guard rpm > 0.5 else {
            return (0.0, rotationalPhase)
        }

        let clampedRatio = min(max(speedRatio, 0.25), 2.5)
        let prevPhase = rotationalPhase
        var nextPhase = prevPhase + ((rpm / 60.0) * clampedRatio / sampleRate)
        let wrapped = nextPhase >= 1.0
        if wrapped {
            nextPhase -= floorf(nextPhase)
        }
        rotationalPhase = nextPhase

        let activeCount = min(max(scratchCount, 0), Self.maxScratches)
        if activeCount > 0 && scratchLinearGain > 1e-5 {
            for idx in 0..<activeCount {
                let targetAngle = angle(at: idx)
                let crossed: Bool
                if !wrapped {
                    crossed = (prevPhase < targetAngle && nextPhase >= targetAngle)
                } else {
                    crossed = (prevPhase < targetAngle || nextPhase >= targetAngle)
                }
                if crossed {
                    triggerVoice(index: idx, sampleRate: sampleRate, baseGain: scratchLinearGain, rng: &rng)
                }
            }
        }

        var sum: Float = 0.0
        if voice0.active { sum += stepVoice(&voice0, rng: &rng) }
        if voice1.active { sum += stepVoice(&voice1, rng: &rng) }
        if voice2.active { sum += stepVoice(&voice2, rng: &rng) }
        if voice3.active { sum += stepVoice(&voice3, rng: &rng) }
        return (sum, rotationalPhase)
    }

    private mutating func triggerVoice(index: Int, sampleRate: Float, baseGain: Float, rng: inout VintagePRNG) {
        // Each scratch on the disc has its own characteristic severity + slight per-revolution organic variation
        let severityScale: Float = (index == 0) ? 1.0 : ((index == 1) ? 0.72 : 0.56)
        let revVariation = 0.82 + (0.36 * rng.nextUniformOpen01())
        let durationMs = (2.8 + 3.0 * rng.nextUniformOpen01()) * (index == 0 ? 1.15 : 0.9)
        let durSamples = max(12, Int(durationMs * 0.001 * sampleRate))

        let thumpHz = (340.0 + 260.0 * rng.nextUniformOpen01())
        let scrapeCenterHz = min(sampleRate * 0.35, 1650.0 + 1100.0 * rng.nextUniformOpen01())
        let fCoeff = 2.0 * sinf(Float.pi * scrapeCenterHz / sampleRate)

        var v = ScratchVoice()
        v.active = true
        v.ageSamples = 0
        v.durationSamples = durSamples
        v.amplitude = baseGain * severityScale * revVariation
        v.thumpPhase = 0.0
        v.thumpPhaseInc = 2.0 * Float.pi * thumpHz / sampleRate
        v.scrapeFreqCoeff = min(max(fCoeff, 0.05), 0.85)

        switch index {
        case 0: voice0 = v
        case 1: voice1 = v
        case 2: voice2 = v
        default: voice3 = v
        }
    }

    @inline(__always)
    private func stepVoice(_ v: inout ScratchVoice, rng: inout VintagePRNG) -> Float {
        let progress = Float(v.ageSamples) / Float(v.durationSamples)
        if progress >= 1.0 {
            v.active = false
            return 0.0
        }

        // Fast 10% attack ramp + exponential decay envelope
        let attack = min(1.0, progress * 12.0)
        let decay = expf(-4.2 * progress)
        let env = attack * decay

        // Low-mid stylus wall deflection thump
        let thump = sinf(v.thumpPhase) * expf(-5.5 * progress)
        v.thumpPhase += v.thumpPhaseInc

        // Chamberlin SVF bandpass abrasive scrape burst
        let white = rng.nextBipolar()
        let low = v.scrapeBPState2 + (v.scrapeFreqCoeff * v.scrapeBPState1)
        let high = white - low - (0.45 * v.scrapeBPState1)
        let band = (v.scrapeFreqCoeff * high) + v.scrapeBPState1
        v.scrapeBPState1 = band
        v.scrapeBPState2 = low

        v.ageSamples += 1
        return v.amplitude * env * ((0.58 * thump) + (0.65 * band))
    }
}

// MARK: - 4. Procedural Surface Noise Generator

/// Generates era-shaped record/tape/broadcast surface noise combining Paul Kellet 1/f pink noise,
/// medium-specific granular mineral/oxide texture, low-mid groove friction, and rotational swish modulation.
struct VintageSurfaceNoiseGenerator {
    // Paul Kellet pink noise filter state (left/mono & decorrelated side)
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
    private var s0: Float = 0, s1: Float = 0, s2: Float = 0
    private var grainBP1: Float = 0
    private var grainBP2: Float = 0
    private var roarLP: Float = 0
    private var slowDriftPhase: Float = 0

    mutating func reset() {
        b0 = 0; b1 = 0; b2 = 0; b3 = 0; b4 = 0; b5 = 0; b6 = 0
        s0 = 0; s1 = 0; s2 = 0
        grainBP1 = 0
        grainBP2 = 0
        roarLP = 0
        slowDriftPhase = 0
    }

    @inline(__always)
    mutating func processSample(
        sampleRate: Float,
        medium: VintagePlaybackMedium,
        rotationalPhase: Float,
        rpm: Float,
        linearGain: Float,
        stereoWidth: Float,
        rng: inout VintagePRNG
    ) -> (left: Float, right: Float) {
        guard linearGain > 1e-6 else { return (0.0, 0.0) }

        let white = rng.nextBipolar()
        // Paul Kellet 7-state pink noise filter
        b0 = 0.99886 * b0 + white * 0.0555179
        b1 = 0.99332 * b1 + white * 0.0750759
        b2 = 0.96900 * b2 + white * 0.1538520
        b3 = 0.86650 * b3 + white * 0.3104856
        b4 = 0.55000 * b4 + white * 0.5329522
        b5 = -0.7616 * b5 - white * 0.0168980
        let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + (white * 0.5362)) * 0.11
        b6 = white * 0.115926

        // Granular high-mid abrasive excitation (cubic emphasis creates rough mineral-filler shellac texture)
        let grainCenterHz: Float
        let grainQ: Float
        let pinkWeight: Float
        let grainWeight: Float
        let roarWeight: Float

        switch medium {
        case .waxCylinder:
            grainCenterHz = 1650.0
            grainQ = 0.65
            pinkWeight = 0.42
            grainWeight = 0.68
            roarWeight = 0.48
        case .acousticGramophone:
            grainCenterHz = 2150.0
            grainQ = 0.70
            pinkWeight = 0.44
            grainWeight = 0.66
            roarWeight = 0.34
        case .shellacElectric:
            grainCenterHz = 2500.0
            grainQ = 0.75
            pinkWeight = 0.48
            grainWeight = 0.54
            roarWeight = 0.25
        case .amRadio:
            grainCenterHz = 2050.0
            grainQ = 0.85
            pinkWeight = 0.50
            grainWeight = 0.52
            roarWeight = 0.10
        case .jukebox45:
            grainCenterHz = 2900.0
            grainQ = 0.90
            pinkWeight = 0.58
            grainWeight = 0.32
            roarWeight = 0.22
        case .vinylLP:
            grainCenterHz = 3600.0
            grainQ = 1.10
            pinkWeight = 0.68
            grainWeight = 0.20
            roarWeight = 0.16
        case .cassetteTape:
            grainCenterHz = 5400.0
            grainQ = 0.95
            pinkWeight = 0.46
            grainWeight = 0.54
            roarWeight = 0.05
        }

        let safeCenter = min(grainCenterHz, sampleRate * 0.38)
        let fSvf = 2.0 * sinf(Float.pi * safeCenter / sampleRate)
        let damp = 1.0 / max(0.4, grainQ)
        let roughExcite = white * (0.55 + 0.75 * white * white)
        let low = grainBP2 + fSvf * grainBP1
        let high = roughExcite - low - damp * grainBP1
        let grainBand = fSvf * high + grainBP1
        grainBP1 = grainBand
        grainBP2 = low

        // Low-mid groove friction texture (~380 Hz one-pole lowpass on pink)
        let roarAlpha = min(0.5, (2.0 * Float.pi * 380.0) / sampleRate)
        roarLP += roarAlpha * (pink - roarLP)

        // Slow modulation: rotational swish for discs/cylinders, ionospheric fade for AM radio
        slowDriftPhase += 0.31 / sampleRate
        if slowDriftPhase >= 1.0 { slowDriftPhase -= 1.0 }

        var envMod: Float = 1.0 + 0.08 * sinf(2.0 * Float.pi * slowDriftPhase)
        if medium.isRotationalGrooveMedium && rpm > 0.5 {
            let swishDepth: Float = (medium == .waxCylinder || medium == .acousticGramophone) ? 0.24 : 0.14
            envMod *= (1.0 + swishDepth * sinf(2.0 * Float.pi * rotationalPhase)
                           + (0.45 * swishDepth) * sinf(4.0 * Float.pi * rotationalPhase + 0.8))
        } else if medium == .amRadio {
            envMod *= (1.0 + 0.18 * sinf(2.0 * Float.pi * slowDriftPhase * 1.9))
        }

        let monoTex = ((pinkWeight * pink) + (grainWeight * grainBand) + (roarWeight * roarLP)) * envMod * linearGain

        if stereoWidth <= 0.001 {
            return (monoTex, monoTex)
        }

        // Decorrelated stereo side noise for stereo vinyl / cassette
        let whiteSide = rng.nextBipolar()
        s0 = 0.997 * s0 + whiteSide * 0.095
        s1 = 0.960 * s1 + whiteSide * 0.220
        s2 = 0.650 * s2 + whiteSide * 0.480
        let sideNoise = (s0 + s1 + s2 + whiteSide * 0.38) * 0.16 * linearGain * stereoWidth * 0.65

        return (monoTex + sideNoise, monoTex - sideNoise)
    }
}

// MARK: - 5. Poisson Crackle, Dust Clicks & Pops Generator

struct TransientVoice {
    var active: Bool = false
    var ageSamples: Int = 0
    var durationSamples: Int = 1
    var attackSamples: Int = 2
    var amplitude: Float = 0.0
    var oscPhase: Float = 0.0
    var oscPhaseInc: Float = 0.0
    var decayRate: Float = 4.0
    var lowPopAmp: Float = 0.0
    var lowPopPhase: Float = 0.0
    var lowPopPhaseInc: Float = 0.0
    var panLeft: Float = 1.0
    var panRight: Float = 1.0
}

/// Sample-accurate Poisson transient process with cluster excitation and 8 damped-resonator voices.
/// Event density per second and transient durations in milliseconds are invariant to sample rate and callback frame count.
struct VintageTransientGenerator {
    private var samplesUntilNextCrackle: Float = 120.0
    private var samplesUntilNextClick: Float = 1200.0
    private var clusterExcitation: Float = 0.0
    private var initializedCountdowns: Bool = false

    private var v0 = TransientVoice()
    private var v1 = TransientVoice()
    private var v2 = TransientVoice()
    private var v3 = TransientVoice()
    private var v4 = TransientVoice()
    private var v5 = TransientVoice()
    private var v6 = TransientVoice()
    private var v7 = TransientVoice()

    mutating func reset() {
        initializedCountdowns = false
        clusterExcitation = 0.0
        v0 = TransientVoice(); v1 = TransientVoice(); v2 = TransientVoice(); v3 = TransientVoice()
        v4 = TransientVoice(); v5 = TransientVoice(); v6 = TransientVoice(); v7 = TransientVoice()
    }

    @inline(__always)
    mutating func processSample(
        sampleRate: Float,
        crackleDensityPerSec: Float,
        crackleLinearGain: Float,
        clickDensityPerSec: Float,
        clickLinearGain: Float,
        stereoWidth: Float,
        rng: inout VintagePRNG
    ) -> (left: Float, right: Float) {
        if !initializedCountdowns {
            initializedCountdowns = true
            samplesUntilNextCrackle = Self.sampleExponential(rate: max(crackleDensityPerSec, 0.5), sampleRate: sampleRate, rng: &rng)
            samplesUntilNextClick = Self.sampleExponential(rate: max(clickDensityPerSec, 0.2), sampleRate: sampleRate, rng: &rng)
        }

        // Decay cluster excitation (~45 ms time constant)
        let clusterDecay = expf(-1.0 / max(1.0, 0.045 * sampleRate))
        clusterExcitation *= clusterDecay

        // 1. Fine Crackles (short 0.35 - 1.6 ms resonant bursts, boosted during cluster patches)
        if crackleDensityPerSec > 0.05 && crackleLinearGain > 1e-5 {
            samplesUntilNextCrackle -= 1.0
            if samplesUntilNextCrackle <= 0.0 {
                spawnCrackle(sampleRate: sampleRate, baseGain: crackleLinearGain, stereoWidth: stereoWidth, rng: &rng)
                // Occasional micro-cluster burst when groove hits a rough shellac patch
                if rng.nextUniformOpen01() < 0.14 {
                    clusterExcitation = min(1.8, clusterExcitation + 0.85 * rng.nextUniformOpen01())
                }
                let effectiveRate = crackleDensityPerSec * (1.0 + 1.65 * clusterExcitation)
                samplesUntilNextCrackle += Self.sampleExponential(rate: effectiveRate, sampleRate: sampleRate, rng: &rng)
                if samplesUntilNextCrackle < 1.0 { samplesUntilNextCrackle = 1.0 }
            }
        }

        // 2. Dust Clicks & Occasional Deeper Groove Pops (1.2 - 5.5 ms shaped transients)
        if clickDensityPerSec > 0.02 && clickLinearGain > 1e-5 {
            samplesUntilNextClick -= 1.0
            if samplesUntilNextClick <= 0.0 {
                spawnDustClickOrPop(sampleRate: sampleRate, baseGain: clickLinearGain, stereoWidth: stereoWidth, rng: &rng)
                // Dust particle often triggers trailing fine crackles
                clusterExcitation = min(2.0, clusterExcitation + 0.95)
                samplesUntilNextClick += Self.sampleExponential(rate: clickDensityPerSec, sampleRate: sampleRate, rng: &rng)
                if samplesUntilNextClick < 2.0 { samplesUntilNextClick = 2.0 }
            }
        }

        var sumL: Float = 0.0
        var sumR: Float = 0.0
        if v0.active { let s = Self.stepVoice(&v0); sumL += s.0; sumR += s.1 }
        if v1.active { let s = Self.stepVoice(&v1); sumL += s.0; sumR += s.1 }
        if v2.active { let s = Self.stepVoice(&v2); sumL += s.0; sumR += s.1 }
        if v3.active { let s = Self.stepVoice(&v3); sumL += s.0; sumR += s.1 }
        if v4.active { let s = Self.stepVoice(&v4); sumL += s.0; sumR += s.1 }
        if v5.active { let s = Self.stepVoice(&v5); sumL += s.0; sumR += s.1 }
        if v6.active { let s = Self.stepVoice(&v6); sumL += s.0; sumR += s.1 }
        if v7.active { let s = Self.stepVoice(&v7); sumL += s.0; sumR += s.1 }

        return (sumL, sumR)
    }

    @inline(__always)
    private static func sampleExponential(rate: Float, sampleRate: Float, rng: inout VintagePRNG) -> Float {
        let safeRate = max(0.02, rate)
        let u = rng.nextUniformOpen01()
        return -logf(u) * (sampleRate / safeRate)
    }

    private mutating func spawnCrackle(sampleRate: Float, baseGain: Float, stereoWidth: Float, rng: inout VintagePRNG) {
        let polarity: Float = rng.nextBipolar() >= 0 ? 1.0 : -1.0
        // Power-law amplitude so subtle crackles outnumber prominent ones
        let mag = 0.18 + 0.95 * powf(rng.nextUniformOpen01(), 1.65)
        let durationMs = 0.35 + 1.35 * rng.nextUniformOpen01()
        let durSamples = max(6, Int(durationMs * 0.001 * sampleRate))
        let attackSamples = max(2, Int(0.06 * 0.001 * sampleRate))
        let freqHz = min(sampleRate * 0.38, 1500.0 + 3400.0 * rng.nextUniformOpen01())

        var voice = TransientVoice()
        voice.active = true
        voice.ageSamples = 0
        voice.durationSamples = durSamples
        voice.attackSamples = attackSamples
        voice.amplitude = polarity * baseGain * mag
        voice.oscPhase = 0.15 * Float.pi
        voice.oscPhaseInc = 2.0 * Float.pi * freqHz / sampleRate
        voice.decayRate = 4.5 + 2.5 * rng.nextUniformOpen01()
        voice.lowPopAmp = 0.0
        let pan = rng.nextBipolar() * stereoWidth * 0.55
        voice.panLeft = 1.0 - max(0.0, pan)
        voice.panRight = 1.0 + min(0.0, pan)

        assignVoice(voice)
    }

    private mutating func spawnDustClickOrPop(sampleRate: Float, baseGain: Float, stereoWidth: Float, rng: inout VintagePRNG) {
        let isDeepPop = rng.nextUniformOpen01() < 0.26
        let polarity: Float = rng.nextBipolar() >= 0 ? 1.0 : -1.0
        let mag = 0.45 + 0.75 * powf(rng.nextUniformOpen01(), 1.2)
        let durationMs = isDeepPop ? (2.6 + 3.2 * rng.nextUniformOpen01()) : (1.1 + 2.1 * rng.nextUniformOpen01())
        let durSamples = max(10, Int(durationMs * 0.001 * sampleRate))
        let attackSamples = max(2, Int((isDeepPop ? 0.18 : 0.09) * 0.001 * sampleRate))
        let clickFreqHz = min(sampleRate * 0.36, isDeepPop ? (750.0 + 900.0 * rng.nextUniformOpen01()) : (1200.0 + 2200.0 * rng.nextUniformOpen01()))
        let lowPopHz = 165.0 + 240.0 * rng.nextUniformOpen01()

        var voice = TransientVoice()
        voice.active = true
        voice.ageSamples = 0
        voice.durationSamples = durSamples
        voice.attackSamples = attackSamples
        voice.amplitude = polarity * baseGain * mag
        voice.oscPhase = 0.2 * Float.pi
        voice.oscPhaseInc = 2.0 * Float.pi * clickFreqHz / sampleRate
        voice.decayRate = isDeepPop ? 3.8 : 4.8
        voice.lowPopAmp = isDeepPop ? (0.65 * polarity * baseGain * mag) : (0.18 * polarity * baseGain * mag)
        voice.lowPopPhase = 0.0
        voice.lowPopPhaseInc = 2.0 * Float.pi * lowPopHz / sampleRate
        let pan = rng.nextBipolar() * stereoWidth * 0.65
        voice.panLeft = 1.0 - max(0.0, pan)
        voice.panRight = 1.0 + min(0.0, pan)

        assignVoice(voice)
    }

    private mutating func assignVoice(_ voice: TransientVoice) {
        if !v0.active { v0 = voice; return }
        if !v1.active { v1 = voice; return }
        if !v2.active { v2 = voice; return }
        if !v3.active { v3 = voice; return }
        if !v4.active { v4 = voice; return }
        if !v5.active { v5 = voice; return }
        if !v6.active { v6 = voice; return }
        if !v7.active { v7 = voice; return }
        // Steal oldest voice
        v0 = voice
    }

    @inline(__always)
    private static func stepVoice(_ v: inout TransientVoice) -> (Float, Float) {
        if v.ageSamples >= v.durationSamples {
            v.active = false
            return (0.0, 0.0)
        }
        let progress = Float(v.ageSamples) / Float(v.durationSamples)
        let attack: Float = v.ageSamples < v.attackSamples
            ? (Float(v.ageSamples + 1) / Float(v.attackSamples + 1))
            : 1.0
        let env = attack * expf(-v.decayRate * progress)

        let highResonant = sinf(v.oscPhase) * v.amplitude * env
        v.oscPhase += v.oscPhaseInc

        var lowThump: Float = 0.0
        if abs(v.lowPopAmp) > 1e-6 {
            lowThump = sinf(v.lowPopPhase) * v.lowPopAmp * attack * expf(-3.1 * progress)
            v.lowPopPhase += v.lowPopPhaseInc
        }

        v.ageSamples += 1
        let sample = highResonant + lowThump
        return (sample * v.panLeft, sample * v.panRight)
    }
}

// MARK: - 6. Mechanical Rumble & Electrical Hum Generators

/// Bearing/platter mechanical rumble with dedicated 28 Hz 2nd-order subsonic protection filter.
struct VintageRumbleGenerator {
    private var lp1: Float = 0.0
    private var lp2: Float = 0.0
    private var motorPhase: Float = 0.0
    private var subsonicGuard = InlineStereoBiquad()
    private var configuredSampleRate: Float = 0.0

    mutating func reset() {
        lp1 = 0.0
        lp2 = 0.0
        motorPhase = 0.0
        subsonicGuard.resetState()
        configuredSampleRate = 0.0
    }

    @inline(__always)
    mutating func processSample(
        sampleRate: Float,
        rpm: Float,
        linearGain: Float,
        rng: inout VintagePRNG
    ) -> Float {
        guard linearGain > 1e-6 else { return 0.0 }

        if abs(sampleRate - configuredSampleRate) > 0.5 {
            configuredSampleRate = sampleRate
            let spec = VintageBiquadSpec(type: .highPass, frequency: 28.0, q: 0.7071)
            subsonicGuard.setCoefficients(VintageEffectConfiguration.biquadCoefficients(spec: spec, sampleRate: sampleRate))
        }

        // Cascaded low-pass bearing rumble (~105 Hz)
        let alpha = min(0.25, (2.0 * Float.pi * 105.0) / sampleRate)
        let white = rng.nextBipolar()
        lp1 += alpha * (white - lp1)
        lp2 += alpha * (lp1 - lp2)

        // Subtle spring-motor / idler gear vibration (~34 Hz + rotational harmonic)
        let gearFreq: Float = rpm > 1.0 ? max(28.0, min(85.0, (rpm / 60.0) * 28.0)) : 36.0
        motorPhase += gearFreq / sampleRate
        if motorPhase >= 1.0 { motorPhase -= 1.0 }
        let motorVibration = 0.22 * sinf(2.0 * Float.pi * motorPhase) + 0.10 * sinf(4.0 * Float.pi * motorPhase + 0.4)

        // Normalize low-passed noise variance compensation (~3.8x) and guard subsonics < 28 Hz
        let raw = ((lp2 * 3.8) + motorVibration) * linearGain
        return subsonicGuard.processMono(raw)
    }
}

/// Phase-continuous 50/60 Hz mains electrical hum + rectifier/transformer harmonics.
struct VintageHumGenerator {
    private var phase: Float = 0.0

    mutating func reset() {
        phase = 0.0
    }

    @inline(__always)
    mutating func processSample(
        sampleRate: Float,
        enabled: Bool,
        frequencyHz: Float,
        harmonics: Float,
        linearGain: Float
    ) -> Float {
        guard enabled && linearGain > 1e-6 else { return 0.0 }

        phase += frequencyHz / sampleRate
        if phase >= 1.0 { phase -= floorf(phase) }

        let w = 2.0 * Float.pi * phase
        let fundamental = sinf(w)
        let h2 = 0.55 * sinf(2.0 * w + 0.3)
        let h3 = 0.36 * sinf(3.0 * w)
        let h5 = 0.14 * sinf(5.0 * w + 0.7)

        let norm = 1.0 / (1.0 + harmonics * 0.75)
        return (fundamental + harmonics * (h2 + h3 + h5)) * norm * linearGain
    }
}

// MARK: - 7. Vintage Dynamic Compressor

struct VintageCompressor {
    private var envelopeLinear: Float = 0.0

    mutating func reset() {
        envelopeLinear = 0.0
    }

    @inline(__always)
    mutating func process(
        left: Float,
        right: Float,
        enabled: Bool,
        effectiveIntensity: Float,
        thresholdDB: Float,
        ratio: Float,
        attackCoeff: Float,
        releaseCoeff: Float,
        makeupDB: Float
    ) -> (Float, Float) {
        guard enabled && effectiveIntensity > 0.001 && ratio > 1.02 else {
            return (left, right)
        }

        let effRatio = 1.0 + effectiveIntensity * (ratio - 1.0)
        let peak = max(abs(left), abs(right))
        if peak > envelopeLinear {
            envelopeLinear += attackCoeff * (peak - envelopeLinear)
        } else {
            envelopeLinear += releaseCoeff * (peak - envelopeLinear)
        }

        let envDB = 20.0 * log10f(max(envelopeLinear, 1e-6))
        let kneeWidth: Float = 4.0
        let over = envDB - thresholdDB

        let gainReductionDB: Float
        if over <= -0.5 * kneeWidth {
            gainReductionDB = 0.0
        } else if over >= 0.5 * kneeWidth {
            gainReductionDB = over * (1.0 - (1.0 / effRatio))
        } else {
            let x = over + 0.5 * kneeWidth
            gainReductionDB = ((x * x) / (2.0 * kneeWidth)) * (1.0 - (1.0 / effRatio))
        }

        let netGainDB = (makeupDB * effectiveIntensity) - gainReductionDB
        let gainLinear = powf(10.0, netGainDB / 20.0)
        return (left * gainLinear, right * gainLinear)
    }
}

// MARK: - 8. 2x Oversampled Anti-Aliased Asymmetric Saturator

/// Polyphase 2-branch allpass half-band filter for low-latency, zero-allocation 2x oversampling (>55 dB stopband rejection).
struct HalfBandPolyphase2x {
    // Classic 2nd-order per branch elliptic half-band allpass coefficients
    private static let a0Branch0: Float = 0.161758
    private static let a1Branch0: Float = 0.733029
    private static let a0Branch1: Float = 0.479401
    private static let a1Branch1: Float = 0.945350

    // Upsampler allpass states
    private var upB0S0: Float = 0, upB0S1: Float = 0
    private var upB1S0: Float = 0, upB1S1: Float = 0

    // Downsampler allpass states + 1-sample branch delay
    private var dnB0S0: Float = 0, dnB0S1: Float = 0
    private var dnB1S0: Float = 0, dnB1S1: Float = 0

    mutating func reset() {
        upB0S0 = 0; upB0S1 = 0; upB1S0 = 0; upB1S1 = 0
        dnB0S0 = 0; dnB0S1 = 0; dnB1S0 = 0; dnB1S1 = 0
    }

    @inline(__always)
    private static func allpass(input x: Float, coeff a: Float, state: inout Float) -> Float {
        let y = a * x + state
        state = x - a * y
        return y
    }

    @inline(__always)
    mutating func upsample(_ x: Float) -> (Float, Float) {
        var y0 = Self.allpass(input: x, coeff: Self.a0Branch0, state: &upB0S0)
        y0 = Self.allpass(input: y0, coeff: Self.a1Branch0, state: &upB0S1)

        var y1 = Self.allpass(input: x, coeff: Self.a0Branch1, state: &upB1S0)
        y1 = Self.allpass(input: y1, coeff: Self.a1Branch1, state: &upB1S1)
        return (y0, y1)
    }

    @inline(__always)
    mutating func downsample(_ x0: Float, _ x1: Float) -> Float {
        // Branch 0 processes newer sample x1; Branch 1 processes delayed sample x0
        var b0 = Self.allpass(input: x1, coeff: Self.a0Branch0, state: &dnB0S0)
        b0 = Self.allpass(input: b0, coeff: Self.a1Branch0, state: &dnB0S1)

        var b1 = Self.allpass(input: x0, coeff: Self.a0Branch1, state: &dnB1S0)
        b1 = Self.allpass(input: b1, coeff: Self.a1Branch1, state: &dnB1S1)

        return 0.5 * (b0 + b1)
    }
}

struct VintageSaturator {
    private var preTilt = InlineStereoBiquad()
    private var postTilt = InlineStereoBiquad()
    private var oversamplerL = HalfBandPolyphase2x()
    private var oversamplerR = HalfBandPolyphase2x()

    // 18 Hz 1st-order DC blocker state
    private var dcPrevInL: Float = 0.0
    private var dcPrevOutL: Float = 0.0
    private var dcPrevInR: Float = 0.0
    private var dcPrevOutR: Float = 0.0

    private var cachedTiltDB: Float = -999.0
    private var cachedSampleRate: Float = 0.0

    mutating func reset() {
        preTilt.resetState()
        postTilt.resetState()
        oversamplerL.reset()
        oversamplerR.reset()
        dcPrevInL = 0; dcPrevOutL = 0; dcPrevInR = 0; dcPrevOutR = 0
        cachedTiltDB = -999.0
        cachedSampleRate = 0.0
    }

    mutating func updateFiltersIfNeeded(sampleRate: Float, effectiveTiltDB: Float) {
        guard abs(effectiveTiltDB - cachedTiltDB) > 0.03 || abs(sampleRate - cachedSampleRate) > 0.5 else {
            return
        }
        cachedTiltDB = effectiveTiltDB
        cachedSampleRate = sampleRate

        if abs(effectiveTiltDB) < 0.02 {
            preTilt.setIdentity()
            postTilt.setIdentity()
        } else {
            // Upper-midrange diaphragm breakup pre-emphasis around 1,850 Hz
            let preSpec = VintageBiquadSpec(type: .peak, frequency: 1850.0, gainDB: effectiveTiltDB, q: 0.85)
            let postSpec = VintageBiquadSpec(type: .peak, frequency: 1850.0, gainDB: -0.62 * effectiveTiltDB, q: 0.85)
            preTilt.setCoefficients(VintageEffectConfiguration.biquadCoefficients(spec: preSpec, sampleRate: sampleRate))
            postTilt.setCoefficients(VintageEffectConfiguration.biquadCoefficients(spec: postSpec, sampleRate: sampleRate))
        }
    }

    @inline(__always)
    mutating func process(
        left: Float,
        right: Float,
        driveGain: Float,
        asymmetry: Float,
        wetMix: Float,
        dcPole: Float
    ) -> (Float, Float) {
        guard wetMix > 0.0005 && (driveGain > 1.002 || asymmetry > 0.002) else {
            return (left, right)
        }

        let (tiltedL, tiltedR) = preTilt.process(left: left, right: right)

        // 2x Upsample -> Monotonic asymmetric soft-clipper -> 2x Downsample
        let normFactor = max(0.35, tanhf(driveGain * 0.35) / 0.35)
        let (upL0, upL1) = oversamplerL.upsample(tiltedL)
        let shL0 = Self.shapeSample(upL0, drive: driveGain, asymmetry: asymmetry, norm: normFactor)
        let shL1 = Self.shapeSample(upL1, drive: driveGain, asymmetry: asymmetry, norm: normFactor)
        let downL = oversamplerL.downsample(shL0, shL1)

        let (upR0, upR1) = oversamplerR.upsample(tiltedR)
        let shR0 = Self.shapeSample(upR0, drive: driveGain, asymmetry: asymmetry, norm: normFactor)
        let shR1 = Self.shapeSample(upR1, drive: driveGain, asymmetry: asymmetry, norm: normFactor)
        let downR = oversamplerR.downsample(shR0, shR1)

        // Remove asymmetric even-harmonic DC offset
        let dcL = downL - dcPrevInL + (dcPole * dcPrevOutL)
        dcPrevInL = downL
        dcPrevOutL = dcL

        let dcR = downR - dcPrevInR + (dcPole * dcPrevOutR)
        dcPrevInR = downR
        dcPrevOutR = dcR

        let (deTiltedL, deTiltedR) = postTilt.process(left: dcL, right: dcR)

        let dryMix = 1.0 - wetMix
        return (
            (dryMix * left) + (wetMix * deTiltedL),
            (dryMix * right) + (wetMix * deTiltedR)
        )
    }

    /// Monotonic asymmetric soft clipper: `f(u) = u + asym * u^2 / (1 + |u|)` is strictly increasing for `|asym| < 1`,
    /// introducing authentic even (2nd) and odd (3rd, 5th) harmonics without wavefolding at high amplitudes.
    @inline(__always)
    private static func shapeSample(_ x: Float, drive: Float, asymmetry: Float, norm: Float) -> Float {
        let u = x * drive
        let biased = u + (asymmetry * (u * u) / (1.0 + abs(u)))
        return tanhf(biased) / norm
    }
}

// MARK: - 9. Multi-Modal Acoustic Horn, Bandwidth & Cabinet/Room Reflections

final class VintageColorationProcessor: @unchecked Sendable {
    private static let maxStages = VintageColorationFilterPlan.maxStages
    private static let maxReflectionSeconds: Double = 0.095

    // 12 inline biquad stages matching VintageColorationFilterPlan
    private var b0 = InlineStereoBiquad()
    private var b1 = InlineStereoBiquad()
    private var b2 = InlineStereoBiquad()
    private var b3 = InlineStereoBiquad()
    private var b4 = InlineStereoBiquad()
    private var b5 = InlineStereoBiquad()
    private var b6 = InlineStereoBiquad()
    private var b7 = InlineStereoBiquad()
    private var b8 = InlineStereoBiquad()
    private var b9 = InlineStereoBiquad()
    private var b10 = InlineStereoBiquad()
    private var b11 = InlineStereoBiquad()
    private var activeStageCount: Int = 0
    private var hasInitializedCoeffs: Bool = false

    // Preallocated stereo early-reflection & internal horn waveguide buffer
    private var reflectionCapacity: Int
    private var reflLeft: UnsafeMutablePointer<Float>
    private var reflRight: UnsafeMutablePointer<Float>
    private var reflWriteIdx: Int = 0
    private var hornDampL: Float = 0.0
    private var hornDampR: Float = 0.0
    private var roomDampL: Float = 0.0
    private var roomDampR: Float = 0.0

    init(maxSampleRate: Double = 192_000.0) {
        let cap = max(512, Int(ceil(maxSampleRate * Self.maxReflectionSeconds)) + 16)
        self.reflectionCapacity = cap
        self.reflLeft = .allocate(capacity: cap)
        self.reflRight = .allocate(capacity: cap)
        self.reflLeft.initialize(repeating: 0.0, count: cap)
        self.reflRight.initialize(repeating: 0.0, count: cap)
    }

    deinit {
        reflLeft.deinitialize(count: reflectionCapacity)
        reflRight.deinitialize(count: reflectionCapacity)
        reflLeft.deallocate()
        reflRight.deallocate()
    }

    func ensureCapacity(forSampleRate sampleRate: Double) {
        let required = max(512, Int(ceil(sampleRate * Self.maxReflectionSeconds)) + 16)
        guard required > reflectionCapacity else { return }
        reflLeft.deinitialize(count: reflectionCapacity)
        reflRight.deinitialize(count: reflectionCapacity)
        reflLeft.deallocate()
        reflRight.deallocate()

        reflectionCapacity = required
        reflLeft = .allocate(capacity: required)
        reflRight = .allocate(capacity: required)
        reflLeft.initialize(repeating: 0.0, count: required)
        reflRight.initialize(repeating: 0.0, count: required)
        reset()
    }

    func reset() {
        b0.resetState(); b1.resetState(); b2.resetState(); b3.resetState()
        b4.resetState(); b5.resetState(); b6.resetState(); b7.resetState()
        b8.resetState(); b9.resetState(); b10.resetState(); b11.resetState()
        hasInitializedCoeffs = false
        reflLeft.update(repeating: 0.0, count: reflectionCapacity)
        reflRight.update(repeating: 0.0, count: reflectionCapacity)
        reflWriteIdx = 0
        hornDampL = 0; hornDampR = 0
        roomDampL = 0; roomDampR = 0
    }

    func updateCoefficients(plan: VintageColorationFilterPlan, sampleRate: Float, snapImmediately: Bool) {
        activeStageCount = plan.count
        let alpha: Float = (snapImmediately || !hasInitializedCoeffs) ? 1.0 : 0.35
        hasInitializedCoeffs = true

        for idx in 0..<Self.maxStages {
            let coeffs: (b0: Float, b1: Float, b2: Float, a1: Float, a2: Float)
            if idx < plan.count {
                coeffs = VintageEffectConfiguration.biquadCoefficients(spec: plan[idx], sampleRate: sampleRate)
            } else {
                coeffs = (1.0, 0.0, 0.0, 0.0, 0.0)
            }
            updateStage(index: idx, coeffs: coeffs, alpha: alpha)
        }
    }

    @inline(__always)
    private func updateStage(
        index: Int,
        coeffs: (b0: Float, b1: Float, b2: Float, a1: Float, a2: Float),
        alpha: Float
    ) {
        switch index {
        case 0: if alpha >= 0.999 { b0.setCoefficients(coeffs) } else { b0.smoothTowards(coeffs, alpha: alpha) }
        case 1: if alpha >= 0.999 { b1.setCoefficients(coeffs) } else { b1.smoothTowards(coeffs, alpha: alpha) }
        case 2: if alpha >= 0.999 { b2.setCoefficients(coeffs) } else { b2.smoothTowards(coeffs, alpha: alpha) }
        case 3: if alpha >= 0.999 { b3.setCoefficients(coeffs) } else { b3.smoothTowards(coeffs, alpha: alpha) }
        case 4: if alpha >= 0.999 { b4.setCoefficients(coeffs) } else { b4.smoothTowards(coeffs, alpha: alpha) }
        case 5: if alpha >= 0.999 { b5.setCoefficients(coeffs) } else { b5.smoothTowards(coeffs, alpha: alpha) }
        case 6: if alpha >= 0.999 { b6.setCoefficients(coeffs) } else { b6.smoothTowards(coeffs, alpha: alpha) }
        case 7: if alpha >= 0.999 { b7.setCoefficients(coeffs) } else { b7.smoothTowards(coeffs, alpha: alpha) }
        case 8: if alpha >= 0.999 { b8.setCoefficients(coeffs) } else { b8.smoothTowards(coeffs, alpha: alpha) }
        case 9: if alpha >= 0.999 { b9.setCoefficients(coeffs) } else { b9.smoothTowards(coeffs, alpha: alpha) }
        case 10: if alpha >= 0.999 { b10.setCoefficients(coeffs) } else { b10.smoothTowards(coeffs, alpha: alpha) }
        default: if alpha >= 0.999 { b11.setCoefficients(coeffs) } else { b11.smoothTowards(coeffs, alpha: alpha) }
        }
    }

    @inline(__always)
    func processSample(
        left: Float,
        right: Float,
        sampleRate: Float,
        hornReflectionMix: Float,
        hornFundamentalHz: Float,
        roomAmount: Float,
        roomDecayMs: Float,
        stereoWidth: Float
    ) -> (Float, Float) {
        var yL = left
        var yR = right

        if activeStageCount > 0 { (yL, yR) = b0.process(left: yL, right: yR) }
        if activeStageCount > 1 { (yL, yR) = b1.process(left: yL, right: yR) }
        if activeStageCount > 2 { (yL, yR) = b2.process(left: yL, right: yR) }
        if activeStageCount > 3 { (yL, yR) = b3.process(left: yL, right: yR) }
        if activeStageCount > 4 { (yL, yR) = b4.process(left: yL, right: yR) }
        if activeStageCount > 5 { (yL, yR) = b5.process(left: yL, right: yR) }
        if activeStageCount > 6 { (yL, yR) = b6.process(left: yL, right: yR) }
        if activeStageCount > 7 { (yL, yR) = b7.process(left: yL, right: yR) }
        if activeStageCount > 8 { (yL, yR) = b8.process(left: yL, right: yR) }
        if activeStageCount > 9 { (yL, yR) = b9.process(left: yL, right: yR) }
        if activeStageCount > 10 { (yL, yR) = b10.process(left: yL, right: yR) }
        if activeStageCount > 11 { (yL, yR) = b11.process(left: yL, right: yR) }

        // Write coloration output (+ tiny horn throat feedback) into preallocated reflection delay buffer
        var outL = yL
        var outR = yR

        if hornReflectionMix > 0.001 || roomAmount > 0.001 {
            // Short internal horn throat/flare acoustic reflections (~1.85 ms and ~3.45 ms scaled inversely with hornFundamental)
            let hornScale = min(max(1500.0 / max(hornFundamentalHz, 650.0), 0.55), 1.65)
            var hornRefL: Float = 0.0
            var hornRefR: Float = 0.0

            if hornReflectionMix > 0.001 {
                let d1 = min(reflectionCapacity - 4, max(2, Int(0.00185 * hornScale * sampleRate)))
                let d2 = min(reflectionCapacity - 4, max(4, Int(0.00342 * hornScale * sampleRate)))
                let idx1 = (reflWriteIdx - d1 + reflectionCapacity) % reflectionCapacity
                let idx2 = (reflWriteIdx - d2 + reflectionCapacity) % reflectionCapacity

                let rawH1L = (0.68 * reflLeft[idx1]) - (0.42 * reflLeft[idx2])
                let rawH1R = (0.68 * reflRight[idx1]) - (0.42 * reflRight[idx2])
                let dampAlpha = min(0.65, (2.0 * Float.pi * 2900.0) / sampleRate)
                hornDampL += dampAlpha * (rawH1L - hornDampL)
                hornDampR += dampAlpha * (rawH1R - hornDampR)
                hornRefL = hornDampL * hornReflectionMix
                hornRefR = hornDampR * hornReflectionMix
            }

            reflLeft[reflWriteIdx] = yL + (0.18 * hornRefL)
            reflRight[reflWriteIdx] = yR + (0.18 * hornRefR)

            outL += hornRefL
            outR += hornRefR

            // Optional cabinet / parlour early reflections (4 prime-spaced taps up to roomDecayMs)
            if roomAmount > 0.001 {
                let spanSec = min(0.085, max(0.010, roomDecayMs * 0.001))
                let t1 = min(reflectionCapacity - 4, max(4, Int(spanSec * 0.24 * sampleRate)))
                let t2 = min(reflectionCapacity - 4, max(6, Int(spanSec * 0.47 * sampleRate)))
                let t3 = min(reflectionCapacity - 4, max(8, Int(spanSec * 0.71 * sampleRate)))
                let t4 = min(reflectionCapacity - 4, max(10, Int(spanSec * 0.98 * sampleRate)))

                let i1 = (reflWriteIdx - t1 + reflectionCapacity) % reflectionCapacity
                let i2 = (reflWriteIdx - t2 + reflectionCapacity) % reflectionCapacity
                let i3 = (reflWriteIdx - t3 + reflectionCapacity) % reflectionCapacity
                let i4 = (reflWriteIdx - t4 + reflectionCapacity) % reflectionCapacity

                let earlyL = (0.44 * reflLeft[i1]) - (0.31 * reflRight[i2]) + (0.22 * reflLeft[i3]) - (0.14 * reflRight[i4])
                let earlyR = (0.44 * reflRight[i1]) - (0.31 * reflLeft[i2]) + (0.22 * reflRight[i3]) - (0.14 * reflLeft[i4])

                let roomAlpha = min(0.55, (2.0 * Float.pi * 2400.0) / sampleRate)
                roomDampL += roomAlpha * (earlyL - roomDampL)
                roomDampR += roomAlpha * (earlyR - roomDampR)

                if stereoWidth <= 0.001 {
                    let monoEarly = 0.5 * (roomDampL + roomDampR) * roomAmount
                    outL += monoEarly
                    outR += monoEarly
                } else {
                    let monoEarly = 0.5 * (roomDampL + roomDampR)
                    let sideEarly = 0.5 * (roomDampL - roomDampR) * stereoWidth
                    outL += (monoEarly + sideEarly) * roomAmount
                    outR += (monoEarly - sideEarly) * roomAmount
                }
            }

            reflWriteIdx += 1
            if reflWriteIdx >= reflectionCapacity {
                reflWriteIdx = 0
            }
        }

        return (outL, outR)
    }
}

// MARK: - Top-Level Real-Time Vintage Audio Processor

/// Modular, real-time-safe vintage audio emulation engine.
/// Preallocates all delay lines and state buffers during initialization so `process(left:right:frameCount:)`
/// performs zero heap allocations, zero locks, zero file I/O, and zero Objective-C messaging.
public final class VintageAudioProcessor: @unchecked Sendable {
    private let configBox: VintageConfigTransferBox
    private var sampleRate: Float
    private var rng: VintagePRNG
    private let initialSeed: UInt64

    // Modular DSP stages
    private var noiseEnvelope = VintageNoiseEnvelope()
    private let pitchModulator: VintagePitchModulator
    private var scratchGenerator = VintageScratchGenerator()
    private var surfaceNoiseGenerator = VintageSurfaceNoiseGenerator()
    private var transientGenerator = VintageTransientGenerator()
    private var rumbleGenerator = VintageRumbleGenerator()
    private var humGenerator = VintageHumGenerator()
    private var compressor = VintageCompressor()
    private var saturator = VintageSaturator()
    private let colorationProcessor: VintageColorationProcessor

    // Smoothed macro parameters (guaranteeing click-free preset switches, bypass toggles, and slider drags)
    private var smoothedEnableMix: Float = 0.0
    private var smoothedIntensity: Float = 0.0
    private var lastFilterUpdateIntensity: Float = -1.0
    private var lastFilterConfig: VintageEffectConfiguration = .disabled
    private var controlSampleCounter: Int = 0
    private var wasDormant: Bool = true
    private var renderConfiguration: VintageEffectConfiguration = .disabled

    public init(
        sampleRate: Float = 48_000.0,
        initialConfiguration: VintageEffectConfiguration = .disabled,
        seed: UInt64 = 0x5350_4541_4B45_5252
    ) {
        let safeRate = max(8_000.0, sampleRate)
        self.sampleRate = safeRate
        self.initialSeed = seed
        self.rng = VintagePRNG(seed: seed)

        var sanitized = initialConfiguration
        sanitized.sanitize()
        self.configBox = VintageConfigTransferBox(initial: sanitized)
        self.renderConfiguration = sanitized

        let maxPreallocRate = max(192_000.0, Double(safeRate))
        self.pitchModulator = VintagePitchModulator(maxSampleRate: maxPreallocRate)
        self.colorationProcessor = VintageColorationProcessor(maxSampleRate: maxPreallocRate)

        let active = sanitized.isEffectivelyActive
        self.smoothedEnableMix = active ? 1.0 : 0.0
        self.smoothedIntensity = active ? sanitized.intensity : 0.0
        self.wasDormant = !active
        self.noiseEnvelope.reset(behaviour: sanitized.noiseBehaviour)

        if active {
            var activeCfg = sanitized
            activeCfg.isEnabled = true
            let plan = activeCfg.colorationFilterPlan(sampleRate: safeRate, effectiveIntensity: sanitized.intensity)
            colorationProcessor.updateCoefficients(plan: plan, sampleRate: safeRate, snapImmediately: true)
            lastFilterConfig = sanitized
            lastFilterUpdateIntensity = sanitized.intensity
        }
    }

    /// Updates the active vintage configuration from any control/UI thread (lock-free on the audio thread).
    public func setConfiguration(_ configuration: VintageEffectConfiguration) {
        configBox.store(configuration)
    }

    /// Reads the latest configuration snapshot.
    public var currentConfiguration: VintageEffectConfiguration {
        configBox.load()
    }

    /// Updates sample rate (call from non-real-time setup / rebuild path when hardware sample rate changes).
    public func updateSampleRate(_ newSampleRate: Float) {
        let safeRate = max(8_000.0, newSampleRate)
        guard abs(safeRate - sampleRate) > 0.5 else { return }
        sampleRate = safeRate
        pitchModulator.ensureCapacity(forSampleRate: Double(safeRate))
        colorationProcessor.ensureCapacity(forSampleRate: Double(safeRate))
        resetState()
    }

    /// Resets all DSP states and reseeds the deterministic PRNG.
    public func resetState(reseed: Bool = true) {
        if reseed {
            rng = VintagePRNG(seed: initialSeed)
        }
        let cfg = configBox.load()
        noiseEnvelope.reset(behaviour: cfg.noiseBehaviour)
        pitchModulator.reset()
        scratchGenerator.reset()
        surfaceNoiseGenerator.reset()
        transientGenerator.reset()
        rumbleGenerator.reset()
        humGenerator.reset()
        compressor.reset()
        saturator.reset()
        colorationProcessor.reset()

        let active = cfg.isEffectivelyActive
        smoothedEnableMix = active ? 1.0 : 0.0
        smoothedIntensity = active ? cfg.intensity : 0.0
        lastFilterUpdateIntensity = -1.0
        controlSampleCounter = 0
        wasDormant = !active
    }

    /// Real-time stereo in-place processing entry point.
    /// Zero allocations, zero locks, zero I/O. Immediately returns with zero sample work when disabled and faded out.
    public func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frameCount: Int
    ) {
        guard frameCount > 0 else { return }

        if let snapshot = configBox.tryLoad() { renderConfiguration = snapshot }
        let cfg = renderConfiguration
        let targetActive = cfg.isEffectivelyActive

        // Fast zero-work exit when disabled/0%-intensity and crossfade envelope has settled
        if !targetActive && smoothedEnableMix <= 1e-5 && smoothedIntensity <= 1e-5 {
            if !wasDormant {
                clearRealtimeStates(behaviour: cfg.noiseBehaviour)
                wasDormant = true
            }
            return
        }

        if wasDormant && targetActive {
            wasDormant = false
            noiseEnvelope.reset(behaviour: cfg.noiseBehaviour)
            var activeCfg = cfg
            activeCfg.isEnabled = true
            let initIntensity = max(0.01, cfg.intensity)
            let plan = activeCfg.colorationFilterPlan(sampleRate: sampleRate, effectiveIntensity: initIntensity)
            colorationProcessor.updateCoefficients(plan: plan, sampleRate: sampleRate, snapImmediately: true)
            lastFilterConfig = cfg
            lastFilterUpdateIntensity = initIntensity
        }

        let fs = sampleRate
        let enableSmoothAlpha = 1.0 - expf(-1.0 / max(1.0, 0.014 * fs))
        let intensitySmoothAlpha = 1.0 - expf(-1.0 / max(1.0, 0.022 * fs))

        // Precompute block-invariant rates & time constants from current config
        let silenceThresholdLin = Self.dbToLinearWithFloor(cfg.silenceThresholdDB, floorDB: -90.0)
        let silenceHoldSamples = max(0, Int(cfg.silenceHoldMs * 0.001 * fs))
        let gateAttackCoeff = 1.0 - expf(-1.0 / max(1.0, 0.025 * fs))
        let gateReleaseCoeff = 1.0 - expf(-1.0 / max(1.0, (cfg.silenceReleaseMs * 0.001) * fs))
        let detAttackCoeff = 1.0 - expf(-1.0 / max(1.0, 0.004 * fs))
        let detReleaseCoeff = 1.0 - expf(-1.0 / max(1.0, 0.075 * fs))

        let compAttackCoeff = 1.0 - expf(-1.0 / max(1.0, (cfg.compressionAttackMs * 0.001) * fs))
        let compReleaseCoeff = 1.0 - expf(-1.0 / max(1.0, (cfg.compressionReleaseMs * 0.001) * fs))
        let dcBlockerPole = max(0.95, 1.0 - ((2.0 * Float.pi * 18.0) / fs))

        let baseScratchGain = Self.dbToLinearWithFloor(cfg.scratchLevelDB)
        let baseSurfaceGain = Self.dbToLinearWithFloor(cfg.surfaceNoiseLevelDB)
        let baseCrackleGain = Self.dbToLinearWithFloor(cfg.crackleLevelDB)
        let baseClickGain = Self.dbToLinearWithFloor(cfg.dustClickLevelDB)
        let baseRumbleGain = Self.dbToLinearWithFloor(cfg.rumbleLevelDB)
        let baseHumGain = cfg.humEnabled ? Self.dbToLinearWithFloor(cfg.humLevelDB) : 0.0

        let routesNoiseThroughColoration = cfg.medium.routesSurfaceNoiseThroughColoration
        let targetEnable: Float = targetActive ? 1.0 : 0.0
        let targetIntensity: Float = cfg.isEnabled ? cfg.intensity : 0.0

        var activeCfgForPlan = cfg
        activeCfgForPlan.isEnabled = true

        for frame in 0..<frameCount {
            let dryL = Self.sanitizeInput(left[frame])
            let dryR = Self.sanitizeInput(right[frame])

            smoothedEnableMix += enableSmoothAlpha * (targetEnable - smoothedEnableMix)
            smoothedIntensity += intensitySmoothAlpha * (targetIntensity - smoothedIntensity)
            let effI = min(max(smoothedIntensity, 0.0), 2.0)

            // Update coloration & saturation tilt biquad coefficients on a sample-counted cadence
            // (independent of callback boundaries for exact callback-size invariance)
            if controlSampleCounter <= 0 {
                controlSampleCounter = 32
                let configChanged = (cfg != lastFilterConfig)
                if configChanged || abs(effI - lastFilterUpdateIntensity) > 0.0015 {
                    let plan = activeCfgForPlan.colorationFilterPlan(sampleRate: fs, effectiveIntensity: max(effI, 0.001))
                    colorationProcessor.updateCoefficients(plan: plan, sampleRate: fs, snapImmediately: false)
                    lastFilterConfig = cfg
                    lastFilterUpdateIntensity = effI
                }
                saturator.updateFiltersIfNeeded(sampleRate: fs, effectiveTiltDB: cfg.distortionTiltDB * effI)
            }
            controlSampleCounter -= 1

            // 1. Programme Silence / Noise Activity Gate (measured on clean input before noise addition)
            let noiseGate = noiseEnvelope.process(
                inputLeft: dryL,
                inputRight: dryR,
                behaviour: cfg.noiseBehaviour,
                thresholdLinear: silenceThresholdLin,
                holdSamples: silenceHoldSamples,
                attackCoeff: gateAttackCoeff,
                releaseCoeff: gateReleaseCoeff,
                detectorAttackCoeff: detAttackCoeff,
                detectorReleaseCoeff: detReleaseCoeff
            )

            // 2. Mid-Side Stereo Width & Channel Imbalance
            let effStereoWidth = max(0.0, 1.0 + effI * (cfg.stereoWidth - 1.0))
            let mid = 0.5 * (dryL + dryR)
            let side = 0.5 * (dryL - dryR) * effStereoWidth
            let imbDB = cfg.channelImbalanceDB * effI
            let imbGainL = (abs(imbDB) > 0.005) ? powf(10.0, (0.5 * imbDB) / 20.0) : 1.0
            let imbGainR = (abs(imbDB) > 0.005) ? powf(10.0, (-0.5 * imbDB) / 20.0) : 1.0

            var sigL = (mid + side) * imbGainL
            var sigR = (mid - side) * imbGainR

            // 3. Wow, Flutter & Irregular Rotational Speed Variation
            let (modL, modR, speedRatio) = pitchModulator.processSample(
                left: sigL,
                right: sigR,
                sampleRate: fs,
                wowRateHz: cfg.wowRateHz,
                wowDepthCents: cfg.wowDepthCents * effI,
                flutterRateHz: cfg.flutterRateHz,
                flutterDepthCents: cfg.flutterDepthCents * effI,
                irregularDepth: cfg.irregularSpeedDepth * effI,
                rng: &rng
            )
            sigL = modL
            sigR = modR

            // 4. Rotational Phase, Periodic Scratches, Surface Noise, Crackle/Clicks & Mechanical Rumble
            let noiseIntensityGain = effI * noiseGate
            let (scratchMono, rotPhase) = scratchGenerator.processSample(
                sampleRate: fs,
                rpm: cfg.rpm,
                speedRatio: speedRatio,
                scratchCount: cfg.scratchCount,
                scratchLinearGain: baseScratchGain * noiseIntensityGain,
                rng: &rng
            )

            let (surfL, surfR) = surfaceNoiseGenerator.processSample(
                sampleRate: fs,
                medium: cfg.medium,
                rotationalPhase: rotPhase,
                rpm: cfg.rpm,
                linearGain: baseSurfaceGain * noiseIntensityGain,
                stereoWidth: effStereoWidth,
                rng: &rng
            )

            let (transL, transR) = transientGenerator.processSample(
                sampleRate: fs,
                crackleDensityPerSec: cfg.crackleDensityPerSecond * effI,
                crackleLinearGain: baseCrackleGain * noiseIntensityGain,
                clickDensityPerSec: cfg.dustClickDensityPerSecond * effI,
                clickLinearGain: baseClickGain * noiseIntensityGain,
                stereoWidth: effStereoWidth,
                rng: &rng
            )

            let rumbleMono = rumbleGenerator.processSample(
                sampleRate: fs,
                rpm: cfg.rpm,
                linearGain: baseRumbleGain * noiseIntensityGain,
                rng: &rng
            )

            if routesNoiseThroughColoration {
                // Groove & broadcast imperfections excite the transducer saturation and acoustic horn/speaker coloration
                sigL += scratchMono + surfL + transL
                sigR += scratchMono + surfR + transR
            } else {
                sigL += scratchMono + transL
                sigR += scratchMono + transR
            }

            // 5. Vintage Dynamic Compression
            (sigL, sigR) = compressor.process(
                left: sigL,
                right: sigR,
                enabled: cfg.compressionEnabled,
                effectiveIntensity: effI,
                thresholdDB: cfg.compressionThresholdDB,
                ratio: cfg.compressionRatio,
                attackCoeff: compAttackCoeff,
                releaseCoeff: compReleaseCoeff,
                makeupDB: cfg.compressionMakeupDB
            )

            // 6. 2x Oversampled Asymmetric Saturation & Frequency-Dependent Breakup
            let driveLinear = powf(10.0, (cfg.saturationDriveDB * effI) / 20.0)
            (sigL, sigR) = saturator.process(
                left: sigL,
                right: sigR,
                driveGain: driveLinear,
                asymmetry: cfg.saturationAsymmetry * effI,
                wetMix: min(1.0, cfg.saturationMix * effI),
                dcPole: dcBlockerPole
            )

            // 7. Cascaded Bandwidth Filtering, Multi-Modal Acoustic Horn & Horn/Room Reflections
            (sigL, sigR) = colorationProcessor.processSample(
                left: sigL,
                right: sigR,
                sampleRate: fs,
                hornReflectionMix: cfg.hornReflectionMix * effI,
                hornFundamentalHz: cfg.hornFundamentalHz,
                roomAmount: cfg.roomResonanceAmount * effI,
                roomDecayMs: cfg.roomDecayMs,
                stereoWidth: effStereoWidth
            )

            // 8. Post-Coloration Mechanical Rumble, Tape Hiss & Mains Electrical Hum
            // Rumble sits at mechanical chassis output (attenuated gently when horn-only acoustic medium is active)
            let postRumbleScale: Float = (cfg.medium == .waxCylinder || cfg.medium == .acousticGramophone) ? 0.45 : 1.0
            sigL += rumbleMono * postRumbleScale
            sigR += rumbleMono * postRumbleScale

            if !routesNoiseThroughColoration {
                sigL += surfL
                sigR += surfR
            }

            let humMono = humGenerator.processSample(
                sampleRate: fs,
                enabled: cfg.humEnabled,
                frequencyHz: cfg.humFrequencyHz,
                harmonics: cfg.humHarmonics,
                linearGain: baseHumGain * noiseIntensityGain
            )
            sigL += humMono
            sigR += humMono

            // 9. Output Level Compensation & Smooth Enable/Disable Crossfade
            let outCompGain = powf(10.0, (cfg.outputCompensationDB * effI) / 20.0)
            sigL *= outCompGain
            sigR *= outCompGain

            let mix = min(max(smoothedEnableMix, 0.0), 1.0)
            let finalL = (mix >= 0.9999) ? sigL : ((1.0 - mix) * dryL + mix * sigL)
            let finalR = (mix >= 0.9999) ? sigR : ((1.0 - mix) * dryR + mix * sigR)

            left[frame] = Self.sanitizeOutput(finalL)
            right[frame] = Self.sanitizeOutput(finalR)
        }
    }

    /// Convenience helper for offline testing and unit tests using Swift arrays.
    public func processForTesting(left: [Float], right: [Float]) -> (left: [Float], right: [Float]) {
        precondition(left.count == right.count, "Left and right channel lengths must match")
        var outL = left
        var outR = right
        let count = outL.count
        guard count > 0 else { return (outL, outR) }
        outL.withUnsafeMutableBufferPointer { lBuf in
            outR.withUnsafeMutableBufferPointer { rBuf in
                process(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: count)
            }
        }
        return (outL, outR)
    }

    private func clearRealtimeStates(behaviour: VintageNoiseBehaviour) {
        noiseEnvelope.reset(behaviour: behaviour)
        pitchModulator.reset()
        scratchGenerator.reset()
        surfaceNoiseGenerator.reset()
        transientGenerator.reset()
        rumbleGenerator.reset()
        humGenerator.reset()
        compressor.reset()
        saturator.reset()
        colorationProcessor.reset()
        smoothedEnableMix = 0.0
        smoothedIntensity = 0.0
        lastFilterUpdateIntensity = -1.0
        controlSampleCounter = 0
    }

    @inline(__always)
    private static func dbToLinearWithFloor(_ db: Float, floorDB: Float = VintageEffectConfiguration.silenceFloorDB) -> Float {
        guard db > floorDB + 0.05 else { return 0.0 }
        return powf(10.0, db / 20.0)
    }

    @inline(__always)
    private static func sanitizeInput(_ x: Float) -> Float {
        guard x.isFinite else { return 0.0 }
        return abs(x) < 1e-24 ? 0.0 : x
    }

    /// Prevents NaN/Inf/denormals and applies a soft high-headroom safety ceiling (+12 dBFS max)
    /// while leaving normal 0 dBFS peak management to the downstream `OutputLimiter`.
    @inline(__always)
    private static func sanitizeOutput(_ x: Float) -> Float {
        guard x.isFinite else { return 0.0 }
        if abs(x) < 1e-24 { return 0.0 }
        let knee: Float = 2.5
        if abs(x) <= knee { return x }
        let sign: Float = x >= 0 ? 1.0 : -1.0
        let excess = abs(x) - knee
        return sign * (knee + 1.48 * tanhf(excess / 1.48))
    }
}
