import Foundation

/// A downloadable, checksum-verified model file.
public struct ModelFile: Equatable, Hashable, Sendable {
    public let fileName: String
    public let downloadURL: URL
    public let sha256: String
    public let sizeDescription: String
    /// Exact size of the verified file. A file of another size under the
    /// same name (cut off, damaged) does not count as installed.
    public let byteCount: Int64?

    public init(fileName: String, downloadURL: URL, sha256: String, sizeDescription: String, byteCount: Int64? = nil) {
        self.fileName = fileName
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.sizeDescription = sizeDescription
        self.byteCount = byteCount
    }

    /// Cheap check on every start; the checksum is verified on download.
    public func isComplete(fileSize: Int64) -> Bool {
        byteCount.map { $0 == fileSize } ?? (fileSize > 0)
    }
}

public enum ModelCatalog {
    public static let whisperRevision = WhisperModel.repositoryRevision
    public static let parakeetRevision = "35156454d1a39de06863303dd209fd2bed6ee079"
    public static let vadRevision = "9ffd54a1e1ee413ddf265af9913beaf518d1639b"
    public static let cohereRevision = "22225efed010d41d55c7b6e188111088fab07be4"

    public static let whisperTurbo = ModelFile(
        fileName: WhisperModel.largeTurbo.fileName,
        downloadURL: WhisperModel.largeTurbo.downloadURL,
        sha256: WhisperModel.largeTurbo.sha256,
        sizeDescription: "550 MB",
        byteCount: 574_041_195
    )

    public static let parakeetV3 = ModelFile(
        fileName: "ggml-parakeet-tdt-0.6b-v3-q8_0.bin",
        downloadURL: URL(
            string: "https://huggingface.co/ggml-org/parakeet-GGUF/resolve/\(parakeetRevision)/ggml-parakeet-tdt-0.6b-v3-q8_0.bin"
        )!,
        sha256: "4d64e9e96c2792186d072fde0034df0ad670cf680a2f53069052ead827fd600e",
        sizeDescription: "670 MB",
        byteCount: 668_757_119
    )

    public static let sileroVAD = ModelFile(
        fileName: "ggml-silero-v5.1.2.bin",
        downloadURL: URL(
            string: "https://huggingface.co/ggml-org/whisper-vad/resolve/\(vadRevision)/ggml-silero-v5.1.2.bin"
        )!,
        sha256: "29940d98d42b91fbd05ce489f3ecf7c72f0a42f027e4875919a28fb4c04ea2cf",
        sizeDescription: "1 MB",
        byteCount: 885_098
    )

    /// Cohere Transcribe 2 (2B, Apache 2.0) as Q5_K: same error rate as Q8_0
    /// in the CrispASR benchmark at two thirds of the size (see
    /// research_notes/…/modelle-2026-12-13.md).
    public static let cohereTranscribe2 = ModelFile(
        fileName: "cohere-transcribe-2-q5_k.gguf",
        downloadURL: URL(
            string: "https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/\(cohereRevision)/cohere-transcribe-2-q5_k.gguf"
        )!,
        sha256: "f13ebce25f139a2cff7055b185a54238bc63f47f849ca41cedc5592a9761bb41",
        sizeDescription: "1,5 GB",
        byteCount: 1_517_371_360
    )

    /// Names accepted by the `--download-model` diagnostic.
    public static func file(named name: String) -> ModelFile? {
        switch name {
        case "parakeet":
            return parakeetV3
        case "whisperTurbo", "largeTurbo":
            return whisperTurbo
        case "vad":
            return sileroVAD
        case "cohere":
            return cohereTranscribe2
        case "small":
            return ModelFile(
                fileName: WhisperModel.small.fileName,
                downloadURL: WhisperModel.small.downloadURL,
                sha256: WhisperModel.small.sha256,
                sizeDescription: "190 MB"
            )
        default:
            return nil
        }
    }
}

/// The speech-to-text backend used for a dictation.
public enum RecognitionEngine: String, CaseIterable, Sendable {
    case apple
    case parakeet
    case whisperTurbo
    case cohere

