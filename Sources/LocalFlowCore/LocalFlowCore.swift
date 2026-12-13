import Foundation

public enum ActivityTone: Equatable, Sendable {
    case neutral
    case accent
    case recording
    case success
    case warning
}

public enum LocalFlowActivity: Equatable, Sendable {
    case ready(keyTitle: String)
    case recording
    case testRecording
    case handsFreeRecording
    case processing
    case cleaning
    case downloadingModel(Int?)
    case success(String)
    case failure(String)
    case cancelled
    case tooShort

    /// Background news (download progress, "ready" after a download) may
    /// replace this activity. A recording or a running transcription must
    /// stay visible, otherwise nobody sees that the microphone is on.
    public var yieldsToBackgroundStatus: Bool {
        switch self {
        case .recording, .handsFreeRecording, .testRecording, .processing, .cleaning:
            return false
        case .ready, .downloadingModel, .success, .failure, .cancelled, .tooShort:
            return true
        }
    }

    public var title: String {
        switch self {
        case .ready:
            return "Bereit"
        case .recording:
            return "Aufnahme läuft"
        case .handsFreeRecording:
            return "Freihändige Aufnahme"
        case .cleaning:
            return "Wird bereinigt"
        case .cancelled:
            return "Abgebrochen"
        case .tooShort:
            return "Zu kurz"
        case .testRecording:
            return "Testaufnahme läuft"
        case .processing:
            return "Wird transkribiert"
        case .downloadingModel(let percentage):
            guard let percentage else { return "Sprachmodell wird geladen" }
            return "Sprachmodell wird geladen · \(percentage) %"
        case .success(let message), .failure(let message):
            return message
        }
    }

    public var detail: String {
        switch self {
        case .ready(let keyTitle):
            return "\(keyTitle) halten und sprechen"
        case .recording:
            return "Loslassen, um den Text einzufügen · Esc bricht ab"
        case .handsFreeRecording:
            return "Sprechtaste erneut tippen, um einzufügen · Esc bricht ab"
        case .cleaning:
            return "Apple Intelligence glättet den Text"
        case .cancelled:
            return "Nichts eingefügt"
        case .tooShort:
            return "Taste halten und sprechen oder doppelt tippen"
        case .testRecording:
            return "Vier Sekunden sprechen"
        case .processing:
            return "Die Aufnahme wird lokal verarbeitet"
        case .downloadingModel:
            return "Einmaliger Download für lokale Transkription"
        case .success:
            return "Local Flow ist bereit"
        case .failure:
            return "Bitte Einstellung oder Berechtigung prüfen"
        }
    }

    public var symbolName: String {
        switch self {
        case .ready:
            return "mic.fill"
        case .recording, .testRecording, .handsFreeRecording:
            return "waveform.circle.fill"
        case .processing, .cleaning:
            return "ellipsis.circle.fill"
        case .cancelled:
            return "xmark.circle.fill"
        case .tooShort:
            return "hand.raised.fill"
        case .downloadingModel:
            return "arrow.down.circle.fill"
        case .success:
            return "checkmark.circle.fill"
        case .failure:
            return "exclamationmark.triangle.fill"
        }
    }

    public var tone: ActivityTone {
        switch self {
        case .ready:
            return .neutral
        case .recording, .testRecording, .handsFreeRecording:
            return .recording
        case .processing, .cleaning, .downloadingModel:
            return .accent
        case .success:
            return .success
        case .failure, .tooShort:
            return .warning
        case .cancelled:
            return .neutral
        }
    }

    public var isPulsing: Bool {
        self == .recording || self == .testRecording || self == .handsFreeRecording
    }
}

public enum OnboardingStep: CaseIterable, Equatable, Sendable {
    case microphone
    case accessibility
    case model
    case testRecording
}

public struct OnboardingProgress: Equatable, Sendable {
    public var microphoneAllowed: Bool
    public var accessibilityAllowed: Bool
    public var modelInstalled: Bool
    public var testRecordingCompleted: Bool

