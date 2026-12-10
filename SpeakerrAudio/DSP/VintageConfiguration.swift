import Foundation

// MARK: - Playback Medium & Enums

/// Historical playback medium represented by the vintage DSP engine.
/// Models creative physical characteristics of each era's transducer and medium.
public enum VintagePlaybackMedium: String, CaseIterable, Codable, Identifiable, Sendable {
    case waxCylinder
    case acousticGramophone
    case shellacElectric
    case amRadio
    case jukebox45
    case vinylLP
    case cassetteTape

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .waxCylinder: return "Wax Cylinder Phonograph"
        case .acousticGramophone: return "Acoustic Horn Gramophone"
        case .shellacElectric: return "Electric Pickup Shellac (78 RPM)"
        case .amRadio: return "AM Tube Broadcast Receiver"
        case .jukebox45: return "45 RPM Tube Jukebox"
        case .vinylLP: return "33⅓ RPM Stereo Vinyl"
        case .cassetteTape: return "Compact Cassette Tape"
        }
    }

    /// True when physical disc/cylinder wear conditions (Mint/Played/Worn/Thrashed) apply.
    public var supportsRecordCondition: Bool {
        switch self {
        case .waxCylinder, .acousticGramophone, .shellacElectric, .jukebox45, .vinylLP:
            return true
        case .amRadio, .cassetteTape:
            return false
        }
    }

    /// True when rotational disc/cylinder mechanics (RPM, periodic scratches) apply.
    public var isRotationalGrooveMedium: Bool {
        supportsRecordCondition
    }

    /// True when groove imperfections should resonate through the horn/transducer coloration stage.
    public var routesSurfaceNoiseThroughColoration: Bool {
        switch self {
        case .waxCylinder, .acousticGramophone, .shellacElectric, .jukebox45, .vinylLP:
            return true
        case .amRadio:
            return true
        case .cassetteTape:
            return false
        }
    }
}

/// Physical wear state for groove-based records and cylinders.
public enum VintageRecordCondition: String, CaseIterable, Codable, Identifiable, Sendable {
    case mint = "Mint"
    case played = "Played"
    case worn = "Worn"
    case thrashed = "Thrashed"

    public var id: String { rawValue }

    public var descriptionText: String {
        switch self {
        case .mint: return "Minimal groove wear, low dust, no deep scratches"
        case .played: return "Light surface wear, occasional dust clicks"
        case .worn: return "Prominent surface hiss, regular crackle, audible revolution scratch"
        case .thrashed: return "Heavy groove abrasion, dense crackle, multiple deep scratches and warp"
        }
    }
}

/// Controls how generated noise behaves when programme audio pauses or stops.
public enum VintageNoiseBehaviour: String, CaseIterable, Codable, Identifiable, Sendable {
    case whenAudioPresent
    case alwaysActive

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .whenAudioPresent: return "When Audio Is Playing"
        case .alwaysActive: return "Always Active"
        }
    }
}

// MARK: - Built-in Vintage Presets

