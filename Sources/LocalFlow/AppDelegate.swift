import AppKit
@preconcurrency import ApplicationServices
import AVFoundation
import LocalFlowCore
import QuartzCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum Keys {
        static let pushToTalkKey = "pushToTalkKey"
        static let legacyWhisperModel = "whisperModel"
        static let recognitionEngine = "recognitionEngine"
        static let microphoneSelection = "microphoneSelection"
        static let transcriptHistory = "transcriptHistory"
        static let onboardingCompleted = "onboardingCompleted"
        static let customWords = "customWords"
        static let personalDictionary = "personalDictionary"
        static let replacementRules = "replacementRules"
        static let cleanupEnabled = "cleanupEnabled"
        static let soundsDisabled = "soundsDisabled"
    }

    private enum TranscriptionDestination {
        case paste
        case test
    }

    private let recorder = AudioRecorder()
    private let defaults = UserDefaults.standard
    private var hotkeyMonitor: PushToTalkMonitor?
    private var settingsWindowController: SettingsWindowController?
    private var onboardingWindowController: OnboardingWindowController?
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var handsFreeMenuItem: NSMenuItem!
    private var cleanupMenuItem: NSMenuItem!
    private var copyLatestMenuItem: NSMenuItem!
    private var updateMenuItem: NSMenuItem!
    private var historyMenu: NSMenu!
    private var engineMenuItem: NSMenuItem!
    private var engineMenu: NSMenu!
    private var pushToTalkState = PushToTalkState()
    private var doubleTap = DoubleTapDetector()
    private var selectedKey = PushToTalkKey.defaultKey
    private var selectedEngine = RecognitionEngine.parakeet
    private var selectedMicrophone = MicrophoneSelection.systemDefault
    private var personalDictionary = PersonalDictionary()
    private var replacementRulesText = ReplacementRules.defaultText
    private var cleanupEnabled = false
    private var soundsEnabled = true
    private var transcriptHistory = TranscriptHistory()
    private var isTestRecording = false
    private var isInstallingModel = false
    private var onboardingTestCompleted = false
    private var appleGermanInstalled = false
    /// Download progress or failure per engine; absent means the installed
    /// state on disk decides.
    private var transientEngineStates: [RecognitionEngine: EngineAvailability] = [:]
    private var recordingEngine: RecognitionEngine?
    private var deferredStatusReset = DeferredReset()
    private var maximumDurationTask: Task<Void, Never>?
    /// The start of the current recording (sound, microphone). A new
    /// recording waits for it, so an older start can never touch it.
    private var recordingStartTask: Task<Void, Never>?
    private var testRecordingTask: Task<Void, Never>?
    /// The push-to-talk key was part of a shortcut during this press.
    private var chordedPress = false
    /// The chosen microphone was missing and the system default recorded.
    private var microphoneFellBack = false
    /// The audio of the last dictation whose recognition failed. It stays
    /// until the next dictation succeeds or the app quits, so a long
    /// dictation is not lost to a crashed or hung tool.
    private var retryableRecording: URL?
    private var retryMenuItem: NSMenuItem!
    private var isRetrying = false
    /// What the user asked for; `cleanupEnabled` is what is possible now.
    private var cleanupWanted = false
    private var currentActivity = LocalFlowActivity.ready(keyTitle: "")

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Leftovers of a crash or force quit: recordings are never kept.
        AudioRecorder.discardAllRecordings()
        loadSettings()
        configureStatusItem()

        hotkeyMonitor = PushToTalkMonitor(
            key: selectedKey,
            onPress: { [weak self] in self?.pushToTalkPressed() },
            onRelease: { [weak self] in self?.pushToTalkReleased() },
            onEscape: { [weak self] in self?.cancelRecording() },
            onChord: { [weak self] in self?.pushToTalkChorded() }
        )
        hotkeyMonitor?.start()
        configureSettingsWindow()
        configureOnboardingWindow()
        updateTranscriptHistoryViews()
        refreshPermissions()
        refreshOnboarding()
        setActivity(readyActivity)

        if defaults.bool(forKey: Keys.onboardingCompleted) {
            settingsWindowController?.show()
        } else {
            onboardingWindowController?.show()
        }

        Task {
            settingsWindowController?.refreshMicrophones(selected: selectedMicrophone)
            await refreshAppleSpeechState()
            await prepareSelectedEngineIfNeeded()
            await checkForUpdates(showCurrentResult: false)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task { await refreshAppleSpeechState() }
        refreshCleanupAvailability()
        refreshPermissions()
        refreshOnboarding()
        settingsWindowController?.setCleanupAvailability(TextCleanup.availability())
        settingsWindowController?.setLoginItemEnabled(LoginItem.isEnabled)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindowController?.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Also gives the system its own microphone back when a manually
        // chosen one is recording.
        recorder.cancel()
        AudioRecorder.discardAllRecordings()
    }

    private func loadSettings() {
        selectedKey = PushToTalkKey(savedValue: defaults.string(forKey: Keys.pushToTalkKey))
        selectedEngine = RecognitionEngine(
            savedValue: defaults.string(forKey: Keys.recognitionEngine),
            legacyWhisperModel: defaults.string(forKey: Keys.legacyWhisperModel),
            appleSupported: AppleSpeechSupport.isSupported
        )
        selectedMicrophone = MicrophoneSelection(savedValue: defaults.string(forKey: Keys.microphoneSelection))
        transcriptHistory = TranscriptHistory(entries: defaults.stringArray(forKey: Keys.transcriptHistory) ?? [])
        if let data = defaults.data(forKey: Keys.personalDictionary),
           let saved = try? JSONDecoder().decode(PersonalDictionary.self, from: data) {
            personalDictionary = saved
        } else {
            personalDictionary = PersonalDictionary(legacyWords: defaults.string(forKey: Keys.customWords) ?? "")
        }
        replacementRulesText = defaults.string(forKey: Keys.replacementRules) ?? ReplacementRules.defaultText
        cleanupWanted = defaults.bool(forKey: Keys.cleanupEnabled)
        cleanupEnabled = cleanupWanted && TextCleanup.availability().isAvailable
        soundsEnabled = !defaults.bool(forKey: Keys.soundsDisabled)
        if cleanupEnabled {
            TextCleanup.prewarm()
        }
    }

    // MARK: - Menu bar

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Local Flow")

        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: readyText, action: nil, keyEquivalent: "")
        menu.addItem(statusMenuItem)
        handsFreeMenuItem = NSMenuItem(
            title: "Freihändige Aufnahme starten",
            action: #selector(toggleHandsFreeFromMenu),
            keyEquivalent: ""
        )
        handsFreeMenuItem.target = self
        menu.addItem(handsFreeMenuItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Einstellungen öffnen", action: #selector(openSettings), keyEquivalent: "")
        engineMenu = NSMenu(title: "Spracherkennung")
        engineMenuItem = NSMenuItem(title: "Spracherkennung", action: nil, keyEquivalent: "")
        engineMenuItem.submenu = engineMenu
        menu.addItem(engineMenuItem)
        cleanupMenuItem = NSMenuItem(
            title: "Text mit Apple Intelligence bereinigen",
            action: #selector(toggleCleanupFromMenu),
            keyEquivalent: ""
        )
        cleanupMenuItem.target = self
        menu.addItem(cleanupMenuItem)
        copyLatestMenuItem = NSMenuItem(
            title: "Letzten Text kopieren",
            action: #selector(copyLatestTranscript),
            keyEquivalent: ""
        )
        copyLatestMenuItem.target = self
        menu.addItem(copyLatestMenuItem)
        retryMenuItem = NSMenuItem(
            title: "Letzte Aufnahme erneut erkennen",
            action: #selector(retryLastRecording),
            keyEquivalent: ""
        )
        retryMenuItem.target = self
        retryMenuItem.isHidden = true
        menu.addItem(retryMenuItem)

        historyMenu = NSMenu(title: "Transkript-Historie")
        let historyItem = NSMenuItem(title: "Transkript-Historie", action: nil, keyEquivalent: "")
        historyItem.submenu = historyMenu
        menu.addItem(historyItem)
        updateMenuItem = NSMenuItem(
            title: "Nach Updates suchen",
            action: #selector(checkForUpdatesFromMenu),
            keyEquivalent: ""
        )
        updateMenuItem.target = self
        menu.addItem(updateMenuItem)
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Local Flow beenden",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        statusItem.menu = menu
        updateCleanupMenuItem()
        refreshEngineMenu()
    }

    /// Switching engines from the menu bar keeps the focus in the current
    /// app, which makes day-to-day comparisons quick.
    private func refreshEngineMenu() {
        guard let engineMenu else { return }
        engineMenuItem.title = "Spracherkennung: \(selectedEngine.shortTitle)"
        engineMenu.removeAllItems()
        for engine in RecognitionEngine.available(appleSupported: AppleSpeechSupport.isSupported) {
            let item = NSMenuItem(
                title: engine.menuTitle(availability: availability(of: engine)),
                action: #selector(selectEngineFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = engine.rawValue
            item.state = engine == selectedEngine ? .on : .off
            engineMenu.addItem(item)
        }
    }

    @objc private func selectEngineFromMenu(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let engine = RecognitionEngine(rawValue: rawValue),
              engine != selectedEngine else { return }
        settingsWindowController?.setSelectedEngine(engine)
        changeEngine(to: engine)
    }

    private func updateCleanupMenuItem() {
        let availability = TextCleanup.availability()
        cleanupMenuItem.isEnabled = availability.isAvailable
        cleanupMenuItem.state = cleanupEnabled ? .on : .off
    }

    // MARK: - Windows

    private func configureSettingsWindow() {
        let state = SettingsWindowController.InitialState(
            selectedKey: selectedKey,
            selectedEngine: selectedEngine,
            availableEngines: RecognitionEngine.available(appleSupported: AppleSpeechSupport.isSupported),
            engineAvailability: Dictionary(uniqueKeysWithValues: RecognitionEngine.allCases.map { ($0, availability(of: $0)) }),
            selectedMicrophone: selectedMicrophone,
            dictionary: personalDictionary,
            replacementRules: replacementRulesText,
            cleanupEnabled: cleanupEnabled,
            cleanupAvailability: TextCleanup.availability(),
            soundsEnabled: soundsEnabled,
            loginItemEnabled: LoginItem.isEnabled
        )
        let callbacks = SettingsWindowController.Callbacks(
            onKeyChanged: { [weak self] key in self?.changePushToTalkKey(to: key) },
            onEngineChanged: { [weak self] engine in self?.changeEngine(to: engine) },
            onMicrophoneChanged: { [weak self] microphone in self?.changeMicrophone(to: microphone) },
            onDictionaryChanged: { [weak self] dictionary in
                self?.personalDictionary = dictionary
                if let data = try? JSONEncoder().encode(dictionary) {
                    self?.defaults.set(data, forKey: Keys.personalDictionary)
                }
            },
            onReplacementRulesChanged: { [weak self] text in
                self?.replacementRulesText = text
                self?.defaults.set(text, forKey: Keys.replacementRules)
            },
            onCleanupChanged: { [weak self] enabled in self?.setCleanupEnabled(enabled) },
            onSoundsChanged: { [weak self] enabled in
                self?.soundsEnabled = enabled
                self?.defaults.set(!enabled, forKey: Keys.soundsDisabled)
            },
            onLoginItemChanged: { [weak self] enabled in self?.setLoginItemEnabled(enabled) },
            onTestRecording: { [weak self] in self?.beginTestRecording() },
            onCopyLatestTranscript: { [weak self] in self?.copyLatestTranscript() },
            onCopyHistoryTranscript: { [weak self] transcript in self?.copyTranscriptToPasteboard(transcript) },
            onRetryEngine: { [weak self] engine in self?.retryEngine(engine) },
            onCheckForUpdates: { [weak self] in Task { await self?.checkForUpdates(showCurrentResult: true) } }
        )
        settingsWindowController = SettingsWindowController(state: state, callbacks: callbacks)
    }

    private func configureOnboardingWindow() {
        onboardingWindowController = OnboardingWindowController(
            onRequestMicrophone: { [weak self] in
                Task {
                    _ = await AVCaptureDevice.requestAccess(for: .audio)
                    await MainActor.run {
                        self?.refreshPermissions()
                        self?.refreshOnboarding()
                        self?.settingsWindowController?.refreshMicrophones(
                            selected: self?.selectedMicrophone ?? .systemDefault
                        )
                    }
                }
            },
            onRequestAccessibility: { [weak self] in
                TextInserter.promptForAccessibility()
                self?.openAccessibilitySettings()
            },
            onInstallModel: { [weak self] in
                Task { await self?.prepareSelectedEngineIfNeeded() }
            },
            onTestRecording: { [weak self] in self?.beginTestRecording() },
            onFinish: { [weak self] in
                self?.defaults.set(true, forKey: Keys.onboardingCompleted)
                self?.onboardingWindowController?.close()
                self?.settingsWindowController?.show()
            },
            onSkip: { [weak self] in
                self?.onboardingWindowController?.close()
                self?.settingsWindowController?.show()
            }
        )
    }

    private var isEngineReady: Bool {
        isInstalled(selectedEngine)
    }

    private func isInstalled(_ engine: RecognitionEngine) -> Bool {
        engine.requiresAppleSpeech ? appleGermanInstalled : ModelInstaller.hasLocalFiles(for: engine)
    }

    private func availability(of engine: RecognitionEngine) -> EngineAvailability {
        transientEngineStates[engine] ?? (isInstalled(engine) ? .ready : .notInstalled)
    }

    private func setTransientState(_ state: EngineAvailability?, for engine: RecognitionEngine) {
        transientEngineStates[engine] = state
        settingsWindowController?.setEngineAvailability(availability(of: engine), for: engine)
        refreshEngineMenu()
    }

    private func refreshEngineAvailability() {
        for engine in RecognitionEngine.allCases {
            settingsWindowController?.setEngineAvailability(availability(of: engine), for: engine)
        }
        refreshEngineMenu()
    }

    private func currentOnboardingProgress() -> OnboardingProgress {
        OnboardingProgress(
            microphoneAllowed: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
            accessibilityAllowed: AXIsProcessTrusted(),
            modelInstalled: isEngineReady,
            testRecordingCompleted: onboardingTestCompleted
        )
    }

    private func refreshOnboarding() {
        onboardingWindowController?.setProgress(currentOnboardingProgress())
    }

    private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    // MARK: - Settings changes

    private func changePushToTalkKey(to key: PushToTalkKey) {
        selectedKey = key
        defaults.set(key.rawValue, forKey: Keys.pushToTalkKey)
        hotkeyMonitor?.updateKey(key)
        doubleTap.reset()
        settingsWindowController?.setSelectedKey(key)
        showReadyIfIdle()
    }

    private func changeEngine(to engine: RecognitionEngine) {
        selectedEngine = engine
        defaults.set(engine.rawValue, forKey: Keys.recognitionEngine)
        refreshEngineMenu()
        refreshOnboarding()
        showReadyIfIdle()
        Task { await prepareSelectedEngineIfNeeded() }
    }

    /// "Erneut versuchen" on a card: choose that engine if needed and load it.
    private func retryEngine(_ engine: RecognitionEngine) {
        if engine != selectedEngine {
            settingsWindowController?.setSelectedEngine(engine)
            changeEngine(to: engine)
        } else {
            Task { await prepareSelectedEngineIfNeeded() }
        }
    }

    private func changeMicrophone(to microphone: MicrophoneSelection) {
        selectedMicrophone = microphone
        defaults.set(microphone.rawValue, forKey: Keys.microphoneSelection)
        showReadyIfIdle()
    }

    private func setCleanupEnabled(_ enabled: Bool) {
        cleanupWanted = enabled
        cleanupEnabled = enabled && TextCleanup.availability().isAvailable
        defaults.set(enabled, forKey: Keys.cleanupEnabled)
        if cleanupEnabled {
            TextCleanup.prewarm()
        }
        settingsWindowController?.setCleanupEnabled(cleanupEnabled)
        updateCleanupMenuItem()
        showReadyIfIdle()
    }

    private func setLoginItemEnabled(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
        } catch {
            show(error)
        }
        settingsWindowController?.setLoginItemEnabled(LoginItem.isEnabled)
    }

    /// Apple Intelligence is often still loading right after login; the
    /// clean-up the user switched on follows as soon as it is ready.
    private func refreshCleanupAvailability() {
        let possible = cleanupWanted && TextCleanup.availability().isAvailable
        guard possible != cleanupEnabled else { return }
        cleanupEnabled = possible
        if possible {
            TextCleanup.prewarm()
        }
        settingsWindowController?.setCleanupAvailability(TextCleanup.availability())
        settingsWindowController?.setCleanupEnabled(cleanupEnabled)
        updateCleanupMenuItem()
        showReadyIfIdle()
    }

    // MARK: - Recording

    private var now: TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    private func pushToTalkPressed() {
        if !pushToTalkState.isRecording, settingsWindowController?.isEditingSettings == true {
            doubleTap.reset()
            return
        }
        if pushToTalkState.isProcessing || isRetrying {
            // The last dictation is still being recognised; nothing records.
            doubleTap.reset()
            NSSound.beep()
            return
        }
        let isDoubleTap = doubleTap.press(at: now)

        if pushToTalkState.isHandsFree {
            if pushToTalkState.press() == .stopRecording {
                stopAndTranscribe(destination: .paste)
            }
            return
        }

        if isDoubleTap, pushToTalkState.isRecording {
            // The first tap's recording is still starting; keep it running.
            pushToTalkState.enableHandsFree()
            setActivity(.handsFreeRecording)
            return
        }

        // A start cancelled with Esc is still opening the microphone.
        guard recordingStartTask == nil else { return }
        guard canStartRecording() else { return }
        guard pushToTalkState.press() == .startRecording else { return }
        if isDoubleTap {
            pushToTalkState.enableHandsFree()
        }
        startRecording()
    }

    /// ⇧ for a capital letter or ⌘C with the push-to-talk key held is a
    /// shortcut, not a dictation: the started recording is dropped quietly
    /// and the press does not count towards a double tap.
    private func pushToTalkChorded() {
        doubleTap.reset()
        if pushToTalkState.isRecording, !pushToTalkState.isHandsFree {
            // After a second of holding it is a dictation; a stray key press
            // must not discard it.
            guard recorder.currentDuration < 1 else { return }
            chordedPress = true
            cancelRecording(quietly: true)
            return
        }
        chordedPress = true
    }

    /// A download of another engine no longer blocks dictation with the
    /// selected, ready one.
    private func canStartRecording() -> Bool {
        switch RecordingStart.decide(
            isTestRecording: isTestRecording,
            selectedEngineReady: isEngineReady,
            downloadInProgress: isInstallingModel
        ) {
        case .start:
            return true
        case .prepareEngine:
            Task { await prepareSelectedEngineIfNeeded() }
            return false
        case .ignore:
            return false
        }
    }

    private func pushToTalkReleased() {
        if chordedPress {
            chordedPress = false
            doubleTap.reset()
            return
        }
        doubleTap.release(at: now)
        guard pushToTalkState.release() == .stopRecording else { return }
        stopAndTranscribe(destination: .paste)
    }

    private func startRecording() {
        recordingEngine = selectedEngine
        refreshCleanupAvailability()
        let handsFree = pushToTalkState.isHandsFree
        setActivity(handsFree ? .handsFreeRecording : .recording)

        recordingStartTask = Task {
            defer { recordingStartTask = nil }
            do {
                // Der Ton läuft vor der Aufnahme, sonst landet er im Transkript.
                await playSoundAndWait(.start)
                guard !Task.isCancelled, pushToTalkState.isRecording else { return }
                microphoneFellBack = try await recorder.start(microphone: selectedMicrophone)
                guard !Task.isCancelled, pushToTalkState.isRecording else {
                    // Cancelled with Esc while the recorder was starting.
                    recorder.cancel()
                    return
                }
                scheduleMaximumDuration()
                if pushToTalkState.isHandsFree {
                    setActivity(.handsFreeRecording)
                }
                if pushToTalkState.recordingDidStart() == .stopRecording {
                    stopAndTranscribe(destination: .paste)
                }
            } catch {
                pushToTalkState.recordingDidFail()
                recorder.cancel()
                show(error)
            }
        }
    }

    private func scheduleMaximumDuration() {
        maximumDurationTask?.cancel()
        maximumDurationTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(RecordingGuard.maximumDuration))
            guard !Task.isCancelled, let self else { return }
            if pushToTalkState.stop() == .stopRecording {
                stopAndTranscribe(destination: .paste)
            }
        }
    }

    @objc private func toggleHandsFreeFromMenu() {
        if pushToTalkState.isRecording {
            if pushToTalkState.stop() == .stopRecording {
                stopAndTranscribe(destination: .paste)
            }
            return
        }
        guard !pushToTalkState.isProcessing, !isRetrying, recordingStartTask == nil else { return }
        guard canStartRecording() else { return }
        guard pushToTalkState.press() == .startRecording else { return }
        pushToTalkState.enableHandsFree()
        startRecording()
    }

    private func cancelRecording(quietly: Bool = false) {
        if !quietly, isTestRecording, testRecordingTask != nil {
            cancelTestRecording()
            return
        }
        guard pushToTalkState.cancel() else { return }
        maximumDurationTask?.cancel()
        recordingStartTask?.cancel()
        recorder.cancel()
        doubleTap.reset()
        if quietly {
            setActivity(readyActivity)
            return
        }
        playSound(.cancel)
        setActivity(.cancelled)
        resetStatusSoon()
    }

    /// Esc during the four seconds of a test recording.
    private func cancelTestRecording() {
        testRecordingTask?.cancel()
        testRecordingTask = nil
        recorder.cancel()
        isTestRecording = false
        settingsWindowController?.setTestRecordingEnabled(true)
        settingsWindowController?.setTestResult("Testaufnahme abgebrochen.")
        onboardingWindowController?.setTestRunning(false)
        playSound(.cancel)
        setActivity(.cancelled)
        resetStatusSoon()
    }

    private func beginTestRecording() {
        guard pushToTalkState.isIdle, !isRetrying, recordingStartTask == nil, canStartRecording() else { return }
        recordingEngine = selectedEngine
        isTestRecording = true
        settingsWindowController?.setTestRecordingEnabled(false)
        settingsWindowController?.setTestResult("Testaufnahme läuft …")
        onboardingWindowController?.setTestRunning(true)
        setActivity(.testRecording)

        testRecordingTask = Task {
            do {
                await playSoundAndWait(.start)
                guard !Task.isCancelled else { return }
                microphoneFellBack = try await recorder.start(microphone: selectedMicrophone)
                guard !Task.isCancelled else {
                    recorder.cancel()
                    return
                }
                try await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                testRecordingTask = nil
                stopAndTranscribe(destination: .test)
            } catch is CancellationError {
                return
            } catch {
                testRecordingTask = nil
                isTestRecording = false
                recorder.cancel()
                settingsWindowController?.setTestRecordingEnabled(true)
                onboardingWindowController?.setTestRunning(false)
                show(error)
            }
        }
    }

    // MARK: - Transcription

    private func stopAndTranscribe(destination: TranscriptionDestination) {
        maximumDurationTask?.cancel()
        let duration = recorder.currentDuration

        do {
            let audioURL = try recorder.stop()
            playSound(.stop)

            if destination == .paste, !RecordingGuard.isLongEnough(duration) {
                AudioRecorder.discard(audioURL)
                finishProcessing(destination: destination)
                setActivity(.tooShort)
                resetStatusSoon()
                return
            }

            // The engine chosen when recording began: switching in the menu
            // during a hands-free recording must not lose the dictation.
            let engine = recordingEngine ?? selectedEngine
            recordingEngine = nil
            recognize(audioURL: audioURL, engine: engine, destination: destination)
        } catch {
            finishProcessing(destination: destination)
            show(error)
        }
    }

    /// Recognises a recording and inserts the text into the app that was in
    /// front when the dictation ended.
    private func recognize(audioURL: URL, engine recognitionEngine: RecognitionEngine, destination: TranscriptionDestination) {
        setActivity(.processing)
        let engine = EngineFactory.make(recognitionEngine)
        let targetApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let dictionary = personalDictionary
        let ordinaryWords = GermanLexicon.ordinaryWords(among: dictionary.promptWords)
        let options = TranscriptionOptions(customWords: dictionary.promptWords)
        let rules = ReplacementRules.parse(replacementRulesText)
        let shouldClean = cleanupEnabled

        Task {
            let result: Result<String, Error>
            do {
                let raw = try await engine.transcribe(audioURL: audioURL, options: options)
                var text = dictionary.apply(to: raw, ordinaryWords: ordinaryWords)
                if shouldClean, !text.isEmpty {
                    setActivity(.cleaning)
                    text = await TextCleanup.clean(text, protectedTerms: dictionary.promptWords, protectedCommands: rules.map(\.match))
                }
                text = ReplacementRules.apply(rules, to: text)
                let final = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if final.isEmpty {
                    result = .failure(LocalFlowError.emptyTranscript)
                } else {
                    result = .success(final)
                }
            } catch {
                result = .failure(error)
            }
            keepForRetryIfUseful(audioURL, after: result, destination: destination)
            handleTranscription(result, destination: destination, targetApp: targetApp)
        }
    }

    /// A failed recognition keeps its audio for "Letzte Aufnahme erneut
    /// erkennen"; silence and successful dictations are deleted at once.
    private func keepForRetryIfUseful(_ audioURL: URL, after result: Result<String, Error>, destination: TranscriptionDestination) {
        // A test recording never replaces the dictation kept for a retry.
        guard destination == .paste else {
            AudioRecorder.discard(audioURL)
            return
        }
        var failed = false
        var silent = false
        if case .failure(let error) = result {
            if case .emptyTranscript? = error as? LocalFlowError {
                silent = true
            } else {
                failed = true
            }
        }
        if silent, audioURL != retryableRecording {
            // A silent recording does not replace the dictation kept for a retry.
            AudioRecorder.discard(audioURL)
            return
        }
        if let previous = retryableRecording, previous != audioURL {
            AudioRecorder.discard(previous)
        }
        retryableRecording = nil
        if failed {
            retryableRecording = audioURL
        } else {
            AudioRecorder.discard(audioURL)
        }
        retryMenuItem?.isHidden = retryableRecording == nil
    }

    @objc private func retryLastRecording() {
        guard let audioURL = retryableRecording,
              pushToTalkState.isIdle, !isTestRecording, !isRetrying, recordingStartTask == nil,
              canStartRecording() else { return }
        isRetrying = true
        retryMenuItem.isHidden = true
        recognize(audioURL: audioURL, engine: selectedEngine, destination: .paste)
    }

    private func handleTranscription(_ result: Result<String, Error>, destination: TranscriptionDestination, targetApp: pid_t?) {
        finishProcessing(destination: destination)
        let fellBack = microphoneFellBack
        microphoneFellBack = false
        do {
            let transcript = try result.get()
            recordTranscript(transcript)

            switch destination {
            case .paste:
                if let targetApp, NSWorkspace.shared.frontmostApplication?.processIdentifier != targetApp {
                    // Another app came to the front while recognising: the
                    // text must not land in a chat it was not meant for.
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(transcript, forType: .string)
                    setActivity(.success("App gewechselt: Text kopiert, mit ⌘V einfügen"))
                } else {
                    try TextInserter.paste(transcript)
                    setActivity(.success(fellBack ? "Eingefügt (Mikrofon fehlte, Systemmikrofon genutzt)" : "Eingefügt"))
                }
            case .test:
                settingsWindowController?.setTestResult(
                    fellBack ? "\(transcript)\n\n(Gewähltes Mikrofon nicht verbunden, Systemmikrofon genutzt.)" : transcript
                )
                onboardingTestCompleted = true
                refreshOnboarding()
                setActivity(.success("Test fertig"))
            }
            resetStatusSoon()
        } catch {
            if destination == .test {
                settingsWindowController?.setTestResult("Fehler: \(error.localizedDescription)")
            }
            show(error)
        }
    }

    private func finishProcessing(destination: TranscriptionDestination) {
        switch destination {
        case .paste:
            isRetrying = false
            pushToTalkState.processingDidFinish()
        case .test:
            isTestRecording = false
            settingsWindowController?.setTestRecordingEnabled(true)
            onboardingWindowController?.setTestRunning(false)
        }
    }

    private func recordTranscript(_ transcript: String) {
        transcriptHistory.record(transcript)
        defaults.set(transcriptHistory.entries, forKey: Keys.transcriptHistory)
        updateTranscriptHistoryViews()
    }

    private func updateTranscriptHistoryViews() {
        let hasHistory = transcriptHistory.latest != nil
        copyLatestMenuItem?.isEnabled = hasHistory
        settingsWindowController?.setHasTranscriptHistory(hasHistory)
        settingsWindowController?.setTranscriptHistory(transcriptHistory)

        historyMenu?.removeAllItems()
        guard hasHistory else {
            historyMenu?.addItem(NSMenuItem(title: "Noch keine Transkripte", action: nil, keyEquivalent: ""))
            return
        }

        for (index, transcript) in transcriptHistory.entries.enumerated() {
            let preview = transcript.count > 60 ? String(transcript.prefix(60)) + " …" : transcript
            let item = NSMenuItem(
                title: "\(index + 1). \(preview.replacingOccurrences(of: "\n", with: " "))",
                action: #selector(copyHistoryTranscript(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = transcript
            historyMenu?.addItem(item)
        }
    }

    @objc private func copyLatestTranscript() {
        guard let transcript = transcriptHistory.latest else { return }
        copyTranscriptToPasteboard(transcript)
    }

    @objc private func copyHistoryTranscript(_ sender: NSMenuItem) {
        guard let transcript = sender.representedObject as? String else { return }
        copyTranscriptToPasteboard(transcript)
    }

    @objc private func toggleCleanupFromMenu() {
        setCleanupEnabled(!cleanupEnabled)
    }

    private func copyTranscriptToPasteboard(_ transcript: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcript, forType: .string)
        settingsWindowController?.setTestResult("Kopiert: \(transcript)")
        // During a dictation the display keeps showing the recording.
        if setBackgroundActivity(.success("Text kopiert")) {
            resetStatusSoon()
        }
    }

    // MARK: - Engine preparation

    private func refreshAppleSpeechState() async {
        guard AppleSpeechSupport.isSupported else { return }
        appleGermanInstalled = await AppleSpeechSupport.isGermanInstalled()
        if appleGermanInstalled, case .failed = transientEngineStates[.apple] {
            // Installed meanwhile, for example through System Settings.
            transientEngineStates[.apple] = nil
        }
        refreshOnboarding()
        refreshEngineAvailability()
    }

    private func prepareSelectedEngineIfNeeded() async {
        let engine = selectedEngine
        if engine.requiresAppleSpeech {
            await refreshAppleSpeechState()
            if appleGermanInstalled {
                setTransientState(nil, for: engine)
                return
            }
        } else if ModelInstaller.hasLocalFiles(for: engine) {
            setTransientState(nil, for: engine)
            EngineWarmUp.once(for: engine)
            return
        }

        guard !isInstallingModel else { return }
        isInstallingModel = true
        defer {
            isInstallingModel = false
            refreshOnboarding()
        }

        let progressHandler: @Sendable (ModelDownloadProgress) -> Void = { [weak self] progress in
            Task { @MainActor in
                guard let self else { return }
                // A late progress event must not overwrite the final state.
                if case .preparing = self.transientEngineStates[engine] {
                    self.setTransientState(.preparing(progress.percentage), for: engine)
                }
                self.onboardingWindowController?.setModelProgress(progress)
                self.setBackgroundActivity(.downloadingModel(progress.percentage))
            }
        }

        setTransientState(.preparing(nil), for: engine)
        onboardingWindowController?.setModelProgress(
            ModelDownloadProgress(receivedBytes: 0, totalBytes: nil)
        )
        setBackgroundActivity(.downloadingModel(nil))

        do {
            if engine.requiresAppleSpeech {
                try await AppleSpeechSupport.installGerman(progress: progressHandler)
                appleGermanInstalled = await AppleSpeechSupport.isGermanInstalled()
                guard appleGermanInstalled else { throw LocalFlowError.appleSpeechUnavailable }
            } else {
                for file in ModelInstaller.missingFiles(for: engine) {
                    try await ModelInstaller.install(file, progress: progressHandler)
                }
            }
            setTransientState(nil, for: engine)
            refreshOnboarding()
            if selectedEngine == engine { EngineWarmUp.once(for: engine) }
            if setBackgroundActivity(.success("\(engine.shortTitle) ist bereit")) {
                resetStatusSoon()
            }
        } catch {
            setTransientState(.failed(error.localizedDescription), for: engine)
            onboardingWindowController?.setModelDownloadFailed()
            // The card shows the failure; a running dictation keeps its display.
            if currentActivity.yieldsToBackgroundStatus {
                show(error)
            }
        }

        if selectedEngine != engine {
            // The user switched engines while this one was downloading.
            Task { await prepareSelectedEngineIfNeeded() }
        }
    }

    // MARK: - Updates

    private func checkForUpdates(showCurrentResult: Bool) async {
        do {
            let release = try await UpdateChecker.latestRelease()
            let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
            let decision = UpdateDecision(current: currentVersion, latestTag: release.tagName)

            if decision.isUpdateAvailable {
                let version = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName
                settingsWindowController?.setUpdateAvailable(version: version, url: release.htmlURL)
                updateMenuItem.title = "Update \(version) laden"
                updateMenuItem.representedObject = release.htmlURL
            } else if showCurrentResult {
                settingsWindowController?.setUpdateCheckResult("App ist aktuell")
                if setBackgroundActivity(.success("Local Flow ist aktuell")) {
                    resetStatusSoon()
                }
            }
        } catch {
            if showCurrentResult {
                settingsWindowController?.setUpdateCheckResult("Update-Prüfung wiederholen")
                if setBackgroundActivity(.failure("Update-Prüfung fehlgeschlagen")) {
                    resetStatusSoon()
                }
            }
        }
    }

    @objc private func checkForUpdatesFromMenu(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL {
            NSWorkspace.shared.open(url)
        } else {
            Task { await checkForUpdates(showCurrentResult: true) }
        }
    }

    // MARK: - Status

    private func show(_ error: Error) {
        NSSound.beep()
        var message = error.localizedDescription
            .replacingOccurrences(of: "\n", with: " ")
        if message.count > 140 {
            message = String(message.prefix(140)) + " …"
        }
        setActivity(.failure(message))
        resetStatusSoon()
    }

    private func playSound(_ kind: SoundFeedback.Kind) {
        guard soundsEnabled else { return }
        SoundFeedback.play(kind)
    }

    private func playSoundAndWait(_ kind: SoundFeedback.Kind) async {
        guard soundsEnabled else { return }
        SoundFeedback.play(kind)
        try? await Task.sleep(for: .milliseconds(120))
    }

    private var readyActivity: LocalFlowActivity {
        .ready(keyTitle: selectedKey.title)
    }

    /// Settings changes refresh the ready line, but never while a dictation
    /// or a test recording is in progress.
    private func showReadyIfIdle() {
        guard pushToTalkState.isIdle, !isTestRecording, !isInstallingModel else { return }
        if case .ready = currentActivity {
            setActivity(readyActivity)
        }
    }

    private var readyText: String {
        var parts = ["Bereit: \(selectedKey.title)", selectedEngine.shortTitle]
        if cleanupEnabled {
            parts.append("bereinigt")
        }
        return parts.joined(separator: " · ")
    }

    /// Download news must not hide a recording or a running transcription.
    @discardableResult
    private func setBackgroundActivity(_ activity: LocalFlowActivity) -> Bool {
        guard currentActivity.yieldsToBackgroundStatus else { return false }
        setActivity(activity)
        return true
    }

    private func setActivity(_ activity: LocalFlowActivity) {
        deferredStatusReset.invalidate()
        currentActivity = activity

        if case .ready = activity {
            statusMenuItem.title = readyText
        } else {
            statusMenuItem.title = activity.title
        }
        handsFreeMenuItem.title = pushToTalkState.isRecording
            ? "Aufnahme beenden und einfügen"
            : "Freihändige Aufnahme starten"
        settingsWindowController?.setActivity(activity)
        statusItem.button?.image = NSImage(
            systemSymbolName: activity.symbolName,
            accessibilityDescription: activity.title
        )
        statusItem.button?.contentTintColor = statusColor(for: activity.tone)
        updateStatusItemPulse(activity.isPulsing)
    }

    private func statusColor(for tone: ActivityTone) -> NSColor {
        switch tone {
        case .neutral:
            return .labelColor
        case .accent:
            return .systemMint
        case .recording:
            return .systemRed
        case .success:
            return .systemGreen
        case .warning:
            return .systemOrange
        }
    }

    private func updateStatusItemPulse(_ pulsing: Bool) {
        guard let button = statusItem.button else { return }
        button.wantsLayer = true
        button.layer?.removeAnimation(forKey: "localFlowPulse")
        button.layer?.opacity = 1
        guard pulsing else { return }

        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1
        animation.toValue = 0.35
        animation.duration = 0.55
        animation.autoreverses = true
        animation.repeatCount = .infinity
        button.layer?.add(animation, forKey: "localFlowPulse")
    }

    private func refreshPermissions() {
        settingsWindowController?.setPermissionsStatus(
            microphoneAllowed: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
            accessibilityAllowed: AXIsProcessTrusted()
        )
    }

    private func resetStatusSoon() {
        let token = deferredStatusReset.schedule()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, deferredStatusReset.isCurrent(token) else { return }
            setActivity(readyActivity)
        }
    }

    @objc private func openSettings() {
        refreshPermissions()
        settingsWindowController?.refreshMicrophones(selected: selectedMicrophone)
        settingsWindowController?.setCleanupAvailability(TextCleanup.availability())
        settingsWindowController?.setCleanupEnabled(cleanupEnabled)
        settingsWindowController?.setLoginItemEnabled(LoginItem.isEnabled)
        settingsWindowController?.show()
    }
}
