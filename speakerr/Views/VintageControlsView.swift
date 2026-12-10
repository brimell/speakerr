import SwiftUI
import SpeakerrAudio

/// Primary and expandable advanced controls for native vintage audio emulation.
struct VintageControlsView: View {
    @EnvironmentObject var eqModel: EQModel
    let isCompact: Bool
    let isMultiSpeakerRouteTarget: Bool
    let onSwitchToMasterTarget: (() -> Void)?
    let onOpenAdvancedWindow: (() -> Void)?

    @State private var isAdvancedExpanded = false

    private var cfg: VintageEffectConfiguration {
        eqModel.vintageConfiguration
    }

    private var isConfigured: Bool {
        cfg.isConfigured || eqModel.selectedVintagePreset != nil
    }

    var body: some View {
        if isMultiSpeakerRouteTarget {
            multiSpeakerRouteNotice
        } else if isCompact {
            if isConfigured {
                compactVintageCard
            }
        } else {
            if isConfigured {
                fullVintageCard
            } else {
                quickLaunchVintageBar
            }
        }
    }

    // MARK: - Multi-Speaker Per-Route Notice

    private var multiSpeakerRouteNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: "opticaldisc")
                .foregroundColor(.orange)
                .font(.caption)

            Text("Vintage Audio Emulation runs across the shared Master programme signal.")
                .font(.caption2)
                .foregroundColor(.secondary)

            Spacer()

            if let onSwitchToMasterTarget {
                Button("Edit on Master") {
                    onSwitchToMasterTarget()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .font(.caption2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.08))
        .cornerRadius(8)
    }

    // MARK: - Unconfigured Quick-Launch Bar (Full Window)

    private var quickLaunchVintageBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "opticaldisc")
                .foregroundColor(.orange)
                .font(.caption)

            Text("Vintage Emulation")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            Button("1920s Gramophone") {
                eqModel.applyVintagePreset(.acousticGramophone1920s)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .help(VintagePreset.acousticGramophone1920s.subtitle)

            Button("1930s Shellac") {
                eqModel.applyVintagePreset(.shellacRecord1930s)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .help(VintagePreset.shellacRecord1930s.subtitle)

            Button("1970s Vinyl") {
                eqModel.applyVintagePreset(.vinyl1970s)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .font(.caption)
            .help(VintagePreset.vinyl1970s.subtitle)

            Menu {
                ForEach(VintagePreset.allCases) { preset in
                    Button {
                        eqModel.applyVintagePreset(preset)
                    } label: {
                        Text("\(preset.rawValue) — \(preset.subtitle)")
                    }
                }
            } label: {
                Text("All Eras…")
                    .font(.caption)
            }
            .controlSize(.small)
            .fixedSize()
            .help("Choose any historical audio emulation preset")

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.secondary.opacity(0.06))
        .cornerRadius(8)
    }

    // MARK: - Compact Menu-Bar Popover Card

    private var compactVintageCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: mediumIconName(cfg.medium))
                    .foregroundColor(cfg.isEnabled && eqModel.isEnabled ? .orange : .secondary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(activeTitleText)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text(cfg.medium.displayName)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if eqModel.isVintageModifiedFromPreset {
                    Button("Defaults") {
                        eqModel.resetVintageToPresetDefaults()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                    .help("Reset vintage parameters to preset defaults")
                }

                Button("Off") {
                    eqModel.disableVintageProcessing()
                }
                .buttonStyle(.borderless)
                .font(.caption2)
                .foregroundColor(.secondary)
                .help("Turn off vintage emulation while keeping corrective EQ")

                Toggle(
                    "",
                    isOn: Binding(
                        get: { cfg.isEnabled },
                        set: { eqModel.setVintageEnabled($0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .disabled(!eqModel.isEnabled)
                .help("Enable or bypass vintage audio emulation")
            }

            HStack(spacing: 8) {
                Text("Intensity")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(width: 58, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { Double(cfg.intensity) },
                        set: { eqModel.setVintageIntensity(Float($0)) }
                    ),
                    in: 0...2
                )
                .controlSize(.small)
                .disabled(!eqModel.isEnabled || !cfg.isEnabled)
                .help("Overall vintage effect intensity (interpolates coloration, modulation, saturation, and noise)")

                Text("\(Int((cfg.intensity * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }

            if cfg.medium.supportsRecordCondition {
                HStack(spacing: 8) {
                    Text("Condition")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 58, alignment: .leading)

                    Picker(
                        "",
                        selection: Binding(
                            get: { cfg.recordCondition },
                            set: { eqModel.setVintageRecordCondition($0) }
                        )
                    ) {
                        ForEach(VintageRecordCondition.allCases) { condition in
                            Text(condition.rawValue).tag(condition)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .disabled(!eqModel.isEnabled || !cfg.isEnabled)
                    .help(cfg.recordCondition.descriptionText)
                }
            }

            if let onOpenAdvancedWindow {
                HStack {
                    Text(activeSummaryCaption)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Spacer()

                    Button("Fine-Tune Vintage…") {
                        onOpenAdvancedWindow()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(cfg.isEnabled && eqModel.isEnabled ? 0.08 : 0.03))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.orange.opacity(cfg.isEnabled && eqModel.isEnabled ? 0.25 : 0.10), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    // MARK: - Full Window Vintage Card + Expandable Advanced DSP

    private var fullVintageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: mediumIconName(cfg.medium))
                    .font(.title3)
                    .foregroundColor(cfg.isEnabled && eqModel.isEnabled ? .orange : .secondary)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(activeTitleText)
                            .font(.subheadline.weight(.semibold))

                        if eqModel.isVintageModifiedFromPreset {
                            Text("Modified")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }

                    Text(eqModel.selectedVintagePreset?.subtitle ?? activeSummaryCaption)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Menu {
                    ForEach(VintagePreset.allCases) { preset in
                        Button {
                            eqModel.applyVintagePreset(preset)
                        } label: {
                            HStack {
                                Text(preset.rawValue)
                                if eqModel.selectedVintagePreset == preset {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Era Preset", systemImage: "clock.arrow.circlepath")
                        .font(.caption)
                }
                .controlSize(.small)
                .fixedSize()
                .help("Switch to another built-in historical audio preset")

                if eqModel.isVintageModifiedFromPreset || eqModel.selectedVintagePreset == nil {
                    Button("Reset Defaults") {
                        eqModel.resetVintageToPresetDefaults()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .font(.caption)
                    .help("Restore all parameters of this vintage medium to its preset defaults")
                }

                Button("Turn Off") {
                    eqModel.disableVintageProcessing()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .font(.caption)
                .help("Disable and hide vintage processing while preserving corrective EQ bands")

                Toggle(
                    "",
                    isOn: Binding(
                        get: { cfg.isEnabled },
                        set: { eqModel.setVintageEnabled($0) }
                    )
                )
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(!eqModel.isEnabled)
                .help("Bypass or enable vintage audio emulation for instant A/B comparison")
            }

            Divider()

            // Primary Controls
            VStack(spacing: 7) {
                if cfg.medium.supportsRecordCondition {
                    HStack(spacing: 10) {
                        Text("Record Condition")
                            .font(.caption.weight(.medium))
                            .foregroundColor(.secondary)
                            .frame(width: 112, alignment: .leading)

                        Picker(
                            "",
                            selection: Binding(
                                get: { cfg.recordCondition },
                                set: { eqModel.setVintageRecordCondition($0) }
                            )
                        ) {
                            ForEach(VintageRecordCondition.allCases) { condition in
                                Text(condition.rawValue).tag(condition)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .help(cfg.recordCondition.descriptionText)

                        Text(cfg.recordCondition.descriptionText)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .frame(maxWidth: 220, alignment: .trailing)
                    }
                }

                macroSliderRow(
                    title: "Intensity",
                    value: Double(cfg.intensity),
                    range: 0...2,
                    readout: "\(Int((cfg.intensity * 100).rounded()))%",
                    tooltip: "Overall vintage transformation depth. Smoothly scales bandwidth restriction, horn resonance, pitch modulation, saturation, and surface imperfections without comb filtering."
                ) { newVal in
                    eqModel.setVintageIntensity(Float(newVal))
                }

                macroSliderRow(
                    title: "Surface Noise",
                    value: Double(cfg.surfaceNoiseNormalized),
                    range: 0...1,
                    readout: dBOrOffText(cfg.surfaceNoiseLevelDB),
                    tooltip: "Era-shaped groove friction, shellac roar, RF static, or tape hiss level."
                ) { newVal in
                    eqModel.mutateVintageConfiguration(context: "vintage-surface-macro") { $0.surfaceNoiseNormalized = Float(newVal) }
                }

                macroSliderRow(
                    title: "Crackle & Dust",
                    value: Double(cfg.crackleNormalized),
                    range: 0...1,
                    readout: cfg.crackleDensityPerSecond < 0.1 || cfg.crackleLevelDB <= -59.9
                        ? "Off"
                        : String(format: "%.0f/s • %.0f dB", cfg.crackleDensityPerSecond, cfg.crackleLevelDB),
                    tooltip: "Stochastic Poisson crackle bursts, dust clicks, and occasional groove pops."
                ) { newVal in
                    eqModel.mutateVintageConfiguration(context: "vintage-crackle-macro") { $0.crackleNormalized = Float(newVal) }
                }

                macroSliderRow(
                    title: "Wow & Drift",
                    value: Double(cfg.wowNormalized),
                    range: 0...1,
                    readout: cfg.wowDepthCents < 0.1 ? "0 ct" : String(format: "±%.1f ct", cfg.wowDepthCents),
                    tooltip: "Slow once-per-revolution pitch modulation from record eccentricity or capstan eccentricity (in musical cents)."
                ) { newVal in
                    eqModel.mutateVintageConfiguration(context: "vintage-wow-macro") { $0.wowNormalized = Float(newVal) }
                }

                macroSliderRow(
                    title: "Distortion",
                    value: Double(cfg.distortionNormalized),
                    range: 0...1,
                    readout: cfg.saturationMix < 0.01 || cfg.saturationDriveDB < 0.1
                        ? "Clean"
                        : String(format: "+%.1f dB", cfg.saturationDriveDB),
                    tooltip: "2x oversampled asymmetric mica-diaphragm / vacuum-tube / tape harmonic saturation."
                ) { newVal in
                    eqModel.mutateVintageConfiguration(context: "vintage-distortion-macro") { $0.distortionNormalized = Float(newVal) }
                }

                macroSliderRow(
                    title: "Stereo Width",
                    value: Double(cfg.stereoWidth),
                    range: 0...1,
                    readout: stereoWidthLabel(cfg.stereoWidth),
                    tooltip: "Mid-side stereo width. 0% produces a genuine (L+R)/2 mono downmix without altering physical speaker routing."
                ) { newVal in
                    eqModel.mutateVintageConfiguration(context: "vintage-width") { $0.stereoWidth = Float(newVal) }
                }
            }
            .disabled(!eqModel.isEnabled || !cfg.isEnabled)
            .opacity(eqModel.isEnabled && cfg.isEnabled ? 1.0 : 0.55)

            // Expandable Advanced Vintage Effects
            DisclosureGroup(isExpanded: $isAdvancedExpanded) {
                advancedVintageSections
                    .padding(.top, 8)
                    .disabled(!eqModel.isEnabled || !cfg.isEnabled)
                    .opacity(eqModel.isEnabled && cfg.isEnabled ? 1.0 : 0.55)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "dial.medium")
                        .font(.caption)
                        .foregroundColor(.orange)
                    Text("Advanced Vintage Effects")
                        .font(.caption.weight(.semibold))
                    Text("(Horn, Bandwidth, Flutter, RPM Scratches, Rumble, Hum, Tube/Tape Dynamics)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(cfg.isEnabled && eqModel.isEnabled ? 0.06 : 0.025))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(cfg.isEnabled && eqModel.isEnabled ? 0.24 : 0.10), lineWidth: 1)
        )
        .cornerRadius(10)
    }

    // MARK: - Advanced Sections

    private var advancedVintageSections: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Drag a slider or type an exact value. Percentage controls use 0–1 for 0–100%; intensity extends to 2 (200%).")
                .font(.caption2)
                .foregroundColor(.secondary)

            // 1. Bandwidth, Acoustic Horn & Room Coloration
            advancedSectionBox(title: "1. Bandwidth, Acoustic Horn & Cabinet Coloration", icon: "waveform.path") {
                HStack(spacing: 10) {
                    Text("Acoustic Medium")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 125, alignment: .leading)

                    Picker(
                        "",
                        selection: Binding(
                            get: { cfg.medium },
                            set: { newMedium in
                                eqModel.mutateVintageConfiguration(context: "vintage-medium") { $0.medium = newMedium }
                            }
                        )
                    ) {
                        ForEach(VintagePlaybackMedium.allCases) { medium in
                            Text(medium.displayName).tag(medium)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .help("Selects the acoustic coloration model and era-specific surface noise shaping.")

                    Spacer()
                }

                HStack(spacing: 8) {
                    advancedSlider(
                        title: "High-Pass Cutoff",
                        value: Double(cfg.highPassHz),
                        range: 20...1500,
                        readout: String(format: "%.0f Hz", cfg.highPassHz),
                        tooltip: "Low-frequency cutoff simulating small acoustic horn mouth or phono roll-off."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-hpf") { $0.highPassHz = Float(val) }
                    }

                    Picker(
                        "",
                        selection: Binding(
                            get: { cfg.highPassOrder },
                            set: { order in
                                eqModel.mutateVintageConfiguration(context: "vintage-hpf-order") { $0.highPassOrder = order }
                            }
                        )
                    ) {
                        Text("12 dB/oct").tag(2)
                        Text("24 dB/oct").tag(4)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 96)
                    .help("High-pass filter slope (2nd-order 12 dB/oct or cascaded 4th-order 24 dB/oct).")
                }

                HStack(spacing: 8) {
                    advancedSlider(
                        title: "Low-Pass Cutoff",
                        value: Double(cfg.lowPassHz),
                        range: Double(max(cfg.highPassHz + 300, 1200))...20000,
                        readout: cfg.lowPassHz >= 10000
                            ? String(format: "%.1f kHz", cfg.lowPassHz / 1000.0)
                            : String(format: "%.0f Hz", cfg.lowPassHz),
                        tooltip: "High-frequency bandwidth limit simulating stylus mass, horn roll-off, AM carrier limit, or tape gap loss."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-lpf") { $0.lowPassHz = Float(val) }
                    }

                    Picker(
                        "",
                        selection: Binding(
                            get: { cfg.lowPassOrder },
                            set: { order in
                                eqModel.mutateVintageConfiguration(context: "vintage-lpf-order") { $0.lowPassOrder = order }
                            }
                        )
                    ) {
                        Text("12 dB/oct").tag(2)
                        Text("24 dB/oct").tag(4)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 96)
                    .help("Low-pass filter slope (2nd-order 12 dB/oct or cascaded 4th-order 24 dB/oct).")
                }

                advancedSlider(
                    title: "Bass Frequency",
                    value: Double(cfg.lowShelfHz),
                    range: 30...500,
                    readout: String(format: "%.1f Hz", cfg.lowShelfHz),
                    tooltip: "Corner frequency of the bass shelf."
                ) { value in
                    eqModel.mutateVintageConfiguration(context: "vintage-lowShelfHz") { $0.lowShelfHz = Float(value) }
                }

                advancedSlider(
                    title: "Bass Gain",
                    value: Double(cfg.lowShelfDB),
                    range: -15...15,
                    readout: String(format: "%.1f dB", cfg.lowShelfDB),
                    tooltip: "Boost or cut low frequencies independently of the bandwidth filters."
                ) { value in
                    eqModel.mutateVintageConfiguration(context: "vintage-lowShelfDB") { $0.lowShelfDB = Float(value) }
                }

                advancedSlider(
                    title: "Treble Frequency",
                    value: Double(cfg.highShelfHz),
                    range: 1200...16000,
                    readout: String(format: "%.1f Hz", cfg.highShelfHz),
                    tooltip: "Corner frequency of the treble shelf."
                ) { value in
                    eqModel.mutateVintageConfiguration(context: "vintage-highShelfHz") { $0.highShelfHz = Float(value) }
                }

                advancedSlider(
                    title: "Treble Gain",
                    value: Double(cfg.highShelfDB),
                    range: -18...12,
                    readout: String(format: "%.1f dB", cfg.highShelfDB),
                    tooltip: "Boost or cut high frequencies independently of the bandwidth filters."
                ) { value in
                    eqModel.mutateVintageConfiguration(context: "vintage-highShelfDB") { $0.highShelfDB = Float(value) }
                }

                advancedSlider(
                    title: "Horn Resonance",
                    value: Double(cfg.hornResonanceAmount),
                    range: 0...1.5,
                    readout: "\(Int((cfg.hornResonanceAmount * 100).rounded()))%",
                    tooltip: "Strength of the multi-modal acoustic horn / mica soundbox resonant peaks and anti-resonances."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-horn-amt") { $0.hornResonanceAmount = Float(val) }
                }

                advancedSlider(
                    title: "Horn Fundamental",
                    value: Double(cfg.hornFundamentalHz),
                    range: 650...3000,
                    readout: String(format: "%.0f Hz", cfg.hornFundamentalHz),
                    tooltip: "Primary acoustic horn / soundbox resonance center frequency (~1,500 Hz for 1920s acoustic gramophone)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-horn-freq") { $0.hornFundamentalHz = Float(val) }
                }

                advancedSlider(
                    title: "Horn Reflections",
                    value: Double(cfg.hornReflectionMix),
                    range: 0...0.5,
                    readout: "\(Int((cfg.hornReflectionMix * 100).rounded()))%",
                    tooltip: "Short internal flare/throat acoustic waveguide reflections that add metallic/wooden horn character."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-horn-refl") { $0.hornReflectionMix = Float(val) }
                }

                advancedSlider(
                    title: "Cabinet / Room",
                    value: Double(cfg.roomResonanceAmount),
                    range: 0...0.6,
                    readout: "\(Int((cfg.roomResonanceAmount * 100).rounded()))%",
                    tooltip: "Subtle early-reflection cabinet/parlour ambience (not a modern concert-hall reverb)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-room-amt") { $0.roomResonanceAmount = Float(val) }
                }

                if cfg.roomResonanceAmount > 0.005 {
                    advancedSlider(
                        title: "Room Span",
                        value: Double(cfg.roomDecayMs),
                        range: 10...80,
                        readout: String(format: "%.0f ms", cfg.roomDecayMs),
                        tooltip: "Early-reflection delay span for wooden cabinet or small listening parlour."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-room-ms") { $0.roomDecayMs = Float(val) }
                    }
                }
            }

            // 2. Speed Variation & Rotational Scratches
            advancedSectionBox(title: "2. Speed Variation (Wow, Flutter, Drift & RPM Scratches)", icon: "metronome") {
                advancedSlider(
                    title: "Wow Rate",
                    value: Double(cfg.wowRateHz),
                    range: 0.1...5.0,
                    readout: String(format: "%.2f Hz", cfg.wowRateHz),
                    tooltip: "Slow rotational pitch modulation frequency (~1.30 Hz for 78 RPM, ~0.75 Hz for 45 RPM, ~0.56 Hz for 33⅓ RPM)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-wow-rate") { $0.wowRateHz = Float(val) }
                }

                advancedSlider(
                    title: "Wow Depth",
                    value: Double(cfg.wowDepthCents),
                    range: 0...100,
                    readout: String(format: "±%.1f cents", cfg.wowDepthCents),
                    tooltip: "Peak wow pitch excursion in musical cents (100 cents = 1 semitone). Computed accurately via delay-derivative calculus."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-wow-cents") { $0.wowDepthCents = Float(val) }
                }

                advancedSlider(
                    title: "Flutter Rate",
                    value: Double(cfg.flutterRateHz),
                    range: 2.0...35.0,
                    readout: String(format: "%.1f Hz", cfg.flutterRateHz),
                    tooltip: "Faster mechanical gear-cogging / capstan flutter modulation rate."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-flutter-rate") { $0.flutterRateHz = Float(val) }
                }

                advancedSlider(
                    title: "Flutter Depth",
                    value: Double(cfg.flutterDepthCents),
                    range: 0...50,
                    readout: String(format: "±%.1f cents", cfg.flutterDepthCents),
                    tooltip: "Peak flutter pitch excursion in musical cents."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-flutter-cents") { $0.flutterDepthCents = Float(val) }
                }

                advancedSlider(
                    title: "Irregular Drift",
                    value: Double(cfg.irregularSpeedDepth),
                    range: 0...1,
                    readout: "\(Int((cfg.irregularSpeedDepth * 100).rounded()))%",
                    tooltip: "Zero-mean bounded spring-governor / belt wander (guaranteed zero long-term timing accumulation)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-drift") { $0.irregularSpeedDepth = Float(val) }
                }

                if cfg.medium.isRotationalGrooveMedium || cfg.rpm > 0 {
                    Divider()

                    HStack(spacing: 8) {
                        Text("Turntable Speed")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(width: 125, alignment: .leading)

                        ForEach([(33.333, "33⅓"), (45.0, "45"), (78.26, "78"), (120.0, "120")], id: \.1) { rpmVal, label in
                            Button("\(label) RPM") {
                                eqModel.mutateVintageConfiguration(context: "vintage-rpm") {
                                    $0.rpm = Float(rpmVal)
                                    $0.wowRateHz = Float(rpmVal / 60.0)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .tint(abs(Double(cfg.rpm) - rpmVal) < 0.8 ? .orange : nil)
                        }

                        Spacer()

                        Text(String(format: "%.1f RPM", cfg.rpm))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }

                advancedSlider(
                    title: "Exact Speed",
                    value: Double(cfg.rpm),
                    range: 0...200,
                    readout: String(format: "%.1f RPM", cfg.rpm),
                    tooltip: "Scratch repetition speed. Zero stops rotational scratches; wow rate remains independently adjustable."
                ) { value in
                    eqModel.mutateVintageConfiguration(context: "vintage-rpm") { $0.rpm = Float(value) }
                }

                    HStack(spacing: 12) {
                        Text("Periodic Scratches")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(width: 125, alignment: .leading)

                        Stepper(
                            value: Binding(
                                get: { cfg.scratchCount },
                                set: { count in
                                    eqModel.mutateVintageConfiguration(context: "vintage-scratch-count") {
                                        $0.scratchCount = count
                                        if count > 0 && $0.scratchLevelDB <= -59.5 {
                                            $0.scratchLevelDB = -20.0
                                        }
                                    }
                                }
                            ),
                            in: 0...4
                        ) {
                            Text("\(cfg.scratchCount) per revolution")
                                .font(.caption.monospacedDigit())
                        }
                        .controlSize(.small)
                        .help("Physical scratches locked to turntable angular phase that recur once every revolution.")

                        Spacer()
                    }

                    if cfg.scratchCount > 0 {
                        advancedSlider(
                            title: "Scratch Level",
                            value: Double(cfg.scratchLevelDB),
                            range: -60 ... 0,
                            readout: dBOrOffText(cfg.scratchLevelDB),
                            tooltip: "Amplitude of recurring once-per-revolution stylus scratch transients."
                        ) { val in
                            eqModel.mutateVintageConfiguration(context: "vintage-scratch-db") { $0.scratchLevelDB = Float(val) }
                        }
                    }
                }
            }

            // 3. Surface Noise, Crackle, Rumble & Electrical Hum
            advancedSectionBox(title: "3. Surface Noise, Transients, Mechanical Rumble & Hum", icon: "sparkles") {
                advancedSlider(
                    title: "Surface Texture",
                    value: Double(cfg.surfaceNoiseLevelDB),
                    range: -60 ... -6,
                    readout: dBOrOffText(cfg.surfaceNoiseLevelDB),
                    tooltip: "Filtered pink + granular surface hiss and rotational swish."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-surf-db") { $0.surfaceNoiseLevelDB = Float(val) }
                }

                advancedSlider(
                    title: "Crackle Density",
                    value: Double(cfg.crackleDensityPerSecond),
                    range: 0...200,
                    readout: String(format: "%.1f /s", cfg.crackleDensityPerSecond),
                    tooltip: "Mean Poisson event rate of fine surface crackle bursts (consistent across all sample rates and buffer sizes)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-crackle-rate") { $0.crackleDensityPerSecond = Float(val) }
                }

                advancedSlider(
                    title: "Crackle Level",
                    value: Double(cfg.crackleLevelDB),
                    range: -60 ... 0,
                    readout: dBOrOffText(cfg.crackleLevelDB),
                    tooltip: "Amplitude of fine resonant crackle transients."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-crackle-db") { $0.crackleLevelDB = Float(val) }
                }

                advancedSlider(
                    title: "Dust & Pop Rate",
                    value: Double(cfg.dustClickDensityPerSecond),
                    range: 0...40,
                    readout: String(format: "%.1f /s", cfg.dustClickDensityPerSecond),
                    tooltip: "Mean Poisson event rate of larger dust clicks and low-mid groove pops."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-click-rate") { $0.dustClickDensityPerSecond = Float(val) }
                }

                advancedSlider(
                    title: "Dust & Pop Level",
                    value: Double(cfg.dustClickLevelDB),
                    range: -60 ... 0,
                    readout: dBOrOffText(cfg.dustClickLevelDB),
                    tooltip: "Amplitude of dust clicks and deeper pops."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-click-db") { $0.dustClickLevelDB = Float(val) }
                }

                advancedSlider(
                    title: "Mechanical Rumble",
                    value: Double(cfg.rumbleLevelDB),
                    range: -60 ... -10,
                    readout: dBOrOffText(cfg.rumbleLevelDB),
                    tooltip: "Bearing, platter, and motor vibration noise (high-passed at 28 Hz to protect speaker excursion and limiter headroom)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-rumble-db") { $0.rumbleLevelDB = Float(val) }
                }

                Divider()

                HStack(spacing: 10) {
                    Toggle(
                        "Electrical Mains Hum",
                        isOn: Binding(
                            get: { cfg.humEnabled },
                            set: { enabled in
                                eqModel.mutateVintageConfiguration(context: "vintage-hum-en") {
                                    $0.humEnabled = enabled
                                    if enabled && $0.humLevelDB <= -59.5 {
                                        $0.humLevelDB = -46.0
                                    }
                                }
                            }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .help("Optional 50/60 Hz power-supply hum (disabled by default on purely acoustic gramophones and wax cylinders).")

                    Spacer()

                    Picker(
                        "Mains",
                        selection: Binding(
                            get: { cfg.humFrequencyHz < 55.0 ? 50 : 60 },
                            set: { hz in
                                eqModel.mutateVintageConfiguration(context: "vintage-hum-hz") { $0.humFrequencyHz = Float(hz) }
                            }
                        )
                    ) {
                        Text("50 Hz (UK/EU)").tag(50)
                        Text("60 Hz (US/JP)").tag(60)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .frame(width: 170)
                    .disabled(!cfg.humEnabled)
                }

                if cfg.humEnabled {
                    advancedSlider(
                        title: "Hum Level",
                        value: Double(cfg.humLevelDB),
                        range: -60 ... -12,
                        readout: dBOrOffText(cfg.humLevelDB),
                        tooltip: "Fundamental electrical hum level."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-hum-db") { $0.humLevelDB = Float(val) }
                    }

                    advancedSlider(
                        title: "Hum Harmonics",
                        value: Double(cfg.humHarmonics),
                        range: 0...1,
                        readout: "\(Int((cfg.humHarmonics * 100).rounded()))%",
                        tooltip: "2nd and 3rd harmonic buzz (100/150 Hz or 120/180 Hz) from tube rectifier ripple."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-hum-harm") { $0.humHarmonics = Float(val) }
                    }
                }
            }

            // 4. Dynamics, Saturation & Silence Behaviour
            advancedSectionBox(title: "4. Nonlinear Saturation, Vintage Compression & Silence", icon: "bolt.horizontal.circle") {
                advancedSlider(
                    title: "Saturation Drive",
                    value: Double(cfg.saturationDriveDB),
                    range: 0...24,
                    readout: String(format: "+%.1f dB", cfg.saturationDriveDB),
                    tooltip: "Input drive into 2x oversampled soft-clipping waveshaper with drive compensation."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-sat-drive") { $0.saturationDriveDB = Float(val) }
                }

                advancedSlider(
                    title: "Saturation Mix",
                    value: Double(cfg.saturationMix),
                    range: 0...1,
                    readout: "\(Int((cfg.saturationMix * 100).rounded()))%",
                    tooltip: "Dry/wet blend of the nonlinear waveshaper stage."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-sat-mix") { $0.saturationMix = Float(val) }
                }

                advancedSlider(
                    title: "Asymmetry (Even)",
                    value: Double(cfg.saturationAsymmetry),
                    range: 0...0.6,
                    readout: "\(Int((cfg.saturationAsymmetry * 100).rounded()))%",
                    tooltip: "Asymmetric diaphragm/triode transfer bias introducing warm 2nd-order even harmonics (followed by 18 Hz DC blocker)."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-sat-asym") { $0.saturationAsymmetry = Float(val) }
                }

                advancedSlider(
                    title: "Upper-Mid Breakup",
                    value: Double(cfg.distortionTiltDB),
                    range: 0...12,
                    readout: String(format: "+%.1f dB", cfg.distortionTiltDB),
                    tooltip: "Pre-emphasizes upper-midrange frequencies (~1.4 kHz) into the saturator to model mica soundbox breakup on loud vocals and brass."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-sat-tilt") { $0.distortionTiltDB = Float(val) }
                }

                advancedSlider(
                    title: "Channel Balance",
                    value: Double(cfg.channelImbalanceDB),
                    range: -3...3,
                    readout: String(format: "%+.1f dB", cfg.channelImbalanceDB),
                    tooltip: "Subtle cartridge/tape-head left-right gain asymmetry when stereo width is above 0%."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-imbalance") { $0.channelImbalanceDB = Float(val) }
                }

                Divider()

                Toggle(
                    "Vintage Dynamic Compression",
                    isOn: Binding(
                        get: { cfg.compressionEnabled },
                        set: { enabled in
                            eqModel.mutateVintageConfiguration(context: "vintage-comp-en") { $0.compressionEnabled = enabled }
                        }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.caption)
                .help("Simulates limited dynamic range of mechanical cutting lathes, AM broadcast limiters, or tape saturation (independent of final safety limiter).")

                if cfg.compressionEnabled {
                    advancedSlider(
                        title: "Comp Threshold",
                        value: Double(cfg.compressionThresholdDB),
                        range: -40...0,
                        readout: String(format: "%.1f dB", cfg.compressionThresholdDB),
                        tooltip: "Level above which vintage dynamic compression begins."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-comp-thresh") { $0.compressionThresholdDB = Float(val) }
                    }

                    advancedSlider(
                        title: "Comp Ratio",
                        value: Double(cfg.compressionRatio),
                        range: 1.0...12.0,
                        readout: String(format: "%.1f : 1", cfg.compressionRatio),
                        tooltip: "Vintage compression ratio."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-comp-ratio") { $0.compressionRatio = Float(val) }
                    }

                    advancedSlider(
                        title: "Comp Attack",
                        value: Double(cfg.compressionAttackMs),
                        range: 0.5...100.0,
                        readout: String(format: "%.1f ms", cfg.compressionAttackMs),
                        tooltip: "Compressor attack time constant in milliseconds."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-comp-atk") { $0.compressionAttackMs = Float(val) }
                    }

                    advancedSlider(
                        title: "Comp Release",
                        value: Double(cfg.compressionReleaseMs),
                        range: 15.0...600.0,
                        readout: String(format: "%.0f ms", cfg.compressionReleaseMs),
                        tooltip: "Compressor release time constant in milliseconds."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-comp-rel") { $0.compressionReleaseMs = Float(val) }
                    }

                    advancedSlider(
                        title: "Comp Makeup",
                        value: Double(cfg.compressionMakeupDB),
                        range: 0...18,
                        readout: String(format: "+%.1f dB", cfg.compressionMakeupDB),
                        tooltip: "Compressor makeup gain in dB."
                    ) { val in
                        eqModel.mutateVintageConfiguration(context: "vintage-comp-makeup") { $0.compressionMakeupDB = Float(val) }
                    }
                }

                Divider()

                advancedSlider(
                    title: "Output Trim",
                    value: Double(cfg.outputCompensationDB),
                    range: -18...18,
                    readout: String(format: "%+.1f dB", cfg.outputCompensationDB),
                    tooltip: "Compensates perceived loudness loss from narrow acoustic bandwidth restriction so A/B comparisons stay level-matched."
                ) { val in
                    eqModel.mutateVintageConfiguration(context: "vintage-out-comp") { $0.outputCompensationDB = Float(val) }
                }

                HStack(spacing: 10) {
                    Text("Noise in Silence")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 125, alignment: .leading)

                    Picker(
                        "",
                        selection: Binding(
                            get: { cfg.noiseBehaviour },
                            set: { mode in
                                eqModel.mutateVintageConfiguration(context: "vintage-noise-mode") { $0.noiseBehaviour = mode }
                            }
                        )
                    ) {
                        ForEach(VintageNoiseBehaviour.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .help("‘When Audio Is Playing’ retains surface noise between musical phrases and fades to silence using the threshold, hold, and fade settings below.")
                }

                if cfg.noiseBehaviour == .whenAudioPresent {
                    advancedSlider(
                        title: "Silence Threshold",
                        value: Double(cfg.silenceThresholdDB),
                        range: -78 ... -30,
                        readout: String(format: "%.1f dB", cfg.silenceThresholdDB),
                        tooltip: "Input level below which playback is considered silent."
                    ) { value in
                        eqModel.mutateVintageConfiguration(context: "vintage-silenceThresholdDB") { $0.silenceThresholdDB = Float(value) }
                    }

                    advancedSlider(
                        title: "Silence Hold",
                        value: Double(cfg.silenceHoldMs),
                        range: 100...8000,
                        readout: String(format: "%.1f ms", cfg.silenceHoldMs),
                        tooltip: "How long surface noise continues after the input falls below the threshold."
                    ) { value in
                        eqModel.mutateVintageConfiguration(context: "vintage-silenceHoldMs") { $0.silenceHoldMs = Float(value) }
                    }

                    advancedSlider(
                        title: "Noise Fade",
                        value: Double(cfg.silenceReleaseMs),
                        range: 100...6000,
                        readout: String(format: "%.1f ms", cfg.silenceReleaseMs),
                        tooltip: "How gradually noise fades after the silence hold expires."
                    ) { value in
                        eqModel.mutateVintageConfiguration(context: "vintage-silenceReleaseMs") { $0.silenceReleaseMs = Float(value) }
                    }

                }
            }
        }
    }

    // MARK: - Reusable Row Helpers

    private func advancedSectionBox<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundColor(.orange)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.primary)
            }
            .padding(.bottom, 2)

            content()
        }
        .padding(10)
        .background(Color.primary.opacity(0.035))
        .cornerRadius(8)
    }

    private func macroSliderRow(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        readout: String,
        tooltip: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(.secondary)
                .frame(width: 112, alignment: .leading)

            Slider(
                value: Binding(
                    get: { value },
                    set: { onChange($0) }
                ),
                in: range
            )
            .controlSize(.small)
            .accessibilityLabel(title)
            .help(tooltip)

            TextField(
                title,
                value: Binding(
                    get: { value },
                    set: { newValue in
                        guard newValue.isFinite else { return }
                        onChange(min(max(newValue, range.lowerBound), range.upperBound))
                    }
                ),
                format: .number.precision(.fractionLength(0...2))
            )
            .textFieldStyle(.roundedBorder)
            .font(.caption.monospacedDigit())
            .multilineTextAlignment(.trailing)
            .frame(width: 66)
            .accessibilityLabel("\(title), exact value")
            .help("\(tooltip) Range: \(range.lowerBound) to \(range.upperBound).")

            Text(readout)
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 104, alignment: .trailing)
        }
    }

    private func advancedSlider(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        readout: String,
        tooltip: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 125, alignment: .leading)

            Slider(
                value: Binding(
                    get: { value },
                    set: { onChange($0) }
                ),
                in: range
            )
            .controlSize(.small)
            .accessibilityLabel(title)
            .help(tooltip)

            TextField(
                title,
                value: Binding(
                    get: { value },
                    set: { newValue in
                        guard newValue.isFinite else { return }
                        onChange(min(max(newValue, range.lowerBound), range.upperBound))
                    }
                ),
                format: .number.precision(.fractionLength(0...2))
            )
            .textFieldStyle(.roundedBorder)
            .font(.caption.monospacedDigit())
            .multilineTextAlignment(.trailing)
            .frame(width: 66)
            .accessibilityLabel("\(title), exact value")
            .help("\(tooltip) Range: \(range.lowerBound) to \(range.upperBound).")

            Text(readout)
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 84, alignment: .trailing)
        }
    }

    // MARK: - Formatting Helpers

    private var activeTitleText: String {
        if let preset = eqModel.selectedVintagePreset {
            return preset.rawValue
        }
        return "Custom Vintage (\(cfg.medium.displayName))"
    }

    private var activeSummaryCaption: String {
        let widthText = cfg.stereoWidth < 0.03 ? "Mono" : "\(Int((cfg.stereoWidth * 100).rounded()))% Stereo"
        let bwText = String(format: "%.0f–%.0f Hz", cfg.highPassHz, cfg.lowPassHz)
        return "\(widthText) • \(bwText) • \(Int((cfg.intensity * 100).rounded()))% Intensity"
    }

    private func dBOrOffText(_ db: Float) -> String {
        if db <= VintageEffectConfiguration.silenceFloorDB + 0.1 {
            return "Off"
        }
        return String(format: "%.1f dB", db)
    }

    private func stereoWidthLabel(_ width: Float) -> String {
        if width <= 0.01 {
            return "0% (Mono)"
        } else if width >= 0.99 {
            return "100% (Stereo)"
        }
        return "\(Int((width * 100).rounded()))%"
    }

    private func mediumIconName(_ medium: VintagePlaybackMedium) -> String {
        switch medium {
        case .waxCylinder:
            return "cylinder.split.1x2"
        case .acousticGramophone, .shellacElectric, .jukebox45, .vinylLP:
            return "opticaldisc"
        case .amRadio:
            return "radio"
        case .cassetteTape:
            return "recordingtape"
        }
    }
}