/// Built-in historical audio emulation presets.
/// Note: Parameters are creative acoustic/mechanical models rather than empirical measurements of a specific unit.
public enum VintagePreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case waxCylinder1900s = "1900s Wax Cylinder"
    case acousticGramophone1920s = "1920s Acoustic Gramophone"
    case shellacRecord1930s = "1930s Shellac Record"
    case amRadio1940s = "1940s AM Radio"
    case jukebox1950s = "1950s Jukebox"
    case vinyl1970s = "1970s Vinyl"
    case cassette1980s = "1980s Cassette"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .waxCylinder1900s:
            return "Mono • ~350–2,500 Hz • Narrow horn, heavy wax roar & speed drift"
        case .acousticGramophone1920s:
            return "Mono • ~300–3,500 Hz • Pronounced acoustic horn, 78 RPM worn shellac"
        case .shellacRecord1930s:
            return "Mono • ~150–5,000 Hz • Early electric pickup, shellac crackle & warm tube drive"
        case .amRadio1940s:
            return "Mono • ~200–4,000 Hz • Broadcast compression, heterodyne bandpass & RF static"
        case .jukebox1950s:
            return "Near-mono • ~100–7,000 Hz • Warm cabinet resonance, 45 RPM vinyl & tube push"
        case .vinyl1970s:
            return "Stereo • Full-range warmth • Light phono saturation, gentle 33⅓ RPM dust"
        case .cassette1980s:
            return "Narrowed stereo • Tape head-bump, rolled-off highs, tape hiss & capstan flutter"
        }
    }

    public var configuration: VintageEffectConfiguration {
        switch self {
        case .waxCylinder1900s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .waxCylinder,
                recordCondition: .worn,
                intensity: 1.0,
                stereoWidth: 0.0,
                channelImbalanceDB: 0.0,
                highPassHz: 360.0,
                highPassOrder: 4,
                lowPassHz: 2450.0,
                lowPassOrder: 4,
                lowShelfHz: 280.0,
                lowShelfDB: -3.5,
                highShelfHz: 1900.0,
                highShelfDB: -5.0,
                hornResonanceAmount: 0.96,
                hornFundamentalHz: 1360.0,
                hornReflectionMix: 0.28,
                roomResonanceAmount: 0.12,
                roomDecayMs: 24.0,
                wowRateHz: 2.0,
                wowDepthCents: 30.0,
                flutterRateHz: 11.5,
                flutterDepthCents: 10.5,
                irregularSpeedDepth: 0.62,
                rpm: 120.0,
                scratchCount: 2,
                scratchLevelDB: -17.0,
                surfaceNoiseLevelDB: -22.5,
                crackleDensityPerSecond: 68.0,
                crackleLevelDB: -21.0,
                dustClickDensityPerSecond: 8.5,
                dustClickLevelDB: -16.5,
                rumbleLevelDB: -32.0,
                humEnabled: false,
                humFrequencyHz: 60.0,
                humLevelDB: -60.0,
                humHarmonics: 0.35,
                saturationDriveDB: 11.5,
                saturationMix: 0.94,
                saturationAsymmetry: 0.38,
                distortionTiltDB: 6.5,
                compressionEnabled: true,
                compressionThresholdDB: -21.0,
                compressionRatio: 4.5,
                compressionAttackMs: 4.0,
                compressionReleaseMs: 95.0,
                compressionMakeupDB: 4.0,
                outputCompensationDB: 4.2,
                noiseBehaviour: .whenAudioPresent
            )

        case .acousticGramophone1920s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .acousticGramophone,
                recordCondition: .worn,
                intensity: 1.0,
                stereoWidth: 0.0,
                channelImbalanceDB: 0.0,
                highPassHz: 300.0,
                highPassOrder: 4,
                lowPassHz: 3500.0,
                lowPassOrder: 4,
                lowShelfHz: 320.0,
                lowShelfDB: -2.5,
                highShelfHz: 2400.0,
                highShelfDB: -4.0,
                hornResonanceAmount: 0.90,
                hornFundamentalHz: 1500.0,
                hornReflectionMix: 0.23,
                roomResonanceAmount: 0.15,
                roomDecayMs: 28.0,
                wowRateHz: 1.30,
                wowDepthCents: 19.0,
                flutterRateHz: 8.8,
                flutterDepthCents: 5.5,
                irregularSpeedDepth: 0.30,
                rpm: 78.26,
                scratchCount: 2,
                scratchLevelDB: -17.5,
                surfaceNoiseLevelDB: -25.5,
                crackleDensityPerSecond: 58.0,
                crackleLevelDB: -21.5,
                dustClickDensityPerSecond: 6.5,
                dustClickLevelDB: -16.5,
                rumbleLevelDB: -35.0,
                humEnabled: false,
                humFrequencyHz: 50.0,
                humLevelDB: -60.0,
                humHarmonics: 0.30,
                saturationDriveDB: 9.0,
                saturationMix: 0.90,
                saturationAsymmetry: 0.32,
                distortionTiltDB: 5.5,
                compressionEnabled: true,
                compressionThresholdDB: -19.0,
                compressionRatio: 3.6,
                compressionAttackMs: 5.5,
                compressionReleaseMs: 110.0,
                compressionMakeupDB: 3.2,
                outputCompensationDB: 3.5,
                noiseBehaviour: .whenAudioPresent
            )

        case .shellacRecord1930s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .shellacElectric,
                recordCondition: .worn,
                intensity: 1.0,
                stereoWidth: 0.0,
                channelImbalanceDB: 0.0,
                highPassHz: 150.0,
                highPassOrder: 4,
                lowPassHz: 5000.0,
                lowPassOrder: 4,
                lowShelfHz: 200.0,
                lowShelfDB: 1.0,
                highShelfHz: 3400.0,
                highShelfDB: -3.0,
                hornResonanceAmount: 0.45,
                hornFundamentalHz: 1300.0,
                hornReflectionMix: 0.10,
                roomResonanceAmount: 0.18,
                roomDecayMs: 32.0,
                wowRateHz: 1.30,
                wowDepthCents: 12.5,
                flutterRateHz: 7.5,
                flutterDepthCents: 4.0,
                irregularSpeedDepth: 0.20,
                rpm: 78.26,
                scratchCount: 1,
                scratchLevelDB: -22.0,
                surfaceNoiseLevelDB: -28.5,
                crackleDensityPerSecond: 44.0,
                crackleLevelDB: -24.0,
                dustClickDensityPerSecond: 4.8,
                dustClickLevelDB: -19.5,
                rumbleLevelDB: -37.0,
                humEnabled: false,
                humFrequencyHz: 50.0,
                humLevelDB: -47.0,
                humHarmonics: 0.40,
                saturationDriveDB: 6.0,
                saturationMix: 0.80,
                saturationAsymmetry: 0.22,
                distortionTiltDB: 3.8,
                compressionEnabled: true,
                compressionThresholdDB: -18.0,
                compressionRatio: 2.8,
                compressionAttackMs: 8.0,
                compressionReleaseMs: 125.0,
                compressionMakeupDB: 2.2,
                outputCompensationDB: 2.0,
                noiseBehaviour: .whenAudioPresent
            )

        case .amRadio1940s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .amRadio,
                recordCondition: .played,
                intensity: 1.0,
                stereoWidth: 0.0,
                channelImbalanceDB: 0.0,
                highPassHz: 200.0,
                highPassOrder: 4,
                lowPassHz: 4000.0,
                lowPassOrder: 4,
                lowShelfHz: 250.0,
                lowShelfDB: -2.0,
                highShelfHz: 2600.0,
                highShelfDB: -3.5,
                hornResonanceAmount: 0.52,
                hornFundamentalHz: 1180.0,
                hornReflectionMix: 0.08,
                roomResonanceAmount: 0.14,
                roomDecayMs: 22.0,
                wowRateHz: 0.45,
                wowDepthCents: 0.0,
                flutterRateHz: 6.0,
                flutterDepthCents: 0.0,
                irregularSpeedDepth: 0.0,
                rpm: 0.0,
                scratchCount: 0,
                scratchLevelDB: -60.0,
                surfaceNoiseLevelDB: -30.5,
                crackleDensityPerSecond: 14.0,
                crackleLevelDB: -30.0,
                dustClickDensityPerSecond: 1.2,
                dustClickLevelDB: -27.0,
                rumbleLevelDB: -60.0,
                humEnabled: true,
                humFrequencyHz: 60.0,
                humLevelDB: -45.0,
                humHarmonics: 0.55,
                saturationDriveDB: 6.5,
                saturationMix: 0.82,
                saturationAsymmetry: 0.26,
                distortionTiltDB: 4.5,
                compressionEnabled: true,
                compressionThresholdDB: -22.0,
                compressionRatio: 5.5,
                compressionAttackMs: 3.5,
                compressionReleaseMs: 150.0,
                compressionMakeupDB: 4.5,
                outputCompensationDB: 2.2,
                noiseBehaviour: .whenAudioPresent
            )

        case .jukebox1950s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .jukebox45,
                recordCondition: .played,
                intensity: 1.0,
                stereoWidth: 0.15,
                channelImbalanceDB: 0.0,
                highPassHz: 95.0,
                highPassOrder: 2,
                lowPassHz: 7000.0,
                lowPassOrder: 4,
                lowShelfHz: 130.0,
                lowShelfDB: 4.2,
                highShelfHz: 4800.0,
                highShelfDB: -2.5,
                hornResonanceAmount: 0.30,
                hornFundamentalHz: 980.0,
                hornReflectionMix: 0.06,
                roomResonanceAmount: 0.28,
                roomDecayMs: 38.0,
                wowRateHz: 0.75,
                wowDepthCents: 8.5,
                flutterRateHz: 6.8,
                flutterDepthCents: 2.8,
                irregularSpeedDepth: 0.14,
                rpm: 45.0,
                scratchCount: 1,
                scratchLevelDB: -28.0,
                surfaceNoiseLevelDB: -35.0,
                crackleDensityPerSecond: 20.0,
                crackleLevelDB: -29.0,
                dustClickDensityPerSecond: 2.8,
                dustClickLevelDB: -22.0,
                rumbleLevelDB: -37.0,
                humEnabled: true,
                humFrequencyHz: 60.0,
                humLevelDB: -50.0,
                humHarmonics: 0.35,
                saturationDriveDB: 5.2,
                saturationMix: 0.75,
                saturationAsymmetry: 0.18,
                distortionTiltDB: 2.0,
                compressionEnabled: true,
                compressionThresholdDB: -17.0,
                compressionRatio: 2.5,
                compressionAttackMs: 10.0,
                compressionReleaseMs: 140.0,
                compressionMakeupDB: 1.8,
                outputCompensationDB: 0.8,
                noiseBehaviour: .whenAudioPresent
            )

        case .vinyl1970s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .vinylLP,
                recordCondition: .played,
                intensity: 1.0,
                stereoWidth: 0.92,
                channelImbalanceDB: 0.2,
                highPassHz: 32.0,
                highPassOrder: 2,
                lowPassHz: 15500.0,
                lowPassOrder: 2,
                lowShelfHz: 110.0,
                lowShelfDB: 1.8,
                highShelfHz: 9500.0,
                highShelfDB: -1.2,
                hornResonanceAmount: 0.0,
                hornFundamentalHz: 1200.0,
                hornReflectionMix: 0.0,
                roomResonanceAmount: 0.0,
                roomDecayMs: 20.0,
                wowRateHz: 0.56,
                wowDepthCents: 4.5,
                flutterRateHz: 5.5,
                flutterDepthCents: 1.6,
                irregularSpeedDepth: 0.08,
                rpm: 33.333,
                scratchCount: 0,
                scratchLevelDB: -36.0,
                surfaceNoiseLevelDB: -43.0,
                crackleDensityPerSecond: 10.0,
                crackleLevelDB: -34.0,
                dustClickDensityPerSecond: 1.5,
                dustClickLevelDB: -26.0,
                rumbleLevelDB: -43.0,
                humEnabled: false,
                humFrequencyHz: 60.0,
                humLevelDB: -56.0,
                humHarmonics: 0.25,
                saturationDriveDB: 2.5,
                saturationMix: 0.55,
                saturationAsymmetry: 0.10,
                distortionTiltDB: 1.0,
                compressionEnabled: false,
                compressionThresholdDB: -14.0,
                compressionRatio: 1.5,
                compressionAttackMs: 15.0,
                compressionReleaseMs: 160.0,
                compressionMakeupDB: 0.5,
                outputCompensationDB: 0.0,
                noiseBehaviour: .whenAudioPresent
            )

        case .cassette1980s:
            return VintageEffectConfiguration(
                isEnabled: true,
                isConfigured: true,
                medium: .cassetteTape,
                recordCondition: .played,
                intensity: 1.0,
                stereoWidth: 0.78,
                channelImbalanceDB: 0.7,
                highPassHz: 46.0,
                highPassOrder: 2,
                lowPassHz: 10500.0,
                lowPassOrder: 2,
                lowShelfHz: 85.0,
                lowShelfDB: 2.8,
                highShelfHz: 6500.0,
                highShelfDB: -3.8,
                hornResonanceAmount: 0.0,
                hornFundamentalHz: 1200.0,
                hornReflectionMix: 0.0,
                roomResonanceAmount: 0.0,
                roomDecayMs: 20.0,
                wowRateHz: 0.85,
                wowDepthCents: 11.0,
                flutterRateHz: 13.5,
                flutterDepthCents: 6.5,
                irregularSpeedDepth: 0.26,
                rpm: 0.0,
                scratchCount: 0,
                scratchLevelDB: -60.0,
                surfaceNoiseLevelDB: -36.5,
                crackleDensityPerSecond: 0.0,
                crackleLevelDB: -60.0,
                dustClickDensityPerSecond: 0.0,
                dustClickLevelDB: -60.0,
                rumbleLevelDB: -50.0,
                humEnabled: false,
                humFrequencyHz: 60.0,
                humLevelDB: -56.0,
                humHarmonics: 0.20,
                saturationDriveDB: 5.0,
                saturationMix: 0.78,
                saturationAsymmetry: 0.05,
                distortionTiltDB: 2.5,
                compressionEnabled: true,
                compressionThresholdDB: -16.0,
                compressionRatio: 2.2,
                compressionAttackMs: 12.0,
                compressionReleaseMs: 180.0,
                compressionMakeupDB: 1.6,
                outputCompensationDB: 0.6,
                noiseBehaviour: .whenAudioPresent
            )
        }
    }
}

