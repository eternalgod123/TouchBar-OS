import Cocoa
import CoreImage

/// A + B Hybrid Music Playback Capsule:
/// - Full-bleed left-to-right GPU-scrolling content poster (never app/software logo)
/// - Soft horizontal gradient scrim preserving poster vibrancy while ensuring crisp legibility
/// - Merged mode (156×26 pt): crisp 18×18 rounded cover thumb + live 4-bar equalizer + scrolling track title marquee + right 20×20 frosted glass Pause pill
/// - Compact split mode (76×26 pt): full-bleed scrolling poster + live 4-bar equalizer + right 20×20 frosted glass Pause pill
final class PosterOnlyCapsuleView: NSView {
    static let capsuleHeight: CGFloat = 26
    static let pauseButtonDiameter: CGFloat = 20
    static let pauseHitZoneWidth: CGFloat = 34

    private let ambientLayer = CAGradientLayer()
    private let posterClipLayer = CALayer()
    private let posterTrackLayer = CALayer()
    private let scrimGradientLayer = CAGradientLayer()

    private let thumbContainerLayer = CALayer()
    private let thumbImageLayer = CALayer()
    private let iPhoneBadgeLayer = CALayer()
    private let iPhoneBadgeTextLayer = CATextLayer()
    private let equalizerLayer = CALayer()
    private var equalizerBars: [CALayer] = []

    private let titleClipLayer = CALayer()
    private let titleTrackLayer = CALayer()

    private let pausePillLayer = CALayer()
    private let pauseSymbolView = NSImageView()

    private var lastArtworkKey: String?
    private var lastPosterImage: NSImage?
    private var lastTrackTitle: String?
    private var isCurrentlyScrolling = false
    private var isMergedMode = false
    private var isPlayingNow = false
    private var isRemoteIPhoneMode = false
    private var lastLayoutWidth: CGFloat = 0

