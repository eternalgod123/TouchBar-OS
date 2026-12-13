import Carbon
import Cocoa

/// Per-App Contextual Touch Bar modes inspired by Apple Native Touch Bar, GoldenChaos-BTT & AquaTouch.
/// Automatically adapts when switching to supported apps, with a prominent left `[⌂ 主栏]` button
/// so the user can always return to the main TouchBar OS bar immediately without fighting focus.
enum ContextualAppCategory: String, Equatable, CaseIterable {
    case browser
    case finder
    case video

    var badgeTitle: String {
        switch self {
        case .browser: return "浏览器"
        case .finder: return "访达"
        case .video: return "视频"
        }
    }
}

struct ContextualAppActionSpec: Equatable {
    let label: String
    let symbol: String?
    let width: CGFloat
    let keyCode: CGKeyCode?
    let modifiers: CGEventFlags
    let auxKeyCode: Int32?
    let accent: Bool

    init(
        label: String,
        symbol: String? = nil,
        width: CGFloat = 48,
        keyCode: CGKeyCode? = nil,
        modifiers: CGEventFlags = [],
        auxKeyCode: Int32? = nil,
        accent: Bool = false
    ) {
        self.label = label
        self.symbol = symbol
        self.width = width
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.auxKeyCode = auxKeyCode
        self.accent = accent
    }
}

enum ContextualAppCatalog {
    static let browserBundleIDs: Set<String> = [
        "com.apple.Safari",
        "com.google.Chrome",
        "company.thebrowser.Browser",
        "com.microsoft.edgemac",
        "org.mozilla.firefox",
        "com.brave.Browser",
    ]
    static let finderBundleIDs: Set<String> = ["com.apple.finder"]
    static let videoBundleIDs: Set<String> = [
        "com.bilibili.bilibiliPC",
        "com.bytedance.douyin.desktop",
        "com.colliderli.iina",
        "org.videolan.vlc",
        "com.apple.QuickTimePlayerX",
    ]

    static func category(
        for bundleID: String?,
        settings: TouchBarAppearanceSettings
    ) -> ContextualAppCategory? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if settings.adaptBrowser && browserBundleIDs.contains(bundleID) {
            return .browser
        }
        if settings.adaptFinder && finderBundleIDs.contains(bundleID) {
            return .finder
        }
        if settings.adaptVideo && videoBundleIDs.contains(bundleID) {
            return .video
        }
        return nil
    }

    static func actions(for category: ContextualAppCategory) -> [ContextualAppActionSpec] {
        switch category {
        case .browser:
            // Safari / Chrome / Arc: Back, Forward, New Tab, Close Tab, Address Search, Reload, Video -5s/Play/+5s
            return [
                ContextualAppActionSpec(label: "", symbol: "chevron.left", width: 42, keyCode: 33, modifiers: .maskCommand),           // Cmd+[
                ContextualAppActionSpec(label: "", symbol: "chevron.right", width: 42, keyCode: 30, modifiers: .maskCommand),          // Cmd+]
                ContextualAppActionSpec(label: "新建", symbol: "plus", width: 64, keyCode: 17, modifiers: .maskCommand, accent: true), // Cmd+T
                ContextualAppActionSpec(label: "关标签", symbol: "xmark", width: 68, keyCode: 13, modifiers: .maskCommand),             // Cmd+W
                ContextualAppActionSpec(label: "地址栏", symbol: "magnifyingglass", width: 74, keyCode: 37, modifiers: .maskCommand),  // Cmd+L
                ContextualAppActionSpec(label: "刷新", symbol: "arrow.clockwise", width: 62, keyCode: 15, modifiers: .maskCommand),    // Cmd+R
                ContextualAppActionSpec(label: "-5s", symbol: "gobackward.5", width: 58, keyCode: 123),                                // Left Arrow
                ContextualAppActionSpec(label: "播/停", symbol: "playpause.fill", width: 64, auxKeyCode: 16, accent: true),            // Media Play/Pause
                ContextualAppActionSpec(label: "+5s", symbol: "goforward.5", width: 58, keyCode: 124),                                 // Right Arrow
                ContextualAppActionSpec(label: "全屏", symbol: "arrow.up.left.and.arrow.down.right", width: 62, keyCode: 3, modifiers: [.maskCommand, .maskControl]), // Ctrl+Cmd+F
            ]
        case .finder:
            // Finder: Quick Look, Rename, New Folder, Icon/List/Column View, Info, Move to Trash
            return [
                ContextualAppActionSpec(label: "预览", symbol: "eye", width: 68, keyCode: 49, accent: true),                                   // Space
                ContextualAppActionSpec(label: "重命名", symbol: "pencil", width: 72, keyCode: 36),                                            // Return
                ContextualAppActionSpec(label: "新建夹", symbol: "folder.badge.plus", width: 76, keyCode: 45, modifiers: [.maskCommand, .maskShift]), // Cmd+Shift+N
                ContextualAppActionSpec(label: "图标", symbol: "square.grid.2x2", width: 64, keyCode: 18, modifiers: .maskCommand),            // Cmd+1
                ContextualAppActionSpec(label: "列表", symbol: "list.bullet", width: 64, keyCode: 19, modifiers: .maskCommand),                // Cmd+2
                ContextualAppActionSpec(label: "分栏", symbol: "rectangle.split.3x1", width: 64, keyCode: 20, modifiers: .maskCommand),        // Cmd+3
                ContextualAppActionSpec(label: "简介", symbol: "info.circle", width: 64, keyCode: 34, modifiers: .maskCommand),                // Cmd+I
                ContextualAppActionSpec(label: "废纸篓", symbol: "trash", width: 74, keyCode: 51, modifiers: .maskCommand),                     // Cmd+Delete
            ]
        case .video:
            // Bilibili / Douyin / IINA / VLC: -5s, Play/Pause, +5s, Mute, Vol-, Vol+, Fullscreen
            return [
                ContextualAppActionSpec(label: "-5s", symbol: "gobackward.5", width: 72, keyCode: 123),
                ContextualAppActionSpec(label: "播放/暂停", symbol: "playpause.fill", width: 98, keyCode: 49, accent: true),
                ContextualAppActionSpec(label: "+5s", symbol: "goforward.5", width: 72, keyCode: 124),
                ContextualAppActionSpec(label: "静音", symbol: "speaker.slash.fill", width: 68, auxKeyCode: 7),
                ContextualAppActionSpec(label: "音量-", symbol: "speaker.wave.1.fill", width: 74, auxKeyCode: 1),
                ContextualAppActionSpec(label: "音量+", symbol: "speaker.wave.3.fill", width: 74, auxKeyCode: 0),
                ContextualAppActionSpec(label: "全屏", symbol: "arrow.up.left.and.arrow.down.right", width: 72, keyCode: 3, modifiers: [.maskCommand, .maskControl]),
            ]
        }
    }

    static func sendShortcut(keyCode: CGKeyCode, modifiers: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
            down.flags = modifiers
            up.flags = modifiers
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}

