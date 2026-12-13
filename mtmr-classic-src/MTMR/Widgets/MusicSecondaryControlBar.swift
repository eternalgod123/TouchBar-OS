import Cocoa

/// Interactive OLED Touch Bar progress bar supporting both direct tap-to-seek and smooth finger scrubbing.
final class MusicScrubberTrackView: NSView {
    var elapsed: TimeInterval = 0 {
        didSet { if !isScrubbing { needsDisplay = true } }
    }
    var duration: TimeInterval = 0 {
        didSet { needsDisplay = true }
    }
    var isPlaying: Bool = false {
        didSet { needsDisplay = true }
    }
    var onSeek: ((TimeInterval) -> Void)?

    private(set) var isScrubbing = false
    private var scrubPreviewTime: TimeInterval = 0
    private var lastLiveSeekAt: TimeInterval = 0

    private let trackHorizontalInset: CGFloat = 44

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        allowedTouchTypes = .direct
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.08).cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func progressFraction(for x: CGFloat) -> CGFloat {
        let trackStart = trackHorizontalInset
        let trackWidth = max(1, bounds.width - trackHorizontalInset * 2)
        return min(1, max(0, (x - trackStart) / trackWidth))
    }

    private func targetSeconds(for x: CGFloat) -> TimeInterval {
        let effectiveDuration = duration > 0 ? duration : 180
        return TimeInterval(progressFraction(for: x)) * effectiveDuration
    }

    func beginScrub(at x: CGFloat) {
        isScrubbing = true
        scrubPreviewTime = targetSeconds(for: x)
        HapticFeedback.instance.tap(type: .weak)
        needsDisplay = true
    }

    func updateScrub(at x: CGFloat) {
        scrubPreviewTime = targetSeconds(for: x)
        needsDisplay = true
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastLiveSeekAt > 0.16 {
            lastLiveSeekAt = now
            onSeek?(scrubPreviewTime)
        }
    }

    func endScrub(at x: CGFloat) {
        scrubPreviewTime = targetSeconds(for: x)
        isScrubbing = false
        elapsed = scrubPreviewTime
        needsDisplay = true
        onSeek?(scrubPreviewTime)
    }

    override func touchesBegan(with event: NSEvent) {
        guard let touch = event.touches(matching: .began, in: self).first else { return }
        beginScrub(at: touch.location(in: self).x)
    }

    override func touchesMoved(with event: NSEvent) {
        guard let touch = event.touches(matching: .moved, in: self).first else { return }
        updateScrub(at: touch.location(in: self).x)
    }

    override func touchesEnded(with event: NSEvent) {
        guard let touch = event.touches(matching: .ended, in: self).first else {
            isScrubbing = false
            needsDisplay = true
            return
        }
        endScrub(at: touch.location(in: self).x)
    }

    override func touchesCancelled(with _: NSEvent) {
        isScrubbing = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        beginScrub(at: loc.x)
    }

    override func mouseDragged(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        updateScrub(at: loc.x)
    }

    override func mouseUp(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        endScrub(at: loc.x)
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = bounds
        let shownElapsed = isScrubbing ? scrubPreviewTime : elapsed
        let total = duration
        let fraction: CGFloat = total > 0 ? CGFloat(min(1, max(0, shownElapsed / total))) : 0

        let trackX = trackHorizontalInset
        let trackW = max(24, b.width - trackHorizontalInset * 2)
        let trackH: CGFloat = isScrubbing ? 5.5 : 4.0
        let trackY = (b.height - trackH) / 2.0

        let bgPath = NSBezierPath(roundedRect: NSRect(x: trackX, y: trackY, width: trackW, height: trackH), xRadius: trackH / 2, yRadius: trackH / 2)
        NSColor(white: 1.0, alpha: 0.22).setFill()
        bgPath.fill()

        let fillW = max(trackH, trackW * fraction)
        if fraction > 0.002 {
            let fillPath = NSBezierPath(roundedRect: NSRect(x: trackX, y: trackY, width: min(trackW, fillW), height: trackH), xRadius: trackH / 2, yRadius: trackH / 2)
            (isScrubbing ? NSColor.systemBlue : NSColor.white).setFill()
            fillPath.fill()
        }

        let knobD: CGFloat = isScrubbing ? 12.0 : 9.5
        let knobX = trackX + trackW * fraction - knobD / 2.0
        let knobY = (b.height - knobD) / 2.0
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: knobX, y: knobY, width: knobD, height: knobD)).fill()

        let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        let leftAttrs: [NSAttributedString.Key: Any] = [
            .font: timeFont,
            .foregroundColor: isScrubbing ? NSColor.white : NSColor(white: 1.0, alpha: 0.82),
        ]
        let rightAttrs: [NSAttributedString.Key: Any] = [
            .font: timeFont,
            .foregroundColor: NSColor(white: 1.0, alpha: 0.56),
        ]
        let leftText = NSString(string: Self.formatTime(shownElapsed))
        let rightText = NSString(string: total > 0 ? Self.formatTime(total) : "--:--")
        let leftSize = leftText.size(withAttributes: leftAttrs)
        let rightSize = rightText.size(withAttributes: rightAttrs)
        leftText.draw(at: NSPoint(x: max(6, trackX - leftSize.width - 7), y: (b.height - leftSize.height) / 2.0), withAttributes: leftAttrs)
        rightText.draw(at: NSPoint(x: min(b.width - rightSize.width - 6, trackX + trackW + 7), y: (b.height - rightSize.height) / 2.0), withAttributes: rightAttrs)
    }
}

