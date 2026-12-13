//
//  AppScrubberTouchBarItem.swift
//  MTMR
//
//  Created by Daniel Apatin on 18.04.2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.

import Cocoa

/// Pure native horizontal Dock scroller replacing `NSScrollView` inside Touch Bar.
/// Completely eliminates macOS AppKit's automatic black-grey edge-fade gradient overlay on overflowing sides,
/// and provides smooth 1:1 finger tracking + inertia with zero tap-vs-scroll gesture conflicts.
final class AppleTouchBarDockScrollerView: NSView, NSGestureRecognizerDelegate {
    override var isOpaque: Bool { false }
    override var isFlipped: Bool { true }

    var documentView: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let doc = documentView {
                doc.translatesAutoresizingMaskIntoConstraints = true
                addSubview(doc)
            }
            clampAndLayoutDocument()
        }
    }

    private(set) var scrollOffsetX: CGFloat = 0
    private var panStartLocalX: CGFloat = 0
    private var panStartOffsetX: CGFloat = 0
    private var lastTouchX: CGFloat = 0
    private var lastTouchTime: CFAbsoluteTime = 0
    private var velocityX: CGFloat = 0
    private var isDragging = false
    private var inertiaTimer: Timer?
    private var panRecognizer: DockDirectScrollRecognizer!

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = true
        allowedTouchTypes = .direct

        panRecognizer = DockDirectScrollRecognizer(owner: self)
        panRecognizer.delegate = self
        addGestureRecognizer(panRecognizer)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        inertiaTimer?.invalidate()
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        return true
    }

    var contentWidth: CGFloat {
        documentView?.fittingSize.width ?? 0
    }

    var maxScrollX: CGFloat {
        max(0, contentWidth - bounds.width)
    }

    override func layout() {
        super.layout()
        clampAndLayoutDocument()
    }

    func setScrollOffsetX(_ next: CGFloat, clamped: Bool = true) {
        let maxX = maxScrollX
        let target: CGFloat
        if clamped {
            target = min(maxX, max(0, next))
        } else if next < 0 {
            target = next * 0.28 // gentle rubber-band resistance
        } else if next > maxX {
            target = maxX + (next - maxX) * 0.28
        } else {
            target = next
        }
        scrollOffsetX = target
        applyDocumentFrame()
    }

    private func clampAndLayoutDocument() {
        scrollOffsetX = min(maxScrollX, max(0, scrollOffsetX))
        applyDocumentFrame()
    }

    private func applyDocumentFrame() {
        guard let doc = documentView else { return }
        let w = max(bounds.width, doc.fittingSize.width)
        let h = bounds.height > 0 ? bounds.height : AppScrubberTouchBarItem.trayHeight
        doc.frame = NSRect(x: -scrollOffsetX, y: 0, width: w, height: h)
    }

    override func scrollWheel(with event: NSEvent) {
        stopInertia()
        let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
        setScrollOffsetX(scrollOffsetX - delta, clamped: true)
    }

    fileprivate func handleDirectTouchBegan(localX: CGFloat) {
        stopInertia()
        panStartLocalX = localX
        panStartOffsetX = scrollOffsetX
        lastTouchX = localX
        lastTouchTime = CFAbsoluteTimeGetCurrent()
        velocityX = 0
        isDragging = false
    }

    fileprivate func handleDirectTouchMoved(localX: CGFloat) {
        let now = CFAbsoluteTimeGetCurrent()
        let totalDx = localX - panStartLocalX
        if !isDragging && abs(totalDx) > 7.0 {
            isDragging = true
        }
        if isDragging {
            let dt = max(0.004, now - lastTouchTime)
            let stepDx = localX - lastTouchX
            velocityX = velocityX * 0.55 + (-stepDx / CGFloat(dt)) * 0.45
            setScrollOffsetX(panStartOffsetX - totalDx, clamped: false)
        }
        lastTouchX = localX
        lastTouchTime = now
    }

    fileprivate func handleDirectTouchEnded() {
        guard isDragging else { return }
        isDragging = false
        let maxX = maxScrollX
        if scrollOffsetX < 0 || scrollOffsetX > maxX || abs(velocityX) > 45 {
            startInertia()
        } else {
            setScrollOffsetX(scrollOffsetX, clamped: true)
        }
    }

    private func stopInertia() {
        inertiaTimer?.invalidate()
        inertiaTimer = nil
    }

    private func startInertia() {
        stopInertia()
        inertiaTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let maxX = self.maxScrollX
            if self.scrollOffsetX < 0 {
                self.scrollOffsetX *= 0.72
                if abs(self.scrollOffsetX) < 0.4 {
                    self.scrollOffsetX = 0
                    self.stopInertia()
                }
                self.applyDocumentFrame()
                return
            }
            if self.scrollOffsetX > maxX {
                let over = self.scrollOffsetX - maxX
                self.scrollOffsetX = maxX + over * 0.72
                if over < 0.4 {
                    self.scrollOffsetX = maxX
                    self.stopInertia()
                }
                self.applyDocumentFrame()
                return
            }
            let next = self.scrollOffsetX + self.velocityX * (1.0 / 60.0)
            self.velocityX *= 0.89
            if next <= 0 {
                self.scrollOffsetX = 0
                self.stopInertia()
            } else if next >= maxX {
                self.scrollOffsetX = maxX
                self.stopInertia()
            } else {
                self.scrollOffsetX = next
                if abs(self.velocityX) < 18 {
                    self.stopInertia()
                }
            }
            self.applyDocumentFrame()
        }
    }
}