// MARK: - VintageEffectConfiguration

/// Strongly-typed, flat value-type configuration for native vintage audio emulation.
/// Contains zero heap-allocated properties so instances can be transferred lock-free to the real-time audio thread.
public struct VintageEffectConfiguration: Codable, Equatable, Sendable {
    public static let silenceFloorDB: Float = -60.0

    public var isEnabled: Bool
    /// True when a vintage preset or custom vintage configuration is active in the UI (even if temporarily bypassed).
    public var isConfigured: Bool
    public var medium: VintagePlaybackMedium
    public var recordCondition: VintageRecordCondition
    /// Overall vintage transformation intensity (0.0 = bypassed, 1.0 = original preset, 2.0 = exaggerated effect).
    public var intensity: Float

    // Stereo / Spatial
    /// 0.0 = true mono (L+R)/2, 1.0 = full original stereo width.
    public var stereoWidth: Float
    /// Subtle left/right gain skew in dB (-3.0 to +3.0 dB).
    public var channelImbalanceDB: Float

    // Bandwidth & Tone
    public var highPassHz: Float
    /// 2 (12 dB/oct) or 4 (24 dB/oct).
    public var highPassOrder: Int
    public var lowPassHz: Float
    /// 2 (12 dB/oct) or 4 (24 dB/oct).
    public var lowPassOrder: Int
    public var lowShelfHz: Float
    public var lowShelfDB: Float
    public var highShelfHz: Float
    public var highShelfDB: Float

    // Acoustic Horn & Cabinet/Room Coloration
    /// Scales multi-modal acoustic horn / soundbox resonances (0.0 to 1.5).
    public var hornResonanceAmount: Float
    /// Primary horn/soundbox resonance center in Hz (700 to 2,800 Hz).
    public var hornFundamentalHz: Float
    /// Short-duration internal horn flare reflection mix (0.0 to 0.5).
    public var hornReflectionMix: Float
    /// Optional cabinet / parlour room early-reflection amount (0.0 to 0.6).
    public var roomResonanceAmount: Float
    /// Characteristic early-reflection decay span in milliseconds (10 to 80 ms).
    public var roomDecayMs: Float

    // Pitch / Speed Modulation
    public var wowRateHz: Float
    public var wowDepthCents: Float
    public var flutterRateHz: Float
    public var flutterDepthCents: Float
    /// Fractional irregular speed drift depth (0.0 to 1.0).
    public var irregularSpeedDepth: Float

    // Rotational Mechanics & Scratches
    public var rpm: Float
    public var scratchCount: Int
    public var scratchLevelDB: Float

    // Surface Noise & Transients
    public var surfaceNoiseLevelDB: Float
    public var crackleDensityPerSecond: Float
    public var crackleLevelDB: Float
    public var dustClickDensityPerSecond: Float
    public var dustClickLevelDB: Float

    // Mechanical Rumble & Electrical Hum
    public var rumbleLevelDB: Float
    public var humEnabled: Bool
    /// Mains hum fundamental (50 or 60 Hz).
    public var humFrequencyHz: Float
    public var humLevelDB: Float
    public var humHarmonics: Float

    // Saturation & Nonlinear Distortion
    public var saturationDriveDB: Float
    public var saturationMix: Float
    public var saturationAsymmetry: Float
    /// Upper-midrange pre-emphasis before nonlinear waveshaper (0 to 12 dB).
    public var distortionTiltDB: Float

    // Dynamic Compression
    public var compressionEnabled: Bool
    public var compressionThresholdDB: Float
    public var compressionRatio: Float
    public var compressionAttackMs: Float
    public var compressionReleaseMs: Float
    public var compressionMakeupDB: Float

    // Output & Silence Behaviour
    public var outputCompensationDB: Float
    public var noiseBehaviour: VintageNoiseBehaviour
    public var silenceThresholdDB: Float
    public var silenceHoldMs: Float
    public var silenceReleaseMs: Float

    /// Default disabled configuration (backwards-compatible fallback when absent in JSON).
    public static let disabled = VintageEffectConfiguration()