/// Full-width 1004×30 pt Native Touch Bar Music Secondary Menu:
/// - Active selected player's app pill morphs directly into the front [Cover Artwork + Track Name] card.
/// - Balanced transport buttons: [⏮ 44pt] [⏸/▶ 50pt] [⏭ 44pt]
/// - Interactive scrubbable progress bar fills center-right space cleanly.
/// - All OTHER background music apps automatically sort to the trailing edge as compact switcher pills;
///   tapping any other app promotes it to the front [Cover + Track] card and moves the previous app to the back!
final class MusicSecondaryControlBarItem: NSCustomTouchBarItem {
    static let prevButtonWidth: CGFloat = 44
    static let playPauseButtonWidth: CGFloat = 50
    static let nextButtonWidth: CGFloat = 44

    private let mediaController: DualAppMediaController
    private var mediaToken: UUID?
    private let rootView = NSView()
    private let mainStack = NSStackView()
    private let closeButton = NSButton()
    private let activeTrackPill = NSView()
    private let coverView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "未选择音乐")
    private let prevButton = NSButton()
    private let playPauseButton = NSButton()
    private let nextButton = NSButton()
    let scrubberView = MusicScrubberTrackView()
    private let otherSourcesStack = NSStackView()

    private var otherSourceButtons: [String: NSButton] = [:]
    private(set) var trailingOtherPlayerIDs: [String] = []
    private(set) var currentSnapshot: DualAppMediaSnapshot = .empty

    var onClose: (() -> Void)?

    init(
        identifier: NSTouchBarItem.Identifier,
        mediaController: DualAppMediaController = .shared
    ) {
        self.mediaController = mediaController
        super.init(identifier: identifier)
        setupUI()
        mediaToken = mediaController.observe { [weak self] snapshot in
            self?.applySnapshot(snapshot)
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let mediaToken { mediaController.removeObserver(mediaToken) }
    }

    func applySnapshot(_ snapshot: DualAppMediaSnapshot) {
        currentSnapshot = snapshot

        // Active player's app pill disappears and morphs into the front [Cover Artwork + Track Name] card.
        if let artwork = snapshot.artwork {
            coverView.image = artwork
        } else {
            coverView.image = makeSymbol("music.note", size: 11, weight: .semibold)
        }

        let displayTitle = snapshot.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let displayTitle, !displayTitle.isEmpty {
            titleLabel.stringValue = displayTitle
        } else if let appName = snapshot.displayName {
            titleLabel.stringValue = "\(appName) · 待播放"
        } else {
            titleLabel.stringValue = "无后台音乐软件"
        }

        let playSymbol = snapshot.isPlaying ? "pause.fill" : "play.fill"
        playPauseButton.image = makeSymbol(playSymbol, size: 13.5, weight: .bold)
        playPauseButton.layer?.backgroundColor = snapshot.isPlaying
            ? NSColor(white: 1.0, alpha: 0.24).cgColor
            : NSColor(calibratedRed: 0.16, green: 0.56, blue: 1.0, alpha: 0.88).cgColor

        scrubberView.isPlaying = snapshot.isPlaying
        scrubberView.duration = snapshot.duration
        scrubberView.elapsed = snapshot.elapsed

        // Re-sort all OTHER inactive background players to the trailing switcher stack.
        let otherPlayers = snapshot.runningPlayers.filter { $0.bundleIdentifier != snapshot.bundleIdentifier }
        rebuildOtherSourcePills(otherPlayers)
    }

    private func setupUI() {
        rootView.translatesAutoresizingMaskIntoConstraints = false
        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.black.cgColor

        // 1. Close button
        configurePillButton(closeButton, symbol: "xmark", symbolSize: 11.5, bgAlpha: 0.16, target: self, action: #selector(handleClose))

        // 2. Active Player Now-Playing Card (replaces active player's app-name pill)
        activeTrackPill.translatesAutoresizingMaskIntoConstraints = false
        activeTrackPill.wantsLayer = true
        activeTrackPill.layer?.cornerRadius = 13
        activeTrackPill.layer?.cornerCurve = .circular
        activeTrackPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        activeTrackPill.layer?.borderWidth = 0.5
        activeTrackPill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.20).cgColor
        activeTrackPill.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        activeTrackPill.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.wantsLayer = true
        coverView.layer?.cornerRadius = 5
        coverView.layer?.cornerCurve = .continuous
        coverView.layer?.masksToBounds = true
        coverView.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        coverView.imageScaling = .scaleAxesIndependently
        coverView.contentTintColor = .white

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        activeTrackPill.addSubview(coverView)
        activeTrackPill.addSubview(titleLabel)
        NSLayoutConstraint.activate([
            activeTrackPill.heightAnchor.constraint(equalToConstant: 26),
            activeTrackPill.widthAnchor.constraint(greaterThanOrEqualToConstant: 112),
            activeTrackPill.widthAnchor.constraint(lessThanOrEqualToConstant: 176),
            coverView.leadingAnchor.constraint(equalTo: activeTrackPill.leadingAnchor, constant: 4),
            coverView.centerYAnchor.constraint(equalTo: activeTrackPill.centerYAnchor),
            coverView.widthAnchor.constraint(equalToConstant: 19),
            coverView.heightAnchor.constraint(equalToConstant: 19),
            titleLabel.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: activeTrackPill.trailingAnchor, constant: -10),
            titleLabel.centerYAnchor.constraint(equalTo: activeTrackPill.centerYAnchor),
        ])

        // 3. Balanced Transport Buttons: 44 - 50 - 44 pt
        configurePillButton(prevButton, symbol: "backward.fill", symbolSize: 12.5, bgAlpha: 0.14, target: self, action: #selector(handlePrevious))
        configurePillButton(playPauseButton, symbol: "play.fill", symbolSize: 13.5, bgAlpha: 0.24, target: self, action: #selector(handlePlayPause))
        configurePillButton(nextButton, symbol: "forward.fill", symbolSize: 12.5, bgAlpha: 0.14, target: self, action: #selector(handleNext))

        let transportStack = NSStackView(views: [prevButton, playPauseButton, nextButton])
        transportStack.translatesAutoresizingMaskIntoConstraints = false
        transportStack.orientation = .horizontal
        transportStack.alignment = .centerY
        transportStack.spacing = 6
        transportStack.setContentHuggingPriority(.required, for: .horizontal)
        transportStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        // 4. Interactive Scrubbable Progress Bar (flex-grows to fill available center-right span)
        scrubberView.translatesAutoresizingMaskIntoConstraints = false
        scrubberView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        scrubberView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        scrubberView.onSeek = { [weak self] seconds in
            self?.mediaController.extendPauseRetention()
            self?.mediaController.seek(to: seconds)
        }

        // 5. Trailing stack for OTHER inactive background players (re-sorted automatically behind!)
        otherSourcesStack.translatesAutoresizingMaskIntoConstraints = false
        otherSourcesStack.orientation = .horizontal
        otherSourcesStack.alignment = .centerY
        otherSourcesStack.spacing = 5
        otherSourcesStack.setContentHuggingPriority(.required, for: .horizontal)
        otherSourcesStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        otherSourcesStack.isHidden = true

        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.orientation = .horizontal
        mainStack.alignment = .centerY
        mainStack.spacing = 8
        mainStack.detachesHiddenViews = true
        mainStack.addArrangedSubview(closeButton)
        mainStack.addArrangedSubview(activeTrackPill)
        mainStack.addArrangedSubview(transportStack)
        mainStack.addArrangedSubview(scrubberView)
        mainStack.addArrangedSubview(otherSourcesStack)

        let brightnessOverlay = TouchBarBrightnessOverlayView()
        brightnessOverlay.translatesAutoresizingMaskIntoConstraints = false

        rootView.addSubview(mainStack)
        rootView.addSubview(brightnessOverlay)

        NSLayoutConstraint.activate([
            rootView.widthAnchor.constraint(equalToConstant: TouchBarGeometry.physicalEscapePanel),
            rootView.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),

            mainStack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 4),
            mainStack.trailingAnchor.constraint(equalTo: rootView.trailingAnchor, constant: -4),
            mainStack.topAnchor.constraint(equalTo: rootView.topAnchor),
            mainStack.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 26),

            prevButton.widthAnchor.constraint(equalToConstant: Self.prevButtonWidth),
            prevButton.heightAnchor.constraint(equalToConstant: 26),
            playPauseButton.widthAnchor.constraint(equalToConstant: Self.playPauseButtonWidth),
            playPauseButton.heightAnchor.constraint(equalToConstant: 26),
            nextButton.widthAnchor.constraint(equalToConstant: Self.nextButtonWidth),
            nextButton.heightAnchor.constraint(equalToConstant: 26),

            scrubberView.heightAnchor.constraint(equalToConstant: 26),
            scrubberView.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
            otherSourcesStack.heightAnchor.constraint(equalToConstant: 26),

            brightnessOverlay.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            brightnessOverlay.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            brightnessOverlay.topAnchor.constraint(equalTo: rootView.topAnchor),
            brightnessOverlay.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
        ])

        view = rootView
    }

    private func rebuildOtherSourcePills(_ otherPlayers: [RunningMediaPlayerInfo]) {
        let ids = otherPlayers.map(\.bundleIdentifier)
        otherSourcesStack.isHidden = otherPlayers.isEmpty
        if ids != trailingOtherPlayerIDs {
            trailingOtherPlayerIDs = ids
            otherSourcesStack.arrangedSubviews.forEach { v in
                otherSourcesStack.removeArrangedSubview(v)
                v.removeFromSuperview()
            }
            otherSourceButtons.removeAll()

            for info in otherPlayers {
                let btn = NSButton(title: "", target: self, action: #selector(handleSourceSelected(_:)))
                btn.translatesAutoresizingMaskIntoConstraints = false
                btn.isBordered = false
                btn.wantsLayer = true
                btn.layer?.cornerRadius = 12
                btn.layer?.cornerCurve = .circular
                btn.layer?.borderWidth = 0.5
                btn.identifier = NSUserInterfaceItemIdentifier(info.bundleIdentifier)
                btn.heightAnchor.constraint(equalToConstant: 24).isActive = true
                otherSourcesStack.addArrangedSubview(btn)
                otherSourceButtons[info.bundleIdentifier] = btn
            }
        }

        for info in otherPlayers {
            guard let btn = otherSourceButtons[info.bundleIdentifier] else { continue }
            let shortName = info.bundleIdentifier == AdaptedMediaApp.appleMusic.rawValue ? "Music" : info.displayName
            let prefix = info.isPlaying ? "● " : "♪ "
            btn.attributedTitle = NSAttributedString(
                string: "  \(prefix)\(shortName)  ",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
                    .foregroundColor: NSColor(white: 1.0, alpha: 0.78),
                ]
            )
            btn.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            btn.layer?.borderColor = NSColor(white: 1.0, alpha: 0.20).cgColor
        }
    }

    private func configurePillButton(
        _ button: NSButton,
        symbol: String,
        symbolSize: CGFloat,
        bgAlpha: CGFloat,
        target: AnyObject,
        action: Selector
    ) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = false
        button.title = ""
        button.image = makeSymbol(symbol, size: symbolSize, weight: .semibold)
        button.imagePosition = .imageOnly
        button.contentTintColor = .white
        button.target = target
        button.action = action
        button.wantsLayer = true
        button.layer?.cornerRadius = 13
        button.layer?.cornerCurve = .circular
        button.layer?.backgroundColor = NSColor(white: 1.0, alpha: bgAlpha).cgColor
        button.layer?.borderWidth = 0.5
        button.layer?.borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
    }

    private func makeSymbol(_ name: String, size: CGFloat, weight: NSFont.Weight) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let img = base.withSymbolConfiguration(config) ?? base
        img.isTemplate = true
        return img
    }

    @objc private func handleClose() {
        HapticFeedback.instance.tap(type: .click)
        onClose?()
    }

    @objc private func handleSourceSelected(_ sender: NSButton) {
        guard let bid = sender.identifier?.rawValue else { return }
        HapticFeedback.instance.tap(type: .click)
        mediaController.selectPlayer(bundleIdentifier: bid)
    }

    @objc private func handlePrevious() {
        HapticFeedback.instance.tap(type: .click)
        mediaController.extendPauseRetention()
        mediaController.previousTrack()
    }

    @objc private func handlePlayPause() {
        HapticFeedback.instance.tap(type: .click)
        mediaController.togglePlayPause()
    }

    @objc private func handleNext() {
        HapticFeedback.instance.tap(type: .click)
        mediaController.extendPauseRetention()
        mediaController.nextTrack()
    }
}

