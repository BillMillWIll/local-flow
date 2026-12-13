# Current State

Updated: 13 December 2026

This is the first file to read in a new session before changing Local Flow.
Repository-wide AI instructions and the mandatory release workflow are defined
in `docs/agent/`.

## Product

- Native Swift 6 macOS application
- Minimum system: macOS 14; Apple engine and clean-up need macOS 26
- Architecture: Apple Silicon (`arm64`)
- Bundle identifier: `de.artmotion.localflow`
- Current version: read from `VERSION`
- Intended distribution: friends and colleagues through GitHub Releases
- Own Git repository at `~/Desktop/apps/local-flow` since 2026-09-04; the ArtMotion
  monorepo only keeps a reference stub

## Runtime Architecture

- Four recognition engines behind `TranscriptionEngine`
  (`Sources/LocalFlow/Engines/`):
  - `apple`: `SpeechAnalyzer`/`SpeechTranscriber` de-DE, macOS 26, no
    download; default when supported.
  - `parakeet`: `parakeet-cli` with `ggml-parakeet-tdt-0.6b-v3-q8_0.bin`
    (670 MB); default on macOS 14/15.
  - `whisperTurbo`: `whisper-cli` with `ggml-large-v3-turbo-q5_0.bin`
    (550 MB) plus Silero VAD (1 MB); receives the dictionary words as prompt.
  - `cohere` (since 2.2.0): CrispASR 0.8.59 `crispasr` with
    `cohere-transcribe-2-q5_k.gguf` (1.5 GB, Apache 2.0), language fixed to
    `de`, no VAD, dictionary words as `--hotwords` with boost 3. One process
    per dictation like the other CLI engines: about 0.6 s for 7 s of speech
    on an M1 Max including model loading, 1.8 GB only while recognising.
    A one-second silent warm-up after download and at launch absorbs the
    one-time Metal compilation (6.5–7 s) of a new binary; since 2.2.1 this
    applies to whichever command-line engine is selected (`EngineWarmUp`).
- Engine choice: cards in the Sprechen tab (`EngineChoiceView`) with the
  same three traits per engine (accuracy, dictionary, download) and the
  state per engine; the menu bar has a `Spracherkennung` submenu for quick
  switching. Choosing an engine that is not loaded starts its download.
- Since 2.2.1 `build-app.sh` builds `whisper-cli` and `parakeet-cli` from
  pinned whisper.cpp 1.9.6 source (SHA-256): statically, Metal embedded, no
  OpenMP, `minos 14.0`. Homebrew's bottles only target the newest macOS
  (`minos 26.0`) and did not start on macOS 14/15 (2.0.0–2.2.0 were affected).
  The bundle also holds `crispasr/crispasr` and `crispasr/libc2pa_c.dylib`
  from the pinned CrispASR release (the CI build's absolute rpath is
  removed). The build stops if any bundled binary needs a newer macOS than
  14.0 or links Homebrew; the portable test checks Metal start-up and real
  inference in a sandbox that hides `/opt/homebrew`.
- Every downloaded model is pinned to a Hugging Face revision and checked
  against a hard-coded SHA-256 checksum (`ModelCatalog` in
  `LocalFlowCore/Engines.swift`).
- Text pipeline after recognition: `TranscriptCleaner` → personal dictionary
  (observed errors and preferred spelling) → optional `TextCleanup` → spoken
  commands / text snippets. `CleanupGuard` protects dictionary names, command
  occurrences and explicit paragraphs, including short dictations.
- Dictionary corrections work for all engines. Whisper and Cohere also
  receive the word list while recognising; this does not train any model.
- Replacement rules match the original input once, longest phrase first,
  with Unicode word boundaries and canonical normalization. Output cannot
  trigger another rule. Horizontal whitespace in phrases is flexible.
- CLI stderr is drained while running; unused stdout goes to `/dev/null`;
  stdin is `/dev/null`, so no tool can wait for an answer.
  Both output channels previously could block on a full pipe.
- Recording guards: recordings under 0.4 s are dropped as accidental taps,
  recordings stop automatically after 5 minutes, `Esc` cancels (also the test
  recording). Holding the push-to-talk key as part of a shortcut (another key
  goes down) drops the recording quietly and does not count as a tap. A
  recognition that fails keeps its audio for `Letzte Aufnahme erneut
  erkennen` until the next successful dictation or quit; CLI tools are
  stopped after 120 s plus three times the audio length.