private final class DockDirectScrollRecognizer: NSGestureRecognizer {
    private weak var owner: AppleTouchBarDockScrollerView?
    private var tracking = false

    init(owner: AppleTouchBarDockScrollerView) {
        self.owner = owner
        super.init(target: nil, action: nil)
        allowedTouchTypes = .direct
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(with event: NSEvent) {
        super.touchesBegan(with: event)
        guard let view = owner else { return }
        let active = event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
        guard active.count == 1, let touch = active.first else {
            tracking = false
            return
        }
        tracking = true
        owner?.handleDirectTouchBegan(localX: touch.location(in: view).x)
    }

    override func touchesMoved(with event: NSEvent) {
        super.touchesMoved(with: event)
        guard tracking, let view = owner else { return }
        let active = event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
        guard active.count == 1, let touch = active.first else {
            tracking = false
            owner?.handleDirectTouchEnded()
            return
        }
        owner?.handleDirectTouchMoved(localX: touch.location(in: view).x)
    }

    override func touchesEnded(with event: NSEvent) {
        super.touchesEnded(with: event)
        if tracking {
            tracking = false
            owner?.handleDirectTouchEnded()
        }
    }

    override func touchesCancelled(with event: NSEvent) {
        super.touchesCancelled(with: event)
        if tracking {
            tracking = false
            owner?.handleDirectTouchEnded()
        }
    }
}

/// Native Apple macOS Dock frosted-glass floating tray for both Main Center Dock and Secondary「常用」Dock.
/// Uses pure luminous translucent white glass (zero opaque black backing) so there are NEVER black borders on OLED or wallpaper.
final class AppleDockTrayBezelView: NSView {
    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerRadius = AppScrubberTouchBarItem.trayCornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = AppScrubberTouchBarItem.trayBorderWidth
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.28).cgColor
        layer?.masksToBounds = true
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        let radius = AppScrubberTouchBarItem.trayCornerRadius
        let pill = NSBezierPath(roundedRect: b, xRadius: radius, yRadius: radius)

        // Pure luminous Apple macOS Dock frosted glass (no heavy dark/black mud!)
        if let sheen = NSGradient(colors: [
            NSColor(white: 1.0, alpha: 0.19),
            NSColor(white: 1.0, alpha: 0.11),
            NSColor(white: 1.0, alpha: 0.14),
        ]) {
            sheen.draw(in: pill, angle: 90)
        }