/// Manages presenting and dismissing the full-width Touch Bar Music Secondary Menu.
final class MusicSecondaryBarController: NSObject, NSTouchBarDelegate {
    private let itemIdentifier = NSTouchBarItem.Identifier("app.mtmr.studio.musicSecondaryBar")
    private let mediaController: DualAppMediaController
    private var barItem: MusicSecondaryControlBarItem?
    private(set) var isPresenting = false

    var onEnterSecondaryBar: ((NSTouchBarDelegate, NSTouchBarItem.Identifier) -> Void)?
    var onExitSecondaryBar: (() -> Void)?

    init(mediaController: DualAppMediaController = .shared) {
        self.mediaController = mediaController
        super.init()
    }

    func present() {
        if barItem == nil {
            let item = MusicSecondaryControlBarItem(identifier: itemIdentifier, mediaController: mediaController)
            item.onClose = { [weak self] in
                self?.dismiss()
            }
            barItem = item
        }
        mediaController.refreshNow()
        guard !isPresenting else { return }
        isPresenting = true
        onEnterSecondaryBar?(self, itemIdentifier)
    }

    func dismiss() {
        guard isPresenting else { return }
        isPresenting = false
        onExitSecondaryBar?()
    }

    func touchBar(_: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        identifier == itemIdentifier ? barItem : nil
    }
}

