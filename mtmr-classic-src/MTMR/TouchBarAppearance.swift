import Cocoa

extension Notification.Name {
    static let mtmrStudioAppearanceChanged = Notification.Name("local.mtmr.studio.appearance-changed")
}

struct TouchBarWallpaperPreset: Equatable, Codable {
    let id: String
    let name: String
    let subtitle: String
}

/// Persistent Touch Bar Wallpaper, OLED Brightness, Dock-Capsule Spacing & Edge Quick-Key settings.
struct TouchBarAppearanceSettings: Equatable, Codable {
    var wallpaperID: String
    var wallpaperOpacity: Double
    var brightness: Double
    var customWallpaperVersion: Int
    var dockCapsuleSpacing: Double
    var quickEdgeAction: String
    var quickEdgeShortcutName: String
    var adaptBrowser: Bool
    var adaptFinder: Bool
    var adaptVideo: Bool
    var preventTouchBarSleep: Bool

    static let validEdgeActions: Set<String> = [
        "show-desktop", "hide-front-app", "mission-control", "switch-previous", "custom-shortcut", "hidden"
    ]

    static let `default` = TouchBarAppearanceSettings(
        wallpaperID: "pure-oled",
        wallpaperOpacity: 0.58,
        brightness: 1.0,
        customWallpaperVersion: 0,
        dockCapsuleSpacing: 3.0,
        quickEdgeAction: "hidden",
        quickEdgeShortcutName: "",
        adaptBrowser: false,
        adaptFinder: false,
        adaptVideo: false,
        preventTouchBarSleep: true
    )

    enum CodingKeys: String, CodingKey {
        case wallpaperID, wallpaperOpacity, brightness, customWallpaperVersion, dockCapsuleSpacing, quickEdgeAction, quickEdgeShortcutName, adaptBrowser, adaptFinder, adaptVideo, preventTouchBarSleep
    }

    init(
        wallpaperID: String,
        wallpaperOpacity: Double,
        brightness: Double,
        customWallpaperVersion: Int,
        dockCapsuleSpacing: Double = 3.0,
        quickEdgeAction: String = "hidden",
        quickEdgeShortcutName: String = "",
        adaptBrowser: Bool = false,
        adaptFinder: Bool = false,
        adaptVideo: Bool = false,
        preventTouchBarSleep: Bool = true
    ) {
        self.wallpaperID = wallpaperID
        self.wallpaperOpacity = wallpaperOpacity
        self.brightness = brightness
        self.customWallpaperVersion = customWallpaperVersion
        self.dockCapsuleSpacing = dockCapsuleSpacing
        self.quickEdgeAction = quickEdgeAction
        self.quickEdgeShortcutName = quickEdgeShortcutName
        self.adaptBrowser = adaptBrowser
        self.adaptFinder = adaptFinder
        self.adaptVideo = adaptVideo
        self.preventTouchBarSleep = preventTouchBarSleep
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wallpaperID = try c.decodeIfPresent(String.self, forKey: .wallpaperID) ?? "pure-oled"
        wallpaperOpacity = try c.decodeIfPresent(Double.self, forKey: .wallpaperOpacity) ?? 0.58
        brightness = try c.decodeIfPresent(Double.self, forKey: .brightness) ?? 1.0
        customWallpaperVersion = try c.decodeIfPresent(Int.self, forKey: .customWallpaperVersion) ?? 0
        dockCapsuleSpacing = try c.decodeIfPresent(Double.self, forKey: .dockCapsuleSpacing) ?? 3.0
        quickEdgeAction = try c.decodeIfPresent(String.self, forKey: .quickEdgeAction) ?? "hidden"
        quickEdgeShortcutName = try c.decodeIfPresent(String.self, forKey: .quickEdgeShortcutName) ?? ""
        adaptBrowser = try c.decodeIfPresent(Bool.self, forKey: .adaptBrowser) ?? false
        adaptFinder = try c.decodeIfPresent(Bool.self, forKey: .adaptFinder) ?? false
        adaptVideo = try c.decodeIfPresent(Bool.self, forKey: .adaptVideo) ?? false
        preventTouchBarSleep = try c.decodeIfPresent(Bool.self, forKey: .preventTouchBarSleep) ?? true
    }

    static let presets: [TouchBarWallpaperPreset] = [
        TouchBarWallpaperPreset(id: "pure-oled", name: "纯粹 OLED 黑", subtitle: "经典纯黑零光晕"),
        TouchBarWallpaperPreset(id: "aurora-flow", name: "极光流光", subtitle: "蓝青紫深邃北极光带"),
        TouchBarWallpaperPreset(id: "sunset-cyber", name: "落日霓虹", subtitle: "暖橙洋红紫赛博霞光"),
        TouchBarWallpaperPreset(id: "midnight-ocean", name: "午夜星海", subtitle: "深海靛蓝与微光星点"),
        TouchBarWallpaperPreset(id: "sakura-mist", name: "樱雾微光", subtitle: "柔粉紫雾搭配原生图标"),
        TouchBarWallpaperPreset(id: "matrix-grid", name: "极客星轨", subtitle: "深钛微网格与微光脉冲"),
    ]

    static var settingsURL: URL {
        URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("appearance-settings.json")
    }

    static var customWallpaperURL: URL {
        URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("touchbar-wallpaper.jpg")
    }