        // Crisp 0.5pt top inner specular highlight like macOS Sequoia Dock
        NSColor(white: 1.0, alpha: 0.24).setFill()
        NSRect(x: radius, y: b.height - 1.0, width: max(0, b.width - radius * 2), height: 0.5).fill()
    }
}

class AppScrubberTouchBarItem: NSCustomTouchBarItem, TouchBarPreviewSource {
    static let trayHeight: CGFloat = 28
    static let trayCornerRadius: CGFloat = 9.0
    static let trayBorderWidth: CGFloat = 0.6
    static let trayHorizontalInset: CGFloat = 4.0
    static let trayIconSize: CGFloat = 20.5
    static let traySlotWidth: CGFloat = 31

    let previewChanges = PreviewChanges()
    let scrollerView = AppleTouchBarDockScrollerView()
    private var containerView: NSView?
    private(set) var bezelView: NSView?
    private var autoResize: Bool = false
    private var widthConstraint: NSLayoutConstraint?
    private var fixedRegionWidth: CGFloat?
    private let filter: NSRegularExpression?
    /// Both Main Center Dock and Secondary「常用」Custom App Dock render with the unified Apple-native glass Dock tray.
    var showsAppleTrayBezel: Bool { true }
    var isMainCenterDock: Bool { presetApps == nil }

    private var persistentAppIdentifiers: [String] = []
    private var runningAppsIdentifiers: [String] = []
    /// 分组 Dock 的独立预设（items.json 里 dock 的 "apps"）：固定集合、固定顺序、未运行也显示
    private let presetApps: [String]?

    private var frontmostApplicationIdentifier: String? {
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    private var applications: [DockItem] = []
    private(set) var items: [DockBarItem] = []

    init(identifier: NSTouchBarItem.Identifier, autoResize: Bool = false, filter: NSRegularExpression? = nil, presetApps: [String]? = nil) {
        self.filter = filter
        self.presetApps = presetApps
        super.init(identifier: identifier)
        self.autoResize = autoResize

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: TouchBarMetrics.height))
        root.translatesAutoresizingMaskIntoConstraints = false
        root.wantsLayer = true
        root.layer?.isOpaque = false
        root.layer?.backgroundColor = NSColor.clear.cgColor
        root.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        root.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let bezel = AppleDockTrayBezelView(frame: NSRect(x: 0, y: 1, width: 240, height: Self.trayHeight))
        bezel.translatesAutoresizingMaskIntoConstraints = false

        scrollerView.translatesAutoresizingMaskIntoConstraints = false

        bezel.addSubview(scrollerView)
        root.addSubview(bezel)

        NSLayoutConstraint.activate([
            root.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            bezel.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bezel.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            bezel.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            bezel.heightAnchor.constraint(equalToConstant: Self.trayHeight),
            scrollerView.leadingAnchor.constraint(equalTo: bezel.leadingAnchor, constant: Self.trayHorizontalInset),
            scrollerView.trailingAnchor.constraint(equalTo: bezel.trailingAnchor, constant: -Self.trayHorizontalInset),
            scrollerView.topAnchor.constraint(equalTo: bezel.topAnchor),
            scrollerView.bottomAnchor.constraint(equalTo: bezel.bottomAnchor),
        ])