    public init(
        microphoneAllowed: Bool = false,
        accessibilityAllowed: Bool = false,
        modelInstalled: Bool = false,
        testRecordingCompleted: Bool = false
    ) {
        self.microphoneAllowed = microphoneAllowed
        self.accessibilityAllowed = accessibilityAllowed
        self.modelInstalled = modelInstalled
        self.testRecordingCompleted = testRecordingCompleted
    }

    public var completedStepCount: Int {
        [
            microphoneAllowed,
            accessibilityAllowed,
            modelInstalled,
            testRecordingCompleted
        ].filter { $0 }.count
    }

    public var nextStep: OnboardingStep? {
        if !microphoneAllowed { return .microphone }
        if !accessibilityAllowed { return .accessibility }
        if !modelInstalled { return .model }
        if !testRecordingCompleted { return .testRecording }
        return nil
    }

    public var canFinish: Bool {
        nextStep == nil
    }
}

public enum WhisperModel: String, CaseIterable, Sendable {
    public static let repositoryRevision = "5359861c739e955e79d9a303bcbc70fb988958b1"

    case small
    case largeTurbo

    public static let defaultModel = WhisperModel.small

    public init(savedValue: String?) {
        self = savedValue.flatMap(Self.init(rawValue:)) ?? Self.defaultModel
    }

    public var title: String {
        switch self {
        case .small:
            return "Small Q5_1 – schneller"
        case .largeTurbo:
            return "Large v3 Turbo Q5_0 – genauer"
        }
    }

    public var fileName: String {
        switch self {
        case .small:
            return "ggml-small-q5_1.bin"
        case .largeTurbo:
            return "ggml-large-v3-turbo-q5_0.bin"
        }
    }

    public var downloadURL: URL {
        URL(
            string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/\(Self.repositoryRevision)/\(fileName)"
        )!
    }

    public var sha256: String {
        switch self {
        case .small:
            return "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb"
        case .largeTurbo:
            return "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2"
        }
    }
}

public struct ModelDownloadProgress: Equatable, Sendable {
    public let receivedBytes: Int64
    public let totalBytes: Int64?

    public init(receivedBytes: Int64, totalBytes: Int64?) {
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
    }

    public var percentage: Int? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        let value = Int((Double(receivedBytes) / Double(totalBytes)) * 100)
        return min(max(value, 0), 100)
    }
}

public enum PasteboardRestoration {
    public static func shouldRestore(
        expectedChangeCount: Int,
        currentChangeCount: Int
    ) -> Bool {
        expectedChangeCount == currentChangeCount
    }
}

public struct DeferredReset: Sendable {
    private var generation = 0

    public init() {}

    public mutating func schedule() -> Int {
        generation += 1
        return generation
    }

    public mutating func invalidate() {
        generation += 1
    }

    public func isCurrent(_ token: Int) -> Bool {
        token == generation
    }
}

public struct TemporaryValueRestoration<Value: Sendable>: Sendable {
    private var rememberedValue: Value?

    public init() {}

    /// Keeps the first value until it is taken: a second switch before the
    /// restore must not replace the user's original device with the
    /// temporary one.
    public mutating func remember(_ value: Value) {
        if rememberedValue == nil {
            rememberedValue = value
        }
    }

    public mutating func takeRememberedValue() -> Value? {
        defer { rememberedValue = nil }
        return rememberedValue
    }
}

public enum ModelInstallationPresentation: Equatable, Sendable {
    case missing
    case installing(Int?)
    case failed
    case installed

    public var detail: String {
        switch self {
        case .missing:
            return "Spracherkennung vorbereiten"
        case .installing(let percentage):
            return percentage.map {
                "Sprachmodell wird geladen · \($0) %"
            } ?? "Sprachmodell wird geladen"
        case .failed:
            return "Download fehlgeschlagen – erneut versuchen"
        case .installed:
            return "Spracherkennung ist bereit"
        }
    }