    public var shortTitle: String {
        switch self {
        case .apple:
            return "Apple"
        case .parakeet:
            return "Parakeet"
        case .whisperTurbo:
            return "Whisper Turbo"
        case .cohere:
            return "Cohere"
        }
    }

    /// One plain sentence that tells the engines apart.
    public var summary: String {
        switch self {
        case .apple:
            return "In macOS eingebaut und am schnellsten."
        case .parakeet:
            return "Kompakt und schnell, von NVIDIA."
        case .whisperTurbo:
            return "Bewährt und schnell, von OpenAI."
        case .cohere:
            return "Neu, von Cohere. Braucht beim Diktieren kurz mehr Arbeitsspeicher."
        }
    }

    /// Always the same three slots, so the engines can be compared at a
    /// glance: accuracy, word list, download size. Accuracy comes from
    /// German read-speech benchmarks, not from real dictations.
    public var traits: [String] {
        switch self {
        case .apple:
            return ["Im Test etwas ungenauer", "Wörterbuch korrigiert danach", downloadSize ?? "Ohne Download"]
        case .parakeet:
            return ["Genau", "Wörterbuch korrigiert danach", downloadSize ?? ""]
        case .whisperTurbo:
            return ["Genau", "Wörterbuch hilft beim Zuhören", downloadSize ?? ""]
        case .cohere:
            return ["Im Test am genauesten", "Wörterbuch hilft beim Zuhören", downloadSize ?? ""]
        }
    }

    /// One-time download, nil when macOS provides the engine.
    public var downloadSize: String? {
        switch self {
        case .apple:
            return nil
        case .parakeet:
            return "670 MB"
        case .whisperTurbo:
            return "551 MB"
        case .cohere:
            return "1,5 GB"
        }
    }

    /// Title in the menu bar's engine submenu. Says when choosing it would
    /// start a download, so nobody pulls 1.5 GB by accident, and shows a
    /// running or failed download like the card does.
    public func menuTitle(availability: EngineAvailability) -> String {
        switch availability {
        case .ready:
            return shortTitle
        case .notInstalled:
            guard let downloadSize else { return "\(shortTitle) – Sprachpaket laden" }
            return "\(shortTitle) – Download \(downloadSize)"
        case .preparing(nil):
            return "\(shortTitle) – wird geladen …"
        case .preparing(let percentage?):
            return "\(shortTitle) – lädt \(percentage) %"
        case .failed:
            return "\(shortTitle) – Laden fehlgeschlagen"
        }
    }

    /// Files that must be present locally before this engine can run.
    public var requiredFiles: [ModelFile] {
        switch self {
        case .apple:
            return []
        case .parakeet:
            return [ModelCatalog.parakeetV3]
        case .whisperTurbo:
            return [ModelCatalog.whisperTurbo, ModelCatalog.sileroVAD]
        case .cohere:
            return [ModelCatalog.cohereTranscribe2]
        }
    }

    /// The engine receives the dictionary words while recognising, not only
    /// as corrections afterwards.
    public var supportsCustomWordPrompt: Bool {
        self == .whisperTurbo || self == .cohere
    }

    public var requiresAppleSpeech: Bool {
        self == .apple
    }

    public static func available(appleSupported: Bool) -> [RecognitionEngine] {
        allCases.filter { appleSupported || !$0.requiresAppleSpeech }
    }

    public static func defaultEngine(appleSupported: Bool) -> RecognitionEngine {
        appleSupported ? .apple : .parakeet
    }

    /// Restores a saved selection, migrates the pre-2.0 Whisper model setting,
    /// and never returns an engine the current macOS cannot run.
    public init(savedValue: String?, legacyWhisperModel: String? = nil, appleSupported: Bool) {
        if let savedValue, let saved = RecognitionEngine(rawValue: savedValue) {
            self = saved
        } else if legacyWhisperModel == "largeTurbo" {
            self = .whisperTurbo
        } else {
            self = Self.defaultEngine(appleSupported: appleSupported)
        }

        if requiresAppleSpeech, !appleSupported {
            self = Self.defaultEngine(appleSupported: false)
        }
    }
}

public struct ParakeetInvocation: Sendable {
    public let modelPath: String
    public let audioPath: String
    public let outputPath: String