    static func normalized(_ raw: TouchBarAppearanceSettings) -> TouchBarAppearanceSettings {
        let validIDs = Set(presets.map(\.id) + ["custom"])
        return TouchBarAppearanceSettings(
            wallpaperID: validIDs.contains(raw.wallpaperID) ? raw.wallpaperID : "pure-oled",
            wallpaperOpacity: min(1.0, max(0.12, raw.wallpaperOpacity)),
            brightness: min(1.0, max(0.15, raw.brightness)),
            customWallpaperVersion: max(0, raw.customWallpaperVersion),
            dockCapsuleSpacing: min(16.0, max(0.0, raw.dockCapsuleSpacing)),
            quickEdgeAction: validEdgeActions.contains(raw.quickEdgeAction) ? raw.quickEdgeAction : "hidden",
            quickEdgeShortcutName: raw.quickEdgeShortcutName.trimmingCharacters(in: .whitespacesAndNewlines),
            adaptBrowser: raw.adaptBrowser,
            adaptFinder: raw.adaptFinder,
            adaptVideo: raw.adaptVideo,
            preventTouchBarSleep: raw.preventTouchBarSleep
        )
    }

    static func load(from url: URL = settingsURL) -> TouchBarAppearanceSettings {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(TouchBarAppearanceSettings.self, from: data) else {
            return .default
        }
        return normalized(decoded)
    }
}

/// Broadcasts Touch Bar wallpaper & OLED brightness updates to all active Touch Bar surfaces with zero restart.
final class TouchBarAppearanceManager {
    static let shared = TouchBarAppearanceManager()

    private(set) var settings: TouchBarAppearanceSettings = TouchBarAppearanceSettings.load()
    private(set) var customWallpaperImage: NSImage?
    private var lastLoadedCustomVersion: Int = -1
    private var observers: [UUID: (TouchBarAppearanceSettings) -> Void] = [:]

    private init() {
        loadCustomImageIfNeeded(force: true)
        DistributedNotificationCenter.default().addObserver(
            forName: .mtmrStudioAppearanceChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reloadFromDisk()
        }
    }

    @discardableResult
    func observe(_ handler: @escaping (TouchBarAppearanceSettings) -> Void) -> UUID {
        let token = UUID()
        observers[token] = handler
        handler(settings)
        return token
    }

    func removeObserver(_ token: UUID) {
        observers.removeValue(forKey: token)
    }

    func reloadFromDisk(url: URL = TouchBarAppearanceSettings.settingsURL) {
        let next = TouchBarAppearanceSettings.load(from: url)
        let customChanged = next.customWallpaperVersion != lastLoadedCustomVersion || (next.wallpaperID == "custom" && customWallpaperImage == nil)
        settings = next
        if customChanged {
            loadCustomImageIfNeeded(force: true)
        }
        observers.values.forEach { $0(next) }
    }

    func applyForTesting(_ next: TouchBarAppearanceSettings, customImage: NSImage? = nil) {
        settings = TouchBarAppearanceSettings.normalized(next)
        if let customImage {
            customWallpaperImage = customImage
        }
        observers.values.forEach { $0(settings) }
    }

    private func loadCustomImageIfNeeded(force: Bool) {
        guard force || settings.customWallpaperVersion != lastLoadedCustomVersion else { return }
        lastLoadedCustomVersion = settings.customWallpaperVersion
        let path = TouchBarAppearanceSettings.customWallpaperURL.path
        if FileManager.default.fileExists(atPath: path), let img = NSImage(contentsOfFile: path) {
            customWallpaperImage = img
        } else {
            customWallpaperImage = nil
        }
    }
}

/// Bottom-most 1004×30 pt Touch Bar wallpaper canvas. Never intercepts touches (`hitTest -> nil`).
/// Renders once into an offscreen cached bitmap per (wallpaperID, opacity, version, size) so layout updates cost ~0 CPU.
final class TouchBarWallpaperView: NSView {
    private struct CacheKey: Equatable {
        let id: String
        let opacityBucket: Int
        let customVersion: Int
        let width: Int
        let height: Int
    }

    private var observerToken: UUID?
    private(set) var currentSettings: TouchBarAppearanceSettings = TouchBarAppearanceManager.shared.settings
    private var cachedKey: CacheKey?
    private var cachedImage: NSImage?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        observerToken = TouchBarAppearanceManager.shared.observe { [weak self] next in
            guard let self else { return }
            let visualChanged = self.currentSettings.wallpaperID != next.wallpaperID
                || abs(self.currentSettings.wallpaperOpacity - next.wallpaperOpacity) > 0.004
                || self.currentSettings.customWallpaperVersion != next.customWallpaperVersion
            self.currentSettings = next
            if visualChanged {
                self.cachedKey = nil
                self.cachedImage = nil
                self.needsDisplay = true
            }
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observerToken {
            TouchBarAppearanceManager.shared.removeObserver(observerToken)
        }
    }

    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        guard b.width > 0 && b.height > 0 else { return }

        let id = currentSettings.wallpaperID
        if id == "pure-oled" {
            NSColor.black.setFill()
            dirtyRect.fill()
            return
        }