/// Frameless custom-drawn Apple-style Music Waves + Note logo key on the main Touch Bar (zero capsule/pill background).
/// Appears automatically whenever any adapted music app is running in the background;
/// tapping opens the full Music Secondary Menu (active track morph + balanced transport + scrubber + other players).
final class MediaLauncherTouchBarItem: NSCustomTouchBarItem {
    static let buttonWidth: CGFloat = 30
    static let buttonHeight: CGFloat = 26

    private let mediaController: DualAppMediaController
    private var mediaToken: UUID?
    private let containerView = NSView()
    private let logoButton = FramelessMusicLogoButton()
    private var widthConstraint: NSLayoutConstraint!

    var onOpenMediaMenu: (() -> Void)?

    init(
        identifier: NSTouchBarItem.Identifier,
        mediaController: DualAppMediaController = .shared
    ) {
        self.mediaController = mediaController
        super.init(identifier: identifier)

        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.setContentHuggingPriority(.required, for: .horizontal)
        containerView.setContentCompressionResistancePriority(.required, for: .horizontal)

        logoButton.translatesAutoresizingMaskIntoConstraints = false
        logoButton.onTap = { [weak self] in
            HapticFeedback.instance.tap(type: .click)
            self?.onOpenMediaMenu?()
        }

        containerView.addSubview(logoButton)
        widthConstraint = containerView.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            widthConstraint,
            containerView.heightAnchor.constraint(equalToConstant: Self.buttonHeight),
            logoButton.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            logoButton.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            logoButton.topAnchor.constraint(equalTo: containerView.topAnchor),
            logoButton.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])
        containerView.isHidden = true
        view = containerView

        mediaToken = mediaController.observe { [weak self] snapshot in
            self?.applyMediaSnapshot(snapshot)
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let mediaToken { mediaController.removeObserver(mediaToken) }
    }

    func applyMediaSnapshot(_ snapshot: DualAppMediaSnapshot) {
        let hasBackgroundMusicApp = snapshot.isRunning || !snapshot.runningPlayers.isEmpty
        containerView.isHidden = !hasBackgroundMusicApp
        let targetWidth: CGFloat = hasBackgroundMusicApp ? Self.buttonWidth : 0
        if abs(widthConstraint.constant - targetWidth) > 0.25 {
            widthConstraint.constant = targetWidth
            containerView.needsLayout = true
            containerView.superview?.needsLayout = true
            containerView.superview?.superview?.needsLayout = true
        }
        logoButton.isPlaying = snapshot.isPlaying
        let count = max(snapshot.runningPlayers.count, snapshot.isRunning ? 1 : 0)
        containerView.setAccessibilityLabel("后台音乐控制，\(count) 个音乐软件运行中，点击选择音源并拖动进度")
    }
}

