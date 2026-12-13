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