        let key = CacheKey(
            id: id,
            opacityBucket: Int((currentSettings.wallpaperOpacity * 100.0).rounded()),
            customVersion: currentSettings.customWallpaperVersion,
            width: Int(b.width.rounded()),
            height: Int(b.height.rounded())
        )
        if cachedKey != key || cachedImage == nil {
            cachedKey = key
            cachedImage = renderWallpaperBitmap(size: b.size, id: id, opacity: CGFloat(currentSettings.wallpaperOpacity))
        }
        if let img = cachedImage {
            img.draw(in: b, from: .zero, operation: .copy, fraction: 1.0)
        }
    }

    private func renderWallpaperBitmap(size: NSSize, id: String, opacity: CGFloat) -> NSImage {
        let b = NSRect(origin: .zero, size: size)
        let img = NSImage(size: size)
        img.lockFocus()
        defer { img.unlockFocus() }

        NSColor.black.setFill()
        b.fill()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(opacity)

        switch id {
        case "aurora-flow":
            drawHorizontalGradient(
                in: b,
                colors: [
                    NSColor(calibratedRed: 0.04, green: 0.14, blue: 0.28, alpha: 1),
                    NSColor(calibratedRed: 0.06, green: 0.44, blue: 0.48, alpha: 1),
                    NSColor(calibratedRed: 0.22, green: 0.24, blue: 0.62, alpha: 1),
                    NSColor(calibratedRed: 0.42, green: 0.18, blue: 0.56, alpha: 1),
                    NSColor(calibratedRed: 0.05, green: 0.18, blue: 0.34, alpha: 1),
                ]
            )
            drawSoftGlow(center: NSPoint(x: b.width * 0.28, y: b.height * 0.65), radius: 130, color: NSColor(calibratedRed: 0.18, green: 0.92, blue: 0.84, alpha: 0.32))
            drawSoftGlow(center: NSPoint(x: b.width * 0.72, y: b.height * 0.45), radius: 140, color: NSColor(calibratedRed: 0.58, green: 0.35, blue: 1.0, alpha: 0.30))

        case "sunset-cyber":
            drawHorizontalGradient(
                in: b,
                colors: [
                    NSColor(calibratedRed: 0.16, green: 0.06, blue: 0.26, alpha: 1),
                    NSColor(calibratedRed: 0.60, green: 0.14, blue: 0.38, alpha: 1),
                    NSColor(calibratedRed: 0.92, green: 0.36, blue: 0.28, alpha: 1),
                    NSColor(calibratedRed: 0.96, green: 0.60, blue: 0.20, alpha: 1),
                    NSColor(calibratedRed: 0.34, green: 0.10, blue: 0.44, alpha: 1),
                ]
            )
            drawSoftGlow(center: NSPoint(x: b.width * 0.52, y: b.height * 0.35), radius: 150, color: NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.32, alpha: 0.28))

        case "midnight-ocean":
            drawHorizontalGradient(
                in: b,
                colors: [
                    NSColor(calibratedRed: 0.03, green: 0.09, blue: 0.22, alpha: 1),
                    NSColor(calibratedRed: 0.06, green: 0.24, blue: 0.44, alpha: 1),
                    NSColor(calibratedRed: 0.09, green: 0.34, blue: 0.42, alpha: 1),
                    NSColor(calibratedRed: 0.04, green: 0.12, blue: 0.28, alpha: 1),
                ]
            )
            // Subtle crisp star glints
            let stars: [(CGFloat, CGFloat, CGFloat)] = [
                (0.08, 0.72, 1.3), (0.16, 0.34, 1.0), (0.24, 0.78, 1.4), (0.37, 0.28, 1.1),
                (0.49, 0.74, 1.5), (0.61, 0.38, 1.0), (0.74, 0.76, 1.3), (0.85, 0.30, 1.2), (0.93, 0.68, 1.1),
            ]
            NSColor(white: 1.0, alpha: 0.65).setFill()
            for (rx, ry, r) in stars {
                NSBezierPath(ovalIn: NSRect(x: b.width * rx - r, y: b.height * ry - r, width: r * 2, height: r * 2)).fill()
            }

        case "sakura-mist":
            drawHorizontalGradient(
                in: b,
                colors: [
                    NSColor(calibratedRed: 0.16, green: 0.08, blue: 0.18, alpha: 1),
                    NSColor(calibratedRed: 0.48, green: 0.20, blue: 0.34, alpha: 1),
                    NSColor(calibratedRed: 0.82, green: 0.44, blue: 0.56, alpha: 1),
                    NSColor(calibratedRed: 0.44, green: 0.24, blue: 0.42, alpha: 1),
                    NSColor(calibratedRed: 0.14, green: 0.08, blue: 0.18, alpha: 1),
                ]
            )
            drawSoftGlow(center: NSPoint(x: b.width * 0.50, y: b.height * 0.55), radius: 160, color: NSColor(calibratedRed: 1.0, green: 0.68, blue: 0.78, alpha: 0.26))

        case "matrix-grid":
            drawHorizontalGradient(
                in: b,
                colors: [
                    NSColor(calibratedRed: 0.05, green: 0.08, blue: 0.09, alpha: 1),
                    NSColor(calibratedRed: 0.07, green: 0.15, blue: 0.14, alpha: 1),
                    NSColor(calibratedRed: 0.05, green: 0.09, blue: 0.12, alpha: 1),
                ]
            )
            NSColor(calibratedRed: 0.24, green: 0.90, blue: 0.68, alpha: 0.18).setStroke()
            let grid = NSBezierPath()
            grid.lineWidth = 0.5
            var gx: CGFloat = 12
            while gx < b.width {
                grid.move(to: NSPoint(x: gx, y: 0))
                grid.line(to: NSPoint(x: gx, y: b.height))
                gx += 22
            }
            for gy in [7.5, 15.0, 22.5] as [CGFloat] {
                grid.move(to: NSPoint(x: 0, y: gy))
                grid.line(to: NSPoint(x: b.width, y: gy))
            }
            grid.stroke()
            drawSoftGlow(center: NSPoint(x: b.width * 0.5, y: b.height * 0.5), radius: 160, color: NSColor(calibratedRed: 0.20, green: 0.92, blue: 0.68, alpha: 0.22))

        case "custom":
            if let img = TouchBarAppearanceManager.shared.customWallpaperImage {
                drawAspectFill(image: img, in: b)
            } else {
                drawHorizontalGradient(
                    in: b,
                    colors: [
                        NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.24, alpha: 1),
                        NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.36, alpha: 1),
                    ]
                )
            }

        default:
            break
        }

        NSGraphicsContext.restoreGraphicsState()

        // Gentle OLED darkening layer so white Touch Bar glyphs & glass trays always pop crisply
        NSColor(white: 0.0, alpha: 0.22).setFill()
        b.fill()
        return img
    }

    private func drawHorizontalGradient(in rect: NSRect, colors: [NSColor]) {
        guard let grad = NSGradient(colors: colors) else { return }
        grad.draw(in: rect, angle: 0)
    }

    private func drawSoftGlow(center: NSPoint, radius: CGFloat, color: NSColor) {
        guard let grad = NSGradient(starting: color, ending: color.withAlphaComponent(0)) else { return }
        let glowRect = NSRect(x: center.x - radius, y: center.y - radius * 0.25, width: radius * 2, height: radius * 0.5)
        grad.draw(in: NSBezierPath(ovalIn: glowRect), relativeCenterPosition: .zero)
    }

    private func drawAspectFill(image: NSImage, in rect: NSRect) {
        let imgSize = image.size
        guard imgSize.width > 0 && imgSize.height > 0 else { return }
        let scale = max(rect.width / imgSize.width, rect.height / imgSize.height)
        let drawW = imgSize.width * scale
        let drawH = imgSize.height * scale
        let drawRect = NSRect(
            x: rect.midX - drawW / 2,
            y: rect.midY - drawH / 2,
            width: drawW,
            height: drawH
        )
        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    }
}

