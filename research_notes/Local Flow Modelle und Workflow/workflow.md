# Local Flow: lokaler Diktierablauf und Vergleichsbasis

*Zweck: Belegt am 18.10.2026 konkrete Workflow-Hebel, drei Vergleichsmechaniken und einen frischen synthetischen Smoke-Test; trennt Messung, Quellenbefund und Empfehlung.*

## 1. Welche Workflow-Hebel fehlen im tatsächlichen Code?

### Takeaway

Apple bleibt auf diesem Mac eine vernünftige schnelle Grundeinstellung. „Das Beste“ ist mit der bisherigen Datenbasis nicht belegt. Der unmittelbar belastbare Hebel liegt bei Fachwortkorrektur und einer kontrollierten Verarbeitungskette; Streaming oder größere Modelle sollten erst einen gemessenen Engpass lösen.

### Cited Findings

Eigener Codecheck: Version 2.1.0, Commit `c8bbb8d08c804ecc03ff6749f8c70a8d42ed47af`, Arbeitsbaum beim Einstieg sauber.

- **Schon vorhanden:** Aufnahme → Dateierkennung → persönliches Wörterbuch → optionale Apple-LLM-Bereinigung → Befehle → Einfügen. Wörterbuch gilt für alle Engines; nur Whisper bekommt zusätzlich Worthinweise. Die neue Wörterbuchoberfläche mit Suche, Bearbeitung, Undo, Bulk und Vorschau ist fertig und kein neuer Vorschlag. — [Current State](../../CURRENT-STATE.md), [Oktober-Audit](../../AUDIT-2026-10.md), [Aufrufkette](../../Sources/LocalFlow/AppDelegate.swift#L485).
- **Kein laufender Erkennungsstrom:** Apple beginnt erst nach `recorder.stop()` mit `AVAudioFile`; gesammelt werden ausschließlich finale Ergebnisse. Die Tatsache, dass Apple eine Analyse-API bietet, macht diesen App-Weg noch nicht zu Streaming. — [Apple-Engine](../../Sources/LocalFlow/Engines/AppleSpeechEngine.swift#L68), [Ablauf](../../Sources/LocalFlow/AppDelegate.swift#L485).
- **Empfänger wird nicht festgehalten oder geprüft:** Einfügen sendet global ⌘V in die dann fokussierte Anwendung. Der beobachtete Code speichert weder ursprüngliche App noch Eingabefeld. Direkt nach dem Senden meldet er „Eingefügt“; das ist keine Bestätigung, dass ein Feld Text annahm. — [TextInserter](../../Sources/LocalFlow/TextInserter.swift#L11), [Erfolgsmeldung](../../Sources/LocalFlow/AppDelegate.swift#L538).
- **Zwischenablage wird nach einer festen Sekunde restauriert.** Ein inzwischen neu kopierter Inhalt wird durch `changeCount` geschützt. Ein langsamer Empfänger wird dagegen nicht über eine Lesequittung erkannt. Das ist eine Code-Lücke, kein in dieser Recherche reproduzierter Nutzervorfall. — [TextInserter](../../Sources/LocalFlow/TextInserter.swift#L44).
- **Verlauf enthält fünf finale Texte**, ohne Rohtext, Engine, Zeitstufen oder nachträgliche Korrekturpaare. Roh-WAV wird nach Verarbeitung gelöscht. — [History](../../Sources/LocalFlowCore/LocalFlowCore.swift#L345), [Speicherung und Löschen](../../Sources/LocalFlow/AppDelegate.swift#L528).
- **Bereinigung ist bereits vorgewärmt** und verwirft Ausgabe bei verlorenen Wörterbuchnamen/Befehlen, geänderten expliziten Zeilenumbrüchen oder unplausiblem Längenverhältnis. Es gibt keinen Zeitrahmen im Bereinigungsaufruf. Die Schutzfunktion kontrolliert keine allgemeine Bedeutungstreue, Zahlenidentität oder Negation. Der alte Auditwert 2,63 s ist historisch; keine frische Bereinigungszeit gemessen. — [TextCleanup](../../Sources/LocalFlow/TextCleanup.swift#L59), [CleanupGuard](../../Sources/LocalFlowCore/Dictation.swift#L116), [September-Audit](../../AUDIT-2026-09.md).

### Inferences

- **Priorität 1: Fehlerquelle und Zeit sichtbar machen.** Ein lokal begrenzter Detaildatensatz pro Diktat sollte Engine, Rohtext, Wörterbuchfassung, bereinigten/finalen Text und Stufenzeiten zeigen; „Fehlvariante übernehmen“ kann aus einer bewusst korrigierten Passage einen editierbaren Wörterbucheintrag vorschlagen. Kein neues Wörterbuchkonzept, sondern kürzerer Weg von tatsächlichem Fehler zur vorhandenen Funktion. Erfolg: zehn bekannte Fehlerfälle lassen sich jeweils mit höchstens zwei Aktionen als Vorschlag öffnen; normale Umformulierungen erzeugen keine automatische Regel; Diagnose lässt sich löschen/deaktivieren.
- **Priorität 2: Einfügen absichern.** App/Feld bei Aufnahmebeginn als Referenz speichern; bei Wechsel den Nutzerwunsch sichtbar berücksichtigen und unsichere Zustellung in „zum Einfügen bereit“ überführen. Kein heimliches Zurückfokussieren, da ein bewusster Appwechsel legitim sein kann. Erfolg: Tests mit unverändertem Feld, Appwechsel während Bereinigung, geschlossenem Ziel, Terminal und Browsereditor; kein Text im unbeabsichtigten Empfänger, aktueller Clipboardinhalt bleibt erhalten.
- **Priorität 3: Bereinigung begrenzen.** Zuerst Latenz messen; dann Abbruch/„Original verwenden“ und begrenzte Wartezeit mit Rohtext-Fallback. Zahlen und explizite Negation als zusätzliche Regressionen prüfen; sie sind durch den bestehenden Namensschutz nicht automatisch geschützt. Erfolg: unterbrochene oder absichtlich verzögerte Bereinigung blockiert die nächste Aktion nicht; 49/94, „nicht“, Beträge und Daten überleben unverändert. Die genaue Zeitgrenze ist Produktentscheidung, keine aus diesen Tests belegte Naturkonstante.
- **Priorität 4: höchstens zwei einfache Modi.** „Direkt“ ohne LLM und „Bereinigt“ mit LLM; damit kostet ein kurzes Agentenkommando keine komplette redaktionelle Nachbearbeitung. Automatische App-/Website-Regeln erst, wenn manueller Wechsel tatsächlich stört.
- **Streaming bleibt ein gezielter Folgeversuch.** Es kann Arbeit während des Sprechens erledigen und bei langen Diktaten Restwartezeit senken. Bei vier kurzen TTS-Sätzen war Apples reine Endverarbeitung schon deutlich unter einer Sekunde; eine Live-Vorschau löst außerdem keinen falschen Eigennamen. Vor direktem Textstream ins Zielfeld erst reversible Vorschau und Finalisierung prüfen.

### Gaps

Keine frische Messung von Stop→tatsächlich sichtbarem Text, Bereinigung an/aus, Korrekturzeit oder Fehlzustellungen. Keine App-UI gestartet und keine Einstellungen verändert. Die Vorschläge wurden in diesem Arbeitsblock nicht implementiert.

## 2. Welche Mechanik aus drei lokalen Mac-Diktierapps hilft konkret?

### Takeaway

Die Vergleichsapps liefern vor allem Vorbilder für Modi, Korrektur-Rückkopplung und Zustellsicherheit. Ihre Existenz beweist keine bessere deutsche Erkennung auf diesem M1 Max. Keine der Apps wurde installiert oder mit denselben Clips gemessen.

### Cited Findings

| App | Offiziell belegt | Nutzen für Local Flow | Grenze |
|---|---|---|---|
| **Superwhisper** | Pro Modus Sprachmodell und Spracherkennung auswählbar, automatische Aktivierung nach App/Site; reiner Voice-to-Text-Modus ohne KI-Nachbearbeitung. Januar-Changelog nennt Offline-Parakeet-Realtime und Wiederauswertung von Verlaufseinträgen; Oktober nennt weitere Paste-/Clipboardkorrekturen. | Zwei klar erkennbare Modi und nachvollziehbare Wiederverarbeitung sind passende Vorbilder. | Cloud und lokal sind kombinierbar; eine Produktvorgabe sagt nichts über unsere lokale Genauigkeit. Live-Erkennung ist kein Nachweis für richtige Namen. |
| **VoiceInk** | Auto Learn vergleicht eingefügten mit korrigiertem Text und schlägt Vokabular/Ersetzung vor. Manueller Review hält Änderungen bis zur Bestätigung zurück. Normale Umformulierungen und Zahlenänderungen sollen nicht als wiederverwendbare Lautkorrekturen gelten. | Bewusst bestätigte Fehlerpaare verkürzen die Pflege wiederkehrender Namen. Für GrokBot lohnt zunächst genau dieser Weg. | Review hat einen eigenen KI-Anbieter; lokal bleibend geht er laut Doku über Ollama, nicht über VoiceInk Refine/Local CLI. Eine lokale Transkriptionswahl allein verhindert keine Cloud-Nachbearbeitung. |
| **Handy** | Lokale Whisper-/Parakeet-Erkennung, VAD. Quellcode für experimentelles `reliable_paste` publiziert Text verzögert und wartet auf Clipboard-Lesequittung; vorherige Zwischenablage wird unter Eigentums-/Sequenzschutz und begrenztem Timeout restauriert. | Konkretes technisches Vorbild gegen zu frühes Clipboard-Restore bei trägen Apps. | Ausdrücklich Debug/Beta, kein fertiges universelles Erfolgsversprechen. Ein Clipboardleser kann Drittsoftware sein; Quittung ist stärker als Timer, beweist aber nicht den richtigen Zieltext. |

Quellen zu den jeweiligen Zeilen: [Superwhisper Modi](https://superwhisper.com/docs/modes/modes), [Superwhisper Changelog](https://superwhisper.com/changelog); [VoiceInk Auto Learn](https://tryvoiceink.com/docs/auto-learn-dictionary), [VoiceInk Datenschutz](https://tryvoiceink.com/docs/privacy-and-data); [Handy README](https://github.com/cjpais/Handy), [Handy Paste-Transaktion](https://github.com/cjpais/Handy/blob/main/src-tauri/src/paste_tx/mod.rs), [Handy Settings-Typen](https://github.com/cjpais/Handy/blob/main/src/bindings.ts). Alle am 18.10.2026 gelesen; bewegliche Onlinedokumentation kann sich ändern.

### Inferences

- **Übernehmen:** einfache Modi; Korrektur ausdrücklich als Vorschlag in das bereits fertige Wörterbuch; Paste-Fokus-/Timeoutnachweis; lokale Zeitstufen.
- **Zurückstellen:** große Meetinghistorie, Audioarchiv, Cloud-Assistent, allgemeiner Shell-Befehlsmodus und kompletter Screen-OCR-Kontext. Sie lösen die gemeldeten Namensfehler nicht direkt und erhöhen Umfang oder Datenerfassung.
- **Kein stilles Auto Learn:** Ein diktiertes „Grok“ ist nicht zwingend „GrokBot“. Ebenso können „Claude“ und ein menschlicher Name verschiedene Dinge bedeuten. Der Mensch bestätigt die konkrete Fehlvariante; kein Fuzzy-Massenersatz.

### Gaps

Kein kontrollierter Gesamtproduktvergleich. Herstellerbehauptungen und fremde Benchmarks wurden nicht in eigene Messwerte umgedeutet. Reife/Fehlerquote der genannten Automatiken im Alltag bleibt ungeprüft.

## 3. Was belegt der frische TTS-Test, und wie folgt eine belastbare Auswahl?

### Takeaway

Im kleinen synthetischen Test helfen Whisper-Worthinweise an einigen englischen Namen, lösen GrokBot aber nicht zuverlässig. Apple verarbeitet die fertigen kurzen Dateien schnell; das ist ein nützlicher Smoke-Test und weder ein Nutzersprachbenchmark noch ein Genauigkeitssieger.

### Cited Findings

**Eigene Messung, 18.10.2026:** M1 Max 32 GB, macOS 26.6.2 (25G83). `say -v Anna -r 175`, WAV PCM16/16 kHz mono, keine Nutzerstimme/keine Mikrofonaufnahme. Vier Sätze dauern 4,11 / 3,62 / 7,11 / 5,84 s; dazu 1,00 s digitale Stille. Installierte Modelle und App-Binaries; Whisper mit vorhandener Silero-VAD, Deutsch und `--suppress-nst`; zusätzlicher Prompt `GrokBot, Claude, Grok, ArtMotion, Perspektiva.`. Kein Wörterbuch und kein Cleanup in diesem Enginevergleich. Apple-Harness übernimmt das Dateiverfahren aus der App und lädt keine Assets nach.

| Eingabetext | Apple | Parakeet v3 q8 | Whisper Turbo q5 ohne Prompt | Whisper Turbo q5 mit Prompt |
|---|---|---|---|---|
| „Bitte GrokBot öffnen und mit Claude den Plan für ArtMotion prüfen.“ | „grob gut“, „Claude“, „Artmotion“ | „Grogboot“, „Klo“, „Artmotion“ | „Grock Boot“, „Klo“, „Artmotion“ | „Grok Boot“, „Claud“, „Artmotion“ |
| „Grok und Claude arbeiten heute gemeinsam an Perspektiva.“ | „Grog“, Claude/Perspektiva richtig | „Grog“, Claude/Perspektiva richtig | „Grock“, Claude/Perspektiva richtig | Grok/Claude/Perspektiva richtig |
| „Die Rechnung beträgt 49 Euro, nicht 94 Euro, und ist am 18. Oktober fällig.“ | Inhalt/Zahlen richtig, Komma vor „und“ anders | Inhalt/Zahlen richtig | Inhalt/Zahlen richtig | Inhalt/Zahlen richtig |
| „Schreibe GrokBot in die erste Zeile. Neue Zeile. ArtMotion übernimmt die Produktion.“ | „Schreibe grob … Atmotion …“ | „Schreibe Grogbot … Artmotion Übernimm …“ | „Treibe Grock boot … Art Motion …“ | „Treibe GrokBoot … ArtMotion …“ |
| 1 s Stille | leer | leer | leer | leer |

**Laufzeiten:** Apple erster Dateilauf 0,437 s, weitere Sprachdateien 0,112–0,147 s; zweite sequenzielle Ausführung nach den CLI-Läufen bei bereits warmem System 0,099–0,155 s. Parakeet erster Prozess 12,515 s als ungeklärter Ausreißer, weitere Sprachdateien 0,412–0,524 s. Whisper ohne Prompt 0,872–1,006 s, mit Prompt 0,888–0,950 s. Kein präziser Kalt/Warm-Durchsatzvergleich: erste Engine-Aufrufe haben unkontrollierte Cache-/Initialisierungseffekte; der erste Apple-Durchlauf war nicht strikt gegen alle CLI-Aktivität isoliert. CLI-Werte sind Wall-Clock-Zeiten vom Prozessstart bis zum Ende inklusive Modellladen, Erkennung und Dateiausgabe; keine reine Inferenzzeit. Apple misst innerhalb eines gemeinsamen Harness-Prozesses pro Datei ab Anlage des Transcribers bis zum fertigen Text; Prozessstart und vorangestellte Installed-Locales-Prüfung sind ausgeschlossen. Deshalb sind insbesondere Apples warme Werte nicht direkt mit kalten CLI-Prozessen gleichzusetzen. Kein Audioende→Zielfeldwert und keine thermisch kontrollierte Versuchsreihe.

Reproduktionsspuren liegen bewusst ignoriert in `build/research-2026-10/`: `smoke.py`, `apple-smoke.swift`, `cli-results.json`, `apple-results.jsonl`, `apple-results-isolated.jsonl`; ausschließlich synthetische WAVs. [Codebasis Apple](../../Sources/LocalFlow/Engines/AppleSpeechEngine.swift), [CLI-Aufruf Parakeet](../../Sources/LocalFlowCore/Engines.swift#L154), [CLI-Aufruf Whisper](../../Sources/LocalFlowCore/LocalFlowCore.swift#L699).

### Inferences

1. **Nicht pauschal auf Whisper umstellen.** Der Prompt hilft in Satz 2 und bei ArtMotion in Satz 4; andere Namen/Verben bleiben falsch. Die vorhandene Wörterbuchkorrektur bleibt sinnvoll, ist aber kein Hörtraining.
2. **Der September-Test war zu klein für eine Siegerbehauptung.** Ein 8-s-TTS-Clip mit „Cuban“ belegt Startlatenz und einen Einzelwortfall. Die frischen vier Sätze erweitern die Fehlerbilder, ersetzen aber keine Messung an der eigenen Sprache. TTS kann englische Namen selbst atypisch aussprechen.
3. **Nächster Auswahlversuch: fester 20-Satz-Satz auf identischen Audiodateien**, zunächst Apple / Parakeet v3 / Whisper Turbo jeweils mit identischem nachgeschaltetem Wörterbuch; Whisper zusätzlich mit/ohne Prompt. Kandidaten Qwen3-ASR 1.7B und Nemotron erst nach gesicherter deutscher Mac-Runtime, nicht allein wegen einer Modellkarte. Vorher kein großer Modelltausch.

**Konkretes 20-Satz-Protokoll (für nächsten Messblock, hier nicht aufgenommen):**

- Sätze 1–4: GrokBot/Claude/Grok/ArtMotion jeweils isoliert, aber in einem normalen deutschen Trägersatz („Bitte öffne …“ / „… übernimmt heute die Planung“).
- Sätze 5–8: dieselben Namen am Anfang/Mitte/Ende sowie zwei Namen im selben deutschen Satz; genau gleiche Schreibzielvorgaben.
- Sätze 9–12: harte Fälle „49, nicht 94 Euro“, Datum/Uhrzeit, E-Mail/URL und AZAV/Jobcenter/SGB II; gesprochenes Soll schriftlich vorab festlegen.
- Sätze 13–16: Selbstkorrektur („Dienstag, nein Mittwoch“), Füllwörter, „neue Zeile/Absatz“ und gemischtes Deutsch/Englisch („Review den Pull Request mit Claude“).
- Sätze 17–20: 2 kurze Kommandos unter 3 s und 2 längere Absätze von 30–60 s; normale eigene Aussprache, ohne absichtliche Modellanpassung. Zusätzlich 1/5 s Stille und ein Hintergrundgeräuschfall als Negativkontrollen, nicht in die 20 Sprachsätze einrechnen.
- Audio nur mit Auftrag aufnehmen; alle Engines bekommen dieselbe lokale Datei. Wörterbuch und Bereinigung für die Rohmessung aus; danach dieselben Texte separat durch identische Korrektur-/Bereinigungskette schicken. Modellversion, Quantisierung, Runtime, Warmzustand und Clipdauer mitführen.
- Je Engine ein erster Lauf und mindestens drei Folgeausführungen; Reihenfolge rotieren. Messen: exakte Namenfehler, Wortfehler mit vorher definierter Normalisierung, falsche Zahlen/Negationen, Stop→Endtextzeit, Bereinigungszeit, händische Korrektursekunden und Fehler beim Einfügen. Kaltlauf separat berichten; keine WER-Prozentzahl aus vier Fachwortsätzen.
- **Vorgeschlagene Entscheidungsregel:** Wechsel erst bei deutlich weniger bestätigtem Korrekturaufwand im eigenen 20-Satz-Satz ohne zusätzliche Inhaltsfehler und bei akzeptierter Restwartezeit. Einen konkreten Grenzwert vor dem Test festlegen, damit das Ergebnis nicht nachträglich passend ausgelegt wird.

### Gaps

Kein Test mit eigener Stimme, Dialekt, externem Mikrofon, Bluetooth oder zweitem Mac. Keine frische LLM-Bereinigungsmessung, keine Qwen-/Nemotron-Gewichte geladen. Der 12,515-s-Parakeet-Ausreißer ist dokumentiert, seine Ursache nicht geklärt. Das sind Grenzen der Aussage, kein Befund, dass die App im Alltag entsprechend langsam ist.