    public var isButtonEnabled: Bool {
        switch self {
        case .missing, .failed:
            return true
        case .installing, .installed:
            return false
        }
    }
}

public struct AppVersion: Comparable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init?(_ value: String) {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]),
              let minor = Int(parts[1]),
              let patch = Int(parts[2]),
              major >= 0, minor >= 0, patch >= 0
        else {
            return nil
        }

        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(gitHubTag: String) {
        let value = gitHubTag.hasPrefix("v")
            ? String(gitHubTag.dropFirst())
            : gitHubTag
        self.init(value)
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

public struct UpdateDecision: Sendable {
    public let isUpdateAvailable: Bool

    public init(current: String, latestTag: String) {
        guard let currentVersion = AppVersion(current),
              let latestVersion = AppVersion(gitHubTag: latestTag)
        else {
            isUpdateAvailable = false
            return
        }

        isUpdateAvailable = latestVersion > currentVersion
    }
}

public struct TranscriptHistory: Equatable, Sendable {
    public static let limit = 5

    public private(set) var entries: [String]

    public var latest: String? {
        entries.first
    }

    public var displayItems: [String] {
        entries.enumerated().map { index, transcript in
            "\(index + 1). \(transcript)"
        }
    }

    public init(entries: [String] = []) {
        self.entries = Array(
            entries
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(Self.limit)
        )
    }

    public mutating func record(_ transcript: String) {
        let cleaned = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        entries.insert(cleaned, at: 0)
        if entries.count > Self.limit {
            entries.removeLast(entries.count - Self.limit)
        }
    }
}

public enum MicrophoneSelection: Equatable, Sendable {
    case systemDefault
    case manual(deviceID: String, name: String)

    public init(savedValue: String?) {
        guard let savedValue, savedValue != Self.systemDefault.rawValue else {
            self = .systemDefault
            return
        }

        if savedValue.hasPrefix("manual-v2:"),
           let data = Data(
               base64Encoded: String(savedValue.dropFirst("manual-v2:".count))
           ),
           let stored = try? JSONDecoder().decode(StoredMicrophone.self, from: data),
           !stored.deviceID.isEmpty,
           !stored.name.isEmpty {
            self = .manual(deviceID: stored.deviceID, name: stored.name)
            return
        }

        let parts = savedValue.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "manual" else {
            self = .systemDefault
            return
        }

        self = .manual(deviceID: parts[1], name: parts[2])
    }

    public var rawValue: String {
        switch self {
        case .systemDefault:
            return "systemDefault"
        case .manual(let deviceID, let name):
            let stored = StoredMicrophone(deviceID: deviceID, name: name)
            guard let data = try? JSONEncoder().encode(stored) else {
                return "systemDefault"
            }
            return "manual-v2:\(data.base64EncodedString())"
        }
    }

    public var title: String {
        switch self {
        case .systemDefault:
            return "Systemstandard verwenden"
        case .manual(_, let name):
            return name
        }
    }

    public var deviceID: String? {
        switch self {
        case .systemDefault:
            return nil
        case .manual(let deviceID, _):
            return deviceID
        }
    }
}

private struct StoredMicrophone: Codable {
    let deviceID: String
    let name: String
}

public struct PushToTalkKey: Equatable, Hashable, Sendable {
    public enum ModifierKind: Sendable {
        case none
        case option
        case command
        case control
        case shift
        case capsLock
        case function
    }

    public let rawValue: String
    public let title: String
    public let keyCode: UInt16
    public let isModifier: Bool
    public let mediaKeyCode: Int?

    public var modifierKind: ModifierKind {
        guard isModifier else { return .none }

        switch keyCode {
        case 58, 61:
            return .option
        case 54, 55:
            return .command
        case 59, 62:
            return .control
        case 56, 60:
            return .shift
        case 57:
            return .capsLock
        case 63:
            return .function
        default:
            return .none
        }
    }

    public static let rightOption = PushToTalkKey(
        rawValue: "rightOption",
        title: "Rechte Wahltaste (⌥)",
        keyCode: 61,
        isModifier: true,
        mediaKeyCode: nil
    )
    public static let leftOption = PushToTalkKey(
        rawValue: "leftOption",
        title: "Linke Wahltaste (⌥)",
        keyCode: 58,
        isModifier: true,
        mediaKeyCode: nil
    )
    public static let rightCommand = PushToTalkKey(
        rawValue: "rightCommand",
        title: "Rechte Befehlstaste (⌘)",
        keyCode: 54,
        isModifier: true,
        mediaKeyCode: nil
    )
    public static let leftCommand = PushToTalkKey(
        rawValue: "leftCommand",
        title: "Linke Befehlstaste (⌘)",
        keyCode: 55,
        isModifier: true,
        mediaKeyCode: nil
    )
    public static let f8 = PushToTalkKey(
        rawValue: "f8",
        title: "F8",
        keyCode: 100,
        isModifier: false,
        mediaKeyCode: 16
    )
    public static let f9 = PushToTalkKey(
        rawValue: "f9",
        title: "F9",
        keyCode: 101,
        isModifier: false,
        mediaKeyCode: 17
    )

    public static let allCases: [PushToTalkKey] = [
        .rightOption,
        .leftOption,
        .rightCommand,
        .leftCommand,
        .f8,
        .f9
    ]

    public static let defaultKey = PushToTalkKey.rightOption

    public init(savedValue: String?) {
        guard let savedValue else {
            self = Self.defaultKey
            return
        }

        if let known = Self.allCases.first(where: { $0.rawValue == savedValue }) {
            self = known
            return
        }

        if let learned = Self.parseLearned(savedValue) {
            self = learned
            return
        }

        self = Self.defaultKey
    }

    private init(
        rawValue: String,
        title: String,
        keyCode: UInt16,
        isModifier: Bool,
        mediaKeyCode: Int?
    ) {
        self.rawValue = rawValue
        self.title = title
        self.keyCode = keyCode
        self.isModifier = isModifier
        self.mediaKeyCode = mediaKeyCode
    }

    public static func learned(
        keyCode: UInt16,
        displayName: String,
        isModifier: Bool
    ) -> PushToTalkKey {
        let kind = isModifier ? "modifier" : "key"
        return PushToTalkKey(
            rawValue: "learned:\(kind):\(keyCode):\(displayName)",
            title: displayName,
            keyCode: keyCode,
            isModifier: isModifier,
            mediaKeyCode: nil
        )
    }

    /// A learned media key has no keyboard key code; its stored 0 is the
    /// "A" key and must never start a recording.
    public var usesKeyboardEvents: Bool {
        !rawValue.hasPrefix("learned:media:")
    }

    /// Function keys F1 to F20. Other keys type text or delete it when held
    /// as a push-to-talk key, because macOS still delivers them to the app.
    public static let learnableKeyCodes: Set<UInt16> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
        105, 107, 113, 106, 64, 79, 80, 90
    ]

    public static func learnedMedia(
        keyCode: Int,
        displayName: String
    ) -> PushToTalkKey {
        PushToTalkKey(
            rawValue: "learned:media:\(keyCode):\(displayName)",
            title: displayName,
            keyCode: 0,
            isModifier: false,
            mediaKeyCode: keyCode
        )
    }

    private static func parseLearned(_ value: String) -> PushToTalkKey? {
        let parts = value.split(separator: ":", maxSplits: 3).map(String.init)
        guard parts.count == 4, parts[0] == "learned" else { return nil }

        switch parts[1] {
        case "key":
            guard let keyCode = UInt16(parts[2]) else { return nil }
            return .learned(
                keyCode: keyCode,
                displayName: parts[3],
                isModifier: false
            )
        case "modifier":
            guard let keyCode = UInt16(parts[2]) else { return nil }
            return .learned(
                keyCode: keyCode,
                displayName: parts[3],
                isModifier: true
            )
        case "media":
            guard let keyCode = Int(parts[2]) else { return nil }
            return .learnedMedia(keyCode: keyCode, displayName: parts[3])
        default:
            return nil
        }
    }
}

