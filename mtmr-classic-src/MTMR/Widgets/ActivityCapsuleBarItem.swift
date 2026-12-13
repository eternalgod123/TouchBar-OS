import Cocoa
import SwiftUI

/// Dynamic Island slot presentation mode:
/// - When NOT playing music: both slots behave 1:1 as original TouchIsland capsules (music hidden).
/// - When PLAYING music alone: both Dynamic Island slots merge 2-into-1 into a single scrolling-poster Music Capsule.
/// - When PLAYING music alongside critical hardware (mic/camera) or a non-media Live Activity:
///   primary shows hardware/activity 1:1 and secondary morphs into a compact scrolling-poster Music Capsule.
enum DynamicIslandSlotMode: Equatable {
    case standard
    case musicMerged(width: CGFloat)
    case musicCompact(width: CGFloat)
    case remoteIPhoneMerged(width: CGFloat)
    case remoteIPhoneCompact(width: CGFloat)
    case collapsedByMerge
}

/// Projects the original TouchIsland demo without replacing any existing MTMR controls,
/// and seamlessly morphs the two Dynamic Island slots into an interactive content-poster music capsule
/// only while adapted players (Apple Music / 喜马拉雅 / future adapters) are actively playing.
final class ActivityCapsuleBarItem: NSCustomTouchBarItem {
    static let mergedMusicWidth: CGFloat = 156
    static let compactMusicWidth: CGFloat = 76
    static let mergedPanelZoneWidth: CGFloat = 34

    enum Kind: Equatable {
        case nowPlaying
        case studioActivity

        var slot: IslandKind {
            switch self {
            case .nowPlaying: return .primary
            case .studioActivity: return .secondary
            }
        }
    }

    private static weak var itemWithExpandedPanel: ActivityCapsuleBarItem?

    let model: IslandViewModel
    let containerView = TouchBarCapsuleContainerView(frame: NSRect(x: 0, y: 0, width: 46, height: 26))
    let hostingView: NSHostingView<IslandTouchBarCompactView>
    let posterOverlayView = PosterOnlyCapsuleView()

    private let kind: Kind
    private let bridge: TouchBarCapsuleBridge
    private let mediaController: DualAppMediaController
    private var observerToken: UUID?
    private var mediaToken: UUID?
    private var snapshot: TouchBarCapsuleSnapshot?
    private var mediaSnapshot: DualAppMediaSnapshot = .empty
    private var content: IslandSlotContent?
    private var requestedWidth: CGFloat?
    private var capsuleWidth: NSLayoutConstraint!
    private var optimisticExpanded: Bool?

    private(set) var slotMode: DynamicIslandSlotMode = .standard
    private(set) var expandedPanel: NSPanel?
    private(set) var expandedHostingView: NSHostingView<IslandTouchBarExpandedView>?

    var togglePlayPauseHandlerForTesting: (() -> Void)?
    var openMusicMenuHandlerForTesting: (() -> Void)?
    var openIPhoneMirroringHandlerForTesting: (() -> Void)?
    var onOpenMusicSecondaryMenu: (() -> Void)?

    var isMergedHidden: Bool { slotMode == .collapsedByMerge }
    var isShowingMusicPoster: Bool {
        switch slotMode {
        case .musicMerged, .musicCompact, .remoteIPhoneMerged, .remoteIPhoneCompact: return true
        case .standard, .collapsedByMerge: return false
        }
    }
    var isShowingRemoteIPhone: Bool {
        switch slotMode {
        case .remoteIPhoneMerged, .remoteIPhoneCompact: return true
        default: return false
        }
    }