    var showsPosterImage: Bool { lastPosterImage != nil }
    var isAnimatingScroll: Bool {
        posterTrackLayer.animation(forKey: "posterLeftToRightScroll") != nil
    }
    var displayedTitle: String? { lastTrackTitle }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = Self.capsuleHeight / 2.0
        layer?.cornerCurve = .circular
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.16, alpha: 0.98).cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.30).cgColor

        ambientLayer.colors = [
            NSColor(calibratedRed: 0.14, green: 0.21, blue: 0.31, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.22, green: 0.17, blue: 0.28, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.12, green: 0.19, blue: 0.25, alpha: 1.0).cgColor,
        ]
        ambientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        ambientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(ambientLayer)

        posterClipLayer.masksToBounds = true
        layer?.addSublayer(posterClipLayer)
        posterClipLayer.addSublayer(posterTrackLayer)

        // Left-to-right liquid-glass readability scrim: keeps scrolling poster atmospheric while making cover, title & pause crystal-clear.
        scrimGradientLayer.colors = [
            NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.09, alpha: 0.42).cgColor,
            NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.09, alpha: 0.58).cgColor,
            NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.09, alpha: 0.70).cgColor,
        ]
        scrimGradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        scrimGradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(scrimGradientLayer)

        // Crisp 18×18 square cover thumbnail (shown in merged A+B mode when artwork is available)
        thumbContainerLayer.cornerRadius = 5.0
        thumbContainerLayer.cornerCurve = .continuous
        thumbContainerLayer.masksToBounds = true
        thumbContainerLayer.borderWidth = 0.5
        thumbContainerLayer.borderColor = NSColor(white: 1.0, alpha: 0.34).cgColor
        thumbContainerLayer.isHidden = true
        thumbImageLayer.contentsGravity = .resizeAspectFill
        thumbContainerLayer.addSublayer(thumbImageLayer)
        layer?.addSublayer(thumbContainerLayer)

        // iPhone Continuity rose pill badge (used for Scheme A remote iPhone media e.g. 红果短剧)
        iPhoneBadgeLayer.cornerRadius = 8.5
        iPhoneBadgeLayer.cornerCurve = .circular
        iPhoneBadgeLayer.backgroundColor = NSColor(calibratedRed: 0.96, green: 0.28, blue: 0.38, alpha: 0.90).cgColor
        iPhoneBadgeLayer.borderWidth = 0.5
        iPhoneBadgeLayer.borderColor = NSColor(white: 1.0, alpha: 0.36).cgColor
        iPhoneBadgeLayer.isHidden = true
        iPhoneBadgeTextLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
        iPhoneBadgeTextLayer.alignmentMode = .center
        iPhoneBadgeTextLayer.string = NSAttributedString(
            string: "iPhone",
            attributes: [
                .font: NSFont.systemFont(ofSize: 8.5, weight: .bold),
                .foregroundColor: NSColor.white,
            ]
        )
        iPhoneBadgeLayer.addSublayer(iPhoneBadgeTextLayer)
        layer?.addSublayer(iPhoneBadgeLayer)

        // Live 4-bar Apple Music style micro-equalizer
        let barBaseHeights: [CGFloat] = [5.0, 10.5, 7.5, 4.5]
        for h in barBaseHeights {
            let bar = CALayer()
            bar.backgroundColor = NSColor(white: 1.0, alpha: 0.90).cgColor
            bar.cornerRadius = 0.9
            bar.bounds = CGRect(x: 0, y: 0, width: 1.8, height: h)
            equalizerLayer.addSublayer(bar)
            equalizerBars.append(bar)
        }
        layer?.addSublayer(equalizerLayer)

        // Track title marquee clip container (merged mode)
        titleClipLayer.masksToBounds = true
        titleClipLayer.isHidden = true
        titleClipLayer.addSublayer(titleTrackLayer)
        layer?.addSublayer(titleClipLayer)

        // Floating frosted-glass circular Pause/Play button on the right (Proposal A)
        pausePillLayer.cornerRadius = Self.pauseButtonDiameter / 2.0
        pausePillLayer.cornerCurve = .circular
        pausePillLayer.backgroundColor = NSColor(white: 0.0, alpha: 0.44).cgColor
        pausePillLayer.borderWidth = 0.5
        pausePillLayer.borderColor = NSColor(white: 1.0, alpha: 0.36).cgColor
        layer?.addSublayer(pausePillLayer)

        pauseSymbolView.imageScaling = .scaleProportionallyDown
        pauseSymbolView.contentTintColor = .white
        pauseSymbolView.wantsLayer = true
        pauseSymbolView.layer?.shadowColor = NSColor.black.cgColor
        pauseSymbolView.layer?.shadowOpacity = 0.55
        pauseSymbolView.layer?.shadowRadius = 1.8
        pauseSymbolView.layer?.shadowOffset = .zero
        addSubview(pauseSymbolView)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let b = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        ambientLayer.frame = b
        posterClipLayer.frame = b
        scrimGradientLayer.frame = b

        let btnD = Self.pauseButtonDiameter
        let btnRect = CGRect(
            x: max(4, b.width - btnD - 3.5),
            y: (b.height - btnD) / 2.0,
            width: btnD,
            height: btnD
        )
        pausePillLayer.frame = btnRect
        pauseSymbolView.frame = btnRect

        let showIPhoneBadge = isRemoteIPhoneMode
        iPhoneBadgeLayer.isHidden = !showIPhoneBadge
        let showThumb = !showIPhoneBadge && isMergedMode && lastPosterImage != nil
        thumbContainerLayer.isHidden = !showThumb
        let thumbSize: CGFloat = 18
        if showThumb {
            thumbContainerLayer.frame = CGRect(
                x: 4.5,
                y: (b.height - thumbSize) / 2.0,
                width: thumbSize,
                height: thumbSize
            )
            thumbImageLayer.frame = thumbContainerLayer.bounds
        }

        if showIPhoneBadge {
            let badgeW: CGFloat = isMergedMode ? 38 : 34
            iPhoneBadgeLayer.frame = CGRect(x: 4.5, y: (b.height - 17) / 2.0, width: badgeW, height: 17)
            iPhoneBadgeTextLayer.frame = CGRect(x: 0, y: 2.5, width: badgeW, height: 12)
        }

        equalizerLayer.isHidden = showIPhoneBadge
        let eqX: CGFloat = showThumb ? 27.5 : 10.5
        equalizerLayer.frame = CGRect(x: eqX, y: (b.height - 12) / 2.0, width: 15, height: 12)
        for (idx, bar) in equalizerBars.enumerated() {
            bar.position = CGPoint(x: 1.2 + CGFloat(idx) * 3.6, y: 6.0)
        }

        let showTitle = isMergedMode && !(lastTrackTitle ?? "").isEmpty
        titleClipLayer.isHidden = !showTitle
        if showTitle {
            let titleLeft = showIPhoneBadge ? (4.5 + 38 + 6.0) : (eqX + 18.0)
            let titleRight = btnRect.minX - 6.0
            let titleWidth = max(20, titleRight - titleLeft)
            titleClipLayer.frame = CGRect(x: titleLeft, y: (b.height - 16) / 2.0, width: titleWidth, height: 16)
        }

        CATransaction.commit()

        if abs(lastLayoutWidth - b.width) > 0.5 {
            lastLayoutWidth = b.width
            rebuildPosterTiles(image: lastPosterImage)
            rebuildTitleMarquee(title: lastTrackTitle)
            updateAnimations(active: isPlayingNow)
        }
    }

    /// Configures A+B hybrid visuals. `posterImage` MUST be the playing content's own cover (never app logo).
    func configure(
        posterImage: NSImage?,
        trackTitle: String? = nil,
        isPlaying: Bool,
        isMerged: Bool,
        hasExpandablePanel: Bool,
        primaryExpanded: Bool,
        artworkKey: String
    ) {
        let modeChanged = (isMergedMode != isMerged) || isRemoteIPhoneMode
        isRemoteIPhoneMode = false
        isMergedMode = isMerged
        isPlayingNow = isPlaying
        ambientLayer.colors = [
            NSColor(calibratedRed: 0.14, green: 0.21, blue: 0.31, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.22, green: 0.17, blue: 0.28, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.12, green: 0.19, blue: 0.25, alpha: 1.0).cgColor,
        ]

        let trimmedTitle = trackTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleChanged = (lastTrackTitle != trimmedTitle)
        lastTrackTitle = trimmedTitle

        layer?.borderColor = NSColor(white: 1.0, alpha: isMerged ? 0.34 : 0.28).cgColor
        pausePillLayer.borderColor = NSColor(
            white: 1.0,
            alpha: primaryExpanded ? 0.55 : 0.36
        ).cgColor

        let symbolName = isPlaying ? "pause.fill" : "play.fill"
        pauseSymbolView.image = symbolImage(symbolName, pointSize: 9.5, weight: .bold)

        let artworkChanged = (lastArtworkKey != artworkKey) || ((lastPosterImage == nil) != (posterImage == nil))
        if artworkChanged {
            lastArtworkKey = artworkKey
            lastPosterImage = posterImage
            if let posterImage, let cg = cgImageForPoster(posterImage) {
                thumbImageLayer.contents = cg
            } else {
                thumbImageLayer.contents = nil
            }
            rebuildPosterTiles(image: posterImage)
        }

        if titleChanged || modeChanged || artworkChanged {
            needsLayout = true
            layoutSubtreeIfNeeded()
            rebuildTitleMarquee(title: trimmedTitle)
        }

        isCurrentlyScrolling = isPlaying && posterImage != nil
        updateAnimations(active: isPlaying)
        needsDisplay = true
    }

    /// Configures Scheme A: iPhone Remote Media Continuity Capsule (e.g. 红果短剧 / 抖音 / iPhone Now Playing).
    func configureRemoteIPhone(
        title: String,
        isMerged: Bool,
        primaryExpanded: Bool
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = (!isRemoteIPhoneMode) || (isMergedMode != isMerged) || (lastTrackTitle != trimmed)
        isRemoteIPhoneMode = true
        isMergedMode = isMerged
        isPlayingNow = true
        lastTrackTitle = trimmed.isEmpty ? "iPhone 正在播放" : trimmed
        lastPosterImage = nil
        lastArtworkKey = "iphone-remote"

        ambientLayer.colors = [
            NSColor(calibratedRed: 0.38, green: 0.12, blue: 0.20, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.32, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.14, green: 0.18, blue: 0.28, alpha: 1.0).cgColor,
        ]
        layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.44, blue: 0.52, alpha: 0.52).cgColor
        pausePillLayer.borderColor = NSColor(white: 1.0, alpha: primaryExpanded ? 0.60 : 0.38).cgColor
        pauseSymbolView.image = symbolImage("iphone.radiowaves.left.and.right", pointSize: 9.0, weight: .semibold)
            ?? symbolImage("iphone", pointSize: 9.5, weight: .semibold)

        rebuildPosterTiles(image: nil)
        if changed {
            needsLayout = true
            layoutSubtreeIfNeeded()
            rebuildTitleMarquee(title: lastTrackTitle)
        }
        updateAnimations(active: false)
        needsDisplay = true
    }

    private func symbolImage(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) -> NSImage? {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        let configured = base.withSymbolConfiguration(config) ?? base
        configured.isTemplate = true
        return configured
    }

    private func softenedBackdropCGImage(from cgImage: CGImage) -> CGImage {
        let ci = CIImage(cgImage: cgImage)
        let clamped = ci.clampedToExtent()
        guard let blur = CIFilter(name: "CIGaussianBlur") else { return cgImage }
        blur.setValue(clamped, forKey: kCIInputImageKey)
        blur.setValue(3.8, forKey: kCIInputRadiusKey)
        guard let output = blur.outputImage?.cropped(to: ci.extent) else { return cgImage }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(output, from: ci.extent) ?? cgImage
    }

    private func rebuildPosterTiles(image: NSImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        posterTrackLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        posterTrackLayer.removeAllAnimations()

        guard let image, let rawCG = cgImageForPoster(image) else {
            CATransaction.commit()
            return
        }

        // Seamless mirrored full-width softened poster strip (Apple Music liquid-art aesthetic, zero harsh tile seams)
        let backdropCG = softenedBackdropCGImage(from: rawCG)
        let height = max(Self.capsuleHeight, bounds.height)
        let tileWidth: CGFloat = 156
        let tileCount = 4

        posterClipLayer.opacity = 0.86
        posterTrackLayer.frame = CGRect(x: 0, y: 0, width: tileWidth * CGFloat(tileCount), height: height)
        for index in 0..<tileCount {
            let tile = CALayer()
            tile.frame = CGRect(x: CGFloat(index) * tileWidth, y: 0, width: tileWidth, height: height)
            tile.contents = backdropCG
            tile.contentsGravity = .resizeAspectFill
            tile.masksToBounds = true
            if index % 2 == 1 {
                tile.transform = CATransform3DMakeScale(-1, 1, 1)
            }
            posterTrackLayer.addSublayer(tile)
        }
        CATransaction.commit()
    }

    private func rebuildTitleMarquee(title: String?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        titleTrackLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        titleTrackLayer.removeAllAnimations()

        guard isMergedMode, let title, !title.isEmpty else {
            CATransaction.commit()
            return
        }

        let font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let measured = ceil(NSString(string: title).size(withAttributes: attrs).width)
        let clipWidth = max(20, titleClipLayer.bounds.width)
        let clipHeight = max(14, titleClipLayer.bounds.height)

        func makeTextLayer(x: CGFloat) -> CATextLayer {
            let tl = CATextLayer()
            tl.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
            tl.string = NSAttributedString(string: title, attributes: attrs)
            tl.alignmentMode = .left
            tl.truncationMode = .none
            tl.frame = CGRect(x: x, y: (clipHeight - 14) / 2.0, width: measured + 4, height: 14)
            tl.shadowColor = NSColor.black.cgColor
            tl.shadowOpacity = 0.65
            tl.shadowRadius = 1.6
            tl.shadowOffset = .zero
            return tl
        }

        if measured <= clipWidth {
            titleTrackLayer.frame = CGRect(x: 0, y: 0, width: clipWidth, height: clipHeight)
            titleTrackLayer.addSublayer(makeTextLayer(x: 0))
        } else {
            let gap: CGFloat = 24
            let cycle = measured + gap
            titleTrackLayer.frame = CGRect(x: 0, y: 0, width: cycle * 2, height: clipHeight)
            titleTrackLayer.addSublayer(makeTextLayer(x: 0))
            titleTrackLayer.addSublayer(makeTextLayer(x: cycle))

            if isPlayingNow {
                let anim = CABasicAnimation(keyPath: "transform.translation.x")
                anim.fromValue = 0
                anim.toValue = -cycle
                anim.duration = max(5.5, Double(cycle) / 22.0)
                anim.repeatCount = .infinity
                anim.timingFunction = CAMediaTimingFunction(name: .linear)
                anim.isRemovedOnCompletion = false
                titleTrackLayer.add(anim, forKey: "titleMarqueeScroll")
            }
        }
        CATransaction.commit()
    }

    private func updateAnimations(active: Bool) {
        let posterKey = "posterLeftToRightScroll"
        if !active || (posterTrackLayer.sublayers?.isEmpty ?? true) {
            posterTrackLayer.removeAnimation(forKey: posterKey)
        } else if posterTrackLayer.animation(forKey: posterKey) == nil {
            let cycleWidth: CGFloat = 312
            let animation = CABasicAnimation(keyPath: "transform.translation.x")
            animation.fromValue = -cycleWidth
            animation.toValue = 0
            animation.duration = 18.0
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .linear)
            animation.isRemovedOnCompletion = false
            posterTrackLayer.add(animation, forKey: posterKey)
        }

        let barDurations: [CFTimeInterval] = [0.58, 0.44, 0.52, 0.64]
        let barMins: [CGFloat] = [3.5, 4.5, 3.8, 3.0]
        let barMaxs: [CGFloat] = [10.0, 12.0, 10.8, 8.5]
        for (idx, bar) in equalizerBars.enumerated() {
            let key = "eqPulse"
            if !active {
                bar.removeAnimation(forKey: key)
            } else if bar.animation(forKey: key) == nil {
                let anim = CABasicAnimation(keyPath: "bounds.size.height")
                anim.fromValue = barMins[idx]
                anim.toValue = barMaxs[idx]
                anim.duration = barDurations[idx]
                anim.autoreverses = true
                anim.repeatCount = .infinity
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                anim.isRemovedOnCompletion = false
                bar.add(anim, forKey: key)
            }
        }
    }

    private func cgImageForPoster(_ image: NSImage) -> CGImage? {
        var rect = NSRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}