    public init(
        isEnabled: Bool = false,
        isConfigured: Bool = false,
        medium: VintagePlaybackMedium = .acousticGramophone,
        recordCondition: VintageRecordCondition = .worn,
        intensity: Float = 1.0,
        stereoWidth: Float = 0.0,
        channelImbalanceDB: Float = 0.0,
        highPassHz: Float = 300.0,
        highPassOrder: Int = 4,
        lowPassHz: Float = 3500.0,
        lowPassOrder: Int = 4,
        lowShelfHz: Float = 320.0,
        lowShelfDB: Float = -2.5,
        highShelfHz: Float = 2400.0,
        highShelfDB: Float = -4.0,
        hornResonanceAmount: Float = 0.90,
        hornFundamentalHz: Float = 1500.0,
        hornReflectionMix: Float = 0.23,
        roomResonanceAmount: Float = 0.15,
        roomDecayMs: Float = 28.0,
        wowRateHz: Float = 1.30,
        wowDepthCents: Float = 19.0,
        flutterRateHz: Float = 8.8,
        flutterDepthCents: Float = 5.5,
        irregularSpeedDepth: Float = 0.30,
        rpm: Float = 78.26,
        scratchCount: Int = 2,
        scratchLevelDB: Float = -17.5,
        surfaceNoiseLevelDB: Float = -25.5,
        crackleDensityPerSecond: Float = 58.0,
        crackleLevelDB: Float = -21.5,
        dustClickDensityPerSecond: Float = 6.5,
        dustClickLevelDB: Float = -16.5,
        rumbleLevelDB: Float = -35.0,
        humEnabled: Bool = false,
        humFrequencyHz: Float = 50.0,
        humLevelDB: Float = -48.0,
        humHarmonics: Float = 0.35,
        saturationDriveDB: Float = 9.0,
        saturationMix: Float = 0.90,
        saturationAsymmetry: Float = 0.32,
        distortionTiltDB: Float = 5.5,
        compressionEnabled: Bool = true,
        compressionThresholdDB: Float = -19.0,
        compressionRatio: Float = 3.6,
        compressionAttackMs: Float = 5.5,
        compressionReleaseMs: Float = 110.0,
        compressionMakeupDB: Float = 3.2,
        outputCompensationDB: Float = 3.5,
        noiseBehaviour: VintageNoiseBehaviour = .whenAudioPresent,
        silenceThresholdDB: Float = -56.0,
        silenceHoldMs: Float = 1800.0,
        silenceReleaseMs: Float = 1200.0
    ) {
        self.isEnabled = isEnabled
        self.isConfigured = isConfigured || isEnabled
        self.medium = medium
        self.recordCondition = recordCondition
        self.intensity = intensity
        self.stereoWidth = stereoWidth
        self.channelImbalanceDB = channelImbalanceDB
        self.highPassHz = highPassHz
        self.highPassOrder = highPassOrder
        self.lowPassHz = lowPassHz
        self.lowPassOrder = lowPassOrder
        self.lowShelfHz = lowShelfHz
        self.lowShelfDB = lowShelfDB
        self.highShelfHz = highShelfHz
        self.highShelfDB = highShelfDB
        self.hornResonanceAmount = hornResonanceAmount
        self.hornFundamentalHz = hornFundamentalHz
        self.hornReflectionMix = hornReflectionMix
        self.roomResonanceAmount = roomResonanceAmount
        self.roomDecayMs = roomDecayMs
        self.wowRateHz = wowRateHz
        self.wowDepthCents = wowDepthCents
        self.flutterRateHz = flutterRateHz
        self.flutterDepthCents = flutterDepthCents
        self.irregularSpeedDepth = irregularSpeedDepth
        self.rpm = rpm
        self.scratchCount = scratchCount
        self.scratchLevelDB = scratchLevelDB
        self.surfaceNoiseLevelDB = surfaceNoiseLevelDB
        self.crackleDensityPerSecond = crackleDensityPerSecond
        self.crackleLevelDB = crackleLevelDB
        self.dustClickDensityPerSecond = dustClickDensityPerSecond
        self.dustClickLevelDB = dustClickLevelDB
        self.rumbleLevelDB = rumbleLevelDB
        self.humEnabled = humEnabled
        self.humFrequencyHz = humFrequencyHz
        self.humLevelDB = humLevelDB
        self.humHarmonics = humHarmonics
        self.saturationDriveDB = saturationDriveDB
        self.saturationMix = saturationMix
        self.saturationAsymmetry = saturationAsymmetry
        self.distortionTiltDB = distortionTiltDB
        self.compressionEnabled = compressionEnabled
        self.compressionThresholdDB = compressionThresholdDB
        self.compressionRatio = compressionRatio
        self.compressionAttackMs = compressionAttackMs
        self.compressionReleaseMs = compressionReleaseMs
        self.compressionMakeupDB = compressionMakeupDB
        self.outputCompensationDB = outputCompensationDB
        self.noiseBehaviour = noiseBehaviour
        self.silenceThresholdDB = silenceThresholdDB
        self.silenceHoldMs = silenceHoldMs
        self.silenceReleaseMs = silenceReleaseMs
        sanitize()
    }

    /// True when vintage processing should actively transform incoming audio.
    public var isEffectivelyActive: Bool {
        isEnabled && intensity > 0.0001
    }

    // MARK: - Normalized UI Macro Accessors (0.0 ... 1.0)

    /// Normalized 0...1 surface noise amount mapped to [-60, -14] dBFS.
    public var surfaceNoiseNormalized: Float {
        get {
            guard surfaceNoiseLevelDB > Self.silenceFloorDB + 0.1 else { return 0.0 }
            return Self.clamp((surfaceNoiseLevelDB - Self.silenceFloorDB) / (-14.0 - Self.silenceFloorDB), 0.0, 1.0)
        }
        set {
            let clamped = Self.clamp(newValue, 0.0, 1.0)
            if clamped <= 0.001 {
                surfaceNoiseLevelDB = Self.silenceFloorDB
            } else {
                surfaceNoiseLevelDB = Self.silenceFloorDB + clamped * (-14.0 - Self.silenceFloorDB)
            }
        }
    }

    /// Normalized 0...1 crackle & dust macro control scaling both density and transient level.
    public var crackleNormalized: Float {
        get {
            guard crackleLevelDB > Self.silenceFloorDB + 0.1 && crackleDensityPerSecond > 0.05 else { return 0.0 }
            let levelNorm = Self.clamp((crackleLevelDB - Self.silenceFloorDB) / (-12.0 - Self.silenceFloorDB), 0.0, 1.0)
            let densityNorm = Self.clamp(crackleDensityPerSecond / 100.0, 0.0, 1.0)
            return Self.clamp(0.65 * levelNorm + 0.35 * densityNorm, 0.0, 1.0)
        }
        set {
            let clamped = Self.clamp(newValue, 0.0, 1.0)
            if clamped <= 0.001 {
                crackleLevelDB = Self.silenceFloorDB
                crackleDensityPerSecond = 0.0
                dustClickLevelDB = Self.silenceFloorDB
                dustClickDensityPerSecond = 0.0
            } else {
                crackleLevelDB = Self.silenceFloorDB + clamped * (-13.0 - Self.silenceFloorDB)
                crackleDensityPerSecond = 4.0 + clamped * clamped * 110.0
                if medium.supportsRecordCondition || medium == .amRadio {
                    dustClickLevelDB = Self.silenceFloorDB + clamped * (-11.0 - Self.silenceFloorDB)
                    dustClickDensityPerSecond = 0.4 + clamped * clamped * 12.0
                }
            }
        }
    }

    /// Normalized 0...1 wow pitch modulation macro (0 to 50 cents).
    public var wowNormalized: Float {
        get { Self.clamp(wowDepthCents / 50.0, 0.0, 1.0) }
        set {
            let clamped = Self.clamp(newValue, 0.0, 1.0)
            wowDepthCents = clamped * 50.0
            if wowRateHz < 0.1 { wowRateHz = 1.0 }
        }
    }

