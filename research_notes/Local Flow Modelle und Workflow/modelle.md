# Lokale Spracherkennung für Local Flow

*Zweck: aktuelle, belegte Modellkandidaten für deutsches Diktat mit englischen Toolnamen auf dem M1 Max bewerten; keine App-Änderung und kein Modelltest.*

Recherche und Quellenzugriff: **18.10.2026**. Zielgerät laut Auftrag: M1 Max, 32 GB, macOS 26.6.2. Projektstand gelesen: `AGENTS.md`, `docs/agent/README.md`, `CURRENT-STATE.md`, `AUDIT-2026-09.md`, `VERSION` (2.1.0). Alle Quellen unten sind Hersteller, Modellanbieter oder die Entwickler der jeweiligen Runtime. Keine Gewichte heruntergeladen, keine Aufnahme übertragen.

## 1. Haben wir weiterhin die beste lokale Erkennung?

### Takeaway

**Das ist nicht belegt.** Der Projektvergleich prüfte acht Sekunden deutsche TTS, keine echte Stimme und keinen belastbaren Fachwortkorpus. Inzwischen sind konkrete lokal betreibbare Alternativen verfügbar. Für die Fehlerklasse „GrokBot wird Crockbot/Krugbot/Grockbot“ sind **Qwen3-ASR und Granite Speech 4.1 mit Kontext während der Erkennung** die sinnvollsten Herausforderer. Einen Wechsel ohne denselben Mikrofontest rechtfertigt die Recherche nicht.

### Cited Findings

- Der vorhandene lokale Audit misst für den achtsekündigen TTS-Clip Apple 0,43 s kalt/0,16 s warm, Parakeet 0,50 s und Whisper Turbo 1,23 s. Alle verfehlten das Fachwort „Cuban“ ohne Zusatzhilfe. Das ist ein brauchbarer Latenzhinweis für diesen Mac, keine Qualitätsrangliste für echte Diktate. — [Projekt-Audit](../../AUDIT-2026-09.md)
- Parakeet TDT 0.6B v3 bleibt eine starke Baseline: Der Hersteller nennt für **FLEURS Deutsch 5,04 % WER**, für CoVoST Deutsch 4,84 %. — [NVIDIA-Modellkarte](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)

**Auswahl: höchstens drei Modellfamilien, in dieser Testreihenfolge.** Dateigrößen sind Downloadgrößen, keine gemessenen RAM-Spitzen.

| Kandidat | Verifizierte Eignung und Veröffentlichung | Konkreter lokaler Weg und Größe | Warum testen / Grenze |
|---|---|---|---|
| **1. Qwen3-ASR-1.7B**, 0.6B als schnellere Variante desselben Kandidaten | Anfang 2026 veröffentlicht; technischer Bericht 30.01.2026. Deutsch und Englisch unter 30 Sprachen, Offline und Streaming, Apache 2.0. | `mlx-audio-swift` bietet beide Größen und 4/6/8-Bit-Varianten. 1.7B-8bit: **2.463.307.541 Byte** Gewichte; 0.6B-8bit: **1.006.229.426 Byte**. | Kontexttokens werden bei ASR berücksichtigt. Auf diesem 32-GB-Mac zunächst 1.7B-8bit testen; 0.6B erst als Latenzvergleich. Kein eigener M1-Max-Messwert. |
| **2. IBM Granite Speech 4.1 2B** | **29.04.2026**, Apache 2.0, Deutsch/Englisch und vier weitere ASR-Sprachen. Explizit verbessertes Keyword-Biasing und deutscher Nomen-Großschrieb. | Offiziell MLX-Audio und llama.cpp. Offizielles Q4_K_M: **1.139.247.200 Byte**, notwendiger Audioprojektor `mmproj-model-f16.gguf`: **1.159.354.752 Byte**; zusammen **2,299 GB**. | Sehr passend für Namen und Fachbegriffe; trainiertes Keyword-Biasing statt nur allgemeiner Sprachkompetenz. Kein belegter M1-Max-Speed und kein hier ausgewerteter deutscher Code-Switch-Benchmark. |
| **3. Voxtral Mini 4B Realtime 2602** | **04.02.2026**, Apache 2.0, 13 Sprachen einschließlich Deutsch. Echte kausale Streamingarchitektur; Hersteller empfiehlt **480 ms** Modellverzögerung. | MLX-Swift vorhanden; 4-Bit-Gewichte **3.133.798.126 Byte**. Alternativ vom Hersteller verlinktes `voxtral.c`: native C-/Metal-Runtime, rund **8,9 GB** BF16-Gewichte. | Relevant, wenn laufender Text während des Sprechens Produktziel wird. Für kurze Push-to-talk-Diktate zunächst hinter Qwen/Granite; 480 ms sind keine nachgemessene gesamte App-Latenz. |

