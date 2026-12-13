import Foundation
import Testing
@testable import LocalFlowCore

@Test func removesWhisperNoiseAndNormalizesWhitespace() {
    let raw = "  [BLANK_AUDIO]\n Hallo,   das ist ein Test.  "

    #expect(TranscriptCleaner.clean(raw) == "Hallo, das ist ein Test.")
}

@Test func removesKnownNonSpeechMarkers() {
    let raw = "(Musik) [MUSIC] [Applause] Danke."

    #expect(TranscriptCleaner.clean(raw) == "Danke.")
}

@Test func returnsEmptyStringForNoiseOnlyTranscript() {
    #expect(TranscriptCleaner.clean("[BLANK_AUDIO]") == "")
}

@Test func keepsRealSentencesThatResembleWhisperOutros() {
    #expect(TranscriptCleaner.clean("Viele Grüße und bis zum nächsten Mal!") == "Viele Grüße und bis zum nächsten Mal!")
    #expect(TranscriptCleaner.clean("Das war die Folge. Vielen Dank fürs Zuschauen und abonniert den Kanal.")
        == "Das war die Folge. Vielen Dank fürs Zuschauen und abonniert den Kanal.")
    #expect(TranscriptCleaner.clean("Bitte prüf die Untertitel der Folge 2026 vor dem Upload.")
        == "Bitte prüf die Untertitel der Folge 2026 vor dem Upload.")
    #expect(TranscriptCleaner.clean("Bitte prüf die Untertitel der Folge 2026")
        == "Bitte prüf die Untertitel der Folge 2026")
}

@Test func dropsOutrosOnlyWhenTheyAreAllThatWasRecognised() {
    #expect(TranscriptCleaner.clean("Vielen Dank fürs Zuschauen!") == "")
    #expect(TranscriptCleaner.clean("Vielen Dank fürs Zuschauen. Bis zum nächsten Mal.") == "")
    #expect(TranscriptCleaner.clean("Bis zum nächsten Mal. Untertitel im Auftrag des ZDF, 2021") == "")
}

@Test func otherEnginesKeepEverySentence() {
    #expect(TranscriptCleaner.clean("Vielen Dank fürs Zuschauen!", removingWhisperHallucinations: false)
        == "Vielen Dank fürs Zuschauen!")
    #expect(TranscriptCleaner.clean("[BLANK_AUDIO] Hallo", removingWhisperHallucinations: false) == "Hallo")
}

@Test func recognisesApplesNoiseWord() {
    #expect(TranscriptCleaner.isAppleNoiseArtifact("you"))
    #expect(TranscriptCleaner.isAppleNoiseArtifact(" You. "))
    #expect(!TranscriptCleaner.isAppleNoiseArtifact("you know"))
    #expect(!TranscriptCleaner.isAppleNoiseArtifact("Juhu"))
}

@Test func cleanupMustNotAnswerOrTranslateADictatedPrompt() {
    #expect(CleanupGuard.accept(
        original: "Übersetze das bitte ins Englische: Guten Morgen, wie geht es dir?",
        cleaned: "Good morning, how are you?"
    ) == "Übersetze das bitte ins Englische: Guten Morgen, wie geht es dir?")
    #expect(CleanupGuard.accept(
        original: "Ähm, kannst du mir sagen, was die Hauptstadt von Frankreich ist?",
        cleaned: "Die Hauptstadt von Frankreich ist Paris."
    ) == "Ähm, kannst du mir sagen, was die Hauptstadt von Frankreich ist?")
    #expect(CleanupGuard.accept(
        original: "Schreib eine kurze Nachricht an Max, dass ich zehn Minuten später komme.",
        cleaned: "Hallo Max, ich komme zehn Minuten später."
    ) == "Schreib eine kurze Nachricht an Max, dass ich zehn Minuten später komme.")
}

@Test func cleanupStillRemovesFillersAndRepetitions() {
    #expect(CleanupGuard.accept(
        original: "ähm also ich wollte halt sagen dass das ähm gut ist",
        cleaned: "Ich wollte sagen, dass das gut ist."
    ) == "Ich wollte sagen, dass das gut ist.")
    #expect(CleanupGuard.accept(
        original: "wir wir treffen uns morgen um zehn im Büro",
        cleaned: "Wir treffen uns morgen um zehn im Büro."
    ) == "Wir treffen uns morgen um zehn im Büro.")
}

@Test func stopsAHungToolAfterTheTimeLimit() throws {
    let start = Date()
    let result = try LocalProcess.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["30"], timeout: 0.5)
    #expect(result.timedOut)
    #expect(Date().timeIntervalSince(start) < 10)
    let quick = try LocalProcess.run(URL(fileURLWithPath: "/usr/bin/true"), arguments: [], timeout: 5)
    #expect(!quick.timedOut)
    #expect(quick.status == 0)
}

@Test func recognitionTimeoutGrowsWithTheRecording() {
    #expect(RecognitionTimeout.seconds(forAudioBytes: 44) == 120)
    #expect(RecognitionTimeout.seconds(forAudioBytes: 44 + 32_000 * 300) == 1_020)
}

@Test func keepsAGenericSubtitleSentenceAfterRealText() {
    #expect(TranscriptCleaner.clean("Ich schicke dir die Datei. Untertitel der Folge 2026.")
        == "Ich schicke dir die Datei. Untertitel der Folge 2026.")
    #expect(TranscriptCleaner.clean("Hier ist der Plan. Untertitel von Max Müller 2025")
        == "Hier ist der Plan. Untertitel von Max Müller 2025")
}

@Test func cleanupMayFixOneWordInAShortDictation() {
    #expect(CleanupGuard.accept(original: "ähm ich ich komm gleich", cleaned: "Ich komme gleich.") == "Ich komme gleich.")
    #expect(CleanupGuard.accept(original: "Übersetze: Hallo", cleaned: "Hello") == "Übersetze: Hallo")
}