    init(
        identifier: NSTouchBarItem.Identifier,
        kind: Kind,
        bridge: TouchBarCapsuleBridge = .shared,
        mediaController: DualAppMediaController = .shared
    ) {
        self.kind = kind
        self.bridge = bridge
        self.mediaController = mediaController
        model = IslandViewModel(mode: .touchBar)
        hostingView = NSHostingView(rootView: IslandTouchBarCompactView(
            model: model,
            kind: kind.slot
        ))
        super.init(identifier: identifier)

        model.commandHandler = { [weak self] command in
            self?.bridge.send(command)
        }
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.setContentHuggingPriority(.required, for: .horizontal)
        containerView.setContentCompressionResistancePriority(.required, for: .horizontal)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        posterOverlayView.translatesAutoresizingMaskIntoConstraints = false
        posterOverlayView.isHidden = true

        containerView.addSubview(hostingView)
        containerView.addSubview(posterOverlayView)

        capsuleWidth = containerView.widthAnchor.constraint(equalToConstant: 46)
        NSLayoutConstraint.activate([
            capsuleWidth,
            containerView.heightAnchor.constraint(equalToConstant: 26),
            hostingView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: containerView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
            posterOverlayView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            posterOverlayView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            posterOverlayView.topAnchor.constraint(equalTo: containerView.topAnchor),
            posterOverlayView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])

        view = containerView

        let directTap = CoordinateTouchTapRecognizer { [weak self] location in
            self?.handleTap(at: location)
        }
        directTap.allowedTouchTypes = .direct
        containerView.addGestureRecognizer(directTap)
        let mouseTap = NSClickGestureRecognizer(target: self, action: #selector(mouseTapped(_:)))
        containerView.addGestureRecognizer(mouseTap)

        observerToken = bridge.observe { [weak self] snapshot in
            self?.update(snapshot: snapshot)
        }
        mediaToken = mediaController.observe { [weak self] media in
            self?.applyMediaSnapshot(media)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observerToken { bridge.removeObserver(observerToken) }
        if let mediaToken { mediaController.removeObserver(mediaToken) }
        closeExpandedPanel()
    }

    /// Detects an active remote iPhone media / Live Activity (e.g. 红果短剧 / 抖音 / iPhone player)
    /// when no local Mac music app is taking the music slot.
    static func activeRemoteIPhoneMedia(in state: IslandState?) -> LiveActivitySnapshot? {
        guard let activity = state?.activity,
              activity.origin == .remote,
              activity.lifecycle == .active else {
            return nil
        }
        let hasTitle = !(activity.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let isGenericTruncatedAgent = activity.sourceBundleIdentifier.lowercased().hasPrefix("mediaremoteagen")
        guard hasTitle || !isGenericTruncatedAgent else { return nil }
        return activity
    }

    /// Pure deterministic Dynamic Island slot assignment rule.
    static func resolveSlotMode(
        slot: IslandKind,
        media: DualAppMediaSnapshot,
        state: IslandState?
    ) -> DynamicIslandSlotMode {
        let hasCriticalHardware = state?.access?.criticalHardware != nil

        // 1) Local Mac music (Apple Music / 喜马拉雅) while playing or during 10s post-pause grace window.
        if media.shouldDisplayInCapsule {
            let hasNonMediaActivity: Bool = {
                if let remote = state?.activity, !remote.isMediaActivity { return true }
                if let local = state?.computerActivity, !local.isMediaActivity { return true }
                return false
            }()
            if hasCriticalHardware || hasNonMediaActivity {
                return slot == .secondary ? .musicCompact(width: compactMusicWidth) : .standard
            }
            return slot == .primary ? .musicMerged(width: mergedMusicWidth) : .collapsedByMerge
        }

        // 2) Scheme A: iPhone Remote Media Continuity (e.g. 红果短剧 / iPhone Now Playing)
        if activeRemoteIPhoneMedia(in: state) != nil {
            if hasCriticalHardware {
                return slot == .secondary ? .remoteIPhoneCompact(width: compactMusicWidth) : .standard
            }
            return slot == .primary ? .remoteIPhoneMerged(width: mergedMusicWidth) : .collapsedByMerge
        }

        return .standard
    }

    /// A preset width remains a hard region boundary in standard mode.
    func setRegionWidth(_ value: CGFloat) {
        requestedWidth = value
        applySlotPresentation()
    }

    /// Deterministic helper for tests and live updates.
    func applyMediaSnapshot(_ media: DualAppMediaSnapshot) {
        mediaSnapshot = media
        applySlotPresentation()
    }

    static func expandedContentSize(for content: IslandSlotContent) -> NSSize {
        guard let access = content.access else {
            return NSSize(width: 300, height: 100)
        }
        let visibleCount = min(2, access.attributions.count)
        let additionalHeight = access.attributions.count > visibleCount ? 24 : 0
        return NSSize(
            width: 340,
            height: max(1, visibleCount) * 60 + additionalHeight
        )
    }

    static func centeredPanelFrame(size: NSSize, visibleFrame: NSRect) -> NSRect {
        NSRect(
            x: floor(visibleFrame.midX - size.width / 2),
            y: floor(visibleFrame.midY - size.height / 2),
            width: size.width,
            height: size.height
        )
    }

    func handleTap(at point: NSPoint) {
        switch slotMode {
        case .collapsedByMerge:
            return
        case .musicCompact(let width):
            let pauseLeftEdge = max(0, width - PosterOnlyCapsuleView.pauseHitZoneWidth)
            if point.x >= pauseLeftEdge {
                triggerPlayPause()
            } else {
                triggerOpenMusicSecondaryMenu()
            }
        case .musicMerged(let width):
            let pauseLeftEdge = max(Self.mergedPanelZoneWidth, width - PosterOnlyCapsuleView.pauseHitZoneWidth)
            if point.x >= pauseLeftEdge {
                triggerPlayPause()
            } else {
                triggerOpenMusicSecondaryMenu()
            }
        case .remoteIPhoneMerged(let width), .remoteIPhoneCompact(let width):
            let rightZone = max(0, width - PosterOnlyCapsuleView.pauseHitZoneWidth)
            if point.x >= rightZone {
                triggerOpenIPhoneMirroring()
            } else {
                tapCapsule()
            }
        case .standard:
            tapCapsule()
        }
    }

    private func triggerOpenIPhoneMirroring() {
        HapticFeedback.instance.tap(type: .click)
        if let openIPhoneMirroringHandlerForTesting {
            openIPhoneMirroringHandlerForTesting()
            return
        }
        let mirroringURL = URL(fileURLWithPath: "/System/Applications/iPhone Mirroring.app")
        if FileManager.default.fileExists(atPath: mirroringURL.path) {
            let cfg = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.openApplication(at: mirroringURL, configuration: cfg)
            return
        }
        _ = MRMediaRemoteSendCommand(2, nil)
    }

    private func triggerOpenMusicSecondaryMenu() {
        HapticFeedback.instance.tap(type: .click)
        if let openMusicMenuHandlerForTesting {
            openMusicMenuHandlerForTesting()
            return
        }
        if let onOpenMusicSecondaryMenu {
            onOpenMusicSecondaryMenu()
            return
        }
        tapCapsule()
    }

    private func triggerPlayPause() {
        HapticFeedback.instance.tap(type: .click)
        if let togglePlayPauseHandlerForTesting {
            togglePlayPauseHandlerForTesting()
            return
        }
        mediaController.togglePlayPause()
    }

    /// Shared by a direct touch and a mouse click; applies instant optimistic panel toggle
    /// so the centered panel opens/closes on the exact tap frame with zero IPC lag.
    func tapCapsule() {
        guard content != nil else { return }
        if let other = Self.itemWithExpandedPanel, other !== self {
            other.optimisticExpanded = false
            other.closeExpandedPanel()
        }
        let currentlyExpanded = optimisticExpanded ?? (snapshot?.state.presentations[kind.slot] == .expanded)
        let nextExpanded = !currentlyExpanded
        optimisticExpanded = nextExpanded

        HapticFeedback.instance.tap(type: .click)
        if nextExpanded, let content {
            Self.itemWithExpandedPanel = self
            showOrUpdateExpandedPanel(content: content)
        } else {
            closeExpandedPanel()
        }
        model.tap(kind.slot)
    }

    func collapseCapsule() {
        optimisticExpanded = false
        closeExpandedPanel()
        model.collapse()
    }

    @objc private func mouseTapped(_ recognizer: NSClickGestureRecognizer) {
        handleTap(at: recognizer.location(in: containerView))
    }

    private func update(snapshot: TouchBarCapsuleSnapshot?) {
        let revisionAdvanced = snapshot?.revision != self.snapshot?.revision
        self.snapshot = snapshot
        content = snapshot?.state.content(for: kind.slot)
        if revisionAdvanced {
            optimisticExpanded = nil
        }
        model.update(state: snapshot?.state ?? IslandState())
        applySlotPresentation()
        synchronizeExpandedPanel()
    }

    private func applySlotPresentation() {
        let resolvedMode = Self.resolveSlotMode(
            slot: kind.slot,
            media: mediaSnapshot,
            state: snapshot?.state
        )
        slotMode = resolvedMode

        let newWidth: CGFloat
        switch resolvedMode {
        case .standard:
            posterOverlayView.isHidden = true
            hostingView.isHidden = false
            containerView.isHidden = false
            newWidth = requestedWidth ?? (content?.isActivity == true ? 54 : 46)
        case .musicMerged(let width), .remoteIPhoneMerged(let width):
            hostingView.isHidden = true
            posterOverlayView.isHidden = false
            containerView.isHidden = false
            newWidth = requestedWidth.map { max($0, width) } ?? width
        case .musicCompact(let width), .remoteIPhoneCompact(let width):
            hostingView.isHidden = true
            posterOverlayView.isHidden = false
            containerView.isHidden = false
            newWidth = requestedWidth.map { max($0, width) } ?? width
        case .collapsedByMerge:
            posterOverlayView.isHidden = true
            hostingView.isHidden = true
            containerView.isHidden = true
            newWidth = 0
            closeExpandedPanel()
        }

        if abs(capsuleWidth.constant - newWidth) > 0.25 {
            capsuleWidth.constant = newWidth
            containerView.needsLayout = true
            containerView.superview?.needsLayout = true
            containerView.superview?.superview?.needsLayout = true
        }

        if isShowingRemoteIPhone, let remote = Self.activeRemoteIPhoneMedia(in: snapshot?.state) {
            let isExpanded = optimisticExpanded ?? (snapshot?.state.presentations[kind.slot] == .expanded)
            let remoteTitle: String = {
                let t = remote.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let sub = remote.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !t.isEmpty && !sub.isEmpty { return "\(t) · \(sub)" }
                if !t.isEmpty { return t }
                return model.activityDisplayName(remote)
            }()
            posterOverlayView.configureRemoteIPhone(
                title: remoteTitle,
                isMerged: resolvedMode == .remoteIPhoneMerged(width: Self.mergedMusicWidth),
                primaryExpanded: isExpanded
            )
        } else if isShowingMusicPoster {
            let isExpanded = optimisticExpanded ?? (snapshot?.state.presentations[kind.slot] == .expanded)
            posterOverlayView.configure(
                posterImage: mediaSnapshot.artwork,
                trackTitle: mediaSnapshot.title,
                isPlaying: mediaSnapshot.isPlaying,
                isMerged: resolvedMode == .musicMerged(width: Self.mergedMusicWidth),
                hasExpandablePanel: content != nil,
                primaryExpanded: isExpanded,
                artworkKey: mediaSnapshot.artworkKey ?? "playing"
            )
        } else {
            posterOverlayView.configure(
                posterImage: nil,
                trackTitle: nil,
                isPlaying: false,
                isMerged: false,
                hasExpandablePanel: false,
                primaryExpanded: false,
                artworkKey: "hidden"
            )
        }
        updateAccessibility()
    }

    private func updateAccessibility() {
        if isShowingMusicPoster {
            let appName = mediaSnapshot.displayName ?? "音乐"
            let track = mediaSnapshot.title.map { "，\($0)" } ?? ""
            let suffix = slotMode == .musicMerged(width: Self.mergedMusicWidth) ? "（双槽合并）" : ""
            let stateText = mediaSnapshot.isPlaying
                ? "正在播放，点左侧展开控制栏，点右侧暂停"
                : "已暂停（停留 10 秒后自动隐藏），点左侧展开控制栏，点右侧继续"
            let label = "\(appName)\(track)，\(stateText)\(suffix)"
            containerView.setAccessibilityLabel(label)
            hostingView.setAccessibilityLabel(label)
            return
        }
        guard let content else {
            let label = "空闲胶囊槽位 \(kind.slot.rawValue)"
            containerView.setAccessibilityLabel(label)
            hostingView.setAccessibilityLabel(label)
            return
        }
        if let activity = content.activity {
            let label = "\(activity.isMediaActivity ? "媒体播放" : "实时活动")，\(model.activityDisplayName(activity))"
            containerView.setAccessibilityLabel(label)
            hostingView.setAccessibilityLabel(label)
        } else if let access = content.access {
            let names = access.attributions.prefix(2).map(\.displayName).joined(separator: "、")
            let label = "\(content.isCriticalHardware ? "重要硬件" : "次级状态")，\(names)"
            containerView.setAccessibilityLabel(label)
            hostingView.setAccessibilityLabel(label)
        }
    }

    private func synchronizeExpandedPanel() {
        guard slotMode != .collapsedByMerge else {
            closeExpandedPanel()
            return
        }
        let shouldExpand = optimisticExpanded ?? (snapshot?.state.presentations[kind.slot] == .expanded)
        guard shouldExpand, let content else {
            closeExpandedPanel()
            return
        }
        if let other = Self.itemWithExpandedPanel, other !== self {
            other.optimisticExpanded = false
            other.closeExpandedPanel()
        }
        Self.itemWithExpandedPanel = self
        showOrUpdateExpandedPanel(content: content)
    }

    private func showOrUpdateExpandedPanel(content: IslandSlotContent) {
        let size = Self.expandedContentSize(for: content)
        let panel: NSPanel
        let hosting: NSHostingView<IslandTouchBarExpandedView>
        if let existingPanel = expandedPanel, let existingHosting = expandedHostingView {
            panel = existingPanel
            hosting = existingHosting
            hosting.rootView = IslandTouchBarExpandedView(model: model, content: content)
        } else {
            hosting = NSHostingView(rootView: IslandTouchBarExpandedView(model: model, content: content))
            hosting.frame = NSRect(origin: .zero, size: size)
            panel = NSPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.isMovable = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.contentView = hosting
            expandedPanel = panel
            expandedHostingView = hosting
        }

        let visibleFrame = NSScreen.main?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        panel.setFrame(Self.centeredPanelFrame(size: size, visibleFrame: visibleFrame), display: true)
        hosting.setFrameSize(size)
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                panel.animator().alphaValue = 1
            }
        }
    }

    /// Only closes this native panel. The original demo's tap/collapse command is sent separately.
    private func closeExpandedPanel() {
        expandedPanel?.orderOut(nil)
        expandedPanel = nil
        expandedHostingView = nil
        if Self.itemWithExpandedPanel === self {
            Self.itemWithExpandedPanel = nil
        }
    }
}

/// Ensures direct Touch Bar touches always land on the capsule container instead of getting swallowed by nested SwiftUI hosting views.
final class TouchBarCapsuleContainerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.01 else { return nil }
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }
}