        containerView = root
        bezelView = bezel
        view = root

        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(hardReloadItems), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(hardReloadItems), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(softReloadItems), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        persistentAppIdentifiers = AppSettings.dockPersistentAppIds
        hardReloadItems()
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc func hardReloadItems() {
        if let preset = presetApps {
            // 独立预设：只显示指定应用，按预设顺序排列，与运行状态无关
            runningAppsIdentifiers = NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier }
            applications = preset.map { DockItem(bundleIdentifier: $0, icon: getIcon(forBundleIdentifier: $0)) }
        } else {
            applications = launchedApplications()
            applications += getDockPersistentAppsList()
        }
        reloadData()
        softReloadItems()
        updateSize()
    }
    
    @objc func softReloadItems() {
        let frontMostAppId = self.frontmostApplicationIdentifier
        let runningAppsIds = NSWorkspace.shared.runningApplications.map { $0.bundleIdentifier }
        for barItem in items {
            let bundleId = barItem.dockItem.bundleIdentifier
            barItem.isRunning = runningAppsIds.contains(bundleId)
            barItem.isFrontmost = frontMostAppId == bundleId
        }
        previewChanges.send()
    }
    
    /// 供居中布局使用：Dock 内容的实际尺寸（图标总宽度 + 苹果风格边框水平内边距）
    var contentFittingSize: CGSize {
        let inner = scrollerView.documentView?.fittingSize ?? CGSize(width: 200, height: TouchBarMetrics.height)
        if showsAppleTrayBezel {
            return CGSize(width: inner.width + Self.trayHorizontalInset * 2, height: TouchBarMetrics.height)
        }
        return inner
    }

    /// Studio's region editor writes the common `width` field. A fixed region wins over autoResize;
    /// the custom scroller keeps oversized content reachable with zero NSScrollView black edge fade.
    func setRegionWidth(_ value: CGFloat) {
        fixedRegionWidth = value
        updateSize()
    }

    func updateSize() {
        guard autoResize || fixedRegionWidth != nil else { return }
        widthConstraint?.isActive = false
        let targetView: NSView = containerView ?? scrollerView
        let innerWidth = scrollerView.documentView?.fittingSize.width ?? 0
        let naturalWidth = showsAppleTrayBezel ? (innerWidth + Self.trayHorizontalInset * 2) : innerWidth
        // When autoResize is active, never stretch the Dock wider than its icons (eliminates empty side blocks!)
        let width: CGFloat
        if let fixed = fixedRegionWidth {
            width = autoResize ? min(fixed, max(Self.traySlotWidth + Self.trayHorizontalInset * 2, naturalWidth)) : fixed
        } else {
            width = naturalWidth
        }
        let constraint = targetView.widthAnchor.constraint(equalToConstant: width)
        // Use defaultHigh so parent layout bounds can cleanly shrink & let custom scroller scroll overflow smoothly.
        constraint.priority = .defaultHigh
        constraint.isActive = true
        widthConstraint = constraint
    }
    
    func reloadData() {
        let preservedOffset = scrollerView.scrollOffsetX
        items = applications.map { self.createAppButton(for: $0) }
        let stackView = NSStackView(views: items.compactMap { $0.view })
        stackView.wantsLayer = true
        stackView.layer?.isOpaque = false
        stackView.layer?.backgroundColor = NSColor.clear.cgColor
        stackView.spacing = showsAppleTrayBezel ? 3 : TouchBarMetrics.stackSpacing
        stackView.orientation = .horizontal
        scrollerView.documentView = stackView
        scrollerView.setScrollOffsetX(preservedOffset, clamped: true)
    }

    public func createAppButton(for app: DockItem) -> DockBarItem {
        let item = DockBarItem(app, compactTrayMode: showsAppleTrayBezel)
        item.isBordered = false
        item.actions.append(contentsOf: [
            ItemAction(trigger: .singleTap) { [weak self] in
                self?.switchToApp(app: app)
            },
            ItemAction(trigger: .longTap) { [weak self] in
                self?.handleHalfLongPress(item: app)
            }
        ])
        item.killAppClosure = {[weak self] in
            self?.handleLongPress(item: app)
        }
        
        return item
    }
    
    public func switchToApp(app: DockItem) {
        let bundleIdentifier = app.bundleIdentifier
        if bundleIdentifier!.contains("file://") {
            NSWorkspace.shared.open(URL(fileURLWithPath: bundleIdentifier!.replacingOccurrences(of: "file://", with: "")))
        } else {
            NSWorkspace.shared.launchApplication(bundleIdentifier: bundleIdentifier!)
        }
        softReloadItems()

        // NB: if you can't open app which on another space, try to check mark
        // "When switching to an application, switch to a Space with open windows for the application"
        // in Mission control settings
    }
    
    //todo
    private func handleLongPress(item: DockItem) {
        if let pid = item.pid, let app = NSRunningApplication(processIdentifier: pid) {
            if !app.terminate() {
                app.forceTerminate()
            }
            hardReloadItems()
        }
    }
    
    private func handleHalfLongPress(item: DockItem) {
        // 独立预设的 Dock 由 MTMR Studio 管理，不走全局常驻列表
        guard presetApps == nil else { return }
        if let index = self.persistentAppIdentifiers.firstIndex(of: item.bundleIdentifier) {
            persistentAppIdentifiers.remove(at: index)
            hardReloadItems()
        } else {
            persistentAppIdentifiers.append(item.bundleIdentifier)
        }

        AppSettings.dockPersistentAppIds = persistentAppIdentifiers
    }
    
    private func launchedApplications() -> [DockItem] {
        runningAppsIdentifiers = []
        var returnable: [DockItem] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == NSApplication.ActivationPolicy.regular else { continue }
            guard let bundleIdentifier = app.bundleIdentifier else { continue }
            if let filter = self.filter,
                let name = app.localizedName,
                filter.numberOfMatches(in: name, options: [], range: NSRange(location: 0, length: name.count)) == 0 {
                continue
            }
            
            runningAppsIdentifiers.append(bundleIdentifier)

            let dockItem = DockItem(bundleIdentifier: bundleIdentifier, icon: app.icon ?? getIcon(forBundleIdentifier: bundleIdentifier), pid: app.processIdentifier)
            returnable.append(dockItem)
        }
        return returnable
    }

    public func getIcon(forBundleIdentifier bundleIdentifier: String? = nil, orPath path: String? = nil) -> NSImage {
        if let bundleIdentifier = bundleIdentifier, let appPath = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)?.path {
            return NSWorkspace.shared.icon(forFile: appPath)
        }

        if let path = path {
            return NSWorkspace.shared.icon(forFile: path)
        }

        let genericIcon = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns")
        return genericIcon ?? NSImage(size: .zero)
    }

    public func getDockPersistentAppsList() -> [DockItem] {
        var returnable: [DockItem] = []

        for bundleIdentifier in persistentAppIdentifiers {
            if !runningAppsIdentifiers.contains(bundleIdentifier) {
                let dockItem = DockItem(bundleIdentifier: bundleIdentifier, icon: getIcon(forBundleIdentifier: bundleIdentifier))
                returnable.append(dockItem)
            }
        }

        return returnable
    }
}