/// Top-most OLED hardware brightness dimmer overlay (`alpha = 1.0 - brightness`, safely clamped to [0.15, 1.0]).
/// On an OLED Touch Bar, overlaying pure black linearly lowers real pixel light emission across every widget.
/// Never intercepts touches (`hitTest -> nil`).
final class TouchBarBrightnessOverlayView: NSView {
    private var observerToken: UUID?
    private(set) var currentBrightness: Double = TouchBarAppearanceManager.shared.settings.brightness

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        observerToken = TouchBarAppearanceManager.shared.observe { [weak self] next in
            self?.applyBrightness(next.brightness)
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let observerToken {
            TouchBarAppearanceManager.shared.removeObserver(observerToken)
        }
    }

    override func hitTest(_: NSPoint) -> NSView? { nil }

    func applyBrightness(_ value: Double) {
        let clamped = min(1.0, max(0.15, value))
        currentBrightness = clamped
        let dimAlpha = CGFloat(1.0 - clamped)
        isHidden = dimAlpha < 0.005
        layer?.backgroundColor = NSColor(white: 0.0, alpha: dimAlpha).cgColor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dimAlpha = CGFloat(1.0 - currentBrightness)
        guard dimAlpha >= 0.005 else { return }
        NSColor(white: 0.0, alpha: dimAlpha).setFill()
        dirtyRect.fill()
    }
}

/// Sleek Windows-taskbar-style rightmost edge quick-return key (next to the Display-Sleep key).
/// Customizable action via Studio: Show Desktop (default), Hide Front App, Mission Control, Switch Previous App, or Hidden.
final class QuickDesktopTouchBarItem: NSCustomTouchBarItem {
    static let keyWidth: CGFloat = 34
    static let keyHeight: CGFloat = 26

    private let containerView = NSView()
    private let keyView = QuickDesktopEdgeView()
    private var widthConstraint: NSLayoutConstraint!
    private var appearanceToken: UUID?
    private var workspaceToken: NSObjectProtocol?
    private var previousAppBundleID: String?
    private var currentFrontBundleID: String?
    private var lastClearedAppPIDs: [pid_t] = []
    private(set) var actionMode: String = TouchBarAppearanceManager.shared.settings.quickEdgeAction

    var actionHandlerForTesting: ((String) -> Void)?
    var onSlideDrawerBegin: ((CGFloat) -> Void)?
    var onSlideDrawerMove: ((CGFloat) -> Void)?
    var onSlideDrawerEnd: ((CGFloat) -> Void)?
    var onSlideDrawerCancel: (() -> Void)?

    override init(identifier: NSTouchBarItem.Identifier) {
        super.init(identifier: identifier)

        currentFrontBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        workspaceToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bid = app.bundleIdentifier,
                  bid != self.currentFrontBundleID else { return }
            self.previousAppBundleID = self.currentFrontBundleID
            self.currentFrontBundleID = bid
        }

        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.setContentHuggingPriority(.required, for: .horizontal)
        containerView.setContentCompressionResistancePriority(.required, for: .horizontal)

        keyView.translatesAutoresizingMaskIntoConstraints = false
        keyView.onTap = { [weak self] in
            self?.triggerAction()
        }
        keyView.onSlideDrawerBegin = { [weak self] normX in
            self?.onSlideDrawerBegin?(normX)
        }
        keyView.onSlideDrawerMove = { [weak self] normX in
            self?.onSlideDrawerMove?(normX)
        }
        keyView.onSlideDrawerEnd = { [weak self] normX in
            self?.onSlideDrawerEnd?(normX)
        }
        keyView.onSlideDrawerCancel = { [weak self] in
            self?.onSlideDrawerCancel?()
        }

        containerView.addSubview(keyView)
        widthConstraint = containerView.widthAnchor.constraint(equalToConstant: Self.keyWidth)
        NSLayoutConstraint.activate([
            widthConstraint,
            containerView.heightAnchor.constraint(equalToConstant: Self.keyHeight),
            keyView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            keyView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            keyView.topAnchor.constraint(equalTo: containerView.topAnchor),
            keyView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
        ])
        view = containerView