    /// Normalized 0...1 nonlinear saturation/distortion macro (0 to 18 dB drive).
    public var distortionNormalized: Float {
        get {
            guard saturationMix > 0.001 else { return 0.0 }
            return Self.clamp((saturationDriveDB / 18.0) * saturationMix, 0.0, 1.0)
        }
        set {
            let clamped = Self.clamp(newValue, 0.0, 1.0)
            if clamped <= 0.001 {
                saturationDriveDB = 0.0
                saturationMix = 0.0
            } else {
                saturationDriveDB = clamped * 18.0
                saturationMix = min(1.0, 0.45 + 0.55 * clamped)
            }
        }
    }

    // MARK: - Record Condition Adjustment

    /// Applies record wear characteristics (surface noise, crackle, pops, scratches, slight warp)
    /// while preserving the underlying playback medium, bandwidth, horn, and saturation settings.
    public mutating func applyRecordCondition(_ condition: VintageRecordCondition) {
        recordCondition = condition
        guard medium.supportsRecordCondition else { return }

        let isShellacOrWax = (medium == .waxCylinder || medium == .acousticGramophone || medium == .shellacElectric)
        let baseNoise: Float = isShellacOrWax ? -34.0 : -48.0
        let baseCrackleLevel: Float = isShellacOrWax ? -31.0 : -40.0
        let baseClickLevel: Float = isShellacOrWax ? -26.0 : -33.0

        switch condition {
        case .mint:
            surfaceNoiseLevelDB = baseNoise - 4.0
            crackleDensityPerSecond = isShellacOrWax ? 10.0 : 2.5
            crackleLevelDB = baseCrackleLevel - 5.0
            dustClickDensityPerSecond = isShellacOrWax ? 0.8 : 0.3
            dustClickLevelDB = baseClickLevel - 5.0
            scratchCount = 0
            scratchLevelDB = Self.silenceFloorDB

        case .played:
            surfaceNoiseLevelDB = baseNoise + 2.0
            crackleDensityPerSecond = isShellacOrWax ? 28.0 : 10.0
            crackleLevelDB = baseCrackleLevel + 2.0
            dustClickDensityPerSecond = isShellacOrWax ? 3.0 : 1.5
            dustClickLevelDB = baseClickLevel + 2.0
            scratchCount = isShellacOrWax ? 1 : 0
            scratchLevelDB = isShellacOrWax ? -25.0 : -34.0

        case .worn:
            surfaceNoiseLevelDB = baseNoise + 8.5
            crackleDensityPerSecond = isShellacOrWax ? 58.0 : 26.0
            crackleLevelDB = baseCrackleLevel + 9.5
            dustClickDensityPerSecond = isShellacOrWax ? 6.5 : 3.6
            dustClickLevelDB = baseClickLevel + 9.5
            scratchCount = isShellacOrWax ? 2 : 1
            scratchLevelDB = isShellacOrWax ? -17.5 : -24.0

        case .thrashed:
            surfaceNoiseLevelDB = baseNoise + 13.5
            crackleDensityPerSecond = isShellacOrWax ? 115.0 : 58.0
            crackleLevelDB = baseCrackleLevel + 14.5
            dustClickDensityPerSecond = isShellacOrWax ? 14.0 : 8.5
            dustClickLevelDB = baseClickLevel + 14.0
            scratchCount = isShellacOrWax ? 4 : 3
            scratchLevelDB = isShellacOrWax ? -12.0 : -17.5
            wowDepthCents = max(wowDepthCents, isShellacOrWax ? 28.0 : 14.0)
            irregularSpeedDepth = max(irregularSpeedDepth, isShellacOrWax ? 0.50 : 0.25)
        }
        sanitize()
    }

    // MARK: - Validation & Sanitization

    public mutating func sanitize() {
        intensity = Self.clamp(intensity, 0.0, 2.0)
        stereoWidth = Self.clamp(stereoWidth, 0.0, 1.0)
        channelImbalanceDB = Self.clamp(channelImbalanceDB, -3.0, 3.0)
        highPassHz = Self.clamp(highPassHz, 20.0, 1500.0)
        highPassOrder = highPassOrder >= 3 ? 4 : 2
        lowPassHz = Self.clamp(lowPassHz, max(highPassHz + 300.0, 1200.0), 20_000.0)
        lowPassOrder = lowPassOrder >= 3 ? 4 : 2
        lowShelfHz = Self.clamp(lowShelfHz, 30.0, 500.0)
        lowShelfDB = Self.clamp(lowShelfDB, -15.0, 15.0)
        highShelfHz = Self.clamp(highShelfHz, 1200.0, 16_000.0)
        highShelfDB = Self.clamp(highShelfDB, -18.0, 12.0)
        hornResonanceAmount = Self.clamp(hornResonanceAmount, 0.0, 1.5)
        hornFundamentalHz = Self.clamp(hornFundamentalHz, 650.0, 3000.0)
        hornReflectionMix = Self.clamp(hornReflectionMix, 0.0, 0.5)
        roomResonanceAmount = Self.clamp(roomResonanceAmount, 0.0, 0.6)
        roomDecayMs = Self.clamp(roomDecayMs, 10.0, 80.0)
        wowRateHz = Self.clamp(wowRateHz, 0.1, 5.0)
        wowDepthCents = Self.clamp(wowDepthCents, 0.0, 100.0)
        flutterRateHz = Self.clamp(flutterRateHz, 2.0, 35.0)
        flutterDepthCents = Self.clamp(flutterDepthCents, 0.0, 50.0)
        irregularSpeedDepth = Self.clamp(irregularSpeedDepth, 0.0, 1.0)
        rpm = Self.clamp(rpm, 0.0, 200.0)
        scratchCount = max(0, min(4, scratchCount))
        scratchLevelDB = Self.clamp(scratchLevelDB, Self.silenceFloorDB, 0.0)
        surfaceNoiseLevelDB = Self.clamp(surfaceNoiseLevelDB, Self.silenceFloorDB, -6.0)
        crackleDensityPerSecond = Self.clamp(crackleDensityPerSecond, 0.0, 200.0)
        crackleLevelDB = Self.clamp(crackleLevelDB, Self.silenceFloorDB, 0.0)
        dustClickDensityPerSecond = Self.clamp(dustClickDensityPerSecond, 0.0, 40.0)
        dustClickLevelDB = Self.clamp(dustClickLevelDB, Self.silenceFloorDB, 0.0)
        rumbleLevelDB = Self.clamp(rumbleLevelDB, Self.silenceFloorDB, -10.0)
        humFrequencyHz = abs(humFrequencyHz - 50.0) < abs(humFrequencyHz - 60.0) ? 50.0 : 60.0
        humLevelDB = Self.clamp(humLevelDB, Self.silenceFloorDB, -12.0)
        humHarmonics = Self.clamp(humHarmonics, 0.0, 1.0)
        saturationDriveDB = Self.clamp(saturationDriveDB, 0.0, 24.0)
        saturationMix = Self.clamp(saturationMix, 0.0, 1.0)
        saturationAsymmetry = Self.clamp(saturationAsymmetry, 0.0, 0.6)
        distortionTiltDB = Self.clamp(distortionTiltDB, 0.0, 12.0)
        compressionThresholdDB = Self.clamp(compressionThresholdDB, -40.0, 0.0)
        compressionRatio = Self.clamp(compressionRatio, 1.0, 12.0)
        compressionAttackMs = Self.clamp(compressionAttackMs, 0.5, 100.0)
        compressionReleaseMs = Self.clamp(compressionReleaseMs, 15.0, 600.0)
        compressionMakeupDB = Self.clamp(compressionMakeupDB, 0.0, 18.0)
        outputCompensationDB = Self.clamp(outputCompensationDB, -18.0, 18.0)
        silenceThresholdDB = Self.clamp(silenceThresholdDB, -78.0, -30.0)
        silenceHoldMs = Self.clamp(silenceHoldMs, 100.0, 8000.0)
        silenceReleaseMs = Self.clamp(silenceReleaseMs, 100.0, 6000.0)
        if isEnabled {
            isConfigured = true
        }
    }