Quellen zur Tabelle:

- Qwen: [offizielle Modellkarte](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), [Bericht](https://arxiv.org/html/2601.21337v2), [Swift-Runtime mit Varianten](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/Qwen3ASR/README.md), [1.7B-Dateiliste](https://huggingface.co/api/models/mlx-community/Qwen3-ASR-1.7B-8bit/tree/main), [0.6B-Dateiliste](https://huggingface.co/api/models/mlx-community/Qwen3-ASR-0.6B-8bit/tree/main).
- Granite: [offizielle Modellkarte](https://huggingface.co/ibm-granite/granite-speech-4.1-2b), [offizielles GGUF mit Projektor](https://huggingface.co/ibm-granite/granite-speech-4.1-2b-GGUF/tree/main), [Hersteller-Runtime mit Keyword-API](https://github.com/ibm-granite/granite-speech).
- Voxtral: [Ankündigung](https://mistral.ai/news/voxtral-transcribe-2/), [offizielle Modellkarte](https://huggingface.co/mistralai/Voxtral-Mini-4B-Realtime-2602), [Swift-Runtime](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/VoxtralRealtime/README.md), [4-Bit-Dateiliste](https://huggingface.co/api/models/mlx-community/Voxtral-Mini-4B-Realtime-2602-4bit/tree/main), [C-/Metal-Runtime](https://github.com/antirez/voxtral.c).

### Inferences

- 32 GB RAM machen die drei Kandidaten speicherseitig plausibel. Gewichtsgröße garantiert weder flüssige Erkennung noch ausreichend freien Speicher neben anderen Apps. **Plausibilität ist hier keine Laufzeitfreigabe.**
- Qwen zuerst: Es verbindet eine ausgereifte Modellfamilie mit echter Kontextunterstützung und einer existierenden Swift-API. Granite ist der gezieltere Gegenkandidat für das Fachwortproblem. Voxtral adressiert vor allem eine andere Bedienung: fortlaufendes Diktat.

### Gaps

- Keine eigenen WER-, Fachwort- oder Latenzmessungen dieser Kandidaten auf dem M1 Max. Keine Quelle belegt, welches Modell Bilals „GrokBot“ am zuverlässigsten erkennt.
- MLX-/GGUF-Quantisierungen sind verfügbare Runtime-Artefakte, keine Garantie derselben Genauigkeit wie die unquantisierten Herstellerbenchmarks.

## 2. Welche Modelle sind konkret geprüft, aber vorerst ausgeschlossen?

### Takeaway

Neuere Veröffentlichungen sind vorhanden, darunter August- und September-Neuigkeiten. Mehrere lösen jedoch Englisch, Meetingtranskription oder Serverdurchsatz besser als deutsches Diktat mit Namen. **Eine englische Leaderboardführung entscheidet diese Auswahl nicht.**

### Cited Findings

- **Cohere Transcribe 03-2026:** 2B, 14 Sprachen einschließlich Deutsch, Apache 2.0; Apple-Silicon-Unterstützung über MLX wird ausdrücklich verlinkt. Die eigene Karte warnt aber vor **inkonsistentem Code-Switching**, fehlender automatischer Spracherkennung und Halluzinationen bei Nicht-Sprache; VAD empfohlen. Der genannte Durchschnitt **5,42 % WER** gilt für acht **englische** Datensätze (AMI, Earnings22, GigaSpeech, LibriSpeech clean/other, SPGISpeech, TEDLIUM, VoxPopuli), Stand 26.03.2026. **Reserve für einsprachiges Deutsch, kein erster Kandidat für Deutsch mit englischen Toolnamen.** — [Cohere-Modellkarte](https://huggingface.co/CohereLabs/cohere-transcribe-03-2026)
- **NVIDIA Nemotron 3.5 ASR Streaming 0.6B:** **04.06.2026**, Lizenz OpenMDW 1.1, Deutsch in der besten Supportstufe. Chunkgrößen 80–1120 ms, offizielles Q8-GGUF **742 MB**; offizielle NeMo-Speech.cpp-Runtime unterstützt macOS/Metal und lokale Echtzeiterkennung. Auf **FLEURS de-DE** nennt NVIDIA **9,81 % WER bei 80 ms**, **8,31 % bei 1120 ms**, jeweils mit vorgegebener Sprache. Interessant für effizientes Streaming; kein belegter Genauigkeitssprung gegenüber Parakeet. Sprach-ID-Prompt ist keine Fachwortliste. — [Modellkarte](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b), [Dateien](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b/tree/main), [NVIDIA-Runtime](https://github.com/NVIDIA/NeMo-Speech.cpp)
- **IBM Granite Speech 5.0 470M TurboCTC:** **25.08.2026**, Apache 2.0, MLX und native Metal/GGUF-Runtime; der Bericht erschien im September. Offiziell **nur Englisch**. Trotz deutlich jüngerer Veröffentlichung kein Ersatz für deutsches Diktat. — [Modellkarte](https://huggingface.co/ibm-granite/granite-speech-5.0-470m-turboctc), [September-Bericht](https://arxiv.org/abs/2609.20104)
- **Moonshine v2/Streaming:** Hersteller nennt Englisch, Spanisch, Mandarin, Japanisch, Koreanisch, Vietnamesisch, Ukrainisch und Arabisch; Deutsch fehlt in dieser offiziellen Abdeckung. Die Überlegenheit gegenüber Whisper large-v3 bezieht sich auf das englische Medium-Streaming-Modell. Kein Kandidat für diesen Anwendungsfall; einzelne deutsche Fremd-Finetunes sind kein gleichwertiger Herstellerbeleg. — [Hersteller-Repository](https://github.com/moonshine-ai/moonshine-v2)
- **Canary 1B v2:** Deutsch unter 25 europäischen Sprachen, CC-BY-4.0, Transkription und Übersetzung. Verfügbar, aber in dieser Recherche kein gegenüber Qwen/Granite klarer zusätzlicher Vorteil für Namen oder Deutsch-Englisch-Diktate belegt. **Nicht mit Canary-Qwen 2.5B oder einem englischen Leaderboardwert gleichsetzen.** — [NVIDIA-Modellkarte](https://huggingface.co/nvidia/canary-1b-v2)
- **Voxtral Mini Transcribe V2:** Die Mistral-Ankündigung nennt Kontext-Biasing, Diarisierung und Wortzeitstempel für die Batch-API, bezeichnet ausdrücklich **Realtime** als Open Weights. Diese API-Funktionen dürfen deshalb nicht automatisch dem lokal verfügbaren Realtime-Modell zugeschrieben werden. — [Mistral-Ankündigung](https://mistral.ai/news/voxtral-transcribe-2/)
- **Whisper large-v3 statt Turbo / beliebiger deutscher Whisper-Finetune:** Vollmodell und Finetunes sind keine durch diese Recherche belegte Verbesserung für genau diese Stimme und Toolnamen. Als zusätzliche Kontrollmessung sinnvoll, als neuer Standard derzeit unbegründet. Verifizierte Baseline bleibt die vorhandene Turbo-Engine. — [offizielles Whisper-Repository](https://github.com/openai/whisper), [Projektstand](../../CURRENT-STATE.md)

### Inferences

- Die Nemotron-/Parakeet-FLEURS-Zahlen stammen von demselben Hersteller und derselben Benchmarkfamilie, aber nicht aus einem hier selbst kontrollierten gemeinsamen Normalisierungs- und Runtime-Lauf. Sie sprechen gegen einen pauschalen Qualitätsgewinn; sie rechtfertigen keine präzise Rangfolge im Alltag.
- Cohere ist kein schlechtes Modell. Seine vom Hersteller genannte Grenze trifft jedoch den konkreten Nutzungsmix stärker als eine gute englische Gesamt-WER diese Eignung belegt.

### Gaps

- Keine vollständige Sichtung jedes HF-Finetunes. Ausgewertet wurden gezielt Anbieterfamilien und konkrete Mac-Runtimes; die Suche nach neuen Releases bis Oktober ergab insbesondere Granite 5.0 und Nemotron 3.5.

## 3. Welche Fähigkeiten bringen für Fachwörter tatsächlich etwas?

### Takeaway

**Kontext während der Erkennung und Ersetzung danach sind zwei verschiedene Hebel.** Local Flow 2.1 verbessert bereits bekannte Fehler nachträglich. Qwen und Granite können zusätzlich die Erkennung anhand einer vorgegebenen Wortliste beeinflussen. Ob das „GrokBot“ zuverlässig rettet, entscheidet ein identischer Mikrofontest mit ausgeschalteter Nachkorrektur und anschließendem Gesamttest.

### Cited Findings

- Projektpipeline: Erkennung → Bereinigung → persönliches Wörterbuch → optionale Textbereinigung → Befehle/Snippets. Alle Engines erhalten Ersetzungen nachträglich; nur Whisper erhält derzeit den Wortprompt vor der Decodierung. — [Projektstand](../../CURRENT-STATE.md)
- **Qwen:** Der technische Bericht beschreibt ausdrücklich Context-Biasing-Trainingsdaten und Kontexttokens im Systemprompt. Die offizielle Python-API bietet `transcribe(audio=..., context=..., language=...)`; der Kontext wird als Systeminhalt verarbeitet. Das ist ein Einfluss auf das ASR-Ergebnis, keine exakte Such-und-Ersetzungsregel. — [Bericht §2.2](https://arxiv.org/html/2601.21337v2), [offizieller Inferenzcode](https://github.com/QwenLM/Qwen3-ASR/blob/main/qwen_asr/inference/qwen3_asr.py)
- **Wichtige Swift-Falle:** Die modellspezifischen Funktionen `generate(... context: String ...)` und `generateStream(... context: String ...)` exponieren Kontext. Die allgemeinen Wrapper mit `STTGenerateParameters` setzen ihn dagegen hart auf `""`. Eine Integration über ausschließlich diese Wrapper würde genau diesen Vorteil verlieren. — [Qwen3ASR.swift, allgemeine Wrapper Zeilen 46–69 und modellspezifische API ab Zeile 1355](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/Qwen3ASR/Qwen3ASR.swift)
- **Granite:** Die offizielle Promptform lautet `transcribe the speech to text. Keywords: <kw1>, <kw2>, ...`; auch für deutsche ASR soll der Prompt Englisch sein. Herstellerbibliothek exponiert `keyword_biases=[...]` bzw. wiederholtes CLI-`--keyword`. — [Modellkarte, Prompttabelle](https://huggingface.co/ibm-granite/granite-speech-4.1-2b), [offizielle Bibliothek](https://github.com/ibm-granite/granite-speech)
- **Streaming sauber trennen:** Qwen unterstützt im Herstellerpaket echtes Streaming über vLLM; das Swift-README zeigt hingegen Tokenausgabe aus einem bereits übergebenen Audioarray. `generateStream` allein beweist kein inkrementelles Mikrofon-Frontend. Voxtral.c bietet ausdrücklich `--from-mic`, inkrementelle Audioeingabe und eine Streaming-C-API. — [Qwen-Karte](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), [Swift-Qwen-Beispiel](https://github.com/Blaizzy/mlx-audio-swift/blob/main/Sources/MLXAudioSTT/Models/Qwen3ASR/README.md), [Voxtral.c](https://github.com/antirez/voxtral.c)
- Hersteller-Speed nicht übernehmen: Qwens „2000 Sekunden Audio pro Sekunde“ entsteht bei **128 gleichzeitigen Anfragen unter vLLM/CUDA**. Voxtral.c nennt **M3 Max, 40 GPU-Kerne, 128 GB** für seine Messungen. Beides beschreibt den M1-Max-Alltagsbetrieb nicht. — [Qwen-Bericht §2.4](https://arxiv.org/html/2601.21337v2), [Voxtral.c-Benchmark](https://github.com/antirez/voxtral.c)

### Inferences

**Konkrete nächste Maßnahme, ohne stillen Modellwechsel:**

1. Einen kleinen festen lokalen Korpus aus echter eigener Sprache aufnehmen: kurze Sätze, zusammenhängendes Diktat, Pausen und deutsch-englischer Mix. Kritische Namen mehrfach in unterschiedlichen Satzpositionen: **GrokBot, Claude, Grok, ArtMotion**. Dazu Negativfälle, in denen ähnliche Wörter tatsächlich gemeint sind.
2. Bestehende drei Engines und zuerst **Qwen3-ASR-1.7B-8bit**, danach **Granite 4.1 2B** mit denselben WAV-Dateien vergleichen. Kontext jeweils aus/an. Zunächst Wörterbuch und Textbereinigung aus, damit erkennbar bleibt, was das Modell leistet; anschließend vollständige Pipeline prüfen.
3. Messen: Gesamt-WER auf identischer Referenz, Trefferquote der Eigennamen, falsche Einfügungen von Kontextwörtern, Nachbearbeitungszeit, Latenz nach Loslassen der Taste, Kalt-/Warmstart, Speicherbedarf. Wortliste klein und auf den Kontext begrenzt halten; zu starke Bevorzugung darf keine falsch gehörten Toolnamen in gewöhnliche Sätze drücken.
4. Wechsel nur bei besserer Korrekturarbeit ohne störende Latenz und ohne mehr falsche Namen. Voxtral erst testen, wenn eine Livevorschau oder längeres Freihanddiktat konkret gewünscht wird.

### Gaps

- Kein Herstellerbenchmark bildet deutsch gesprochene Fantasie-/Markennamen wie „GrokBot“ zuverlässig ab. Multilingualität allein beweist keine gute Erkennung englischer Einschübe.
- Die vorhandenen Modell-Download-Prüfsummen, portable App-Verteilung und Mindestversion macOS 14 müssen bei einer späteren Integration erhalten bzw. neu geprüft werden. Die bloße Existenz einer Swift-Bibliothek belegt diese Produkteigenschaften noch nicht.