        appearanceToken = TouchBarAppearanceManager.shared.observe { [weak self] next in
            self?.applyActionMode(next.quickEdgeAction)
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let appearanceToken { TouchBarAppearanceManager.shared.removeObserver(appearanceToken) }
        if let workspaceToken { NSWorkspace.shared.notificationCenter.removeObserver(workspaceToken) }
    }

    func applyActionMode(_ mode: String) {
        actionMode = mode
        let hidden = (mode == "hidden")
        containerView.isHidden = hidden
        widthConstraint.constant = hidden ? 0 : Self.keyWidth
        keyView.mode = mode
        containerView.needsLayout = true
        containerView.superview?.needsLayout = true
    }

    func triggerAction() {
        HapticFeedback.instance.tap(type: .click)
        if let actionHandlerForTesting {
            actionHandlerForTesting(actionMode)
            return
        }
        switch actionMode {
        case "hide-front-app":
            if let front = NSWorkspace.shared.frontmostApplication,
               front.bundleIdentifier != "com.apple.finder",
               front.bundleIdentifier != Bundle.main.bundleIdentifier,
               front.hide() {
                return
            }
            performCleanDesktopToggle()
        case "mission-control":
            Self.sendCoreDockNotification("com.apple.expose.awake")
        case "switch-previous":
            if let bid = previousAppBundleID,
               let target = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
                target.activate(options: [.activateIgnoringOtherApps])
            } else {
                NSWorkspace.shared.frontmostApplication?.hide()
            }
        case "custom-shortcut":
            let name = TouchBarAppearanceManager.shared.settings.quickEdgeShortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                performCleanDesktopToggle()
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                proc.arguments = ["run", name]
                try? proc.run()
            }
        case "show-desktop":
            // Pure non-modal Show Desktop: hides visible app windows cleanly WITHOUT entering macOS Exposé modal mode
            // (which previously froze Touch Bar button interaction!). Never affects the Dock or TouchBar OS.
            performCleanDesktopToggle()
        default:
            break
        }
    }

    /// Clears the main screen to reveal the Desktop wallpaper without entering Exposé modal state.
    /// Tapping again when the desktop is already clear restores the previously hidden apps.
    private func performCleanDesktopToggle() {
        let excludedBundleIDs: Set<String> = [
            "com.apple.finder",
            "app.mtmr.studio.activities.engine",
            Bundle.main.bundleIdentifier ?? "",
        ]
        let visibleRegularApps = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular, !app.isHidden, !app.isTerminated else { return false }
            let bid = app.bundleIdentifier ?? ""
            return !excludedBundleIDs.contains(bid)
        }

        if !visibleRegularApps.isEmpty {
            lastClearedAppPIDs = visibleRegularApps.map(\.processIdentifier)
            for app in visibleRegularApps {
                app.hide()
            }
            if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
                finder.activate(options: [])
            }
        } else if !lastClearedAppPIDs.isEmpty {
            let pidsToRestore = lastClearedAppPIDs
            lastClearedAppPIDs = []
            for pid in pidsToRestore {
                NSRunningApplication(processIdentifier: pid)?.unhide()
            }
            if let firstPID = pidsToRestore.first {
                NSRunningApplication(processIdentifier: firstPID)?.activate(options: [.activateIgnoringOtherApps])
            }
        }
    }

    private static func sendCoreDockNotification(_ name: String) {
        typealias CoreDockFn = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Void
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY),
              let sym = dlsym(handle, "CoreDockSendNotification") else {
            return
        }
        let fn = unsafeBitCast(sym, to: CoreDockFn.self)
        fn(name as CFString, nil)
    }
}

/// Disables Apple's automatic 60s Touch Bar dimming / 75s blackout while the main Mac display is awake.
/// Automatically pauses when the Mac display sleeps so system display sleep works normally,
/// and never resets HIDIdleTime so Touch Bar Desktop Pet idle detection remains unaffected.
final class TouchBarKeepAwakeManager {
    static let shared = TouchBarKeepAwakeManager()

    private typealias DFRSetStatusFn = @convention(c) (Int32) -> Void
    private typealias DFRSetDimmingStepFn = @convention(c) (Int32) -> Void
    private typealias DFRGetStatusFn = @convention(c) () -> Int32

    private var timer: Timer?
    private var isStarted = false
    private var isMainScreenAsleep = false
    private var appearanceToken: UUID?
    private var sleepTokens: [NSObjectProtocol] = []