    private static func clamp(_ value: Float, _ lower: Float, _ upper: Float) -> Float {
        guard value.isFinite else { return lower }
        return min(max(value, lower), upper)
    }

    // MARK: - Backwards-Compatible Codable

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = VintageEffectConfiguration.disabled

        let decodedEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let decodedConfigured = try c.decodeIfPresent(Bool.self, forKey: .isConfigured) ?? decodedEnabled

        self.init(
            isEnabled: decodedEnabled,
            isConfigured: decodedConfigured,
            medium: try c.decodeIfPresent(VintagePlaybackMedium.self, forKey: .medium) ?? d.medium,
            recordCondition: try c.decodeIfPresent(VintageRecordCondition.self, forKey: .recordCondition) ?? d.recordCondition,
            intensity: try c.decodeIfPresent(Float.self, forKey: .intensity) ?? d.intensity,
            stereoWidth: try c.decodeIfPresent(Float.self, forKey: .stereoWidth) ?? d.stereoWidth,
            channelImbalanceDB: try c.decodeIfPresent(Float.self, forKey: .channelImbalanceDB) ?? d.channelImbalanceDB,
            highPassHz: try c.decodeIfPresent(Float.self, forKey: .highPassHz) ?? d.highPassHz,
            highPassOrder: try c.decodeIfPresent(Int.self, forKey: .highPassOrder) ?? d.highPassOrder,
            lowPassHz: try c.decodeIfPresent(Float.self, forKey: .lowPassHz) ?? d.lowPassHz,
            lowPassOrder: try c.decodeIfPresent(Int.self, forKey: .lowPassOrder) ?? d.lowPassOrder,
            lowShelfHz: try c.decodeIfPresent(Float.self, forKey: .lowShelfHz) ?? d.lowShelfHz,
            lowShelfDB: try c.decodeIfPresent(Float.self, forKey: .lowShelfDB) ?? d.lowShelfDB,
            highShelfHz: try c.decodeIfPresent(Float.self, forKey: .highShelfHz) ?? d.highShelfHz,
            highShelfDB: try c.decodeIfPresent(Float.self, forKey: .highShelfDB) ?? d.highShelfDB,
            hornResonanceAmount: try c.decodeIfPresent(Float.self, forKey: .hornResonanceAmount) ?? d.hornResonanceAmount,
            hornFundamentalHz: try c.decodeIfPresent(Float.self, forKey: .hornFundamentalHz) ?? d.hornFundamentalHz,
            hornReflectionMix: try c.decodeIfPresent(Float.self, forKey: .hornReflectionMix) ?? d.hornReflectionMix,
            roomResonanceAmount: try c.decodeIfPresent(Float.self, forKey: .roomResonanceAmount) ?? d.roomResonanceAmount,
            roomDecayMs: try c.decodeIfPresent(Float.self, forKey: .roomDecayMs) ?? d.roomDecayMs,
            wowRateHz: try c.decodeIfPresent(Float.self, forKey: .wowRateHz) ?? d.wowRateHz,
            wowDepthCents: try c.decodeIfPresent(Float.self, forKey: .wowDepthCents) ?? d.wowDepthCents,
            flutterRateHz: try c.decodeIfPresent(Float.self, forKey: .flutterRateHz) ?? d.flutterRateHz,
            flutterDepthCents: try c.decodeIfPresent(Float.self, forKey: .flutterDepthCents) ?? d.flutterDepthCents,
            irregularSpeedDepth: try c.decodeIfPresent(Float.self, forKey: .irregularSpeedDepth) ?? d.irregularSpeedDepth,
            rpm: try c.decodeIfPresent(Float.self, forKey: .rpm) ?? d.rpm,
            scratchCount: try c.decodeIfPresent(Int.self, forKey: .scratchCount) ?? d.scratchCount,
            scratchLevelDB: try c.decodeIfPresent(Float.self, forKey: .scratchLevelDB) ?? d.scratchLevelDB,
            surfaceNoiseLevelDB: try c.decodeIfPresent(Float.self, forKey: .surfaceNoiseLevelDB) ?? d.surfaceNoiseLevelDB,
            crackleDensityPerSecond: try c.decodeIfPresent(Float.self, forKey: .crackleDensityPerSecond) ?? d.crackleDensityPerSecond,
            crackleLevelDB: try c.decodeIfPresent(Float.self, forKey: .crackleLevelDB) ?? d.crackleLevelDB,
            dustClickDensityPerSecond: try c.decodeIfPresent(Float.self, forKey: .dustClickDensityPerSecond) ?? d.dustClickDensityPerSecond,
            dustClickLevelDB: try c.decodeIfPresent(Float.self, forKey: .dustClickLevelDB) ?? d.dustClickLevelDB,
            rumbleLevelDB: try c.decodeIfPresent(Float.self, forKey: .rumbleLevelDB) ?? d.rumbleLevelDB,
            humEnabled: try c.decodeIfPresent(Bool.self, forKey: .humEnabled) ?? d.humEnabled,
            humFrequencyHz: try c.decodeIfPresent(Float.self, forKey: .humFrequencyHz) ?? d.humFrequencyHz,
            humLevelDB: try c.decodeIfPresent(Float.self, forKey: .humLevelDB) ?? d.humLevelDB,
            humHarmonics: try c.decodeIfPresent(Float.self, forKey: .humHarmonics) ?? d.humHarmonics,
            saturationDriveDB: try c.decodeIfPresent(Float.self, forKey: .saturationDriveDB) ?? d.saturationDriveDB,
            saturationMix: try c.decodeIfPresent(Float.self, forKey: .saturationMix) ?? d.saturationMix,
            saturationAsymmetry: try c.decodeIfPresent(Float.self, forKey: .saturationAsymmetry) ?? d.saturationAsymmetry,
            distortionTiltDB: try c.decodeIfPresent(Float.self, forKey: .distortionTiltDB) ?? d.distortionTiltDB,
            compressionEnabled: try c.decodeIfPresent(Bool.self, forKey: .compressionEnabled) ?? d.compressionEnabled,
            compressionThresholdDB: try c.decodeIfPresent(Float.self, forKey: .compressionThresholdDB) ?? d.compressionThresholdDB,
            compressionRatio: try c.decodeIfPresent(Float.self, forKey: .compressionRatio) ?? d.compressionRatio,
            compressionAttackMs: try c.decodeIfPresent(Float.self, forKey: .compressionAttackMs) ?? d.compressionAttackMs,
            compressionReleaseMs: try c.decodeIfPresent(Float.self, forKey: .compressionReleaseMs) ?? d.compressionReleaseMs,
            compressionMakeupDB: try c.decodeIfPresent(Float.self, forKey: .compressionMakeupDB) ?? d.compressionMakeupDB,
            outputCompensationDB: try c.decodeIfPresent(Float.self, forKey: .outputCompensationDB) ?? d.outputCompensationDB,
            noiseBehaviour: try c.decodeIfPresent(VintageNoiseBehaviour.self, forKey: .noiseBehaviour) ?? d.noiseBehaviour,
            silenceThresholdDB: try c.decodeIfPresent(Float.self, forKey: .silenceThresholdDB) ?? d.silenceThresholdDB,
            silenceHoldMs: try c.decodeIfPresent(Float.self, forKey: .silenceHoldMs) ?? d.silenceHoldMs,
            silenceReleaseMs: try c.decodeIfPresent(Float.self, forKey: .silenceReleaseMs) ?? d.silenceReleaseMs
        )
    }
}

