import AppKit
import LocalFlowCore

/// Engine selection as a list of cards, so all engines can be compared at a
/// glance: name and state, one distinguishing sentence and three traits in
/// the same order (accuracy, word list, download). Choosing an engine that
/// is not loaded starts its one-time download, as before.
@MainActor
final class EngineChoiceView: NSView {
    static let footnote = "Genauigkeit aus deutschen Vorlese-Tests, nicht aus echten Diktaten. Was zu dir passt, zeigt „Aufnahme testen“. Alle Erkennungen belegen Arbeitsspeicher nur während des Diktats."

    private let onSelect: (RecognitionEngine) -> Void
    private let onRetry: (RecognitionEngine) -> Void
    private var cards: [RecognitionEngine: EngineCard] = [:]
    private var selected: RecognitionEngine

    init(
        engines: [RecognitionEngine],
        selected: RecognitionEngine,
        availability: [RecognitionEngine: EngineAvailability],
        onSelect: @escaping (RecognitionEngine) -> Void,
        onRetry: @escaping (RecognitionEngine) -> Void
    ) {
        self.selected = selected
        self.onSelect = onSelect
        self.onRetry = onRetry
        super.init(frame: .zero)

        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel("Spracherkennung")

        var views: [NSView] = []
        for engine in engines {
            let card = EngineCard(
                engine: engine,
                availability: availability[engine] ?? .notInstalled,
                onSelect: { [weak self] in self?.choose(engine) },
                onRetry: { [weak self] in self?.onRetry(engine) }
            )
            card.isSelected = engine == selected
            cards[engine] = card
            views.append(card)
        }

        let footnote = NSTextField(wrappingLabelWithString: Self.footnote)
        footnote.font = .systemFont(ofSize: 11)
        footnote.textColor = .secondaryLabelColor
        views.append(footnote)

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ] + views.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSelected(_ engine: RecognitionEngine) {
        selected = engine
        for (cardEngine, card) in cards {
            card.isSelected = cardEngine == engine
        }
    }

    func setAvailability(_ availability: EngineAvailability, for engine: RecognitionEngine) {
        cards[engine]?.availability = availability
    }

    private func choose(_ engine: RecognitionEngine) {
        guard engine != selected else {
            // Clicking the chosen card after a failed download retries it.
            if case .failed = cards[engine]?.availability { onRetry(engine) }
            return
        }
        setSelected(engine)
        onSelect(engine)
    }
}

/// One selectable card. The whole card is clickable; the radio button
/// carries the accessibility description for VoiceOver.
@MainActor
private final class EngineCard: NSView {
    private let engine: RecognitionEngine
    private let onSelect: () -> Void
    private let onRetry: () -> Void

    private let radio = NSButton(radioButtonWithTitle: "", target: nil, action: nil)
    private let titleLabel = NSTextField(labelWithString: "")
    private let statusSymbol = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let summaryLabel = NSTextField(wrappingLabelWithString: "")
    private let traitsLabel = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()
    private let errorLabel = NSTextField(wrappingLabelWithString: "")
    private let retryButton = NSButton(title: "Erneut versuchen", target: nil, action: nil)
    private let errorRow = NSStackView()

    var isSelected = false {
        didSet {
            radio.state = isSelected ? .on : .off
            needsDisplay = true
            updateAccessibility()
        }
    }

    var availability: EngineAvailability {
        didSet {
            guard availability != oldValue else { return }
            applyAvailability()
        }
    }

    override var wantsUpdateLayer: Bool { true }