    private lazy var dfrHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)
    }()
    private lazy var setStatusFn: DFRSetStatusFn? = {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRSetStatus") else { return nil }
        return unsafeBitCast(sym, to: DFRSetStatusFn.self)
    }()
    private lazy var setDimmingStepFn: DFRSetDimmingStepFn? = {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRSetDimmingStep") else { return nil }
        return unsafeBitCast(sym, to: DFRSetDimmingStepFn.self)
    }()
    private lazy var getStatusFn: DFRGetStatusFn? = {
        guard let h = dfrHandle, let sym = dlsym(h, "DFRGetStatus") else { return nil }
        return unsafeBitCast(sym, to: DFRGetStatusFn.self)
    }()

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true

        let nc = NSWorkspace.shared.notificationCenter
        sleepTokens.append(nc.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isMainScreenAsleep = true
        })
        sleepTokens.append(nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isMainScreenAsleep = true
        })
        sleepTokens.append(nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isMainScreenAsleep = false
            self?.keepAwakeTick()
        })
        sleepTokens.append(nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isMainScreenAsleep = false
            self?.keepAwakeTick()
        })

        appearanceToken = TouchBarAppearanceManager.shared.observe { [weak self] next in
            if next.preventTouchBarSleep {
                self?.startTimerIfNeeded()
                self?.keepAwakeTick()
            } else {
                self?.timer?.invalidate()
                self?.timer = nil
            }
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        // Fire every 20s (well before Apple's 60s dim & 75s blackout thresholds)
        let t = Timer(timeInterval: 20.0, repeats: true) { [weak self] _ in
            self?.keepAwakeTick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func keepAwakeTick() {
        guard TouchBarAppearanceManager.shared.settings.preventTouchBarSleep else { return }
        guard !isMainScreenAsleep, CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        setDimmingStepFn?(0)
        setStatusFn?(1)
    }
}

private final class QuickEdgeDirectTouchRecognizer: NSGestureRecognizer, NSGestureRecognizerDelegate {
    var onTap: (() -> Void)?
    var onSlideDrawerBegin: ((CGFloat) -> Void)?
    var onSlideDrawerMove: ((CGFloat) -> Void)?
    var onSlideDrawerEnd: ((CGFloat) -> Void)?
    var onSlideDrawerCancel: (() -> Void)?

    private var startLocalX: CGFloat = 0
    private var startNormX: CGFloat = 1.0
    private var lastNormX: CGFloat = 1.0
    private var activeSingleTouch = false
    private var drawerActive = false
    private var holdTimer: Timer?
    private var lastTapTime: CFAbsoluteTime = 0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = .direct
        delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        holdTimer?.invalidate()
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        return true
    }

    override func reset() {
        super.reset()
        holdTimer?.invalidate()
        holdTimer = nil
        activeSingleTouch = false
    }

    private func activateDrawerIfNeeded(normX: CGFloat) {
        guard !drawerActive else { return }
        holdTimer?.invalidate()
        holdTimer = nil
        drawerActive = true
        HapticFeedback.instance.tap(type: .weak)
        DispatchQueue.main.async { [weak self] in
            self?.onSlideDrawerBegin?(normX)
        }
    }

    override func touchesBegan(with event: NSEvent) {
        super.touchesBegan(with: event)
        guard let view else { return }
        let active = event.touches(matching: .any, in: view).filter {
            $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
        }
        guard active.count == 1, let touch = active.first else {
            holdTimer?.invalidate()
            holdTimer = nil
            activeSingleTouch = false
            return
        }
        activeSingleTouch = true
        drawerActive = false
        startLocalX = touch.location(in: view).x
        startNormX = touch.normalizedPosition.x
        lastNormX = startNormX
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.34, repeats: false) { [weak self] _ in
            guard let self, self.activeSingleTouch else { return }
            self.activateDrawerIfNeeded(normX: self.lastNormX)
        }
    }

    override func touchesMoved(with event: NSEvent) {
        super.touchesMoved(with: event)
        guard let view, activeSingleTouch else { return }
        guard let touch = event.touches(matching: .moved, in: view).first
                ?? event.touches(matching: .any, in: view).first else { return }
        let nx = touch.normalizedPosition.x
        lastNormX = nx
        if !drawerActive {
            if (startNormX - nx) > 0.026 {
                activateDrawerIfNeeded(normX: nx)
            }
        } else {
            onSlideDrawerMove?(nx)
        }
    }

    override func touchesEnded(with event: NSEvent) {
        super.touchesEnded(with: event)
        holdTimer?.invalidate()
        holdTimer = nil
        let wasActive = activeSingleTouch
        activeSingleTouch = false
        guard wasActive else { return }

        let endedTouch = view.flatMap { event.touches(matching: .ended, in: $0).first }
        let nx = endedTouch?.normalizedPosition.x ?? lastNormX
        if drawerActive {
            drawerActive = false
            DispatchQueue.main.async { [weak self] in
                self?.onSlideDrawerEnd?(nx)
            }
            return
        }
        if let view, let endX = endedTouch?.location(in: view).x, abs(endX - startLocalX) > 18.0 {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastTapTime >= 0.08 else { return }
        lastTapTime = now
        DispatchQueue.main.async { [weak self] in
            self?.onTap?()
        }
    }

    override func touchesCancelled(with event: NSEvent) {
        super.touchesCancelled(with: event)
        holdTimer?.invalidate()
        holdTimer = nil
        activeSingleTouch = false
        if drawerActive {
            drawerActive = false
            DispatchQueue.main.async { [weak self] in
                self?.onSlideDrawerCancel?()
            }
        }
    }
}

private final class QuickDesktopEdgeView: NSView {
    var mode: String = "show-desktop" {
        didSet { needsDisplay = true }
    }
    var onTap: (() -> Void)? {
        didSet { touchRecognizer.onTap = onTap }
    }
    var onSlideDrawerBegin: ((CGFloat) -> Void)? {
        didSet { touchRecognizer.onSlideDrawerBegin = onSlideDrawerBegin }
    }
    var onSlideDrawerMove: ((CGFloat) -> Void)? {
        didSet { touchRecognizer.onSlideDrawerMove = onSlideDrawerMove }
    }
    var onSlideDrawerEnd: ((CGFloat) -> Void)? {
        didSet { touchRecognizer.onSlideDrawerEnd = onSlideDrawerEnd }
    }
    var onSlideDrawerCancel: (() -> Void)? {
        didSet { touchRecognizer.onSlideDrawerCancel = onSlideDrawerCancel }
    }

    private let touchRecognizer = QuickEdgeDirectTouchRecognizer(target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        allowedTouchTypes = .direct
        layer?.backgroundColor = NSColor.clear.cgColor
        addGestureRecognizer(touchRecognizer)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with _: NSEvent) {
        onTap?()
    }

