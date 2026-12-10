import Darwin
import AVFoundation
import Foundation
import SpeakerrAudio

private enum CLIError: LocalizedError {
    case missingOptionValue(String)
    case unknownOption(String)
    case outputNotFound(String)
    case inputNotFound(String)
    case invalidNumber(option: String, value: String)
    case invalidSelection

    var errorDescription: String? {
        switch self {
        case .missingOptionValue(let option): "Missing value for \(option)."
        case .unknownOption(let option): "Unknown option \(option)."
        case .outputNotFound(let uid): "No available non-aggregate output has UID \(uid)."
        case .inputNotFound(let uid): "No available input has UID \(uid)."
        case .invalidNumber(let option, let value): "Invalid numeric value '\(value)' for \(option)."
        case .invalidSelection: "Enter the number of an available output device."
        }
    }
}

@main
struct SpeakerrTest {
    static func main() async {
        setbuf(stdout, nil)
        setbuf(stderr, nil)
        do {
            let arguments = Array(CommandLine.arguments.dropFirst())
            switch arguments.first {
            case "vintage-render":
                try VintageOfflineRender.run(Array(arguments.dropFirst()))
            case "devices":
                try printDevices()
            case "play":
                try await play(arguments: Array(arguments.dropFirst()))
            case "calibrate":
                try await calibrate(arguments: Array(arguments.dropFirst()))
            case "calibrate-multi":
                try await calibrateMulti(arguments: Array(arguments.dropFirst()))
            case "system-audio":
                try await systemAudio(arguments: Array(arguments.dropFirst()))
            default:
                printUsage()
                if !arguments.isEmpty { exit(EXIT_FAILURE) }
            }
        } catch {
            fputs("speakerr-test: \(error.localizedDescription)\n", stderr)
            exit(EXIT_FAILURE)
        }
    }

    private static func printUsage() {
        print("""
        Usage:
          speakerr-test devices
          speakerr-test play [--output-a <uid>] [--output-b <uid>]
          speakerr-test calibrate [--output-a <uid>] [--output-b <uid>] [--input <uid>]
                                 [--gain <0.01...0.5>] [--verbose]
                                 [--stability]
                                 [--save-diagnostics <directory>]
          speakerr-test system-audio [--output-a <uid>] [--output-b <uid>] [--input <uid>]
                                 [--system-input <uid>] [--gain <0.01...0.5>]
        """)
    }

    private static func printDevices() throws {
        let discovery = AudioDeviceDiscovery()
        print("OUTPUTS")
        for (index, device) in try discovery.outputDevices().enumerated() {
            let unsupported = device.isAggregate ? " [aggregate: unavailable for nesting]" : ""
            print("[\(index)] \(device.name)\(unsupported)")
            print("    uid=\(device.id) coreAudioID=\(device.coreAudioID) transport=\(device.transport.rawValue) rate=\(device.sampleRate)Hz channels=\(device.channelCount)")
        }

        print("\nMICROPHONES / INPUTS")
        for (index, device) in try discovery.inputDevices().enumerated() {
            print("[\(index)] \(device.name)")
            print("    uid=\(device.id) coreAudioID=\(device.coreAudioID) transport=\(device.transport.rawValue) rate=\(device.sampleRate)Hz channels=\(device.channelCount)")
        }
    }

