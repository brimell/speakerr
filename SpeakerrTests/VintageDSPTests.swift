import XCTest
@testable import SpeakerrAudio

final class VintageDSPTests: XCTestCase {
    func testMissingFieldsDisableVintage() throws {
        let config = try JSONDecoder().decode(VintageEffectConfiguration.self, from: Data("{}".utf8))
        XCTAssertFalse(config.isEffectivelyActive)
    }

    func testEveryPresetRoundTrips() throws {
        for preset in VintagePreset.allCases {
            let config = preset.configuration
            XCTAssertTrue(config.isEffectivelyActive)
            XCTAssertEqual(try JSONDecoder().decode(VintageEffectConfiguration.self,
                from: JSONEncoder().encode(config)), config)
        }
    }

    func testGramophoneBandwidthAndHorn() {
        let config = VintagePreset.acousticGramophone1920s.configuration
        XCTAssertLessThan(config.colorationResponseDB(at: 50, sampleRate: 48_000), -20)
        XCTAssertLessThan(config.colorationResponseDB(at: 12_000, sampleRate: 48_000), -20)
        XCTAssertGreaterThan(config.colorationResponseDB(at: 1500, sampleRate: 48_000), 2)
        XCTAssertFalse(config.humEnabled)
    }

    func testDeterministicProcessingIndependentOfCallbackSize() {
        let input = (0..<24_000).map { Float(sin(Double($0) * 0.17) * 0.1) }
        for rate: Float in [44_100, 48_000, 88_200, 96_000] {
            let cfg = VintagePreset.acousticGramophone1920s.configuration
            let whole = VintageAudioProcessor(sampleRate: rate, initialConfiguration: cfg, seed: 42)
                .processForTesting(left: input, right: input)
            let processor = VintageAudioProcessor(sampleRate: rate, initialConfiguration: cfg, seed: 42)
            var output = [Float]()
            for start in stride(from: 0, to: input.count, by: 127) {
                let block = Array(input[start..<min(start + 127, input.count)])
                output += processor.processForTesting(left: block, right: block).left
            }
            XCTAssertEqual(output, whole.left)
            XCTAssertTrue(output.allSatisfy { $0.isFinite })
            XCTAssertEqual(whole.left, whole.right, "Mono remains coherent at \(rate)")
        }
    }

    func testSilenceAndDisabledTransparency() {
        let input: [Float] = [0.1, -0.2, 0.3, -0.4]
        let bypass = VintageAudioProcessor().processForTesting(left: input, right: input.reversed())
        XCTAssertEqual(bypass.left, input)
        XCTAssertEqual(bypass.right, input.reversed())
        let cfg = VintagePreset.acousticGramophone1920s.configuration
        let silence = [Float](repeating: 0, count: 96_000)
        let output = VintageAudioProcessor(initialConfiguration: cfg).processForTesting(left: silence, right: silence)
        XCTAssertTrue(output.left.allSatisfy { abs($0) < 0.00001 })
    }

    func testHandoffRetainsWholeSnapshots() {
        let box = VintageConfigTransferBox()
        DispatchQueue.concurrentPerform(iterations: 1000) { index in
            if index.isMultiple(of: 2) {
                box.store(VintagePreset.allCases[index % VintagePreset.allCases.count].configuration)
            } else if let value = box.tryLoad() {
                XCTAssertTrue(value == .disabled || VintagePreset.allCases.contains { $0.configuration == value })
            }
        }
    }
}