public class DockItem: NSObject {
    var bundleIdentifier: String!, icon: NSImage!, pid: Int32!

    convenience init(bundleIdentifier: String, icon: NSImage, pid: Int32? = nil) {
        self.init()
        self.bundleIdentifier = bundleIdentifier
        self.icon = icon
        self.pid = pid
    }
}

final class DockPassThroughOverlayView: NSView {
    override func hitTest(_: NSPoint) -> NSView? { nil }
}

class DockBarItem: CustomButtonTouchBarItem {
    let activeHighlightView = DockPassThroughOverlayView(frame: .zero)
    let dotView = DockPassThroughOverlayView(frame: .zero)
    let dockItem: DockItem
    let compactTrayMode: Bool
    private var compactSizeConstraintsInstalled = false
    fileprivate var killGestureRecognizer: LongPressGestureRecognizer!
    var killAppClosure: () -> Void = { }
    
    var isRunning = false {
        didSet {
            redrawDotView()
        }
    }
    
    var isFrontmost = false {
        didSet {
            redrawDotView()
        }
    }
    
    init(_ app: DockItem, compactTrayMode: Bool = false) {
        self.dockItem = app
        self.compactTrayMode = compactTrayMode
        super.init(identifier: .init(app.bundleIdentifier), title: "")
        activeHighlightView.wantsLayer = true
        activeHighlightView.layer?.cornerRadius = 6.5
        activeHighlightView.layer?.cornerCurve = .continuous
        activeHighlightView.layer?.backgroundColor = NSColor.clear.cgColor

        dotView.wantsLayer = true
        
        let iconSide: CGFloat = compactTrayMode ? AppScrubberTouchBarItem.trayIconSize : TouchBarMetrics.dockIcon
        image = app.icon
        image?.size = NSSize(width: iconSide, height: iconSide)

        killGestureRecognizer = LongPressGestureRecognizer(target: self, action: #selector(firePanGestureRecognizer))
        killGestureRecognizer.allowedTouchTypes = .direct
        killGestureRecognizer.delegate = self
        killGestureRecognizer.recognizeTimeout = 1.5
        killGestureRecognizer.minimumPressDuration = 1.5
        killGestureRecognizer.isEnabled = isRunning
        
        self.finishViewConfiguration = { [weak self] in
            guard let selfie = self else { return }
            if selfie.compactTrayMode {
                if !selfie.compactSizeConstraintsInstalled {
                    selfie.compactSizeConstraintsInstalled = true
                    selfie.view.translatesAutoresizingMaskIntoConstraints = false
                    NSLayoutConstraint.activate([
                        selfie.view.widthAnchor.constraint(equalToConstant: AppScrubberTouchBarItem.traySlotWidth),
                        selfie.view.heightAnchor.constraint(equalToConstant: AppScrubberTouchBarItem.trayHeight),
                    ])
                }
            }
            if selfie.activeHighlightView.superview !== selfie.view {
                selfie.view.addSubview(selfie.activeHighlightView, positioned: .below, relativeTo: nil)
            }
            if selfie.dotView.superview !== selfie.view {
                selfie.view.addSubview(selfie.dotView)
            }
            selfie.redrawDotView()
            if !selfie.view.gestureRecognizers.contains(where: { $0 === selfie.killGestureRecognizer }) {
                selfie.view.addGestureRecognizer(selfie.killGestureRecognizer)
            }
        }
    }
    
    func redrawDotView() {
        let slotW = compactTrayMode ? AppScrubberTouchBarItem.traySlotWidth : 36
        let slotH = compactTrayMode ? AppScrubberTouchBarItem.trayHeight : TouchBarMetrics.height

        // Subtle macOS Dock active-app frosted highlight behind the frontmost app icon
        activeHighlightView.frame = NSRect(x: 2.0, y: 2.0, width: slotW - 4.0, height: slotH - 4.0)
        activeHighlightView.layer?.backgroundColor = isFrontmost
            ? NSColor(white: 1.0, alpha: 0.16).cgColor
            : NSColor.clear.cgColor
        activeHighlightView.layer?.borderWidth = isFrontmost ? 0.5 : 0
        activeHighlightView.layer?.borderColor = isFrontmost
            ? NSColor(white: 1.0, alpha: 0.24).cgColor
            : NSColor.clear.cgColor

        // Authentic Apple macOS Dock circular dot underneath running apps
        let dotDiameter: CGFloat = isFrontmost ? 3.2 : 2.5
        dotView.layer?.cornerRadius = dotDiameter / 2.0
        dotView.layer?.backgroundColor = isRunning
            ? NSColor(white: 1.0, alpha: isFrontmost ? 0.98 : 0.78).cgColor
            : NSColor.clear.cgColor
        dotView.frame = NSRect(
            x: (slotW - dotDiameter) / 2.0,
            y: slotH - dotDiameter - 1.2,
            width: dotDiameter,
            height: dotDiameter
        )
    }
    
    @objc func firePanGestureRecognizer() {
        self.killAppClosure()
    }
    
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