/// Crisp custom-drawn frameless OLED double-beamed musical note + audio wave icon (no capsule background).
private final class FramelessMusicLogoButton: NSView {
    var isPlaying = false {
        didSet { needsDisplay = true }
    }
    var onTap: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        allowedTouchTypes = .direct
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesEnded(with event: NSEvent) {
        guard !event.touches(matching: .ended, in: self).isEmpty else { return }
        onTap?()
    }

    override func mouseDown(with _: NSEvent) {
        onTap?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let cx = bounds.midX
        let cy = bounds.midY

        // Crisp double-beamed Apple Music style glyph (pure white, frameless)
        let color = NSColor(white: 1.0, alpha: isPlaying ? 1.0 : 0.90)
        color.setFill()
        color.setStroke()

        // Two angled note heads
        NSBezierPath(ovalIn: NSRect(x: cx - 7.8, y: cy - 6.8, width: 5.2, height: 4.0)).fill()
        NSBezierPath(ovalIn: NSRect(x: cx + 1.2, y: cy - 5.4, width: 5.2, height: 4.0)).fill()

        // Stems + slanted top beam
        let stems = NSBezierPath()
        stems.lineWidth = 1.65
        stems.lineCapStyle = .round
        stems.lineJoinStyle = .round
        stems.move(to: NSPoint(x: cx - 3.2, y: cy - 4.8))
        stems.line(to: NSPoint(x: cx - 3.2, y: cy + 5.6))
        stems.line(to: NSPoint(x: cx + 5.8, y: cy + 7.2))
        stems.line(to: NSPoint(x: cx + 5.8, y: cy - 3.4))
        stems.stroke()

        // Secondary beam accent bar
        let beam = NSBezierPath()
        beam.lineWidth = 2.0
        beam.lineCapStyle = .round
        beam.move(to: NSPoint(x: cx - 3.2, y: cy + 5.6))
        beam.line(to: NSPoint(x: cx + 5.8, y: cy + 7.2))
        beam.stroke()

        // Subtle audio wave arc on top-left when actively playing
        if isPlaying {
            NSColor(calibratedRed: 0.28, green: 0.90, blue: 0.48, alpha: 0.96).setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.width - 6.0, y: bounds.height - 6.5, width: 4.2, height: 4.2)).fill()
        }
    }
}