- Insertion goes only to the app that was in front when the dictation ended;
  otherwise the text is left on the clipboard with a hint.
- Push-to-talk gestures: hold; double tap for hands-free; a menu item can
  start and stop hands-free recording too (`PushToTalkState`,
  `DoubleTapDetector`).
- The start sound plays before the recorder starts and the stop sound after
  it stops; otherwise the Apple engine transcribes the beep as a word.
- Recording WAV and tool output files are deleted after each dictation.
- The start sound plays before the recorder starts and the stop sound after
  it stops; otherwise the Apple engine transcribes the sound as a word.
- Models are stored in `~/Library/Application Support/LocalFlow/`.
- App settings, dictionary and the last five transcripts are stored in macOS
  `UserDefaults`. The dictionary is Codable JSON Data under `personalDictionary`;
  the old `customWords` list is migrated on read and kept for recovery. The
  pre-2.0 `whisperModel` key is migrated to
  `recognitionEngine`.

## Main Files

- `Sources/LocalFlow/AppDelegate.swift`: menu bar, recording flow, engine
  preparation, updates
- `Sources/LocalFlow/SettingsWindowController.swift`: resizable settings with
  the scrollable tabs Sprechen, Wörterbuch, Text, Erweitert
- `Sources/LocalFlow/DictionaryView.swift`: searchable native table, add/edit,
  remove with undo, examples, bulk paste and correction preview
- `Sources/LocalFlow/ApplicationMenu.swift`: native application and editing menus;
  clipboard and select-all keyboard shortcuts need this responder-chain wiring
- `Sources/LocalFlowCore/PersonalDictionary.swift`: migration, validation,
  preferred spellings and exact recognition variants
- `Sources/LocalFlow/OnboardingWindowController.swift`: four-step setup
- `Sources/LocalFlow/Engines/`: engine protocol, runtime lookup, Whisper,
  Parakeet, Apple, Cohere
- `Sources/LocalFlow/EngineChoiceView.swift`: engine cards
- `Sources/LocalFlow/TextCleanup.swift`: Apple Intelligence clean-up
- `Sources/LocalFlow/SystemIntegration.swift`: sounds, login item
- `Sources/LocalFlowCore/`: testable logic (engines, dictionary, gestures,
  state machine, cleaner, history)
- `Tests/LocalFlowCoreTests/`: automated tests (119 as of 2.2.1)
- `scripts/check-release.sh`: secret scan, tracked-file validation and tests
- `scripts/build-app.sh`: portable application bundle
- `scripts/build-dmg.sh`: final DMG and SHA-256 file
- `scripts/test-portable-release.sh`: bundled-runtime check (backends load
  from the bundle), pinned downloads and, locally, real inference with both
  command-line tools
- `.github/workflows/release-check.yml`: fresh ARM64 macOS 26 release check
- `AUDIT-2026-09.md`: measured engine comparison behind the 2.0 decisions

## Release State

- 2.2.1 fixes 25 findings of a four-reviewer bug round (three Claude
  subagents, Codex Astra), each verified by Claude before fixing; list,
  evidence and deliberately open items in `AUDIT-2026-12.md`. Largest:
  Whisper/Parakeet now start on macOS 14/15, a learned media key no longer
  fires on "A", the push-to-talk key in shortcuts no longer records, real
  sentences are no longer cut by the hallucination filter, and the clean-up
  can no longer answer a dictated prompt. Not verified on a real macOS 14/15
  machine (only `minos 14.0` of every binary). Published and installed
  locally; public DMG re-downloaded, identical to the local build and
  verified. Fresh macOS-26 release check (first CI run with the self-built
  whisper.cpp) passed:
  https://github.com/BillMillWIll/local-flow/actions/runs/49102323288

- 2.2.0 adds Cohere Transcribe 2 as fourth engine, the engine cards and the
  menu-bar engine switch. Defaults are unchanged (Apple on macOS 26, else
  Parakeet). The UI concept came from Antigravity (Gemini 4 Neon) and was
  revised by Claude: no ranking between Whisper and Parakeet, because the
  two German benchmarks disagree on it. Independent review in two rounds
  (three flow bugs and one follow-up bug fixed with tests).
  Published and installed locally; public DMG re-downloaded, identical to
  the local build and verified. The release check of the tagged commit
  failed because Homebrew moved the runner to ggml 1.2.0
  (`libggml.1.dylib`); `build-app.sh` now derives the library name, and the
  check passed on `9dd6623`:
  https://github.com/BillMillWIll/local-flow/actions/runs/49095626496