/// Optional standalone playback capsule item (`"type": "musicCapsule"`):
/// Auto-hides (0 pt) whenever nothing is playing; uses the A+B hybrid poster + title + frosted pause pill.
final class MusicPlaybackCapsuleBarItem: NSCustomTouchBarItem {
    static let playingWidth: CGFloat = 148

    private let mediaController: DualAppMediaController
    private var mediaToken: UUID?
    private(set) var mediaSnapshot: DualAppMediaSnapshot = .empty

    private let rootView = NSView(frame: NSRect(x: 0, y: 0, width: 0, height: TouchBarMetrics.height))
    private let posterView = PosterOnlyCapsuleView()
    private var widthConstraint: NSLayoutConstraint!
    private var requestedWidth: CGFloat?

    var toggleHandlerForTesting: (() -> Void)?

    init(
        identifier: NSTouchBarItem.Identifier,
        mediaController: DualAppMediaController = .shared
    ) {
        self.mediaController = mediaController
        super.init(identifier: identifier)

        rootView.translatesAutoresizingMaskIntoConstraints = false
        posterView.translatesAutoresizingMaskIntoConstraints = false
        posterView.isHidden = true
        rootView.addSubview(posterView)

        widthConstraint = rootView.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            widthConstraint,
            rootView.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            posterView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            posterView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            posterView.centerYAnchor.constraint(equalTo: rootView.centerYAnchor),
            posterView.heightAnchor.constraint(equalToConstant: PosterOnlyCapsuleView.capsuleHeight),
        ])
        view = rootView

        let directTap = TouchTapRecognizer { [weak self] in self?.tapPlayPause() }
        directTap.allowedTouchTypes = .direct
        posterView.addGestureRecognizer(directTap)

        let mouseTap = NSClickGestureRecognizer(target: self, action: #selector(mouseTapped))
        posterView.addGestureRecognizer(mouseTap)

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

    func setRegionWidth(_ value: CGFloat) {
        requestedWidth = value
        render()
    }

    func applyMediaSnapshot(_ snapshot: DualAppMediaSnapshot) {
        mediaSnapshot = snapshot
        render()
    }

    func tapPlayPause() {
        guard mediaSnapshot.isPlaying else { return }
        HapticFeedback.instance.tap(type: .click)
        if let toggleHandlerForTesting {
            toggleHandlerForTesting()
            return
        }
        mediaController.togglePlayPause()
    }

    @objc private func mouseTapped() {
        tapPlayPause()
    }

    private func render() {
        let visible = mediaSnapshot.isPlaying
        posterView.isHidden = !visible
        let targetWidth: CGFloat = visible ? (requestedWidth ?? Self.playingWidth) : 0
        if abs(widthConstraint.constant - targetWidth) > 0.25 {
            widthConstraint.constant = targetWidth
        }
        posterView.configure(
            posterImage: mediaSnapshot.artwork,
            trackTitle: mediaSnapshot.title,
            isPlaying: mediaSnapshot.isPlaying,
            isMerged: true,
            hasExpandablePanel: false,
            primaryExpanded: false,
            artworkKey: mediaSnapshot.artworkKey ?? "idle"
        )
    }
}