    override func draw(_ dirtyRect: NSRect) {
        // Subtle Windows-taskbar-inspired edge divider + centered crisp desktop-return frame
        NSColor(white: 1.0, alpha: 0.24).setFill()
        NSRect(x: 2.0, y: 5, width: 1.0, height: bounds.height - 10).fill()

        let boxW: CGFloat = 15.0
        let boxH: CGFloat = 12.0
        let box = NSRect(x: 3.0 + (bounds.width - 3.0 - boxW) / 2.0, y: (bounds.height - boxH) / 2.0, width: boxW, height: boxH)
        let path = NSBezierPath(roundedRect: box, xRadius: 2.4, yRadius: 2.4)
        NSColor(white: 1.0, alpha: 0.88).setStroke()
        path.lineWidth = 1.25
        path.stroke()

        // Inner desktop dock line accent
        NSColor(white: 1.0, alpha: 0.65).setFill()
        NSRect(x: box.minX + 3.0, y: box.minY + 2.0, width: box.width - 6.0, height: 1.5).fill()
    }
}

/// Secondary Slide-to-Switch App Drawer popped immediately by holding & sliding left from the rightmost edge key.
struct QuickDrawerAppEntry: Equatable {
    let bundleIdentifier: String
    let displayName: String
    let icon: NSImage?

    static func == (lhs: QuickDrawerAppEntry, rhs: QuickDrawerAppEntry) -> Bool {
        lhs.bundleIdentifier == rhs.bundleIdentifier && lhs.displayName == rhs.displayName
    }
}

final class QuickAppSlideDrawerView: NSView {
    static let labelZoneWidth: CGFloat = 132
    static let cancelZoneWidth: CGFloat = 46

    private(set) var entries: [QuickDrawerAppEntry] = []
    private(set) var highlightedIndex: Int?
    var onSelectApp: ((String) -> Void)?
    var onCancel: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        allowedTouchTypes = .direct
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setEntries(_ newEntries: [QuickDrawerAppEntry]) {
        entries = Array(newEntries.prefix(15))
        highlightedIndex = nil
        needsDisplay = true
    }

    func slotRect(for index: Int) -> NSRect {
        guard !entries.isEmpty, index >= 0, index < entries.count else { return .zero }
        let startX = Self.labelZoneWidth + 8
        let usableW = max(120, bounds.width - startX - Self.cancelZoneWidth - 8)
        let slotW = min(54.0, usableW / CGFloat(entries.count))
        let totalW = slotW * CGFloat(entries.count)
        let originX = startX + (usableW - totalW) / 2.0
        return NSRect(x: originX + CGFloat(index) * slotW, y: 1, width: slotW, height: bounds.height - 2)
    }

    func indexForX(_ x: CGFloat) -> Int? {
        guard x < bounds.width - Self.cancelZoneWidth else { return nil }
        guard !entries.isEmpty else { return nil }
        for i in 0..<entries.count {
            if slotRect(for: i).contains(NSPoint(x: x, y: bounds.midY)) {
                return i
            }
        }
        return nil
    }

    func updateSelection(normalizedX: CGFloat) {
        let x = min(bounds.width, max(0, normalizedX * bounds.width))
        let next = indexForX(x)
        if next != highlightedIndex {
            highlightedIndex = next
            if next != nil {
                HapticFeedback.instance.tap(type: .weak)
            }
            needsDisplay = true
        }
    }

    @discardableResult
    func commitSelection(normalizedX: CGFloat) -> String? {
        let x = min(bounds.width, max(0, normalizedX * bounds.width))
        let chosen = indexForX(x) ?? highlightedIndex
        highlightedIndex = nil
        needsDisplay = true
        guard x < bounds.width - Self.cancelZoneWidth,
              let idx = chosen,
              entries.indices.contains(idx) else {
            onCancel?()
            return nil
        }
        let bid = entries[idx].bundleIdentifier
        HapticFeedback.instance.tap(type: .click)
        onSelectApp?(bid)
        return bid
    }

    override func touchesBegan(with event: NSEvent) {
        guard let t = event.touches(matching: .began, in: self).first else { return }
        updateSelection(normalizedX: t.normalizedPosition.x)
    }

    override func touchesMoved(with event: NSEvent) {
        guard let t = event.touches(matching: .moved, in: self).first else { return }
        updateSelection(normalizedX: t.normalizedPosition.x)
    }

    override func touchesEnded(with event: NSEvent) {
        guard let t = event.touches(matching: .ended, in: self).first else {
            onCancel?()
            return
        }
        commitSelection(normalizedX: t.normalizedPosition.x)
    }

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let normX = bounds.width > 0 ? loc.x / bounds.width : 1.0
        commitSelection(normalizedX: normX)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()

        // Left dynamic status pill showing currently hovered app name
        let labelRect = NSRect(x: 6, y: 3, width: Self.labelZoneWidth - 10, height: bounds.height - 6)
        let isHovering = highlightedIndex != nil
        let labelPath = NSBezierPath(roundedRect: labelRect, xRadius: 12, yRadius: 12)
        (isHovering
            ? NSColor(calibratedRed: 0.08, green: 0.48, blue: 0.98, alpha: 0.42)
            : NSColor(white: 1.0, alpha: 0.10)).setFill()
        labelPath.fill()
        NSColor(white: 1.0, alpha: isHovering ? 0.42 : 0.18).setStroke()
        labelPath.lineWidth = 0.5
        labelPath.stroke()