public struct MediaKeyEvent: Equatable, Sendable {
    public let keyCode: Int
    public let isPressed: Bool

    public init(keyCode: Int, isPressed: Bool) {
        self.keyCode = keyCode
        self.isPressed = isPressed
    }

    public init?(data1: Int) {
        let keyCode = (data1 & 0xFFFF0000) >> 16
        let state = (data1 & 0x0000FF00) >> 8

        switch state {
        case 0x0A:
            self.init(keyCode: keyCode, isPressed: true)
        case 0x0B:
            self.init(keyCode: keyCode, isPressed: false)
        default:
            return nil
        }
    }
}

public enum TranscriptCleaner {
    private static let noiseMarkers = [
        "[BLANK_AUDIO]",
        "[MUSIC]",
        "[Music]",
        "[Applause]",
        "(Musik)"
    ]

    /// Subtitle credits Whisper invents for silence. They come from its
    /// training data and never from the user, but they only count as invented
    /// when they stand as their own sentence at the very end: "Bitte prüf die
    /// Untertitel der Folge 2026 vor dem Upload" is a real dictation.
    static let creditPatterns = [
        "Untertitel(ung)? der Amara\\.org[\\p{L}\\- ]*",
        "Untertitel(ung)? von Stephanie Geiges",
        "Untertitel(ung)?\\s+(im Auftrag )?(des|der|von|durch)\\s+(ZDF|WDR|SWR|NDR|BR|MDR|ARD|ORF|SRF|3sat|arte|funk|Phoenix|KiKA)[\\p{L}]*(,?\\s*(19|20)\\d{2})?",
        "Copyright (WDR|ZDF|SWR|NDR|BR|MDR|ARD)\\s*\\d{4}"
    ]

