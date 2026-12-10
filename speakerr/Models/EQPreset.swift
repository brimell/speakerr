import Foundation
import SpeakerrAudio

// Built-in presets
enum BuiltInPreset: String, CaseIterable, Identifiable {
    case flat = "Flat"
    case bassBoost = "Bass Boost"
    case trebleBoost = "Treble Boost"
    case vocal = "Vocal"
    case rock = "Rock"
    case electronic = "Electronic"
    case acoustic = "Acoustic"

    var id: String { rawValue }

    var bands: [EQBand] {
        EQBand.tenBand(withGains: values)
    }

    var values: [Float] {
        switch self {
        case .flat:
            return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .bassBoost:
            return [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]
        case .trebleBoost:
            return [0, 0, 0, 0, 0, 0, 2, 4, 5, 6]
        case .vocal:
            return [-2, -1, 0, 2, 4, 4, 3, 2, 0, -1]
        case .rock:
            return [5, 4, 2, 0, -1, 0, 2, 4, 5, 5]
        case .electronic:
            return [5, 4, 2, 0, -2, -2, 0, 2, 4, 5]
        case .acoustic:
            return [3, 2, 1, 1, 2, 2, 2, 3, 3, 2]
        }
    }
}

// Custom user preset
struct CustomPreset: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var values: [Float]
    var parametricBands: [EQBand]?
    var preGain: Float
    var outputGain: Float
    var limiterEnabled: Bool
    var limiterCeilingDB: Float
    var vintageConfiguration: VintageEffectConfiguration?

    init(name: String, values: [Float], vintageConfiguration: VintageEffectConfiguration? = nil) {
        self.id = UUID()
        self.name = name
        self.values = values
        self.parametricBands = EQBand.tenBand(withGains: values)
        self.preGain = 0.0
        self.outputGain = 0.0
        self.limiterEnabled = false
        self.limiterCeilingDB = -1.0
        self.vintageConfiguration = vintageConfiguration
    }

    init(
        name: String,
        bands: [EQBand],
        preGain: Float = 0.0,
        outputGain: Float = 0.0,
        limiterEnabled: Bool = false,
        limiterCeilingDB: Float = -1.0,
        vintageConfiguration: VintageEffectConfiguration? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.values = bands.map { $0.gain }
        self.parametricBands = bands
        self.preGain = preGain
        self.outputGain = outputGain
        self.limiterEnabled = limiterEnabled
        self.limiterCeilingDB = limiterCeilingDB
        self.vintageConfiguration = vintageConfiguration
    }

    var effectiveBands: [EQBand] {
        parametricBands ?? EQBand.tenBand(withGains: values)
    }

    var effectiveVintageConfiguration: VintageEffectConfiguration {
        vintageConfiguration ?? .disabled
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case values
        case parametricBands
        case preGain
        case outputGain
        case limiterEnabled
        case limiterCeilingDB
        case vintageConfiguration
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        values = try container.decode([Float].self, forKey: .values)
        parametricBands = try container.decodeIfPresent([EQBand].self, forKey: .parametricBands)
        preGain = try container.decodeIfPresent(Float.self, forKey: .preGain) ?? 0.0
        outputGain = try container.decodeIfPresent(Float.self, forKey: .outputGain) ?? 0.0
        limiterEnabled = try container.decodeIfPresent(Bool.self, forKey: .limiterEnabled) ?? false
        limiterCeilingDB = try container.decodeIfPresent(Float.self, forKey: .limiterCeilingDB) ?? -1.0
        vintageConfiguration = try container.decodeIfPresent(VintageEffectConfiguration.self, forKey: .vintageConfiguration)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(values, forKey: .values)
        try container.encode(parametricBands, forKey: .parametricBands)
        try container.encode(preGain, forKey: .preGain)
        try container.encode(outputGain, forKey: .outputGain)
        try container.encode(limiterEnabled, forKey: .limiterEnabled)
        try container.encode(limiterCeilingDB, forKey: .limiterCeilingDB)
        try container.encodeIfPresent(vintageConfiguration, forKey: .vintageConfiguration)
    }
}

// Manager for custom presets
class PresetManager: ObservableObject {
    @Published var customPresets: [CustomPreset] = []

    private let presetsKey = "custom_presets"

    init() {
        loadPresets()
    }

    func savePreset(
        name: String,
        bands: [EQBand],
        preGain: Float = 0.0,
        outputGain: Float = 0.0,
        limiterEnabled: Bool = false,
        limiterCeilingDB: Float = -1.0,
        vintageConfiguration: VintageEffectConfiguration? = nil
    ) {
        let storedVintage = (vintageConfiguration?.isConfigured == true) ? vintageConfiguration : nil
        let preset = CustomPreset(
            name: name,
            bands: bands,
            preGain: preGain,
            outputGain: outputGain,
            limiterEnabled: limiterEnabled,
            limiterCeilingDB: limiterCeilingDB,
            vintageConfiguration: storedVintage
        )
        customPresets.append(preset)
        persistPresets()
    }

    func deletePreset(_ preset: CustomPreset) {
        customPresets.removeAll { $0.id == preset.id }
        persistPresets()
    }

    func updatePreset(
        _ preset: CustomPreset,
        bands: [EQBand],
        preGain: Float = 0.0,
        outputGain: Float = 0.0,
        limiterEnabled: Bool = false,
        limiterCeilingDB: Float = -1.0,
        vintageConfiguration: VintageEffectConfiguration? = nil
    ) {
        if let index = customPresets.firstIndex(where: { $0.id == preset.id }) {
            customPresets[index].values = bands.map { $0.gain }
            customPresets[index].parametricBands = bands
            customPresets[index].preGain = preGain
            customPresets[index].outputGain = outputGain
            customPresets[index].limiterEnabled = limiterEnabled
            customPresets[index].limiterCeilingDB = limiterCeilingDB
            customPresets[index].vintageConfiguration = (vintageConfiguration?.isConfigured == true) ? vintageConfiguration : nil
            persistPresets()
        }
    }

    func replacePresets(with presets: [CustomPreset]) {
        customPresets = presets
        persistPresets()
    }

    private func loadPresets() {
        guard let data = UserDefaults.standard.data(forKey: presetsKey),
              let presets = try? JSONDecoder().decode([CustomPreset].self, from: data) else {
            return
        }
        customPresets = presets
    }

    private func persistPresets() {
        if let data = try? JSONEncoder().encode(customPresets) {
            UserDefaults.standard.set(data, forKey: presetsKey)
        }
    }
}