    public init(modelPath: String, audioPath: String, outputPath: String) {
        self.modelPath = modelPath
        self.audioPath = audioPath
        self.outputPath = outputPath
    }

    public var arguments: [String] {
        [
            "-m", modelPath,
            "-f", audioPath,
            "-otxt",
            "-of", outputPath,
            "-np"
        ]
    }
}

/// Whether an engine can be used right now, as shown next to its name.
public enum EngineAvailability: Equatable, Sendable {
    case ready
    case notInstalled
    case preparing(Int?)
    case failed(String)

    public var statusText: String {
        switch self {
        case .ready:
            return "Bereit"
        case .notInstalled:
            return "Noch nicht geladen"
        case .preparing(nil):
            return "Wird vorbereitet …"
        case .preparing(let percentage?):
            return "Lädt … \(percentage) %"
        case .failed:
            return "Fehler"
        }
    }
}

/// Arguments for CrispASR running Cohere Transcribe 2. No VAD: the model
/// card measured a higher error rate behind Silero VAD. The language is
/// fixed because short clips misdetect it.
public struct CohereInvocation: Sendable {
    /// CrispASR adds the boost to a hotword's first token and twice that to
    /// the following ones. 2 (default) missed "ArtMotion" and "GrokBot" in
    /// our test clips, 3 got both without extra false insertions.
    public static let hotwordBoost = 3
    /// Every hotword is boosted; the setting was measured with up to 29
    /// terms, so a very long dictionary is cut instead of biasing everything.
    public static let maximumHotwords = 100

    public let modelPath: String
    public let audioPath: String
    public let outputPath: String
    public let hotwords: [String]

    public init(modelPath: String, audioPath: String, outputPath: String, hotwords: [String]) {
        self.modelPath = modelPath
        self.audioPath = audioPath
        self.outputPath = outputPath
        self.hotwords = hotwords
    }

    /// CrispASR splits the list at commas, so a comma inside an entry
    /// becomes a space. Duplicates and empty entries are dropped.
    public var hotwordList: String {
        var seen = Set<String>()
        let words = hotwords
            .map { $0.replacingOccurrences(of: ",", with: " ") }
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            // The list is one argument; a leading dash must not look like an option.
            .map { String($0.drop(while: { $0 == "-" })) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        return words.prefix(Self.maximumHotwords).joined(separator: ",")
    }

    public var arguments: [String] {
        var arguments = [
            "-m", modelPath,
            "-f", audioPath,
            "-l", "de",
            "-otxt",
            "-of", outputPath,
            "-np"
        ]
        let list = hotwordList
        if !list.isEmpty {
            arguments += ["--hotwords", list, "--hotwords-boost", String(Self.hotwordBoost)]
        }
        return arguments
    }
}

/// A silent 16 kHz mono 16-bit WAV, used to warm up an engine without
/// recording anything.
public enum SilentWAV {
    public static func data(seconds: Int, sampleRate: Int = 16_000) -> Data {
        let sampleBytes = seconds * sampleRate * 2
        var data = Data()
        func append(_ text: String) { data.append(contentsOf: Array(text.utf8)) }
        func append32(_ value: Int) { withUnsafeBytes(of: UInt32(value).littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: Int) { withUnsafeBytes(of: UInt16(value).littleEndian) { data.append(contentsOf: $0) } }
        append("RIFF"); append32(36 + sampleBytes); append("WAVE")
        append("fmt "); append32(16); append16(1); append16(1)
        append32(sampleRate); append32(sampleRate * 2); append16(2); append16(16)
        append("data"); append32(sampleBytes)
        data.append(Data(count: sampleBytes))
        return data
    }
}

/// Whether a push-to-talk press, the menu or a test may start recording.
/// A download of another engine must not block dictation with a ready one.
public enum RecordingStart: Equatable, Sendable {
    case start
    case prepareEngine
    case ignore

    public static func decide(isTestRecording: Bool, selectedEngineReady: Bool, downloadInProgress: Bool) -> RecordingStart {
        guard !isTestRecording else { return .ignore }
        if selectedEngineReady { return .start }
        return downloadInProgress ? .ignore : .prepareEngine
    }
}
