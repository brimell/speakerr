import AVFoundation
import Foundation
import SpeakerrAudio

/// Development-only renderer; uses exactly the live DSP with deterministic seed.
enum VintageOfflineRender {
    static func run(_ arguments: [String]) throws {
        guard arguments.count == 3, let index = Int(arguments[0]),
              VintagePreset.allCases.indices.contains(index) else {
            throw NSError(domain: "VintageRender", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "Usage: speakerr-test vintage-render <preset-index 0...6> <input.wav|input.aiff|sine|sweep|impulse|silence|multitone|pink> <output.wav>"])
        }
        let rate = 48_000.0
        let generated = ["sine", "sweep", "impulse", "silence", "multitone", "pink"].contains(arguments[1])
        let input = generated ? nil : try AVAudioFile(forReading: URL(fileURLWithPath: arguments[1]))
        let sampleRate = input?.processingFormat.sampleRate ?? rate
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let output = try AVAudioFile(forWriting: URL(fileURLWithPath: arguments[2]), settings: format.settings)
        let processor = VintageAudioProcessor(sampleRate: Float(sampleRate),
            initialConfiguration: VintagePreset.allCases[index].configuration, seed: 42)
        let total = input?.length ?? Int64(sampleRate * 10)
        var offset: Int64 = 0
        var rng = VintagePRNG(seed: 42)
        var pink: Float = 0
        while offset < total {
            let count = AVAudioFrameCount(min(1024, total - offset))
            let buffer: AVAudioPCMBuffer
            if let input {
                guard input.processingFormat.channelCount <= 2 else {
                    throw NSError(domain: "VintageRender", code: 2, userInfo: [NSLocalizedDescriptionKey: "Use mono or stereo input."])
                }
                let source = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: count)!
                try input.read(into: source, frameCount: count)
                buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
                buffer.frameLength = source.frameLength
                for channel in 0..<2 {
                    for frame in 0..<Int(source.frameLength) {
                        buffer.floatChannelData![channel][frame] = source.floatChannelData![min(channel, Int(input.processingFormat.channelCount) - 1)][frame]
                    }
                }
            } else {
                buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
                buffer.frameLength = count
                for frame in 0..<Int(count) {
                    let t = Double(offset + Int64(frame)) / sampleRate
                    let value: Float
                    switch arguments[1] {
                    case "sine": value = Float(0.15 * sin(2 * .pi * 1000 * t))
                    case "sweep":
                        let k = log(20_000.0 / 20) / 10
                        value = Float(0.15 * sin(2 * .pi * 20 * (exp(k * t) - 1) / k))
                    case "impulse": value = offset + Int64(frame) == 0 ? 0.5 : 0
                    case "multitone": value = Float([100.0, 500, 1500, 5000].reduce(0) { $0 + 0.04 * sin(2 * .pi * $1 * t) })
                    case "pink":
                        // Approximate low-frequency-weighted diagnostic noise.
                        pink = 0.98 * pink + 0.02 * rng.nextBipolar()
                        value = pink * 0.5
                    default: value = 0
                    }
                    buffer.floatChannelData![0][frame] = value
                    buffer.floatChannelData![1][frame] = value
                }
            }
            guard buffer.frameLength > 0 else { break }
            processor.process(left: buffer.floatChannelData![0], right: buffer.floatChannelData![1], frameCount: Int(buffer.frameLength))
            try output.write(from: buffer)
            offset += Int64(buffer.frameLength)
        }
        print("Rendered \(offset) frames at \(sampleRate) Hz using \(VintagePreset.allCases[index].rawValue)")
    }
}
