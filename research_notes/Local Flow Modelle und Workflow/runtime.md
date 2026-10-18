# Local Flow: Apple-Vokabular, native Laufzeiten und konkrete Updates

*Zweck: Primärquellenbasierte Entscheidungsgrundlage für bessere lokale Erkennung und kürzere Wartezeit; keine App-Änderung. Geprüft am 18.10.2026 für M1 Max, 32 GB, macOS 26.6.2.*

## 1. Welche Apple-Module unterstützen Kontextwörter und eigene Sprachmodelle?

### Takeaway

„Apple kann kein eigenes Vokabular“ ist zu pauschal. Apple unterstützt es mit **DictationTranscriber** beziehungsweise älterem SFSpeechRecognizer. Für den in Local Flow tatsächlich verwendeten **SpeechTranscriber** ist diese Anpassung dagegen nicht dokumentiert. Ein Wechsel zu DictationTranscriber wäre ein Wechsel des Erkennungsmodells und muss gegen die vorhandene Qualität gemessen werden.

### Cited Findings

- **Vorhanden:** `AppleSpeechEngine` erstellt pro Diktat `SpeechTranscriber(locale: de-DE, preset: .transcription)`, liest die fertige Audiodatei und sammelt finale Ergebnisse. Weder `AnalysisContext` noch `prepareToAnalyze` oder fortlaufende Audiobuffer werden verwendet. [Lokaler Code](../../Sources/LocalFlow/Engines/AppleSpeechEngine.swift)
- **Technisch verfügbar, macOS 26:** `AnalysisContext.contextualStrings: [ContextualStringsTag: [String]]`, anschließend `SpeechAnalyzer.setContext(...)`. Die offizielle Beschreibung nennt ausdrücklich **DictationTranscriber**. Apple empfiehlt kurze Phrasen, möglichst ein oder zwei Wörter, und höchstens **100 Phrasen insgesamt** über alle Tags. Für ungewöhnliche Aussprache verweist Apple auf eigene Sprachmodelle. Daraus folgt **keine belegte Wirkung desselben Contexts auf SpeechTranscriber**. [Apple: contextualStrings](https://developer.apple.com/documentation/speech/analysiscontext/contextualstrings)
- **Technisch verfügbar, macOS 26:** `DictationTranscriber.ContentHint.customizedLanguage(modelConfiguration:)` akzeptiert `SFSpeechLanguageModel.Configuration`. [Apple: customizedLanguage](https://developer.apple.com/documentation/speech/dictationtranscriber/contenthint/customizedlanguage(modelconfiguration:))
- **Technisch verfügbar, bereits macOS 14:** `SFSpeechLanguageModel` stammt aus der älteren Speech-API; das ist eine weitere Apple-Option für die unterstützten älteren Betriebssysteme, aber keine zusätzliche Fähigkeit des aktuellen SpeechTranscriber. [Apple: SFSpeechLanguageModel](https://developer.apple.com/documentation/speech/sfspeechlanguagemodel)
- **Modellunterschied:** Apple beschreibt SpeechTranscriber als neues, lokales Modell für lange, entfernte und gesprächsartige Sprache. DictationTranscriber verwendet das bisherige Modell des lokalen SFSpeechRecognizer. Apples Referenz zeigt echte Mikrofonverarbeitung mit `AsyncStream<AnalyzerInput>`, `.volatileResults` und `.audioTimeRange`; das Ergebnis enthält vorläufige und finale Textbereiche. [Apple WWDC25, Session 277](https://developer.apple.com/videos/play/wwdc2025/277/)
- **Lokale SDK-Gegenprüfung:** Xcode 26.4.1, Swift 6.3.1. Die ausgelieferte `Speech.swiftinterface` deklariert `contextualStrings`, `setContext`, `prepareToAnalyze(in:)` und `DictationTranscriber.ContentHint.customizedLanguage` ab macOS 26.0. SpeechTranscriber hat keinen entsprechenden ContentHint-Parameter. Fundstellen: `arm64e-apple-macos.swiftinterface`, Zeilen 49–74, 207–232, 335–337, 465–482 im [installierten Speech-SDK](/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/System/Library/Frameworks/Speech.framework/Modules/Speech.swiftmodule/arm64e-apple-macos.swiftinterface).

### Inferences

- **Erst zu messen:** DictationTranscriber mit denselben Wörterbucheinträgen kann Fachworttreffer verbessern und gleichzeitig allgemeine Erkennung verschlechtern. Deshalb zunächst separater Vergleich, Standard-SpeechTranscriber erhalten.
- **Technisch verfügbar:** Vorbereiten eines Analyzers während des Aufnahmestarts und Verarbeitung während des Sprechens können die Wartezeit nach Loslassen senken. Das ist eine Änderung des Aufnahmeablaufs, keine Auswahl einer anderen Modelldatei. Erfolg braucht keinen Live-Text in der Oberfläche: intern vorarbeiten und erst das finale Ergebnis einfügen genügt.

### Gaps

- Kein Beleg einer unterstützten Vokabularanpassung für SpeechTranscriber im geprüften SDK und in den geprüften Apple-Seiten. Ein vorhandenes API-Feld im Analyzer ist kein Beleg dafür, dass jedes Modul es auswertet.
- Keine eigenen Mikrofonmessungen mit DictationTranscriber, eigenen Aussprachemodellen oder dem vorbereiteten Analyzer. Das ältere Audit verglich nur SpeechTranscriber und synthetisches Audio. [Lokales Audit](../../AUDIT-2026-09.md)

## 2. Was liefern FluidAudio, WhisperKit und MLX-Swift konkret?

### Takeaway

FluidAudio ist der direkteste native Pfad zu Parakeet/Core ML und inzwischen auch deutschem Nemotron-Streaming. Qwen3-ASR lässt sich über MLX-Audio-Swift integrieren und mit Kontexttext steuern. Das sind neue Engine-Integrationen mit eigenem Modellformat, Zustand und Downloadvertrag; vorhandene GGML-Dateien werden dadurch nicht einfach austauschbar.

### Cited Findings

- **Technisch verfügbar:** FluidAudio **v0.17.7**, veröffentlicht 08.10.2026, hat Swift-tools 6.0 und Deployment macOS 14. Bibliothek **Apache-2.0**, nicht MIT. [Release](https://github.com/FluidInference/FluidAudio/releases/tag/v0.17.7), [Package.swift](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Package.swift), [Lizenz](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/LICENSE)
- **Technisch verfügbar:** `AsrModels.downloadAndLoad(...)` und eine gehaltene `AsrManager`-Instanz verarbeiten Parakeet TDT v3 nativ mit Core ML und Token-Timings. Standardberechnung ist `.cpuAndNeuralEngine`; der Quellcode erlaubt andere Compute-Units. Modelle und Caches können über Diktate hinweg gehalten werden. Keine Zusage, dass die ANE auf dem M1 Max immer schneller als Metal ist. [AsrModels](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Sources/FluidAudio/ASR/Parakeet/SlidingWindow/TDT/AsrModels.swift), [AsrManager](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Sources/FluidAudio/ASR/Parakeet/SlidingWindow/TDT/AsrManager.swift)
- **Technisch verfügbar mit wichtiger Sprachgrenze:** FluidAudio besitzt akustisch gestütztes CTC-Vokabular-Rescoring. Parakeet 0.6B v3 benötigt dafür einen zusätzlichen CTC-Encoder, keinen bloßen Textprompt. Dokumentierte Streaming-Grenzen: begrenzte Mehrworterkennung, keine Erkennung über Chunkgrenzen. Die zugrunde liegenden NVIDIA-CTC-Modelle sind **englisch**. Die beworbene Trefferzahl 99,4 % ist kein deutscher Genauigkeitsnachweis. [FluidAudio: CustomVocabulary](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Documentation/ASR/CustomVocabulary.md), [NVIDIA CTC 0.6B](https://huggingface.co/nvidia/parakeet-ctc-0.6b), [NVIDIA TDT-CTC 110M](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m)
- **Technisch verfügbar, deutsche echte Streaming-Eingabe:** `StreamingNemotronMultilingualAsrManager` ist ein Actor mit gehaltenen Modellen, `process(audioBuffer:)`/`process(samples:)`, `setPartialCallback`, `setLanguage`, `reset`, `finish` und `finishWithTokenTimings`. Die Konfiguration verwendet Core ML, standardmäßig CPU/ANE. v0.17.7 dokumentiert en/es/fr/it/pt/**de**/zh/ja und Core-ML-Chunkstufen **560/1120/2240/4480 ms**, 2240 ms empfohlen. Die Latenzen der ursprünglichen NVIDIA-Ausführung dürfen nicht pauschal auf diese Konvertierung übertragen werden. [Modellübersicht](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Documentation/Models.md), [konkrete API](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Sources/FluidAudio/ASR/Parakeet/Streaming/Nemotron/StreamingNemotronMultilingualAsrManager.swift)
- **Abgrenzung:** Parakeet EOU und Parakeet Unified werden für englische Streaming-Erkennung angeboten. Parakeet-v3-Sliding-Window und cachebewusstes Nemotron-Streaming sind unterschiedliche Abläufe. [FluidAudio: Modelle](https://github.com/FluidInference/FluidAudio/blob/v0.17.7/Documentation/Models.md)
- **Technisch verfügbar:** WhisperKit ist inzwischen Produkt im **Argmax Open-Source SDK**, Release **v1.1.1 vom 08.10.2026**, MIT. `WhisperKitConfig(prewarm:load:...)`, `prewarmModels()`, gehaltene Modelle, Prompt und Wort-/Segmentzeitstempel sind vorhanden. Release 1.1.1 verbessert unter anderem abgebrochene Downloads und Fehlerbehandlung. Erweiterte Custom-Vocabulary-Funktionen werden separat für das **Pro SDK** beworben; sie sind nicht automatisch im freien WhisperKit enthalten. [Release](https://github.com/argmaxinc/argmax-oss-swift/releases/tag/v1.1.1), [Quellcode WhisperKit](https://github.com/argmaxinc/argmax-oss-swift/blob/v1.1.1/Sources/WhisperKit/Core/WhisperKit.swift), [README](https://github.com/argmaxinc/argmax-oss-swift), [MIT-Lizenz](https://github.com/argmaxinc/argmax-oss-swift/blob/v1.1.1/LICENSE)
- **Technisch verfügbar:** MLX-Audio-Swift bietet `Qwen3ASRModel.fromPretrained(...)` und `generate(audio:context:language:...)`, einschließlich 1.7B-/0.6B-Varianten mit 4/6/8 Bit. **Konkrete Integrationsfalle:** Der generische Aufruf mit `STTGenerateParameters` setzt `context: ""`; für Wörterbuchkontext muss Local Flow den spezifischen Modellaufruf verwenden. `generateStream(audio:)` liefert Tokens zu übergebenem Audio, damit ist noch keine fortlaufende Mikrofoneingabe nachgewiesen. Wortzeitstempel benötigen in der gezeigten Integration das zusätzliche Qwen3-ForcedAligner-Modell. [Qwen-API](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/Qwen3ASR/Qwen3ASR.swift), [Qwen-Dokumentation](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/Qwen3ASR/README.md)
- **Kompatibilität:** MLX-Audio-Swift verwendet aktuell Swift-tools **6.2**, Deployment macOS 14 und unter anderem mlx-swift ab 0.30.6. Das installierte Swift 6.3.1 erfüllt die deklarierte Compilergrenze. Keine Schlussfolgerung, dass die gesamte Abhängigkeitskette bereits mit Local Flow gebaut wurde. MLX-Audio-Swift ist MIT; Gewichte haben ihre eigenen Lizenzen. MLX ist ein anderes Ausführungsmodell als Core ML/ANE. [Package.swift](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Package.swift), [MLX-Audio-Swift](https://github.com/Blaizzy/mlx-audio-swift)

### Inferences

- **Erst zu messen:** Für deutsches Diktieren ist Nemotron/Core ML der konkretere Streaming-Kandidat als das englische Parakeet EOU. Qwen/MLX ist vor allem ein Kandidat für Genauigkeit und kontextgestützte Fachwörter. Beides benötigt einen eigenen `TranscriptionEngine`-Adapter.
- **Vorhanden:** Wörterbuch-Nachkorrektur, Whisper-Prompt und FoundationModels-Bereinigung sind bereits implementiert. Eine neue Runtime rechtfertigt sich durch messbar weniger Erkennungsfehler oder weniger Wartezeit, nicht durch dieselben Features unter neuem Namen. [Current State](../../CURRENT-STATE.md)

### Gaps

- Keine belastbare Messung für deutsches CTC-Boosting, M1-Max-Latenz/Energieverbrauch, residente Speichernutzung oder Qwen-Kontexttreffer in Local Flow. Keine Modelle heruntergeladen.
- Modelle, SDKs und Konverter haben getrennte Lizenzen. Insbesondere NVIDIA-CTC verwendet CC-BY-4.0; die Apache-Lizenz der FluidAudio-Bibliothek deckt nicht automatisch alle Gewichte ab. [NVIDIA CTC-Modellkarte](https://huggingface.co/nvidia/parakeet-ctc-0.6b)

## 3. Welche bestehenden Runtime-Updates und Maßnahmen lohnen zuerst?

### Takeaway

Der kleinste konkrete Hebel ist ein kontrolliertes Update der vorhandenen whisper.cpp-Laufzeit: Seit 1.9.2 gibt es einen echten Parakeet-Decoder-Fix und M1-Max-Metal-Tunings. Danach lohnt ein nativer Vergleich mit residenten Modellen und Aufnahmeverarbeitung während des Sprechens; eine neue Standard-Engine ist erst nach Sprachtests gerechtfertigt.

### Cited Findings

- **Technisch verfügbar:** whisper.cpp **1.9.5 vom 06.10.2026**, ggml **0.26.0**. Release 1.9.4 enthält unter anderem M1-Max-Flash-Attention-Tunings, Metal-Speicher-/Fehlerkorrekturen und den Parakeet-TDT-Fix. Das sind Implementierungsänderungen, keine neuen Whisper-Gewichte. [1.9.5](https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.5), [1.9.4](https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.4)
- **Konkreter Nutzen, begrenzte Übertragbarkeit:** PR #4017 korrigiert die TDT-Decodierung durch rohe Logits aus dem Joint-Netz. Autorenmessung an **Parakeet v2 f16 auf M3 Max**, 27:50-Minuten-Datei: Decoderzeit 6532→2196 ms, mittlerer Wortendfehler gegenüber NeMo 89→2 ms. Vier knappe Text-/Interpunktionsabweichungen. Das beweist weder 66 % Beschleunigung der gesamten App noch bessere deutsche v3-q8-WER. [Primärmessung PR #4017](https://github.com/ggml-org/whisper.cpp/pull/4017)
- **Nicht für die Routineintegration priorisieren:** 1.9.5 enthält optional ANEForge als Whisper-Encoder. Die PR nennt private, undokumentierte Espresso-`e5rt`-Symbole, OS-abhängiges Kompilieren und ausdrücklich einen Forschungsweg. Encoder-Benchmarks reichen nur bis medium; keine belastbare Aussage zum aktuell verwendeten large-v3-turbo-q5. [ANEForge-PR #3905](https://github.com/ggml-org/whisper.cpp/pull/3905)
- **Vorhandener Prüfpfad:** Local Flow besitzt portable Bundle-/Backend-Prüfung, Checksummen für Modelle und echte lokale CLI-Inferenztests. Wegen dynamischer ggml-Backends muss das Update einschließlich sämtlicher passender Bibliotheken geprüft werden. [Current State](../../CURRENT-STATE.md), [portabler Test](../../scripts/test-portable-release.sh)

### Inferences

1. **Priorität 1 – bestehende Laufzeit 1.9.5 vergleichen und pinnen.** Ansatz: `scripts/build-app.sh`, `Engines/ParakeetEngine.swift`, `Engines/WhisperEngine.swift`, `scripts/test-portable-release.sh`. Gleiche vorhandene Modelle, gleicher deutscher Sprachsatz, Wörterbuch und Bereinigung zunächst aus. Erfolgstest: keine zusätzliche Einfügung/Auslassung bei Stille oder Befehlen, stabile wiederholte Inferenz, bessere oder unveränderte WER und Namenstreffer, p50/p95 Aufnahmeende→Rohtext separat für kalt/warm; danach portabler Test ohne Homebrew-Zugriff. Vorteil kann direkt aus einem Decoder-Fix kommen, ohne den Aufnahmeablauf umzubauen.
2. **Priorität 2 – Apple-Kontrollversuch ohne Standardwechsel.** Ansatz: `AppleSpeechEngine.swift` und Optionen aus `PersonalDictionary`. SpeechTranscriber unverändert gegen DictationTranscriber mit maximal 100 kurzen Kontextphrasen vergleichen; Aussprachemodell erst bei nachgewiesenen, wiederkehrenden Ausspracheproblemen. Parallel `prepareToAnalyze` und fortlaufende Buffer für SpeechTranscriber messen. Erfolgstest: Fachworttreffer steigen, allgemeine WER verschlechtert sich nicht, keine Wörterbuchwörter in Sätze hineinerfinden, kürzere p95-Wartezeit. Scheitert der Vergleich, bleibt das neuere SpeechTranscriber-Modell Standard.
3. **Priorität 3 – eigener nativer Versuchsadapter, zuerst deutsch.** Ansatz: neues Modul neben `Engines/`, bewusst getrennt von produktiver Engine-Auswahl; `AppDelegate` nur im späteren Integrationsschritt. FluidAudio/Nemotron3.5 de mit residentem Actor, Mikrofonbuffer während der Aufnahme und finalem Flush gegen Qwen3-ASR1.7B/MLX mit `context` aus dem Wörterbuch vergleichen. Erfolgstest: dieselben 30–50 echten Diktate, vorab festgelegte schwierige Wörter, Namenstreffer/Fehleinfügungen, p95 Wartezeit nach Loslassen, RAM und Abbruch während Aufnahme. Nur bei Nutzen übernehmen. Nemotron ist Streaming-Workflow-Kandidat, Qwen Qualitäts-/Kontext-Kandidat.

### Gaps

- Keine neue Engine ausgeführt, App verändert oder persönliche Audiodatei übertragen. Alle Leistungsgewinne für **diesen** M1 Max bleiben bis zum beschriebenen Vergleich ungemessen.
- Priorität 3 enthält zwei technische Vergleichsarme; sie ist kein Auftrag, beide vollständig zu produktisieren. Auswahl nach demselben deutschen Testsatz, nicht nach Marketingbenchmarks.