// MARK: - Analytical Coloration Filter Specification (Shared by DSP & Response Graph)

/// Inline biquad filter descriptor used identically by the real-time coloration bank and UI response graph.
public struct VintageBiquadSpec: Equatable, Sendable {
    public var type: EQFilterType
    public var frequency: Float
    public var gainDB: Float
    public var q: Float

    public init(type: EQFilterType, frequency: Float, gainDB: Float = 0.0, q: Float = 0.7071) {
        self.type = type
        self.frequency = frequency
        self.gainDB = gainDB
        self.q = q
    }
}

/// Fixed-capacity inline list of coloration biquad specs (no heap allocation on the audio thread).
public struct VintageColorationFilterPlan: Sendable {
    public static let maxStages = 12
    public var count: Int = 0
    public var s0 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s1 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s2 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s3 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s4 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s5 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s6 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s7 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s8 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s9 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s10 = VintageBiquadSpec(type: .peak, frequency: 1000)
    public var s11 = VintageBiquadSpec(type: .peak, frequency: 1000)

    public init() {}

    public mutating func append(_ spec: VintageBiquadSpec) {
        switch count {
        case 0: s0 = spec
        case 1: s1 = spec
        case 2: s2 = spec
        case 3: s3 = spec
        case 4: s4 = spec
        case 5: s5 = spec
        case 6: s6 = spec
        case 7: s7 = spec
        case 8: s8 = spec
        case 9: s9 = spec
        case 10: s10 = spec
        case 11: s11 = spec
        default: return
        }
        count += 1
    }

    public subscript(index: Int) -> VintageBiquadSpec {
        switch index {
        case 0: return s0
        case 1: return s1
        case 2: return s2
        case 3: return s3
        case 4: return s4
        case 5: return s5
        case 6: return s6
        case 7: return s7
        case 8: return s8
        case 9: return s9
        case 10: return s10
        default: return s11
        }
    }
}

public extension VintageEffectConfiguration {
    /// Builds the exact 12-stage (up to) cascaded coloration biquad plan for a given sample rate and smoothed intensity.
    /// Uses parameter interpolation so `effectiveIntensity == 0` yields flat unity response without comb filtering.
    func colorationFilterPlan(sampleRate: Float, effectiveIntensity: Float? = nil) -> VintageColorationFilterPlan {
        var plan = VintageColorationFilterPlan()
        let intensityValue = min(max(effectiveIntensity ?? (isEnabled ? intensity : 0.0), 0.0), 2.0)
        guard isEnabled && intensityValue > 0.0005 else { return plan }

        let safeRate = max(8_000.0, sampleRate)
        let nyquistLimit = (safeRate * 0.5) - 20.0

        // 1. Cascaded High-Pass Filter(s) interpolated logarithmically from sub-audible 5 Hz to target highPassHz.
        let minHP: Float = 5.0
        let targetHP = min(max(highPassHz, minHP), nyquistLimit * 0.8)
        // Above 100%, narrow the bandwidth gently while strengthening coloration.
        let bandwidthIntensity = min(intensityValue, 1.0) + max(0.0, intensityValue - 1.0) * 0.25
        let activeHP = min(minHP * powf(targetHP / minHP, bandwidthIntensity), nyquistLimit * 0.8)
        if activeHP > 6.0 {
            if highPassOrder >= 4 {
                // 4th-order Butterworth Q pair (0.5412, 1.3066), slightly resonant at horn cutoff when horn is strong
                let flareQBoost = 1.0 + (0.22 * hornResonanceAmount * intensityValue)
                plan.append(VintageBiquadSpec(type: .highPass, frequency: activeHP, q: 0.5412))
                plan.append(VintageBiquadSpec(type: .highPass, frequency: activeHP, q: 1.3066 * flareQBoost))
            } else {
                plan.append(VintageBiquadSpec(type: .highPass, frequency: activeHP, q: 0.7071))
            }
        }

        // 2. Cascaded Low-Pass Filter(s) interpolated logarithmically from near-Nyquist down to target lowPassHz.
        let maxLP = min(22_000.0, nyquistLimit)
        let targetLP = min(max(lowPassHz, activeHP + 250.0), maxLP)
        let activeLP = min(maxLP, max(activeHP + 250.0, maxLP * powf(targetLP / maxLP, bandwidthIntensity)))
        if activeLP < maxLP - 15.0 {
            if lowPassOrder >= 4 {
                plan.append(VintageBiquadSpec(type: .lowPass, frequency: activeLP, q: 0.5412))
                plan.append(VintageBiquadSpec(type: .lowPass, frequency: activeLP, q: 1.3066))
            } else {
                plan.append(VintageBiquadSpec(type: .lowPass, frequency: activeLP, q: 0.7071))
            }
        }

        // 3. Low-shelf & High-shelf body/attenuation shaping
        let scaledLowShelf = lowShelfDB * intensityValue
        if abs(scaledLowShelf) >= 0.05 {
            plan.append(VintageBiquadSpec(type: .lowShelf, frequency: min(lowShelfHz, nyquistLimit), gainDB: scaledLowShelf, q: 0.75))
        }
        let scaledHighShelf = highShelfDB * intensityValue
        if abs(scaledHighShelf) >= 0.05 {
            plan.append(VintageBiquadSpec(type: .highShelf, frequency: min(highShelfHz, nyquistLimit), gainDB: scaledHighShelf, q: 0.75))
        }

        // 4. Multi-modal Acoustic Horn & Soundbox Resonator Bank (up to 6 modal peaks & impedance notches)
        let hornScale = hornResonanceAmount * intensityValue
        if hornScale >= 0.01 {
            let center = min(max(hornFundamentalHz, 650.0), min(3200.0, nyquistLimit * 0.85))
            let ratio = center / 1500.0

            // Mode A: Lower horn throat/mouth impedance resonance (~520 Hz at 1500 Hz center)
            let f1 = min(max(520.0 * ratio, 220.0), nyquistLimit)
            plan.append(VintageBiquadSpec(type: .peak, frequency: f1, gainDB: 3.4 * hornScale, q: 2.3))

            // Notch A: Acoustic horn longitudinal cancellation dip (~710 Hz at 1500 Hz center)
            let n1 = min(max(710.0 * ratio, 300.0), nyquistLimit)
            plan.append(VintageBiquadSpec(type: .peak, frequency: n1, gainDB: -3.8 * hornScale, q: 3.1))

            // Mode B: Secondary horn flare resonance (~980 Hz at 1500 Hz center)
            let f2 = min(max(980.0 * ratio, 420.0), nyquistLimit)
            plan.append(VintageBiquadSpec(type: .peak, frequency: f2, gainDB: 4.1 * hornScale, q: 2.6))

            // Mode C: Primary soundbox & horn coupling resonance (~1500 Hz, +5.8 dB at hornScale=1)
            plan.append(VintageBiquadSpec(type: .peak, frequency: center, gainDB: 5.8 * hornScale, q: 1.85))

            // Notch B: Upper soundbox cavity anti-resonance (~2020 Hz at 1500 Hz center)
            let n2 = min(max(2020.0 * ratio, 800.0), nyquistLimit)
            if n2 < nyquistLimit - 50.0 {
                plan.append(VintageBiquadSpec(type: .peak, frequency: n2, gainDB: -3.6 * hornScale, q: 3.4))
            }

            // Mode D: Mica/aluminium diaphragm upper breakup mode (~2480 Hz at 1500 Hz center)
            let f4 = min(max(2480.0 * ratio, 1000.0), nyquistLimit)
            if f4 < nyquistLimit - 50.0 {
                plan.append(VintageBiquadSpec(type: .peak, frequency: f4, gainDB: 4.4 * hornScale, q: 3.6))
            }
        }

        return plan
    }