    private static func play(arguments: [String]) async throws {
        let options = try parseOptions(arguments)
        let outputs = try AudioDeviceDiscovery().outputDevices().filter { !$0.isAggregate }
        guard outputs.count >= 2 else { throw AudioRoutingError.requiresAtLeastTwoOutputs }

        print("Available non-aggregate outputs:")
        for (index, output) in outputs.enumerated() {
            print("[\(index)] \(output.name) — \(output.transport.rawValue), \(output.channelCount)ch, \(output.sampleRate)Hz")
        }

        let outputA = try selectOutput(label: "A", uid: options.outputA, outputs: outputs)
        let outputB = try selectOutput(label: "B", uid: options.outputB, outputs: outputs)
        guard outputA.id != outputB.id else { throw AudioRoutingError.duplicateOutput }

        let backend = CoreAudioAggregateRoutingBackend()
        try await backend.configureOutputs([outputA, outputB])
        try await backend.start()

        signal(SIGINT, SIG_IGN)
        let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        signalSource.setEventHandler {
            Task {
                await backend.stop()
                fputs("\nStopped.\n", stderr)
                exit(EXIT_SUCCESS)
            }
        }
        signalSource.resume()

        let status = backend.status()
        print("""

        Playing a repeating broadband transient.
        A: \(outputA.name) (uid=\(outputA.id))
        B: \(outputB.name) (uid=\(outputB.id))
        Sample rate: \(status.sampleRate ?? 0) Hz
        Clock source: \(status.clockDeviceUID ?? "unknown")
        Drift compensated: \(status.driftCompensatedDeviceUIDs.joined(separator: ", "))

        Commands: a|b +0.1, -0.1, +1, -1, +10, -10, or absolute milliseconds.
        Also: status, help, quit
        """)

        while let line = readLine(strippingNewline: true) {
            guard let command = InteractiveDelayCommand.parse(line) else {
                print("Unrecognised command. Enter 'help' for examples.")
                continue
            }
            switch command {
            case .adjust(let device, let delta):
                let target = device == "a" ? outputA.id : outputB.id
                let current = backend.status().outputs.first(where: { $0.id == target })?.delayMilliseconds ?? 0
                let adjusted = max(0, min(FractionalDelayLine.maximumDelayMilliseconds, current + delta))
                try await backend.setDelay(deviceID: target, milliseconds: adjusted)
                printStatus(backend.status())
            case .set(let device, let milliseconds):
                let target = device == "a" ? outputA.id : outputB.id
                try await backend.setDelay(deviceID: target, milliseconds: milliseconds)
                printStatus(backend.status())
            case .status:
                printStatus(backend.status())
            case .help:
                print("Examples: 'a +10', 'b -0.1', 'a 73.4', 'status', 'quit'")
            case .quit:
                await backend.stop()
                signalSource.cancel()
                print("Stopped.")
                return
            }
        }
        await backend.stop()
        signalSource.cancel()
    }

    private struct CalibrationOptions {
        var outputA: String?
        var outputB: String?
        var input: String?
        var gain = 0.12
        var verbose = false
        var diagnosticsDirectory: String?
        var stability = false
    }

