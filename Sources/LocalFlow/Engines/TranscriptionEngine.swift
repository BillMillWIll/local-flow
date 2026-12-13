import Foundation
import LocalFlowCore

struct TranscriptionOptions: Sendable {
    let customWords: [String]
}

protocol TranscriptionEngine: Sendable {
    func transcribe(audioURL: URL, options: TranscriptionOptions) async throws -> String
}

enum EngineFactory {
    static func make(_ engine: RecognitionEngine) -> any TranscriptionEngine {
        switch engine {
        case .apple:
            if #available(macOS 26.0, *) {
                return AppleSpeechEngine()
            }
            return ParakeetEngine()
        case .parakeet:
            return ParakeetEngine()
        case .whisperTurbo:
            return WhisperEngine()
        case .cohere:
            return CohereEngine()
        }
    }
}

/// The first run of a new whisper.cpp or CrispASR binary compiles its Metal
/// shaders (about 7 s on an M1 Max, once per installed version); later runs,
/// model loading included, take well under a second. One second of silence
/// at launch moves that wait out of the first real dictation after an
/// update. Once per engine and app run: the compiled shaders stay cached.
@MainActor
enum EngineWarmUp {
    private static var warmedUp = Set<RecognitionEngine>()

    static func once(for engine: RecognitionEngine) {
        guard !engine.requiresAppleSpeech,
              !warmedUp.contains(engine),
              ModelInstaller.hasLocalFiles(for: engine) else { return }
        warmedUp.insert(engine)
        let recognizer = EngineFactory.make(engine)
        Task.detached(priority: .utility) {
            let silence = FileManager.default.temporaryDirectory
                .appendingPathComponent("local-flow-warmup-\(UUID().uuidString).wav")
            defer { try? FileManager.default.removeItem(at: silence) }
            guard (try? SilentWAV.data(seconds: 1).write(to: silence)) != nil else { return }
            _ = try? await recognizer.transcribe(audioURL: silence, options: TranscriptionOptions(customWords: []))
        }
    }
}

/// Locates the bundled command-line runtimes and runs them: whisper.cpp in
/// `whisper/bin`, CrispASR (own, statically linked ggml) in `crispasr`.
enum EngineRuntime {
    static func executable(named name: String) throws -> URL {
        let resources = Bundle.main.resourceURL
        let bundled = [
            resources?.appendingPathComponent("whisper/bin/\(name)"),
            resources?.appendingPathComponent("crispasr/\(name)")
        ]
        // CrispASR is pinned by checksum in the build; a foreign Homebrew
        // copy of it is never used.
        let homebrew = name == "crispasr" ? [] : [URL(fileURLWithPath: "/opt/homebrew/bin/\(name)")]
        let candidates = bundled + homebrew
        for candidate in candidates.compactMap({ $0 })
        where FileManager.default.isExecutableFile(atPath: candidate.path) {
            return candidate
        }
        throw LocalFlowError.missingWhisper
    }

    /// ggml loads its Metal and CPU backends at runtime and searches next to
    /// the executable, which is why the build script places them in `bin`.
    static var environment: [String: String] {
        ProcessInfo.processInfo.environment
    }

    /// Runs a tool that writes `<outputURL>.txt` and returns the cleaned
    /// text. The text file is removed in every case, also when the tool
    /// fails: it holds the dictation.
    static func transcribe(
        _ executableURL: URL,
        arguments: [String],
        audioURL: URL,
        outputURL: URL,
        removingWhisperHallucinations: Bool
    ) throws -> String {
        let textURL = outputURL.appendingPathExtension("txt")
        defer { try? FileManager.default.removeItem(at: textURL) }
        try run(executableURL, arguments: arguments, timeout: timeout(forAudio: audioURL))
        let transcript = try String(contentsOf: textURL, encoding: .utf8)
        return TranscriptCleaner.clean(transcript, removingWhisperHallucinations: removingWhisperHallucinations)
    }

    static func timeout(forAudio audioURL: URL) -> TimeInterval {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: audioURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        return RecognitionTimeout.seconds(forAudioBytes: bytes)
    }

    static func run(_ executableURL: URL, arguments: [String], timeout: TimeInterval? = nil) throws {
        let result = try LocalProcess.run(executableURL, arguments: arguments, timeout: timeout)
        if result.timedOut {
            throw LocalFlowError.transcriptionFailed(
                "Die Erkennung hat nicht geantwortet und wurde abgebrochen. Die Aufnahme lässt sich über das Menü erneut erkennen."
            )
        }
        guard result.status == 0 else {
            if result.uncaughtSignal {
                throw LocalFlowError.transcriptionFailed(
                    "\(executableURL.lastPathComponent) ist abgestürzt (Signal \(result.status))."
                )
            }
            let details = result.standardError
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines)
                .filter { !$0.hasPrefix("load_backend") && !$0.hasPrefix("ggml_") }
                .suffix(3)
                .joined(separator: " ")
            throw LocalFlowError.transcriptionFailed(details)
        }
    }

    static func transcriptOutputURL(prefix: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("local-flow-\(prefix)-\(UUID().uuidString)")
    }

}