    /// Evaluates the linear-system coloration magnitude response (in dB) at a given frequency.
    /// Used by the EQ response graph and automated frequency-response tests.
    func colorationResponseDB(at frequency: Float, sampleRate: Float) -> Float {
        guard isEffectivelyActive else { return 0.0 }
        let safeRate = max(8_000.0, sampleRate)
        guard frequency > 0 && frequency < safeRate * 0.5 else { return 0.0 }

        let plan = colorationFilterPlan(sampleRate: safeRate)
        var totalMagnitude: Float = 1.0
        for index in 0..<plan.count {
            totalMagnitude *= Self.biquadMagnitude(spec: plan[index], at: frequency, sampleRate: safeRate)
        }
        return 20.0 * log10f(max(totalMagnitude, 1e-7))
    }

    static func biquadCoefficients(
        spec: VintageBiquadSpec,
        sampleRate: Float
    ) -> (b0: Float, b1: Float, b2: Float, a1: Float, a2: Float) {
        let limitedSampleRate = max(8_000.0, sampleRate)
        let nyquist = (limitedSampleRate * 0.5) - 1.0
        // Allow down to 5 Hz internally for smooth intensity interpolation of high-pass cutoffs.
        let limitedFrequency = max(5.0, min(spec.frequency, nyquist))
        let limitedQ = max(0.05, spec.q)
        let limitedGain = max(-30.0, min(30.0, spec.gainDB))

        let A = powf(10.0, limitedGain / 40.0)
        let omega = 2.0 * Float.pi * limitedFrequency / limitedSampleRate
        let sinOmega = sinf(omega)
        let cosOmega = cosf(omega)
        let alpha = sinOmega / (2.0 * limitedQ)
        let sqrtA = sqrtf(A)

        var b0Raw: Float = 1.0
        var b1Raw: Float = 0.0
        var b2Raw: Float = 0.0
        var a0Raw: Float = 1.0
        var a1Raw: Float = 0.0
        var a2Raw: Float = 0.0

        switch spec.type {
        case .peak:
            if abs(limitedGain) < 0.005 {
                return (1.0, 0.0, 0.0, 0.0, 0.0)
            }
            b0Raw = 1.0 + alpha * A
            b1Raw = -2.0 * cosOmega
            b2Raw = 1.0 - alpha * A
            a0Raw = 1.0 + alpha / A
            a1Raw = -2.0 * cosOmega
            a2Raw = 1.0 - alpha / A

        case .lowShelf:
            if abs(limitedGain) < 0.005 {
                return (1.0, 0.0, 0.0, 0.0, 0.0)
            }
            b0Raw = A * ((A + 1.0) - (A - 1.0) * cosOmega + 2.0 * sqrtA * alpha)
            b1Raw = 2.0 * A * ((A - 1.0) - (A + 1.0) * cosOmega)
            b2Raw = A * ((A + 1.0) - (A - 1.0) * cosOmega - 2.0 * sqrtA * alpha)
            a0Raw = (A + 1.0) + (A - 1.0) * cosOmega + 2.0 * sqrtA * alpha
            a1Raw = -2.0 * ((A - 1.0) + (A + 1.0) * cosOmega)
            a2Raw = (A + 1.0) + (A - 1.0) * cosOmega - 2.0 * sqrtA * alpha

        case .highShelf:
            if abs(limitedGain) < 0.005 {
                return (1.0, 0.0, 0.0, 0.0, 0.0)
            }
            b0Raw = A * ((A + 1.0) + (A - 1.0) * cosOmega + 2.0 * sqrtA * alpha)
            b1Raw = -2.0 * A * ((A - 1.0) + (A + 1.0) * cosOmega)
            b2Raw = A * ((A + 1.0) + (A - 1.0) * cosOmega - 2.0 * sqrtA * alpha)
            a0Raw = (A + 1.0) - (A - 1.0) * cosOmega + 2.0 * sqrtA * alpha
            a1Raw = 2.0 * ((A - 1.0) - (A + 1.0) * cosOmega)
            a2Raw = (A + 1.0) - (A - 1.0) * cosOmega - 2.0 * sqrtA * alpha

        case .lowPass:
            b0Raw = (1.0 - cosOmega) * 0.5
            b1Raw = 1.0 - cosOmega
            b2Raw = (1.0 - cosOmega) * 0.5
            a0Raw = 1.0 + alpha
            a1Raw = -2.0 * cosOmega
            a2Raw = 1.0 - alpha

        case .highPass:
            b0Raw = (1.0 + cosOmega) * 0.5
            b1Raw = -(1.0 + cosOmega)
            b2Raw = (1.0 + cosOmega) * 0.5
            a0Raw = 1.0 + alpha
            a1Raw = -2.0 * cosOmega
            a2Raw = 1.0 - alpha

        case .notch:
            b0Raw = 1.0
            b1Raw = -2.0 * cosOmega
            b2Raw = 1.0
            a0Raw = 1.0 + alpha
            a1Raw = -2.0 * cosOmega
            a2Raw = 1.0 - alpha

        case .bandPass:
            b0Raw = alpha
            b1Raw = 0.0
            b2Raw = -alpha
            a0Raw = 1.0 + alpha
            a1Raw = -2.0 * cosOmega
            a2Raw = 1.0 - alpha
        }

        let safeA0 = abs(a0Raw) < 1e-8 ? 1.0 : a0Raw
        return (
            b0Raw / safeA0,
            b1Raw / safeA0,
            b2Raw / safeA0,
            a1Raw / safeA0,
            a2Raw / safeA0
        )
    }

    static func biquadMagnitude(spec: VintageBiquadSpec, at frequency: Float, sampleRate: Float) -> Float {
        let c = biquadCoefficients(spec: spec, sampleRate: sampleRate)
        let omega = 2.0 * Float.pi * frequency / sampleRate
        let cosW = cosf(omega)
        let sinW = sinf(omega)
        let cos2W = cosf(2.0 * omega)
        let sin2W = sinf(2.0 * omega)

        let numReal = c.b0 + (c.b1 * cosW) + (c.b2 * cos2W)
        let numImag = -(c.b1 * sinW) - (c.b2 * sin2W)
        let denReal = 1.0 + (c.a1 * cosW) + (c.a2 * cos2W)
        let denImag = -(c.a1 * sinW) - (c.a2 * sin2W)

        let numSq = (numReal * numReal) + (numImag * numImag)
        let denSq = max((denReal * denReal) + (denImag * denImag), 1e-12)
        return sqrtf(numSq / denSq)
    }
}