        let text: String
        if let idx = highlightedIndex, entries.indices.contains(idx) {
            text = "切换 · \(entries[idx].displayName)"
        } else {
            text = "◀ 左滑选应用"
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let ns = NSString(string: text)
        let sz = ns.size(withAttributes: attrs)
        ns.draw(
            in: NSRect(x: labelRect.minX + 10, y: labelRect.midY - sz.height / 2, width: labelRect.width - 18, height: sz.height + 2),
            withAttributes: attrs
        )

        // Center fan of quick apps
        for (i, entry) in entries.enumerated() {
            let slot = slotRect(for: i)
            let selected = (i == highlightedIndex)
            if selected {
                let halo = NSRect(x: slot.midX - 17, y: 1.5, width: 34, height: bounds.height - 3)
                let hp = NSBezierPath(roundedRect: halo, xRadius: 8, yRadius: 8)
                NSColor(calibratedRed: 0.10, green: 0.52, blue: 1.0, alpha: 0.48).setFill()
                hp.fill()
                NSColor(white: 1.0, alpha: 0.58).setStroke()
                hp.lineWidth = 0.8
                hp.stroke()
            }
            let iconSide: CGFloat = selected ? 24 : 21
            let iconRect = NSRect(x: slot.midX - iconSide / 2, y: (bounds.height - iconSide) / 2, width: iconSide, height: iconSide)
            if let img = entry.icon {
                img.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: selected ? 1.0 : 0.88)
            } else {
                NSColor(white: 1.0, alpha: 0.25).setFill()
                NSBezierPath(roundedRect: iconRect, xRadius: 5, yRadius: 5).fill()
            }
        }

        // Far-right cancel zone
        let cancelRect = NSRect(x: bounds.width - Self.cancelZoneWidth + 4, y: 3, width: Self.cancelZoneWidth - 8, height: bounds.height - 6)
        let cp = NSBezierPath(roundedRect: cancelRect, xRadius: 12, yRadius: 12)
        NSColor(white: 1.0, alpha: 0.14).setFill()
        cp.fill()
        let xAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor(white: 1.0, alpha: 0.80),
        ]
        let xStr = NSString(string: "✕")
        let xSz = xStr.size(withAttributes: xAttrs)
        xStr.draw(at: NSPoint(x: cancelRect.midX - xSz.width / 2, y: cancelRect.midY - xSz.height / 2), withAttributes: xAttrs)
    }
}

final class QuickAppSlideDrawerBarItem: NSCustomTouchBarItem {
    let drawerView = QuickAppSlideDrawerView()

    override init(identifier: NSTouchBarItem.Identifier) {
        super.init(identifier: identifier)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        host.translatesAutoresizingMaskIntoConstraints = false
        drawerView.translatesAutoresizingMaskIntoConstraints = false
        let brightnessOverlay = TouchBarBrightnessOverlayView(frame: host.bounds)
        brightnessOverlay.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(drawerView)
        host.addSubview(brightnessOverlay)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: TouchBarGeometry.physicalEscapePanel),
            host.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            drawerView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            drawerView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            drawerView.topAnchor.constraint(equalTo: host.topAnchor),
            drawerView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            brightnessOverlay.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            brightnessOverlay.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            brightnessOverlay.topAnchor.constraint(equalTo: host.topAnchor),
            brightnessOverlay.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
        view = host
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class QuickAppSlideDrawerController: NSObject, NSTouchBarDelegate {
    private let itemIdentifier = NSTouchBarItem.Identifier("app.mtmr.studio.quickAppSlideDrawer")
    private var barItem: QuickAppSlideDrawerBarItem?
    private(set) var isPresenting = false

    var onEnterDrawer: ((NSTouchBarDelegate, NSTouchBarItem.Identifier) -> Void)?
    var onExitDrawer: (() -> Void)?

    func beginSlide(normalizedX: CGFloat, appBundleIDs: [String]) {
        if barItem == nil {
            let item = QuickAppSlideDrawerBarItem(identifier: itemIdentifier)
            item.drawerView.onSelectApp = { [weak self] bid in
                self?.launchAndDismiss(bundleIdentifier: bid)
            }
            item.drawerView.onCancel = { [weak self] in
                self?.dismiss()
            }
            barItem = item
        }
        let entries = Self.resolveEntries(preferredBundleIDs: appBundleIDs)
        barItem?.drawerView.setEntries(entries)
        barItem?.drawerView.updateSelection(normalizedX: normalizedX)
        guard !isPresenting else { return }
        isPresenting = true
        onEnterDrawer?(self, itemIdentifier)
    }

    func updateSlide(normalizedX: CGFloat) {
        guard isPresenting else { return }
        barItem?.drawerView.updateSelection(normalizedX: normalizedX)
    }

    func endSlide(normalizedX: CGFloat) {
        guard isPresenting else { return }
        barItem?.drawerView.commitSelection(normalizedX: normalizedX)
    }

    func dismiss() {
        guard isPresenting else { return }
        isPresenting = false
        onExitDrawer?()
    }

    private func launchAndDismiss(bundleIdentifier: String) {
        dismiss()
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first {
            app.activate(options: [.activateIgnoringOtherApps])
            return
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    static func resolveEntries(preferredBundleIDs: [String]) -> [QuickDrawerAppEntry] {
        var orderedIDs: [String] = []
        var seen: Set<String> = []
        for bid in preferredBundleIDs where !bid.isEmpty && !seen.contains(bid) {
            seen.insert(bid)
            orderedIDs.append(bid)
        }
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bid = app.bundleIdentifier, !seen.contains(bid) else { continue }
            seen.insert(bid)
            orderedIDs.append(bid)
        }
        return orderedIDs.prefix(14).map { bid in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid)
            let name: String = {
                if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first,
                   let loc = running.localizedName, !loc.isEmpty {
                    return loc
                }
                if let url {
                    return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                }
                return bid.components(separatedBy: ".").last ?? bid
            }()
            let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            return QuickDrawerAppEntry(bundleIdentifier: bid, displayName: name, icon: icon)
        }
    }

    func touchBar(_: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        identifier == itemIdentifier ? barItem : nil
    }
}