/// Full-width 1004×30 pt Per-App Dynamic Touch Bar item with `[⌂ 主栏]` escape button + contextual controls.
final class ContextualAppBarItem: NSCustomTouchBarItem {
    private let rootView = NSView()
    private let stack = NSStackView()
    private let homeButton = NSButton()
    private let appBadge = NSTextField(labelWithString: "")
    private let actionStack = NSStackView()
    private var currentActions: [ContextualAppActionSpec] = []
    private(set) var activeCategory: ContextualAppCategory = .browser

    var onReturnToMainBar: (() -> Void)?
    var actionHandlerForTesting: ((ContextualAppActionSpec) -> Void)?

    override init(identifier: NSTouchBarItem.Identifier) {
        super.init(identifier: identifier)
        setupUI()
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(category: ContextualAppCategory, appDisplayName: String) {
        activeCategory = category
        appBadge.stringValue = appDisplayName.isEmpty ? category.badgeTitle : appDisplayName

        actionStack.arrangedSubviews.forEach { v in
            actionStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        currentActions = ContextualAppCatalog.actions(for: category)

        for (idx, spec) in currentActions.enumerated() {
            let btn = NSButton(title: "", target: self, action: #selector(handleActionButton(_:)))
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.tag = idx
            btn.isBordered = false
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 12
            btn.layer?.cornerCurve = .circular
            btn.layer?.borderWidth = 0.5
            btn.layer?.backgroundColor = spec.accent
                ? NSColor(calibratedRed: 0.08, green: 0.48, blue: 0.98, alpha: 0.44).cgColor
                : NSColor(white: 1.0, alpha: 0.12).cgColor
            btn.layer?.borderColor = spec.accent
                ? NSColor(calibratedRed: 0.35, green: 0.72, blue: 1.0, alpha: 0.65).cgColor
                : NSColor(white: 1.0, alpha: 0.22).cgColor
            btn.contentTintColor = .white

            if let sym = spec.symbol,
               let base = NSImage(systemSymbolName: sym, accessibilityDescription: spec.label) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
                let img = base.withSymbolConfiguration(cfg) ?? base
                img.isTemplate = true
                btn.image = IconLibrary.tinted(img, color: .white)
                btn.imagePosition = spec.label.isEmpty ? .imageOnly : .imageLeft
                btn.imageHugsTitle = true
                btn.alignment = .center
            }
            if !spec.label.isEmpty {
                btn.attributedTitle = NSAttributedString(
                    string: spec.label,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
                        .foregroundColor: NSColor.white,
                    ]
                )
            }
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: spec.width),
                btn.heightAnchor.constraint(equalToConstant: 25),
            ])
            actionStack.addArrangedSubview(btn)
        }
        rootView.needsLayout = true
    }

    private func setupUI() {
        rootView.translatesAutoresizingMaskIntoConstraints = false
        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.black.cgColor

        let wallpaper = TouchBarWallpaperView(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        wallpaper.translatesAutoresizingMaskIntoConstraints = false

        // Left `[⌂ 主栏]` button — instant return to main TouchBar OS bar
        homeButton.translatesAutoresizingMaskIntoConstraints = false
        homeButton.isBordered = false
        homeButton.target = self
        homeButton.action = #selector(handleReturnHome)
        homeButton.wantsLayer = true
        homeButton.layer?.cornerRadius = 12
        homeButton.layer?.cornerCurve = .circular
        homeButton.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        homeButton.layer?.borderWidth = 0.5
        homeButton.layer?.borderColor = NSColor(white: 1.0, alpha: 0.28).cgColor
        homeButton.attributedTitle = NSAttributedString(
            string: "⌂ 主栏",
            attributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: NSColor.white]
        )

        appBadge.translatesAutoresizingMaskIntoConstraints = false
        appBadge.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        appBadge.textColor = NSColor(calibratedRed: 0.55, green: 0.82, blue: 1.0, alpha: 0.95)
        appBadge.lineBreakMode = .byTruncatingTail

        actionStack.translatesAutoresizingMaskIntoConstraints = false
        actionStack.orientation = .horizontal
        actionStack.alignment = .centerY
        actionStack.spacing = 6

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        stack.addArrangedSubview(homeButton)
        stack.addArrangedSubview(appBadge)
        stack.addArrangedSubview(actionStack)

        let brightness = TouchBarBrightnessOverlayView()
        brightness.translatesAutoresizingMaskIntoConstraints = false

        rootView.addSubview(wallpaper)
        rootView.addSubview(stack)
        rootView.addSubview(brightness)

        NSLayoutConstraint.activate([
            rootView.widthAnchor.constraint(equalToConstant: TouchBarGeometry.physicalEscapePanel),
            rootView.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            wallpaper.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            wallpaper.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            wallpaper.topAnchor.constraint(equalTo: rootView.topAnchor),
            wallpaper.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            brightness.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            brightness.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            brightness.topAnchor.constraint(equalTo: rootView.topAnchor),
            brightness.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),
            homeButton.widthAnchor.constraint(equalToConstant: 56),
            homeButton.heightAnchor.constraint(equalToConstant: 25),
            appBadge.widthAnchor.constraint(lessThanOrEqualToConstant: 82),
            stack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: rootView.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: rootView.centerYAnchor),
            stack.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
        ])

        view = rootView
    }

    func performReturnToMainBar() {
        handleReturnHome()
    }

    @objc private func handleReturnHome() {
        HapticFeedback.instance.tap(type: .click)
        onReturnToMainBar?()
    }

    @objc private func handleActionButton(_ sender: NSButton) {
        guard currentActions.indices.contains(sender.tag) else { return }
        let spec = currentActions[sender.tag]
        HapticFeedback.instance.tap(type: .click)
        if let actionHandlerForTesting {
            actionHandlerForTesting(spec)
            return
        }
        if let aux = spec.auxKeyCode {
            HIDPostAuxKey(aux)
        } else if let keyCode = spec.keyCode {
            ContextualAppCatalog.sendShortcut(keyCode: keyCode, modifiers: spec.modifiers)
        }
    }
}