- 2.1.0 replaces the misleading comma field with an engine-aware dictionary.
  Existing lists are preserved. The app supports search, individual editing,
  undo, example forms, bulk paste and a local preview. It fixes cascading
  replacements, identifier boundaries, decomposed umlauts, clean-up removing
  names or commands, short-text clean-up expansion and CLI pipe deadlocks.
  Editing settings no longer starts dictation through an ordinary configured
  typing key; Esc cancels key capture. Tests cannot overlap a running dictation.
  Standard editing shortcuts now work through the native Edit menu.
  Evidence and remaining limits: `AUDIT-2026-10.md`.
  Published and installed locally; public DMG re-downloaded and verified.
  Fresh macOS-26 release check passed:
  https://github.com/BillMillWIll/local-flow/actions/runs/39139963634

- 2.0.0 is the first release with engine selection, clean-up, dictionary,
  hands-free mode and the hallucination guards.
- 2.0.1 fixes review findings: a double tap during recorder start-up now
  becomes hands-free instead of being swallowed, `Esc` during start-up no
  longer leaves the microphone running, the hallucination filter only removes
  known broadcaster credits or phrases with a year, switching engines during
  a download prepares the new engine afterwards, each recording uses its own
  temporary file, and the clean-up model is pre-warmed while enabled. Engine
  names say which one is new and which one is the previous recognition.
- 1.2.1 bundled whisper.cpp 1.8.6 with ggml 0.15.1, which linked its
  backends statically. Builds against ggml 0.20 need the bundled `.so`
  backends, otherwise the tools only work on Macs with Homebrew.
- Current signature is ad-hoc; Apple notarization is not configured.
- There is no automatic updater; the app links to the newest GitHub release.
- The GitHub runner (`macos-26`) validates build, bundled backends, the VAD
  download and the DMG. Real inference is tested locally.

## Safety Rules

- Never commit models, recordings, DMGs, private keys, signing certificates,
  `.env` files or credentials.
- Run `./scripts/check-release.sh` before every release.
- Do not add analytics, cloud transcription or external APIs without an
  explicit product decision and privacy review.

## Next Sensible Steps

0. Start the 2.2.1 DMG once on a Mac or VM with macOS 14 or 15 (Parakeet
   and Whisper). Compare Cohere and Whisper Turbo on the founder's real
   dictations before any default change.
1. Confirm the Apple engine and the clean-up with real microphone speech on
   a second Mac.
2. Add Developer ID signing and notarization if distribution expands.
3. Consider Sparkle only when browser-based update installation becomes
   inconvenient.

## Recherche: Modelle und Workflow (18.10.2026)

[Entscheidungsbericht](reports/Local%20Flow%20Modelle%20und%20Workflow.md):
Apple vorerst beibehalten; im nächsten Umbaublock Stufenmessung und begrenzte
Bereinigung, Empfängerprüfung und bestätigte Korrekturpaare umsetzen.
Qwen3-ASR-1.7B und Granite Speech 4.1 erst mit denselben 20 echten Diktaten
gegen die vorhandenen Engines prüfen; neue Modelle wurden noch nicht lokal
gemessen. Apple-Streaming und Laufzeit-Updates sind getrennte Messversuche.

## Nachtrag Modelle (13.12.2026)

[Nachtrag](research_notes/Local%20Flow%20Modelle%20und%20Workflow/modelle-2026-12-13.md),
von Claude und Codex (`gpt-6.3-astra`) unabhängig recherchiert und gegenseitig
geprüft: **Cohere Transcribe 2 (2B, Apache 2.0, 07.12.2026)** ist das stärkste
lokal lauffähige Modell für Deutsch (FLEURS de 3,31 % gegen 5,24 % für Parakeet
v3 in derselben Messkette, Intervalle getrennt). Eine Wortliste dafür gibt es
seit 09.12. über CrispASR. Es löst Qwen3-ASR und Granite 4.1 als ersten
Herausforderer ab. Gegen Apple gibt es nur ein Indiz (Apple 7,6 % gegen Parakeet
6,29 % in einer Einzelmessung). Seit 2.2.0 eingebaut und lokal gemessen
(schneller als Whisper Turbo, kein residentes Modell); ein Standardwechsel erst
nach dem Vergleich mit echten Diktaten.
