import Testing
@testable import LocalFlowCore

@Test func offersCohereOnEveryMac() {
    #expect(RecognitionEngine.available(appleSupported: false).contains(.cohere))
    #expect(RecognitionEngine.available(appleSupported: true).contains(.cohere))
    #expect(RecognitionEngine(savedValue: "cohere", appleSupported: false) == .cohere)
}

@Test func keepsExistingDefaultsWhenCohereIsAdded() {
    #expect(RecognitionEngine.defaultEngine(appleSupported: true) == .apple)
    #expect(RecognitionEngine.defaultEngine(appleSupported: false) == .parakeet)
}

@Test func cohereNeedsOnlyItsPinnedModelAndUsesTheWordList() {
    #expect(RecognitionEngine.cohere.requiredFiles == [ModelCatalog.cohereTranscribe2])
    #expect(RecognitionEngine.cohere.supportsCustomWordPrompt)
    #expect(!RecognitionEngine.cohere.requiresAppleSpeech)
}

@Test func pinsCohereDownloadToRevisionAndChecksum() {
    #expect(
        ModelCatalog.cohereTranscribe2.downloadURL.absoluteString ==
        "https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/22225efed010d41d55c7b6e188111088fab07be4/cohere-transcribe-2-q5_k.gguf"
    )
    #expect(ModelCatalog.cohereTranscribe2.sha256 == "f13ebce25f139a2cff7055b185a54238bc63f47f849ca41cedc5592a9761bb41")
    #expect(ModelCatalog.cohereTranscribe2.fileName == "cohere-transcribe-2-q5_k.gguf")
    #expect(ModelCatalog.file(named: "cohere") == ModelCatalog.cohereTranscribe2)
}

@Test func buildsGermanCohereArgumentsWithoutVad() {
    let invocation = CohereInvocation(modelPath: "/m.gguf", audioPath: "/a.wav", outputPath: "/out", hotwords: [])
    #expect(invocation.arguments == ["-m", "/m.gguf", "-f", "/a.wav", "-l", "de", "-otxt", "-of", "/out", "-np"])
    #expect(!invocation.arguments.contains("--vad"))
}

@Test func passesDictionaryWordsAsHotwords() {
    let invocation = CohereInvocation(
        modelPath: "/m.gguf",
        audioPath: "/a.wav",
        outputPath: "/out",
        hotwords: ["Claude", "GrokBot", "Local Flow"]
    )
    let arguments = invocation.arguments
    #expect(arguments.firstIndex(of: "--hotwords").map { arguments[$0 + 1] } == "Claude,GrokBot,Local Flow")
    #expect(arguments.firstIndex(of: "--hotwords-boost").map { arguments[$0 + 1] } == "3")
}

@Test func keepsEveryHotwordIntactInTheCommaList() {
    // A comma inside an entry would split it into two hotwords.
    let invocation = CohereInvocation(
        modelPath: "/m.gguf",
        audioPath: "/a.wav",
        outputPath: "/out",
        hotwords: ["Müller, Schmidt  GmbH", "  ", "Claude", "claude", ","]
    )
    #expect(invocation.hotwordList == "Müller Schmidt GmbH,Claude")
}

@Test func describesEveryEngineWithThreeComparableTraits() {
    for engine in RecognitionEngine.allCases {
        #expect(!engine.summary.isEmpty)
        #expect(engine.traits.count == 3)
    }
    #expect(RecognitionEngine.cohere.traits.last == "1,5 GB")
    #expect(RecognitionEngine.whisperTurbo.traits.last == "551 MB")
    #expect(RecognitionEngine.parakeet.traits.last == "670 MB")
    #expect(RecognitionEngine.apple.traits.last == "Ohne Download")
}

@Test func titlesAreThePlainNames() {
    #expect(RecognitionEngine.allCases.map(\.shortTitle) == ["Apple", "Parakeet", "Whisper Turbo", "Cohere"])
}

@Test func statusTextsForEachAvailability() {
    #expect(EngineAvailability.ready.statusText == "Bereit")
    #expect(EngineAvailability.notInstalled.statusText == "Noch nicht geladen")
    #expect(EngineAvailability.preparing(nil).statusText == "Wird vorbereitet …")
    #expect(EngineAvailability.preparing(42).statusText == "Lädt … 42 %")
    #expect(EngineAvailability.failed("Netz weg").statusText == "Fehler")
}

@Test func writesAPlayableSilentWav() {
    let wav = SilentWAV.data(seconds: 1)
    #expect(wav.count == 44 + 32_000)
    #expect(String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
    #expect(String(decoding: wav[8..<16], as: UTF8.self) == "WAVEfmt ")
    #expect(wav[24..<28].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) } == 16_000)
    #expect(wav.suffix(32_000).allSatisfy { $0 == 0 })
}

@Test func menuTitleFollowsTheEngineState() {
    #expect(RecognitionEngine.cohere.menuTitle(availability: .ready) == "Cohere")
    #expect(RecognitionEngine.cohere.menuTitle(availability: .notInstalled) == "Cohere – Download 1,5 GB")
    #expect(RecognitionEngine.cohere.menuTitle(availability: .preparing(nil)) == "Cohere – wird geladen …")
    #expect(RecognitionEngine.cohere.menuTitle(availability: .preparing(42)) == "Cohere – lädt 42 %")
    #expect(RecognitionEngine.cohere.menuTitle(availability: .failed("x")) == "Cohere – Laden fehlgeschlagen")
    #expect(RecognitionEngine.apple.menuTitle(availability: .notInstalled) == "Apple – Sprachpaket laden")
}

@Test func aDownloadOfAnotherEngineDoesNotBlockDictation() {
    #expect(RecordingStart.decide(isTestRecording: false, selectedEngineReady: true, downloadInProgress: true) == .start)
    #expect(RecordingStart.decide(isTestRecording: false, selectedEngineReady: false, downloadInProgress: false) == .prepareEngine)
    #expect(RecordingStart.decide(isTestRecording: false, selectedEngineReady: false, downloadInProgress: true) == .ignore)
    #expect(RecordingStart.decide(isTestRecording: true, selectedEngineReady: true, downloadInProgress: false) == .ignore)
}

@Test func limitsHotwordsAndStripsOptionLikeDashes() {
    let many = (1...150).map { "Wort\($0)" }
    let invocation = CohereInvocation(modelPath: "/m", audioPath: "/a", outputPath: "/o", hotwords: ["--verbose"] + many)
    let words = invocation.hotwordList.split(separator: ",")
    #expect(words.count == CohereInvocation.maximumHotwords)
    #expect(words.first == "verbose")
}

@Test func downloadStatusNeverHidesARunningDictation() {
    for busy in [LocalFlowActivity.recording, .handsFreeRecording, .testRecording, .processing, .cleaning] {
        #expect(!busy.yieldsToBackgroundStatus)
    }
    for idle in [LocalFlowActivity.ready(keyTitle: "fn"), .downloadingModel(3), .success("ok"), .failure("x"), .cancelled, .tooShort] {
        #expect(idle.yieldsToBackgroundStatus)
    }
}