    private static func calibrate(arguments: [String]) async throws {
        let options = try parseCalibrationOptions(arguments)
        let discovery = AudioDeviceDiscovery()
        let outputs = try discovery.outputDevices().filter { !$0.isAggregate }
        let inputs = try discovery.inputDevices()
        guard outputs.count >= 2 else { throw AudioRoutingError.requiresAtLeastTwoOutputs }

        print("Available non-aggregate outputs:")
        for (index, output) in outputs.enumerated() {
            print("[\(index)] \(output.name) — \(output.transport.rawValue), \(output.channelCount)ch, \(output.sampleRate)Hz")
        }
        let outputA = try selectOutput(label: "A", uid: options.outputA, outputs: outputs)
        let outputB = try selectOutput(label: "B", uid: options.outputB, outputs: outputs)
        guard outputA.id != outputB.id else { throw AudioRoutingError.duplicateOutput }

        print("\nAvailable microphones / inputs:")
        for (index, input) in inputs.enumerated() {
            print("[\(index)] \(input.name) — \(input.transport.rawValue), \(input.channelCount)ch, \(input.sampleRate)Hz")
        }
        let input = try selectInput(uid: options.input, inputs: inputs)
        guard await requestMicrophoneAccess() else {
            throw CalibrationSessionError.inputUnavailable("\(input.name) (microphone permission denied)")
        }

        var configuration = CalibrationExperimentConfiguration()
        configuration.level = options.gain
        if options.stability { configuration.stabilityMeasurementOffsetsSeconds = [0, 30, 60, 120, 300] }
        let session = try AcousticCalibrationSession(outputs: [outputA, outputB], input: input, configuration: configuration)
        var completedPasses: [CalibrationPassMeasurements] = []
        var residuals: [Double] = []
        var compensation = DelayCompensation(calibrationDelayA: 0, calibrationDelayB: 0)
        let convergence = ConvergenceController(targetResidualMilliseconds: configuration.targetResidualMilliseconds, maximumPasses: configuration.maximumPasses)
        var success = false

        print("""

        Output A: \(outputA.name)
          uid=\(outputA.id)
        Output B: \(outputB.name)
          uid=\(outputB.id)
        Input: \(input.name)
          uid=\(input.id)
        Calibration gain: \(String(format: "%.3f", options.gain)) (conservative digital full scale)

        Place the Mac near the listening position and keep the room reasonably quiet.
        Starting one continuous output and microphone-capture session...
        """)

        do {
            try await session.start()
            print("Sample rate: \(Int(session.sampleRate)) Hz")
            print("Output clock: \(outputA.name); drift compensation: \(outputB.name)\n")

            for pass in 0..<configuration.maximumPasses {
                print(pass == 0 ? "Initial measurement" : "Verification pass \(pass)/\(configuration.maximumPasses - 1)")
                let measured = try await session.waitForPass(pass)
                completedPasses.append(measured)
                printPass(measured, outputs: [outputA, outputB], verbose: options.verbose)
                guard measured.canApplyCompensation else {
                    print("Timing estimates are too uncertain; compensation was not applied.")
                    break
                }
                let residual = measured.relativeArrivalBMinusAMilliseconds
                residuals.append(residual)

                if pass > 0, convergence.isSuccessful(residuals: residuals) {
                    success = true
                    print("\nResidual offset: \(String(format: "%.2f", abs(residual))) ms")
                    print("Calibration successful.")
                    break
                }
                if pass == 0, abs(residual) <= configuration.targetResidualMilliseconds {
                    success = true
                    print("\nSpeakers are already within \(String(format: "%.2f", abs(residual))) ms; no compensation required.")
                    print("Calibration successful.")
                    break
                }
                guard convergence.shouldContinue(residuals: residuals) else {
                    print("\nCalibration stopped: residual is unstable or the correction-pass limit was reached.")
                    break
                }

                if residual >= 0 {
                    compensation = DelayCompensation(calibrationDelayA: compensation.calibrationDelayA + residual, calibrationDelayB: compensation.calibrationDelayB)
                } else {
                    compensation = DelayCompensation(calibrationDelayA: compensation.calibrationDelayA, calibrationDelayB: compensation.calibrationDelayB - residual)
                }
                try session.setCalibrationDelays(compensation)
                print("""

                Applying compensation without restarting streams:
                  \(outputA.name): manual +\(String(format: "%.2f", session.manualDelays[0])) ms, calibration +\(String(format: "%.2f", compensation.calibrationDelayA)) ms
                  \(outputB.name): manual +\(String(format: "%.2f", session.manualDelays[1])) ms, calibration +\(String(format: "%.2f", compensation.calibrationDelayB)) ms
                """)
            }

            if success, options.stability {
                print("\nStarting fixed-compensation stability measurements (no further delay changes).")
                for (index, offset) in configuration.stabilityMeasurementOffsetsSeconds.enumerated() {
                    let measured = try await session.waitForPass(configuration.maximumPasses + index)
                    completedPasses.append(measured)
                    print("\nStability t=\(Int(offset)) s")
                    printPass(measured, outputs: [outputA, outputB], verbose: options.verbose)
                }
            }

            if let path = options.diagnosticsDirectory {
                let captured = try session.capturedAudio()
                let reference = try GolayComplementaryPairGenerator(level: configuration.level).generate(sampleRate: session.sampleRate)
                let metadata = CalibrationDiagnosticMetadata(
                    outputUIDs: [outputA.id, outputB.id], outputNames: [outputA.name, outputB.name],
                    inputUID: input.id, inputName: input.name, sampleRate: session.sampleRate,
                    configuration: configuration, emissions: session.allEmissions(), passes: completedPasses,
                    finalCalibrationDelays: [compensation.calibrationDelayA, compensation.calibrationDelayB]
                )
                let url = URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).standardizedFileURL
                try CalibrationDiagnosticWriter.write(directory: url, reference: reference, captured: captured, metadata: metadata)
                print("Diagnostics saved to \(url.path)")
            }
            await session.stop()
        } catch {
            if let path = options.diagnosticsDirectory, session.sampleRate > 0,
               let captured = try? session.capturedAudio(),
               let reference = try? GolayComplementaryPairGenerator(level: configuration.level).generate(sampleRate: session.sampleRate) {
                let metadata = CalibrationDiagnosticMetadata(
                    outputUIDs: [outputA.id, outputB.id], outputNames: [outputA.name, outputB.name], inputUID: input.id, inputName: input.name,
                    sampleRate: session.sampleRate, configuration: configuration, emissions: session.allEmissions(), passes: completedPasses,
                    finalCalibrationDelays: [compensation.calibrationDelayA, compensation.calibrationDelayB]
                )
                let url = URL(fileURLWithPath: path, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).standardizedFileURL
                try? CalibrationDiagnosticWriter.write(directory: url, reference: reference, captured: captured, metadata: metadata)
                fputs("Partial diagnostics saved to \(url.path)\n", stderr)
            }
            await session.stop()
            throw error
        }
        if !success { throw CalibrationSessionError.didNotConverge(residualMilliseconds: residuals.last ?? .infinity) }
    }

    private static func printPass(_ pass: CalibrationPassMeasurements, outputs: [OutputDevice], verbose: Bool) {
        let paired = min(pass.measurementsA.count, pass.measurementsB.count)
        for index in 0..<paired {
            printMeasurement(pass.measurementsA[index], label: "A\(index + 1)", name: outputs[0].name, verbose: verbose)
            printMeasurement(pass.measurementsB[index], label: "B\(index + 1)", name: outputs[1].name, verbose: verbose)
            let relative = pass.measurementsB[index].acousticLatencyMilliseconds - pass.measurementsA[index].acousticLatencyMilliseconds
            print("    paired relative B-A=\(String(format: "%+.2f", relative)) ms")
        }
        for failure in pass.failures { print("  rejected: \(failure)") }
        for (index, estimate) in pass.speakerEstimates.enumerated() {
            print("  \(outputs[index].name): arrival=\(estimate.delayMilliseconds.map { String(format: "%.2f", $0) } ?? "unavailable") ms quality=\(estimate.quality.rawValue) method=\(estimate.method)")
        }
        let relative = pass.relativeArrivalBMinusAMilliseconds
        print("  Relative B-A: \(String(format: "%+.2f", relative)) ms (\(relative >= 0 ? outputs[0].name + " arrives earlier" : outputs[1].name + " arrives earlier"))")
    }

    private static func printMeasurement(_ measurement: AcousticMeasurement, label: String, name: String, verbose: Bool) {
        print("  \(label) \(name): arrival=\(String(format: "%.2f", measurement.acousticLatencyMilliseconds)) ms confidence=\(String(format: "%.2f", measurement.estimate.confidence))")
        if verbose {
            print("    outputFrame=\(measurement.emission.scheduledOutputFrame) outputHost=\(measurement.emission.scheduledOutputHostTime) inputHost=\(measurement.arrivalHostTime)")
            print("    correlation peak=\(String(format: "%.4f", measurement.estimate.peakValue)) second=\(String(format: "%.4f", measurement.estimate.secondBestPeak)) prominence=\(String(format: "%.2f", measurement.estimate.peakProminence)) sampleOffset=\(String(format: "%.3f", measurement.estimate.sampleOffset))")
        }
    }

    private static func selectInput(uid: String?, inputs: [InputDevice]) throws -> InputDevice {
        if let uid {
            guard let input = inputs.first(where: { $0.id == uid }) else { throw CLIError.inputNotFound(uid) }
            return input
        }
        print("Select microphone/input: ", terminator: "")
        guard let line = readLine(), let index = Int(line), inputs.indices.contains(index) else { throw CLIError.invalidSelection }
        return inputs[index]
    }

    private static func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    private static func printStatus(_ status: RoutingStatus) {
        let labels = ["A", "B"]
        for (index, output) in status.outputs.enumerated() {
            print("\(labels[index]) \(output.name): \(String(format: "%.1f", output.delayMilliseconds)) ms")
        }
        if let error = status.lastRenderError {
            print("Render callback error: \(error)")
        }
    }

    private static func selectOutput(label: String, uid: String?, outputs: [OutputDevice]) throws -> OutputDevice {
        if let uid {
            guard let output = outputs.first(where: { $0.id == uid }) else { throw CLIError.outputNotFound(uid) }
            return output
        }
        print("Select output \(label): ", terminator: "")
        guard let line = readLine(), let index = Int(line), outputs.indices.contains(index) else { throw CLIError.invalidSelection }
        return outputs[index]
    }

    private static func parseOptions(_ arguments: [String]) throws -> (outputA: String?, outputB: String?) {
        var outputA: String?
        var outputB: String?
        var index = 0
        while index < arguments.count {
            let option = arguments[index]
            guard option == "--output-a" || option == "--output-b" else { throw CLIError.unknownOption(option) }
            guard arguments.indices.contains(index + 1) else { throw CLIError.missingOptionValue(option) }
            if option == "--output-a" { outputA = arguments[index + 1] } else { outputB = arguments[index + 1] }
            index += 2
        }
        return (outputA, outputB)
    }

    private struct SystemAudioOptions {
        var outputA: String?
        var outputB: String?
        var micInput: String?
        var systemInput: String?
        var gain = 0.12
    }

    private static func systemAudio(arguments: [String]) async throws {
        let options = try parseSystemAudioOptions(arguments)
        let discovery = AudioDeviceDiscovery()
        let outputs = try discovery.outputDevices().filter { !$0.isAggregate }
        let inputs = try discovery.inputDevices()
        guard outputs.count >= 2 else { throw AudioRoutingError.requiresAtLeastTwoOutputs }

        print("Available non-aggregate outputs:")
        for (index, output) in outputs.enumerated() {
            print("[\(index)] \(output.name) — \(output.transport.rawValue), \(output.channelCount)ch, \(output.sampleRate)Hz")
        }
        let outputA = try selectOutput(label: "A", uid: options.outputA, outputs: outputs)
        let outputB = try selectOutput(label: "B", uid: options.outputB, outputs: outputs)
        guard outputA.id != outputB.id else { throw AudioRoutingError.duplicateOutput }

        print("\nAvailable microphones / inputs (used only for calibration/recheck):")
        for (index, input) in inputs.enumerated() {
            print("[\(index)] \(input.name) — \(input.transport.rawValue), \(input.channelCount)ch, \(input.sampleRate)Hz")
        }
        let microphone = try selectInput(uid: options.micInput, inputs: inputs)
        guard await requestMicrophoneAccess() else {
            throw CalibrationSessionError.inputUnavailable("\(microphone.name) (microphone permission denied)")
        }

        print("\nAvailable system-audio capture inputs (for example BlackHole 2ch):")
        for (index, input) in inputs.enumerated() {
            print("[\(index)] \(input.name) — \(input.transport.rawValue), \(input.channelCount)ch, \(input.sampleRate)Hz")
        }
        let systemInput = try selectInput(uid: options.systemInput, inputs: inputs)

        let session = try PersistentSpeakerSession(outputs: [outputA, outputB])
        try session.start(calibrationLevel: options.gain)
        try session.startLifecycleMonitoring()

        print("""

        Output A: \(outputA.name)
        Output B: \(outputB.name)
        Sample rate: \(Int(session.sampleRate)) Hz

        Calibrating (both outputs will briefly emit a chirp)...
        """)

        var configuration = CalibrationExperimentConfiguration()
        configuration.level = options.gain
        do {
            let passes = try await session.performCalibration(input: microphone, configuration: configuration)
            if let last = passes.last {
                print("Calibration successful. Residual \(String(format: "%+.2f", last.relativeArrivalBMinusAMilliseconds)) ms")
            }
        } catch {
            fputs("Calibration failed: \(error.localizedDescription). System audio can still play, but timing may be unaligned.\n", stderr)
        }

        let conversion = try session.attachProgrammeInput(systemInput)

        print("""

        System-audio input: \(systemInput.name)
        Capture rate: \(Int(conversion.captureRate)) Hz, render rate: \(Int(conversion.renderRate)) Hz\(conversion.requiresConversion ? " (resampled by the input AUHAL)" : "")

        If you want ordinary macOS applications (Spotify, browser, Music, VLC) to
        reach these speakers, set \"\(systemInput.name)\" as the system output device
        in System Settings > Sound, or route it there with a multi-output/aggregate
        device in Audio MIDI Setup. Speakerr only captures from it; it does not
        change the system output route for you.

        Commands:
          status                 show current state, delays, and calibration
          recheck                pause programme audio, measure residual, resume (no correction)
          correct                apply the last recheck residual as a dynamic correction
          calibrate              re-run full acoustic calibration
          a|b +0.1, -0.1, +10, -10, or an absolute number of milliseconds
          quit
        """)

        var lastRecheckResidual: Double?
        signal(SIGINT, SIG_IGN)
        let signalSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        signalSource.setEventHandler {
            session.stop()
            fputs("\nStopped.\n", stderr)
            exit(EXIT_SUCCESS)
        }
        signalSource.resume()

        printSessionStatus(session)

        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            switch trimmed {
            case "quit", "q":
                session.stop()
                signalSource.cancel()
                print("Stopped.")
                return
            case "status":
                printSessionStatus(session)
            case "help":
                print("Commands: status, recheck, correct, calibrate, a|b +0.1|-0.1|+10|-10|<absolute ms>, quit")
            case "recheck":
                do {
                    let measurement = try await session.recheck(input: microphone)
                    let residual = measurement.relativeArrivalBMinusAMilliseconds
                    lastRecheckResidual = measurement.canApplyCompensation ? residual : nil
                    print("\nCurrent acoustic residual: \(String(format: "%+.2f", residual)) ms")
                    let early = residual >= 0 ? outputB.name : outputA.name
                    print("\(early) is early by \(String(format: "%.2f", abs(residual))) ms.")
                    print("No correction applied.")
                } catch {
                    fputs("recheck failed: \(error.localizedDescription)\n", stderr)
                }
            case "correct":
                guard let residual = lastRecheckResidual else {
                    print("Run 'recheck' first.")
                    continue
                }
                do {
                    try session.applyDynamicCorrection(relativeResidualBMinusA: residual)
                    let corrected = residual >= 0 ? outputA.name : outputB.name
                    print("Applied +\(String(format: "%.2f", abs(residual))) ms dynamic correction to \(corrected).")
                    lastRecheckResidual = nil
                    printSessionStatus(session)
                } catch {
                    fputs("correct failed: \(error.localizedDescription)\n", stderr)
                }
            case "calibrate":
                do {
                    let passes = try await session.performCalibration(input: microphone, configuration: configuration)
                    if let last = passes.last {
                        print("Calibration successful. Residual \(String(format: "%+.2f", last.relativeArrivalBMinusAMilliseconds)) ms")
                    }
                } catch {
                    fputs("Calibration failed: \(error.localizedDescription)\n", stderr)
                }
            default:
                if let command = InteractiveDelayCommand.parse(trimmed) {
                    do {
                        switch command {
                        case .adjust(let device, let delta):
                            try adjustManualDelay(session: session, device: device, delta: delta)
                            printSessionStatus(session)
                        case .set(let device, let milliseconds):
                            try setManualDelay(session: session, device: device, milliseconds: milliseconds)
                            printSessionStatus(session)
                        case .status:
                            printSessionStatus(session)
                        case .help:
                            print("Examples: 'a +10', 'b -0.1', 'a 73.4', 'status', 'quit'")
                        case .quit:
                            session.stop()
                            signalSource.cancel()
                            print("Stopped.")
                            return
                        }
                    } catch {
                        fputs("\(error.localizedDescription)\n", stderr)
                    }
                } else {
                    print("Unrecognised command. Enter 'help' for examples.")
                }
            }
        }
        session.stop()
        signalSource.cancel()
    }

    private static func adjustManualDelay(session: PersistentSpeakerSession, device: Character, delta: Double) throws {
        let index = device == "a" ? 0 : 1
        let current = session.status().delays[index]
        let newManual = max(0, min(FractionalDelayLine.maximumDelayMilliseconds, current.manual + delta))
        try session.setDelayComponents(index: index, value: try DelayComponents(manual: newManual, calibration: current.calibration, dynamicCorrection: current.dynamicCorrection))
    }

    private static func setManualDelay(session: PersistentSpeakerSession, device: Character, milliseconds: Double) throws {
        let index = device == "a" ? 0 : 1
        let current = session.status().delays[index]
        try session.setDelayComponents(index: index, value: try DelayComponents(manual: milliseconds, calibration: current.calibration, dynamicCorrection: current.dynamicCorrection))
    }

    private static func printSessionStatus(_ session: PersistentSpeakerSession) {
        let status = session.status()
        print("\nState: \(status.state)")
        let labels = ["A", "B"]
        for (index, delay) in status.delays.enumerated() {
            print("\(labels[index]): manual=\(String(format: "%.2f", delay.manual)) calibration=\(String(format: "%.2f", delay.calibration)) dynamic=\(String(format: "%.2f", delay.dynamicCorrection)) effective=\(String(format: "%.2f", delay.effectiveMilliseconds)) ms")
        }
        if let calibration = status.calibration {
            print("Calibration: valid, residual=\(String(format: "%.2f", calibration.residualMilliseconds)) ms confidence=\(String(format: "%.2f", calibration.confidence))")
        } else {
            print("Calibration: stale/none")
        }
        let transport = status.transport
        print("Transport — captured=\(transport.capturedFrames) rendered=\(transport.renderedFrames) underflows=\(transport.underflowCallbacks) overflows=\(transport.overflowCallbacks) dropped=\(transport.droppedFrames)")
        print("Render callbacks: \(status.renderCallbacks)")
        if let error = status.renderError { print("Render error: \(error)") }
    }

    private static func parseSystemAudioOptions(_ arguments: [String]) throws -> SystemAudioOptions {
        var result = SystemAudioOptions()
        var index = 0
        while index < arguments.count {
            let option = arguments[index]
            guard ["--output-a", "--output-b", "--input", "--system-input", "--gain"].contains(option) else { throw CLIError.unknownOption(option) }
            guard arguments.indices.contains(index + 1) else { throw CLIError.missingOptionValue(option) }
            let value = arguments[index + 1]
            switch option {
            case "--output-a": result.outputA = value
            case "--output-b": result.outputB = value
            case "--input": result.micInput = value
            case "--system-input": result.systemInput = value
            case "--gain":
                guard let gain = Double(value) else { throw CLIError.invalidNumber(option: option, value: value) }
                result.gain = gain
            default: break
            }
            index += 2
        }
        return result
    }

    private static func calibrateMulti(arguments: [String]) async throws {
        var outputUIDs: [String] = [
            "BuiltInSpeakerDevice",
            "74-68-59-E0-71-4C:output",
            "68-59-32-EA-E5-67:output",
            "68-F2-1F-55-9C-BA:output"
        ]
        var micUID = "BuiltInMicrophoneDevice"
        var gain = 0.50

        var index = 0
        while index < arguments.count {
            let opt = arguments[index]
            if opt == "--outputs" && index + 1 < arguments.count {
                outputUIDs = arguments[index + 1].split(separator: ",").map(String.init)
                index += 2
            } else if opt == "--mic" && index + 1 < arguments.count {
                micUID = arguments[index + 1]
                index += 2
            } else if opt == "--gain" && index + 1 < arguments.count {
                if let g = Double(arguments[index + 1]) { gain = g }
                index += 2
            } else {
                index += 1
            }
        }

        let discovery = AudioDeviceDiscovery()
        let availableOutputs = try discovery.outputDevices().filter { !$0.isAggregate }
        let availableInputs = try discovery.inputDevices()

        var selectedOutputs: [OutputDevice] = []
        for uid in outputUIDs {
            if let found = availableOutputs.first(where: { $0.id == uid || $0.name.localizedCaseInsensitiveContains(uid) }) {
                selectedOutputs.append(found)
            } else {
                throw CLIError.outputNotFound(uid)
            }
        }

        guard let mic = availableInputs.first(where: { $0.id == micUID || $0.name.localizedCaseInsensitiveContains(micUID) }) else {
            throw CLIError.inputNotFound(micUID)
        }

        guard await requestMicrophoneAccess() else {
            throw CalibrationSessionError.inputUnavailable("\(mic.name) (microphone permission denied)")
        }

        print("=== 4-Speaker Discrete Generation Calibration ===")
        for (idx, out) in selectedOutputs.enumerated() {
            print("  Output [\(idx)]: \(out.name) [\(out.id)] (transport: \(out.transport.rawValue))")
        }
        print("  Microphone: \(mic.name) [\(mic.id)]")
        print("  Gain: \(gain)\n")

        let session = try PersistentSpeakerSession(outputs: selectedOutputs)
        try session.start(calibrationLevel: gain)

        var config = CalibrationExperimentConfiguration()
        config.level = gain
        config.targetResidualMilliseconds = 2.0
        config.maximumVerificationGenerations = 3
        config.maximumMeasurementAgeSkewSeconds = 5.0

        do {
            let passes = try await session.performCalibration(input: mic, configuration: config)
            print("\n=== Calibration Succeeded ===")
            print("Total passes/generations completed: \(passes.count)")
            if let last = passes.last {
                print("Final spread: \(String(format: "%.3f", last.residualSpreadMilliseconds ?? .nan)) ms")
            }
        } catch {
            print("\n=== Calibration Failed ===")
            print("Error: \(error.localizedDescription)")
        }

        session.stop()
        print("Done.")
    }

    private static func parseCalibrationOptions(_ arguments: [String]) throws -> CalibrationOptions {
        var result = CalibrationOptions()
        var index = 0
        while index < arguments.count {
            let option = arguments[index]
            if option == "--verbose" {
                result.verbose = true
                index += 1
                continue
            }
            if option == "--stability" {
                result.stability = true
                index += 1
                continue
            }
            guard ["--output-a", "--output-b", "--input", "--gain", "--save-diagnostics"].contains(option) else { throw CLIError.unknownOption(option) }
            guard arguments.indices.contains(index + 1) else { throw CLIError.missingOptionValue(option) }
            let value = arguments[index + 1]
            switch option {
            case "--output-a": result.outputA = value
            case "--output-b": result.outputB = value
            case "--input": result.input = value
            case "--gain":
                guard let gain = Double(value) else { throw CLIError.invalidNumber(option: option, value: value) }
                result.gain = gain
            case "--save-diagnostics": result.diagnosticsDirectory = value
            default: break
            }
            index += 2
        }
        return result
    }
}