/// Manages switching into/out of Contextual Per-App Touch Bars cleanly when frontmost app changes.
final class ContextualAppBarController: NSObject, NSTouchBarDelegate {
    private let itemIdentifier = NSTouchBarItem.Identifier("app.mtmr.studio.contextualAppBar")
    private var barItem: ContextualAppBarItem?
    private var dismissedBundleID: String?
    private(set) var isPresenting = false

    var onEnterContextualBar: ((NSTouchBarDelegate, NSTouchBarItem.Identifier) -> Void)?
    var onExitContextualBar: (() -> Void)?

    func evaluateFrontmostApp(_ app: NSRunningApplication?, canPresent: Bool) {
        let bid = app?.bundleIdentifier
        if bid != dismissedBundleID {
            dismissedBundleID = nil
        }
        guard canPresent,
              let bid,
              bid != dismissedBundleID,
              let category = ContextualAppCatalog.category(for: bid, settings: TouchBarAppearanceManager.shared.settings) else {
            if isPresenting { dismiss(suppressCurrentApp: false) }
            return
        }
        if barItem == nil {
            let item = ContextualAppBarItem(identifier: itemIdentifier)
            item.onReturnToMainBar = { [weak self] in
                self?.dismiss(suppressCurrentApp: true)
            }
            barItem = item
        }
        let name = app?.localizedName ?? category.badgeTitle
        barItem?.configure(category: category, appDisplayName: name)
        guard !isPresenting else { return }
        isPresenting = true
        onEnterContextualBar?(self, itemIdentifier)
    }

    func dismiss(suppressCurrentApp: Bool) {
        if suppressCurrentApp {
            dismissedBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        }
        guard isPresenting else { return }
        isPresenting = false
        onExitContextualBar?()
    }

    func touchBar(_: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        identifier == itemIdentifier ? barItem : nil
    }
}