    init(engine: RecognitionEngine, availability: EngineAvailability, onSelect: @escaping () -> Void, onRetry: @escaping () -> Void) {
        self.engine = engine
        self.availability = availability
        self.onSelect = onSelect
        self.onRetry = onRetry
        super.init(frame: .zero)
        wantsLayer = true
        configure()
        applyAvailability()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateLayer() {
        guard let layer else { return }
        layer.cornerRadius = 10
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isSelected {
                layer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.08).cgColor
                layer.borderColor = NSColor.controlAccentColor.cgColor
                layer.borderWidth = 1.5
            } else {
                layer.backgroundColor = NSColor.controlBackgroundColor.cgColor
                layer.borderColor = NSColor.separatorColor.cgColor
                layer.borderWidth = 1
            }
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    /// Labels would otherwise swallow the click; only the two buttons keep
    /// their own handling.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if let hit, hit === radio || hit.isDescendant(of: retryButton) { return hit }
        return hit == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect()
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    private func configure() {
        radio.target = self
        radio.action = #selector(radioClicked)
        radio.setContentHuggingPriority(.required, for: .horizontal)

        titleLabel.stringValue = engine.shortTitle
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        statusSymbol.symbolConfiguration = .init(pointSize: 11, weight: .medium)
        statusSymbol.setAccessibilityElement(false)
        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let header = NSStackView(views: [titleLabel, spacer, statusSymbol, statusLabel])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 4

        summaryLabel.stringValue = engine.summary
        summaryLabel.font = .systemFont(ofSize: 12)
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        traitsLabel.stringValue = engine.traits.joined(separator: "  ·  ")
        traitsLabel.font = .systemFont(ofSize: 11, weight: .medium)
        traitsLabel.textColor = .secondaryLabelColor
        traitsLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        progress.style = .bar
        progress.controlSize = .small
        progress.minValue = 0
        progress.maxValue = 100

        errorLabel.font = .systemFont(ofSize: 11)
        errorLabel.textColor = .systemOrange
        errorLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        retryButton.bezelStyle = .rounded
        retryButton.controlSize = .small
        retryButton.target = self
        retryButton.action = #selector(retryClicked)
        retryButton.setAccessibilityLabel(engine.downloadSize == nil
            ? "Sprachpaket für \(engine.shortTitle) erneut laden"
            : "Download für \(engine.shortTitle) erneut versuchen")
        errorRow.setViews([errorLabel, retryButton], in: .leading)
        errorRow.orientation = .horizontal
        errorRow.alignment = .centerY
        errorRow.spacing = 10

        let content = NSStackView(views: [header, summaryLabel, traitsLabel, progress, errorRow])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 4

        // Fixed edges instead of a horizontal stack: every card puts its
        // status at the same right edge, whatever the text length.
        radio.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(radio)
        addSubview(content)
        NSLayoutConstraint.activate([
            radio.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            radio.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            content.leadingAnchor.constraint(equalTo: radio.trailingAnchor, constant: 8),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ] + [header, summaryLabel, traitsLabel, progress, errorRow].map {
            $0.widthAnchor.constraint(equalTo: content.widthAnchor)
        })

        for label in [titleLabel, statusLabel, summaryLabel, traitsLabel] {
            label.setAccessibilityElement(false)
        }
    }

    private func applyAvailability() {
        statusLabel.stringValue = availability.statusText
        statusLabel.textColor = .secondaryLabelColor
        statusSymbol.isHidden = false
        progress.isHidden = true
        progress.stopAnimation(nil)
        errorRow.isHidden = true

        switch availability {
        case .ready:
            statusSymbol.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
            statusSymbol.contentTintColor = .systemGreen
        case .notInstalled:
            statusSymbol.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)
            statusSymbol.contentTintColor = .secondaryLabelColor
        case .preparing(let percentage):
            statusSymbol.isHidden = true
            progress.isHidden = false
            if let percentage {
                progress.isIndeterminate = false
                progress.doubleValue = Double(percentage)
            } else {
                progress.isIndeterminate = true
                progress.startAnimation(nil)
            }
        case .failed(let message):
            statusSymbol.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
            statusSymbol.contentTintColor = .systemOrange
            statusLabel.textColor = .systemOrange
            errorLabel.stringValue = message
            errorRow.isHidden = false
        }
        updateAccessibility()
    }

    private func updateAccessibility() {
        var status = availability.statusText
        if case .failed(let message) = availability { status += ": \(message)" }
        radio.setAccessibilityLabel("\(engine.shortTitle), \(status)")
        radio.setAccessibilityHelp("\(engine.summary) \(engine.traits.joined(separator: ", ")).")
    }

    @objc private func radioClicked() {
        onSelect()
    }

    @objc private func retryClicked() {
        onRetry()
    }
}
