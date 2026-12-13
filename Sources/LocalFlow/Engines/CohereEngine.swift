import Foundation
import LocalFlowCore

/// Cohere Transcribe 2 through CrispASR. Like the other command-line engines
/// it starts one process per dictation: the model takes memory only while
/// the dictation is recognised (about 1.8 GB for half a second on an M1 Max)
/// and is released when the process ends.
struct CohereEngine: TranscriptionEngine {
    func transcribe(audioURL: URL, options: TranscriptionOptions) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            try Self.transcribeSync(audioURL: audioURL, hotwords: options.customWords)
        }.value
    }

    @MainActor private static var hasWarmedUp = false

    /// The first run of a new CrispASR binary compiles its Metal shaders
    /// (measured 6.5 s on an M1 Max); later runs, model loading included,
    /// take about 0.6 s. One second of silence moves that wait out of the
    /// first real dictation. Once per app run is enough: the compiled
    /// shaders stay cached, so repeated engine switches start nothing.
    @MainActor static func warmUpOnce() {
        guard !hasWarmedUp else { return }
        hasWarmedUp = true
        Task.detached(priority: .utility) {
            guard ModelInstaller.isInstalled(ModelCatalog.cohereTranscribe2) else { return }
            let silence = FileManager.default.temporaryDirectory
                .appendingPathComponent("local-flow-warmup-\(UUID().uuidString).wav")
            defer { try? FileManager.default.removeItem(at: silence) }
            guard (try? SilentWAV.data(seconds: 1).write(to: silence)) != nil else { return }
            _ = try? transcribeSync(audioURL: silence, hotwords: [])
        }
    }

    private static func transcribeSync(audioURL: URL, hotwords: [String]) throws -> String {
        let executableURL = try EngineRuntime.executable(named: "crispasr")
        guard ModelInstaller.isInstalled(ModelCatalog.cohereTranscribe2) else {
            throw LocalFlowError.missingModel
        }

        let outputURL = EngineRuntime.transcriptOutputURL(prefix: "cohere")
        let invocation = CohereInvocation(
            modelPath: ModelInstaller.modelURL(for: ModelCatalog.cohereTranscribe2).path,
            audioPath: audioURL.path,
            outputPath: outputURL.path,
            hotwords: hotwords
        )

        return try EngineRuntime.transcribe(
            executableURL,
            arguments: invocation.arguments,
            audioURL: audioURL,
            outputURL: outputURL,
            removingWhisperHallucinations: false
        )
    }
}