    /// Any "Untertitel von <Name>, <Jahr>": invented when it is all that was
    /// recognised, but a real closing sentence after other text.
    static let genericCreditPattern =
        "Untertitel(ung)?\\s+(im Auftrag )?(des|der|von|durch)\\s+[\\p{L}\\-]+(\\s+[\\p{L}\\-]+){0,2},?\\s*(19|20)\\d{2}"

    /// Video outros Whisper invents for silence. People also say them
    /// ("Viele Grüße und bis zum nächsten Mal!"), so they are dropped only
    /// when they are all that was recognised.
    static let outroPatterns = [
        "Vielen Dank f(ü|ue)rs? Zuschauen",
        "Bis zum n(ä|ae)chsten Mal"
    ]

    /// Cleans a transcript. `removingWhisperHallucinations` is for Whisper
    /// only; the other engines do not invent subtitle credits, and removing
    /// them there could only delete real dictation.
    public static func clean(_ transcript: String, removingWhisperHallucinations: Bool = true) -> String {
        let withoutNoise = noiseMarkers.reduce(transcript) { text, marker in
            text.replacingOccurrences(of: marker, with: " ")
        }
        var text = normalizeWhitespace(withoutNoise)

        if removingWhisperHallucinations {
            let credits = creditPatterns.joined(separator: "|")
            let trailingCredit = "(?:^|(?<=[.!?…])\\s+)(?:\(credits))[.!]?\\s*$"
            while true {
                let shortened = text.replacingOccurrences(
                    of: trailingCredit,
                    with: "",
                    options: [.regularExpression, .caseInsensitive]
                )
                if shortened == text { break }
                text = shortened.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let anyHallucination = (creditPatterns + [genericCreditPattern] + outroPatterns).joined(separator: "|")
            let onlyHallucinations = "^(?:\\s*(?:\(anyHallucination))[.!,]?)+\\s*$"
            if text.range(of: onlyHallucinations, options: [.regularExpression, .caseInsensitive]) != nil {
                text = ""
            }
        }

        return text.replacingOccurrences(of: "^[\\s.,;:]+", with: "", options: .regularExpression)
    }

    /// Apple's recogniser returns the English word "you" for pure background
    /// noise; nobody dictates a lone "you" into a German dictation app.
    public static func isAppleNoiseArtifact(_ transcript: String) -> Bool {
        transcript.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            .lowercased() == "you"
    }

    private static func normalizeWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

public struct WhisperInvocation: Sendable {
    public let modelPath: String
    public let audioPath: String
    public let outputPath: String
    public let language: String
    public let prompt: String?
    public let vadModelPath: String?

    public init(
        modelPath: String,
        audioPath: String,
        outputPath: String,
        language: String = "de",
        prompt: String? = nil,
        vadModelPath: String? = nil
    ) {
        self.modelPath = modelPath
        self.audioPath = audioPath
        self.outputPath = outputPath
        self.language = language
        self.prompt = prompt
        self.vadModelPath = vadModelPath
    }

    public var arguments: [String] {
        var arguments = [
            "-m", modelPath,
            "-f", audioPath,
            "-l", language,
            "-otxt",
            "-of", outputPath,
            "-np",
            "--suppress-nst"
        ]
        if let vadModelPath {
            arguments += ["--vad", "--vad-model", vadModelPath]
        }
        if let prompt, !prompt.isEmpty {
            arguments += ["--prompt", prompt]
        }
        return arguments
    }
}

public struct PushToTalkState: Sendable {
    public enum Action: Sendable {
        case none
        case startRecording
        case stopRecording
    }

    private enum Phase: Sendable {
        case idle
        case starting
        case recording
        case waitingToStop
        case processing
    }

    private var phase: Phase = .idle
    public private(set) var isHandsFree = false

    public init() {}

    public var isRecording: Bool {
        phase == .starting || phase == .recording || phase == .waitingToStop
    }

    public var isProcessing: Bool {
        phase == .processing
    }

    public var isIdle: Bool {
        phase == .idle
    }

    public mutating func press() -> Action {
        if isHandsFree, phase == .recording {
            phase = .processing
            isHandsFree = false
            return .stopRecording
        }
        if isHandsFree, phase == .starting {
            // Stop wanted before the microphone was open: stop right after.
            phase = .waitingToStop
            isHandsFree = false
            return .none
        }
        guard phase == .idle else { return .none }
        phase = .starting
        return .startRecording
    }

    public mutating func release() -> Action {
        if isHandsFree { return .none }
        switch phase {
        case .starting:
            phase = .waitingToStop
            return .none
        case .recording:
            phase = .processing
            return .stopRecording
        case .idle, .waitingToStop, .processing:
            return .none
        }
    }

    /// Keeps the current recording running after the key is released. A
    /// second tap that arrives while the recorder is still starting up turns
    /// that pending recording into a hands-free one instead of stopping it.
    public mutating func enableHandsFree() {
        switch phase {
        case .starting, .recording:
            isHandsFree = true
        case .waitingToStop:
            phase = .starting
            isHandsFree = true
        case .idle, .processing:
            return
        }
    }

    /// Ends the current recording without transcribing.
    public mutating func cancel() -> Bool {
        guard isRecording else { return false }
        phase = .idle
        isHandsFree = false
        return true
    }

    /// Ends a running recording from outside (time limit, menu).
    public mutating func stop() -> Action {
        if phase == .starting {
            // Remembered; `recordingDidStart` then stops at once.
            phase = .waitingToStop
            isHandsFree = false
            return .none
        }
        guard phase == .recording else { return .none }
        phase = .processing
        isHandsFree = false
        return .stopRecording
    }

    public mutating func recordingDidStart() -> Action {
        switch phase {
        case .starting:
            phase = .recording
            return .none
        case .waitingToStop:
            phase = .processing
            return .stopRecording
        case .idle, .recording, .processing:
            return .none
        }
    }

    public mutating func recordingDidFail() {
        phase = .idle
        isHandsFree = false
    }

    public mutating func processingDidFinish() {
        phase = .idle
        isHandsFree = false
    }
}