private final class CoordinateTouchTapRecognizer: NSGestureRecognizer, NSGestureRecognizerDelegate {
    private let onTap: (NSPoint) -> Void
    private var initialPoint: NSPoint?
    private var lastTapTime: CFAbsoluteTime = 0

    init(onTap: @escaping (NSPoint) -> Void) {
        self.onTap = onTap
        super.init(target: nil, action: nil)
        self.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        return true
    }

    override func reset() {
        super.reset()
        initialPoint = nil
    }

    override func touchesBegan(with event: NSEvent) {
        super.touchesBegan(with: event)
        guard let view else { return }
        let touches = event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
        if touches.count == 1, let touch = touches.first {
            initialPoint = touch.location(in: view)
        } else {
            initialPoint = nil
        }
    }

    override func touchesMoved(with event: NSEvent) {
        super.touchesMoved(with: event)
        guard let view, let start = initialPoint else { return }
        let touches = event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
        if touches.count != 1 {
            initialPoint = nil
            return
        }
        if let touch = touches.first {
            let p = touch.location(in: view)
            if abs(p.x - start.x) > 16.0 {
                initialPoint = nil
            }
        }
    }

    override func touchesEnded(with event: NSEvent) {
        super.touchesEnded(with: event)
        guard let view, let start = initialPoint else {
            initialPoint = nil
            return
        }
        initialPoint = nil
        let point = event.touches(matching: .ended, in: view).first?.location(in: view) ?? start
        let hitBounds = view.bounds.insetBy(dx: -10.0, dy: -24.0)
        guard hitBounds.contains(point), abs(point.x - start.x) <= 18.0 else {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastTapTime >= 0.06 else { return }
        lastTapTime = now
        let handler = onTap
        DispatchQueue.main.async {
            handler(point)
        }
    }

    override func touchesCancelled(with event: NSEvent) {
        super.touchesCancelled(with: event)
        initialPoint = nil
    }
}
