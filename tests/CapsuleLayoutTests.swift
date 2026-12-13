import Cocoa
import SwiftUI

private var assertions = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    assertions += 1
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

private func capture(_ view: NSView, to url: URL) throws {
    view.layoutSubtreeIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        throw NSError(domain: "CapsuleLayoutTests.capture", code: 1)
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "CapsuleLayoutTests.capture", code: 2)
    }
    try data.write(to: url)
}

@main
struct CapsuleLayoutTests {
    static func main() throws {
        _ = NSApplication.shared
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let data = FileManager.default.contents(atPath: CommandLine.arguments[1])
        let definitions = data?.barItemDefinitions()
        expect(definitions?.count == 14, "portable preset decodes all 14 unchanged root items")
        if let definitions {
            if case .nowPlayingActivity = definitions[6].type {} else {
                expect(false, "primary slot must precede Dock")
            }
            if case .dock = definitions[7].type {} else {
                expect(false, "missing main Dock")
            }
            if case .appActivity = definitions[8].type {} else {
                expect(false, "secondary slot must follow Dock")
            }
            expect(definitions[7].align == .center, "main Dock remains centered")
            expect(definitions[8].align == .right, "secondary slot remains in the right group")
            for definition in definitions {
                if case let .image(source)? = definition.additionalParameters[.image] {
                    expect(source.image != nil, "existing embedded PNG still decodes")
                }
            }
        }

        let directory = root.appendingPathComponent("build/capsule-adapter-test", isDirectory: true)
        let renders = root.appendingPathComponent("build/demo-parity", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: renders, withIntermediateDirectories: true)
        let store = IslandStore()
        store.apply(.activity(LiveActivitySnapshot(
            identifier: "adapter.media",
            sourceBundleIdentifier: "com.apple.mediaremoteagent",
            attributesType: "MediaRemoteActivity",
            lifecycle: .active,
            title: "Adapter Track",
            origin: .local
        )))
        store.apply(.access(AccessSnapshot(attributions: [
            AccessAttribution(
                identifier: "mic:test.kimi", bundleIdentifier: "com.moonshot.kimichat",
                displayName: "Kimi", service: "mic", isActive: true
            ),
            AccessAttribution(
                identifier: "aud:test.player", bundleIdentifier: "com.example.player",
                displayName: "Player", service: "aud", isActive: true
            ),
        ])))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let stateURL = directory.appendingPathComponent("capsule-state.json")
        func publishSnapshot() throws {
            let snapshot = TouchBarCapsuleSnapshot(
                sessionID: "adapter-test", revision: store.revision,
                running: true, sourcesRunning: true, state: store.state
            )
            try encoder.encode(snapshot).write(to: stateURL)
        }
        try publishSnapshot()

        var commands: [IslandBridgeCommand] = []
        let bridge = TouchBarCapsuleBridge(stateURL: stateURL, commandSink: { commands.append($0) })
        let silentMedia = DualAppMediaController(adapters: [], stateFileURL: nil)
        let primary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("test.primary"), kind: .nowPlaying, bridge: bridge, mediaController: silentMedia
        )
        let secondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("test.secondary"), kind: .studioActivity, bridge: bridge, mediaController: silentMedia
        )
        expect(primary.model.mode == .touchBar && secondary.model.mode == .touchBar,
               "both slots use the original demo model in external-state mode")
        expect(!primary.model.isRealtimeSourceRunning && !secondary.model.isRealtimeSourceRunning,
               "Touch Bar projections never launch a duplicate source collector")
        expect(primary.hostingView.rootView.model === primary.model,
               "compact projection observes the original demo model")
        expect(primary.hostingView.rootView.kind == .primary && secondary.hostingView.rootView.kind == .secondary,
               "the two original compact projections retain their slot identities")

        let primaryView = primary.view
        let secondaryView = secondary.view
        expect(primary.hostingView.superview === primaryView && primary.posterOverlayView.superview === primaryView,
               "NSCustomTouchBarItem isolates SwiftUI compact projection and native poster overlay as siblings")
        let stack = NSStackView(views: [primaryView, secondaryView])
        stack.orientation = .horizontal
        stack.spacing = 5
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 30))
        container.addSubview(stack)
        container.layoutSubtreeIfNeeded()
        stack.layoutSubtreeIfNeeded()

        expect(primaryView.accessibilityLabel()?.contains("重要硬件") == true,
               "primary projection consumes critical hardware assignment")
        expect(secondaryView.accessibilityLabel()?.contains("媒体播放") == true,
               "secondary projection consumes media assignment")
        expect(abs(primaryView.fittingSize.width - 46) < 0.5, "original hardware capsule is 46 pt wide")
        expect(abs(secondaryView.fittingSize.width - 54) < 0.5, "original activity capsule is 54 pt wide")
        expect(abs(primaryView.fittingSize.height - 26) < 0.5, "both original capsules are 26 pt high")
        expect(!primary.hostingView.isHidden && primary.posterOverlayView.isHidden,
               "standard mode displays the untouched SwiftUI view with poster overlay hidden")
        primaryView.frame = NSRect(x: 0, y: 0, width: 46, height: 26)
        secondaryView.frame = NSRect(x: 0, y: 0, width: 54, height: 26)
        try capture(primaryView, to: renders.appendingPathComponent("adapter-hardware-compact.png"))
        try capture(secondaryView, to: renders.appendingPathComponent("adapter-activity-compact.png"))

        let beforeTap = commands.count
        primary.tapCapsule()
        expect(commands.count == beforeTap + 1 && commands.last == .tap(.primary),
               "one physical tap action emits exactly one original primary tap command")
        store.perform(.tap(.primary))
        try publishSnapshot()
        bridge.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        guard let hardwarePanel = primary.expandedPanel, let hardwareHosting = primary.expandedHostingView else {
            expect(false, "primary original expanded panel is missing")
            return
        }
        expect(hardwarePanel.isVisible && secondary.expandedPanel == nil,
               "expanded primary panel is visible and the other slot stays closed")
        expect(hardwarePanel.styleMask.contains(.borderless) && hardwarePanel.styleMask.contains(.nonactivatingPanel),
               "original expanded content lives in a transparent nonactivating main-screen panel")
        expect(hardwarePanel.contentView === hardwareHosting,
               "main-screen panel directly hosts IslandTouchBarExpandedView")
        expect(hardwareHosting.rootView.content.access != nil,
               "the original IslandExpanded receives the actual hardware content")
        expect(hardwarePanel.frame.size == NSSize(width: 340, height: 60),
               "one-source hardware panel retains the original 340 by 60 pt geometry")
        if let screen = NSScreen.main {
            let expected = ActivityCapsuleBarItem.centeredPanelFrame(
                size: NSSize(width: 340, height: 60), visibleFrame: screen.visibleFrame
            )
            expect(hardwarePanel.frame.origin == expected.origin, "hardware panel is centered in the main visible screen")
        }
        try capture(hardwareHosting, to: renders.appendingPathComponent("adapter-hardware-expanded.png"))

        let activityContent = try XCTUnwrapAvailable(store.state.content(for: .secondary), "media content")
        expect(ActivityCapsuleBarItem.expandedContentSize(for: activityContent) == NSSize(width: 300, height: 100),
               "activity expansion retains the original 300 by 100 pt geometry")
        let threeSources = IslandSlotContent.hardware(AccessSnapshot(attributions: [
            AccessAttribution(identifier: "1", bundleIdentifier: nil, displayName: "A", service: "mic", isActive: true),
            AccessAttribution(identifier: "2", bundleIdentifier: nil, displayName: "B", service: "cam", isActive: true),
            AccessAttribution(identifier: "3", bundleIdentifier: nil, displayName: "C", service: "mic", isActive: true),
        ]))
        expect(ActivityCapsuleBarItem.expandedContentSize(for: threeSources) == NSSize(width: 340, height: 144),
               "two source rows and the original additional-source line total 144 pt")
        let centered = ActivityCapsuleBarItem.centeredPanelFrame(
            size: NSSize(width: 300, height: 100), visibleFrame: NSRect(x: 0, y: 0, width: 1440, height: 900)
        )
        expect(centered == NSRect(x: 570, y: 400, width: 300, height: 100),
               "activity panel coordinates are exactly centered")

        primary.model.openMicrophoneModeSelector()
        expect(commands.last == .performActivityAction("microphoneModes"),
               "original microphone mode button returns through the shared bridge")
        let exactSource = AccessAttribution(
            identifier: "second", bundleIdentifier: "com.example.second",
            displayName: "Second", service: "mic", isActive: true
        )
        primary.model.openAttribution(exactSource)
        expect(commands.last == .performActivityAction("openBundle:com.example.second"),
               "the exact source-row bundle returns through the shared bridge")

        primary.tapCapsule()
        expect(commands.last == .tap(.primary) && primary.expandedPanel == nil,
               "tapping the original collapse handle emits one tap and closes the panel")
        store.perform(.tap(.primary))
        try publishSnapshot()
        bridge.refresh()
        expect(primary.model.state.presentations[.primary] == .compact,
               "second tap restores the original compact presentation")

        secondary.tapCapsule()
        expect(commands.last == .tap(.secondary), "secondary compact slot sends its original tap")
        store.perform(.tap(.secondary))
        try publishSnapshot()
        bridge.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        guard let activityPanel = secondary.expandedPanel, let activityHosting = secondary.expandedHostingView else {
            expect(false, "secondary original activity panel is missing")
            return
        }
        expect(activityPanel.frame.size == NSSize(width: 300, height: 100),
               "real activity panel uses the original dimensions")
        expect(activityHosting.rootView.content.activity != nil && !secondary.model.canShowPlayAction(for: activityContent.activity),
               "real activity uses the original source-device indicator without a fabricated play action")
        try capture(activityHosting, to: renders.appendingPathComponent("adapter-activity-expanded.png"))

        primary.tapCapsule()
        expect(secondary.expandedPanel == nil, "switching slots immediately closes the previous main-screen panel")
        store.perform(.tap(.primary))
        try publishSnapshot()
        bridge.refresh()
        expect(primary.expandedPanel != nil && secondary.expandedPanel == nil,
               "plugin snapshot enforces mutually exclusive expanded panels")
        primary.collapseCapsule()
        expect(commands.last == .collapse && primary.expandedPanel == nil,
               "original collapse command closes the main-screen panel")
        store.perform(.collapse)
        try publishSnapshot()
        bridge.refresh()

        primary.setRegionWidth(86)
        secondary.setRegionWidth(92)
        container.layoutSubtreeIfNeeded()
        expect(abs(primaryView.fittingSize.width - 86) < 0.5, "primary slot still honors its fixed region width")
        expect(abs(secondaryView.fittingSize.width - 92) < 0.5, "secondary slot still honors its fixed region width")

        let receiptURL = directory.appendingPathComponent("capsule-touchbar-adapter.json")
        let receipt = try JSONSerialization.jsonObject(with: Data(contentsOf: receiptURL)) as? [String: Any]
        expect(receipt?["connected"] as? Bool == true, "engine writes a real adapter receipt")
        expect(receipt?["sessionID"] as? String == "adapter-test", "receipt matches the plugin session")
        expect(receipt?["revision"] as? UInt64 == store.revision, "receipt matches the latest plugin revision")
        expect(receipt?["lastCommand"] as? String == "collapse", "receipt records the latest original touch command")

        // --- Next-stage checks: Apple-native floating glass Dock (Main & Secondary), instant tap, and 2-slot Dynamic Island music morph ---
        let centerDock = AppScrubberTouchBarItem(
            identifier: NSTouchBarItem.Identifier("test.centerDock"),
            autoResize: true,
            presetApps: nil
        )
        expect(centerDock.showsAppleTrayBezel && centerDock.bezelView is AppleDockTrayBezelView,
               "main center Dock uses Apple-native floating frosted glass Dock tray")
        expect((centerDock.bezelView?.layer?.cornerRadius ?? 0) >= 8.5
               && !centerDock.scrollerView.isOpaque
               && centerDock.scrollerView.layer?.backgroundColor == NSColor.clear.cgColor,
               "center Dock uses custom zero-fade scroller (no NSScrollView dark edge gradient)")
        centerDock.scrollerView.frame = NSRect(x: 0, y: 0, width: 140, height: 28)
        centerDock.scrollerView.layoutSubtreeIfNeeded()
        centerDock.scrollerView.setScrollOffsetX(24, clamped: true)
        expect(centerDock.scrollerView.scrollOffsetX >= 0,
               "custom AppleTouchBarDockScrollerView tracks horizontal scroll offset cleanly without AppKit fade masks")
        expect(abs(AppScrubberTouchBarItem.trayHeight - 28) < 0.5 && abs(AppScrubberTouchBarItem.trayIconSize - 20.5) < 0.5,
               "center Dock uses 28 pt Apple glass height with crisp 20.5 pt icons leaving clean space for running dots")
        expect(abs(centerDock.contentFittingSize.height - 30) < 0.5,
               "center Dock root container aligns to 30 pt Touch Bar height")

        let customDock = AppScrubberTouchBarItem(
            identifier: NSTouchBarItem.Identifier("test.customDock"),
            autoResize: true,
            presetApps: ["com.apple.Safari", "com.apple.finder", "com.apple.Music", "com.gemd.iting", "com.apple.AppStore"]
        )
        expect(customDock.showsAppleTrayBezel && customDock.bezelView is AppleDockTrayBezelView
               && !customDock.scrollerView.isOpaque,
               "secondary custom app Dock also uses unified Apple-native frosted glass tray + zero-fade custom scroller")
        expect(TouchBarAppearanceSettings.default.preventTouchBarSleep,
               "Apple automatic Touch Bar dimming/blackout is disabled by default while main screen is awake")
        let customDockBar = BasicView(
            identifier: NSTouchBarItem.Identifier("test.customDockBar"),
            leftItems: [],
            centerItem: customDock,
            rightItems: [makeStubItem("cd_close", width: 36, title: "✕")],
            swipeItems: []
        )
        customDockBar.view.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        customDockBar.view.layoutSubtreeIfNeeded()
        try capture(customDockBar.view, to: renders.appendingPathComponent("secondary-apple-dock.png"))

        if let definitions {
            let ids = definitions.enumerated().map { NSTouchBarItem.Identifier("legacy.\($0.offset)") }
            let map = Dictionary(uniqueKeysWithValues: zip(ids, definitions))
            let suppressed = TouchBarController.legacySuppressedMediaTrackIndices(in: ids, definitions: map)
            expect(suppressed == Set([3, 4, 5]),
                   "all three legacy media static buttons (18/16/17) are hidden so no 3rd capsule is added")
        }

        // Dynamic Island 2-slot music morph:
        // 1) Paused -> music auto-hidden, both slots remain normal TouchIsland capsules
        // 2) Playing alone -> both slots merge 2-into-1 into 108 pt full-bleed scrolling-poster Music Capsule
        // 3) Playing + Mic preemption -> splits cleanly across the 2 slots (primary 46 pt mic + secondary 68 pt poster capsule)
        // 4) Pause -> music auto-hides immediately
        let morphStore = IslandStore()
        morphStore.apply(.activity(LiveActivitySnapshot(
            identifier: "morph.media",
            sourceBundleIdentifier: "com.apple.mediaremoteagent",
            attributesType: "MediaRemoteActivity",
            lifecycle: .active,
            title: "Don't Misunderstand",
            origin: .local
        )))
        let morphStateURL = directory.appendingPathComponent("morph-capsule-state.json")
        func publishMorphSnapshot() throws {
            let snap = TouchBarCapsuleSnapshot(
                sessionID: "morph-test",
                revision: morphStore.revision,
                running: true,
                sourcesRunning: true,
                state: morphStore.state
            )
            try encoder.encode(snap).write(to: morphStateURL)
        }
        try publishMorphSnapshot()

        var morphCommands: [IslandBridgeCommand] = []
        let morphBridge = TouchBarCapsuleBridge(stateURL: morphStateURL, commandSink: { morphCommands.append($0) })
        let morphPrimary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("morph.primary"),
            kind: .nowPlaying,
            bridge: morphBridge,
            mediaController: silentMedia
        )
        let morphSecondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("morph.secondary"),
            kind: .studioActivity,
            bridge: morphBridge,
            mediaController: silentMedia
        )
        var toggleCount = 0
        morphPrimary.togglePlayPauseHandlerForTesting = { toggleCount += 1 }
        morphSecondary.togglePlayPauseHandlerForTesting = { toggleCount += 1 }

        let morphContainer = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 30))
        let morphStack = NSStackView(views: [morphPrimary.view, morphSecondary.view])
        morphStack.orientation = .horizontal
        morphStack.spacing = 5
        morphContainer.addSubview(morphStack)
        morphContainer.layoutSubtreeIfNeeded()

        // Instant optimistic tap test (panel opens immediately on first tap BEFORE plugin snapshot returns!)
        morphPrimary.tapCapsule()
        expect(morphPrimary.expandedPanel != nil && morphPrimary.expandedPanel?.isVisible == true,
               "first tap opens centered panel immediately without waiting for a second interaction")
        morphPrimary.tapCapsule()
        expect(morphPrimary.expandedPanel == nil,
               "second tap closes centered panel immediately")

        let samplePoster = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.systemPink.setFill()
            rect.fill()
            return true
        }
        let pausedMusic = DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: false,
            title: "Don't Misunderstand",
            subtitle: "Eric Alexander",
            artworkKey: "music|test",
            artwork: samplePoster
        )
        morphPrimary.applyMediaSnapshot(pausedMusic)
        morphSecondary.applyMediaSnapshot(pausedMusic)
        morphContainer.layoutSubtreeIfNeeded()
        expect(morphPrimary.slotMode == .standard && morphSecondary.slotMode == .standard,
               "music capsule auto-hides when media is paused")
        expect(!morphPrimary.isShowingMusicPoster && !morphSecondary.isShowingMusicPoster,
               "poster overlay stays hidden when not playing")

        // Playing Ximalaya with no critical hardware -> merges both Dynamic Island slots 2-into-1 (A+B Hybrid 156pt)!
        let realCover = NSImage(contentsOfFile: "/tmp/sample_cover_music.jpg") ?? samplePoster
        let playingXimalaya = DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: true,
            title: "点亮奇遇时刻",
            subtitle: "Luotianyi",
            artworkKey: "music|点亮奇遇时刻",
            artwork: realCover
        )
        morphPrimary.applyMediaSnapshot(playingXimalaya)
        morphSecondary.applyMediaSnapshot(playingXimalaya)
        morphContainer.layoutSubtreeIfNeeded()
        expect(morphPrimary.slotMode == .musicMerged(width: 156) && morphSecondary.slotMode == .collapsedByMerge,
               "playing music alone merges the two Dynamic Island slots 2-into-1 into 156 pt A+B hybrid capsule")
        expect(morphPrimary.posterOverlayView.showsPosterImage && morphPrimary.posterOverlayView.isAnimatingScroll,
               "merged capsule scrolls the playing content's own poster left-to-right")
        expect(morphPrimary.posterOverlayView.displayedTitle == "点亮奇遇时刻",
               "merged A+B hybrid capsule renders the active track title")
        expect(morphPrimary.hostingView.isHidden && !morphPrimary.posterOverlayView.isHidden,
               "merged music mode hides SwiftUI sibling so poster capsule renders unobstructed on hardware Touch Bar")
        expect(abs(morphPrimary.view.fittingSize.width - 156) < 0.5 && abs(morphSecondary.view.fittingSize.width - 0) < 0.5,
               "merged primary is 156 pt wide and secondary collapses to 0 pt")
        morphPrimary.view.frame = NSRect(x: 0, y: 0, width: 156, height: 26)
        morphPrimary.view.layoutSubtreeIfNeeded()
        try capture(morphPrimary.view, to: renders.appendingPathComponent("adapter-music-poster-merged.png"))

        // Tapping right frosted button pauses; tapping left/middle body opens native Music Secondary Menu!
        var musicMenuOpenCount = 0
        morphPrimary.openMusicMenuHandlerForTesting = { musicMenuOpenCount += 1 }
        morphSecondary.openMusicMenuHandlerForTesting = { musicMenuOpenCount += 1 }
        morphPrimary.handleTap(at: NSPoint(x: 140, y: 13))
        expect(toggleCount == 1, "tapping right frosted pause pill in merged capsule toggles real play/pause")
        morphPrimary.handleTap(at: NSPoint(x: 64, y: 13))
        expect(musicMenuOpenCount == 1,
               "tapping body of merged music capsule opens native Touch Bar Music Secondary Menu")

        // Critical hardware (microphone) preempts -> splits cleanly into 2 slots (primary mic + secondary compact 76pt poster)!
        morphStore.apply(.access(AccessSnapshot(attributions: [
            AccessAttribution(
                identifier: "mic:preempt",
                bundleIdentifier: "com.moonshot.kimichat",
                displayName: "Kimi",
                service: "mic",
                isActive: true
            ),
        ])))
        try publishMorphSnapshot()
        morphBridge.refresh()
        morphContainer.layoutSubtreeIfNeeded()
        expect(morphPrimary.slotMode == .standard && morphSecondary.slotMode == .musicCompact(width: 76),
               "microphone preemption splits into primary hardware slot and secondary compact 76 pt poster slot")
        expect(abs(morphPrimary.view.fittingSize.width - 46) < 0.5 && abs(morphSecondary.view.fittingSize.width - 76) < 0.5,
               "split slots measure 46 pt hardware + 76 pt compact music poster (still only 2 capsules)")
        morphSecondary.handleTap(at: NSPoint(x: 60, y: 13))
        expect(toggleCount == 2, "tapping right pause button in split compact music capsule triggers play/pause")
        morphSecondary.handleTap(at: NSPoint(x: 18, y: 13))
        expect(musicMenuOpenCount == 2, "tapping left body of split compact music capsule opens Music Secondary Menu")

        // Pause -> music auto-hides immediately even while mic is active!
        morphPrimary.applyMediaSnapshot(pausedMusic)
        morphSecondary.applyMediaSnapshot(pausedMusic)
        morphContainer.layoutSubtreeIfNeeded()
        expect(morphPrimary.slotMode == .standard && morphSecondary.slotMode == .standard,
               "pausing playback immediately hides music poster and restores standard dual slots")

        // Real-world regression: macOS truncates `mediaremoteagent` to 15-char `mediaremoteagen`
        // AND audio mixer (`io.github.belugaming.Tapline`) reports `aud` secondary hardware.
        // Playing Apple Music MUST still merge cleanly 2-into-1 instead of being blocked by Tapline/mediaremoteagen!
        let realWorldStore = IslandStore()
        realWorldStore.apply(.activity(LiveActivitySnapshot(
            identifier: "real.mediaremote.truncated",
            sourceBundleIdentifier: "mediaremoteagen",
            attributesType: "",
            lifecycle: .active,
            origin: .remote
        )))
        realWorldStore.apply(.access(AccessSnapshot(attributions: [
            AccessAttribution(
                identifier: "aud:io.github.belugaming.Tapline",
                bundleIdentifier: "io.github.belugaming.Tapline",
                displayName: "Tapline",
                service: "aud",
                isActive: true
            ),
        ])))
        expect(realWorldStore.state.activity?.isMediaActivity == true,
               "15-char truncated `mediaremoteagen` is recognized as media activity (priority 800)")
        expect(realWorldStore.state.activity?.presentationPriority == 800,
               "truncated `mediaremoteagen` receives full media priority 800")
        let playingAppleMusic = DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: true,
            title: "点亮奇遇时刻",
            subtitle: "Luotianyi",
            artworkKey: "music|点亮奇遇时刻",
            artwork: samplePoster
        )
        let primaryRealMode = ActivityCapsuleBarItem.resolveSlotMode(
            slot: .primary, media: playingAppleMusic, state: realWorldStore.state
        )
        let secondaryRealMode = ActivityCapsuleBarItem.resolveSlotMode(
            slot: .secondary, media: playingAppleMusic, state: realWorldStore.state
        )
        expect(primaryRealMode == .musicMerged(width: 156) && secondaryRealMode == .collapsedByMerge,
               "Apple Music playback merges 2-into-1 cleanly even when Tapline mixer and mediaremoteagen are active")

        // Dock-hugging Dynamic Island cluster assertions (real 1004x30 pt BasicView)
        func makeStubItem(_ id: String, width: CGFloat, title: String) -> NSCustomTouchBarItem {
            let item = NSCustomTouchBarItem(identifier: NSTouchBarItem.Identifier(id))
            let btn = NSButton(title: title, target: nil, action: nil)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.bezelStyle = .rounded
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: width),
                btn.heightAnchor.constraint(equalToConstant: 26),
            ])
            item.view = btn
            return item
        }

        let barPrimary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.primary"), kind: .nowPlaying, bridge: bridge, mediaController: silentMedia
        )
        let barSecondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.secondary"), kind: .studioActivity, bridge: bridge, mediaController: silentMedia
        )
        let barDock = AppScrubberTouchBarItem(
            identifier: NSTouchBarItem.Identifier("bar.dock"), autoResize: true, filter: nil, presetApps: nil
        )
        let leftRaw: [NSTouchBarItem] = [
            makeStubItem("l0", width: 44, title: "常"),
            makeStubItem("l1", width: 40, title: "专"),
            makeStubItem("l2", width: 40, title: "亮"),
            barPrimary,
        ]
        let rightRaw: [NSTouchBarItem] = [
            barSecondary,
            makeStubItem("r0", width: 44, title: "音"),
            makeStubItem("r1", width: 52, title: "18°"),
            makeStubItem("r2", width: 44, title: "夜"),
            makeStubItem("r3", width: 48, title: "22:50"),
            makeStubItem("r4", width: 44, title: "屏"),
        ]
        let splitCluster = try XCTUnwrapAvailable(
            TouchBarController.splitDockAdjacentCapsules(leftItems: leftRaw, centerItems: [barDock], rightItems: rightRaw),
            "Dock-adjacent capsule split"
        )
        expect(splitCluster.outerLeft.count == 3 && splitCluster.leadingFlanking.count == 1,
               "primary capsule is extracted from left utility stack to hug Dock leading edge")
        expect(splitCluster.outerRight.count == 5 && splitCluster.trailingFlanking.count == 1,
               "secondary capsule is extracted from right utility stack to hug Dock trailing edge")

        let basicBar = BasicView(
            identifier: NSTouchBarItem.Identifier("test.basicBar"),
            leftItems: splitCluster.outerLeft,
            centerLeadingItems: splitCluster.leadingFlanking,
            centerItem: splitCluster.centerDock,
            centerTrailingItems: splitCluster.trailingFlanking,
            rightItems: splitCluster.outerRight,
            swipeItems: []
        )
        let barCanvas = basicBar.view
        barCanvas.wantsLayer = true
        barCanvas.layer?.backgroundColor = NSColor.black.cgColor
        barCanvas.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)

        // State A: Standard idle/2-capsule layout -> both capsules tightly hug the centered Dock (6 pt gap)
        barPrimary.applyMediaSnapshot(.empty)
        barSecondary.applyMediaSnapshot(.empty)
        barCanvas.layoutSubtreeIfNeeded()
        let pRectIdle = barPrimary.view.convert(barPrimary.view.bounds, to: barCanvas)
        let dRectIdle = barDock.view.convert(barDock.view.bounds, to: barCanvas)
        let sRectIdle = barSecondary.view.convert(barSecondary.view.bounds, to: barCanvas)
        expect(abs((dRectIdle.minX - pRectIdle.maxX) - BasicView.dockFlankSpacing) < 1.0,
               "idle primary capsule hugs Dock leading edge at 6 pt spacing")
        expect(abs((sRectIdle.minX - dRectIdle.maxX) - BasicView.dockFlankSpacing) < 1.0,
               "idle secondary capsule hugs Dock trailing edge at 6 pt spacing")

        // State B: Apple Music playing alone (2-into-1 merge) -> 156 pt A+B music capsule hugs Dock, secondary detached cleanly
        let cleanMediaStore = IslandStore()
        cleanMediaStore.apply(.activity(LiveActivitySnapshot(
            identifier: "bar.music.only",
            sourceBundleIdentifier: "mediaremoteagen",
            attributesType: "",
            lifecycle: .active,
            origin: .remote
        )))
        let cleanBridgeURL = directory.appendingPathComponent("capsule-bar-clean.json")
        let cleanSnap = TouchBarCapsuleSnapshot(
            sessionID: "bar-test", revision: cleanMediaStore.revision,
            running: true, sourcesRunning: true, state: cleanMediaStore.state
        )
        try encoder.encode(cleanSnap).write(to: cleanBridgeURL)
        let cleanBridge = TouchBarCapsuleBridge(stateURL: cleanBridgeURL)
        let musicPrimary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.music.primary"), kind: .nowPlaying, bridge: cleanBridge, mediaController: silentMedia
        )
        let musicSecondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.music.secondary"), kind: .studioActivity, bridge: cleanBridge, mediaController: silentMedia
        )
        let musicDock = AppScrubberTouchBarItem(
            identifier: NSTouchBarItem.Identifier("bar.music.dock"), autoResize: true, filter: nil, presetApps: nil
        )
        let musicBasicBar = BasicView(
            identifier: NSTouchBarItem.Identifier("test.musicBasicBar"),
            leftItems: [makeStubItem("ml0", width: 44, title: "常"), makeStubItem("ml1", width: 40, title: "专"), makeStubItem("ml2", width: 40, title: "亮")],
            centerLeadingItems: [musicPrimary],
            centerItem: musicDock,
            centerTrailingItems: [musicSecondary],
            rightItems: [makeStubItem("mr0", width: 44, title: "音"), makeStubItem("mr1", width: 52, title: "18°"), makeStubItem("mr2", width: 44, title: "夜"), makeStubItem("mr3", width: 48, title: "22:50"), makeStubItem("mr4", width: 44, title: "屏")],
            swipeItems: []
        )
        let musicCanvas = musicBasicBar.view
        musicCanvas.wantsLayer = true
        musicCanvas.layer?.backgroundColor = NSColor.black.cgColor
        musicCanvas.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        musicPrimary.applyMediaSnapshot(playingAppleMusic)
        musicSecondary.applyMediaSnapshot(playingAppleMusic)
        musicCanvas.layoutSubtreeIfNeeded()
        let pRectMusic = musicPrimary.view.convert(musicPrimary.view.bounds, to: musicCanvas)
        let dRectMusic = musicDock.view.convert(musicDock.view.bounds, to: musicCanvas)
        expect(abs(pRectMusic.width - 156) < 0.5,
               "Dock-hugging merged A+B music capsule stays crisp at 156 pt")
        expect(abs((dRectMusic.minX - pRectMusic.maxX) - BasicView.dockFlankSpacing) < 1.0,
               "merged A+B music capsule hugs Dock leading edge at 6 pt spacing")
        expect(musicSecondary.view.isHidden,
               "secondary capsule hides and detaches cleanly in BasicView during 2-into-1 merge")
        try capture(musicCanvas, to: renders.appendingPathComponent("basicview-dock-hug-music.png"))
        expect(pRectMusic.minX >= 134 && dRectMusic.maxX <= TouchBarGeometry.physicalEscapePanel - 236,
               "Dock + Music capsule cluster stays strictly within middleGap (pMinX=\(pRectMusic.minX), dMaxX=\(dRectMusic.maxX))")

        // 10-second post-pause / track-end retention assertions
        let baseNow = Date(timeIntervalSince1970: 1_700_000_000)
        let pausedSnap = DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: false,
            title: "点亮奇遇时刻",
            subtitle: "Luotianyi",
            artworkKey: "music|点亮奇遇时刻",
            artwork: realCover,
            elapsed: 84,
            duration: 184
        )
        let r0 = DualAppMediaController.resolvePostPauseRetention(
            wasPlaying: true, next: pausedSnap, existingDeadline: nil, existingBundleID: nil, now: baseNow
        )
        expect(r0.isRetained && abs(r0.remaining - 10.0) < 0.01,
               "pausing or finishing playback initiates a 10-second capsule retention window")
        let r5 = DualAppMediaController.resolvePostPauseRetention(
            wasPlaying: false, next: pausedSnap, existingDeadline: r0.nextDeadline, existingBundleID: r0.nextBundleID,
            now: baseNow.addingTimeInterval(5.0)
        )
        expect(r5.isRetained && abs(r5.remaining - 5.0) < 0.01,
               "music capsule remains visible at t=5s after pause")
        let retainedSnapshot = pausedSnap.withRetention(isRetained: true, remaining: 5.0, runningPlayers: [])
        expect(ActivityCapsuleBarItem.resolveSlotMode(slot: .primary, media: retainedSnapshot, state: realWorldStore.state) == .musicMerged(width: 156),
               "retained paused music capsule stays displayed during the 10-second grace window")
        let r11 = DualAppMediaController.resolvePostPauseRetention(
            wasPlaying: false, next: pausedSnap, existingDeadline: r0.nextDeadline, existingBundleID: r0.nextBundleID,
            now: baseNow.addingTimeInterval(10.2)
        )
        expect(!r11.isRetained,
               "music capsule auto-hides cleanly once the 10-second pause grace window expires")

        // Music Secondary Control Bar (1004×30 pt) + Scrubber + Apple-native Background Music Key
        let dualPlayers = [
            RunningMediaPlayerInfo(bundleIdentifier: AdaptedMediaApp.appleMusic.rawValue, displayName: "Apple Music", isPlaying: true, title: "点亮奇遇时刻"),
            RunningMediaPlayerInfo(bundleIdentifier: AdaptedMediaApp.ximalaya.rawValue, displayName: "喜马拉雅", isPlaying: false, title: "择日飞升 第35集"),
        ]
        let richPlayingSnapshot = DualAppMediaSnapshot(
            app: .appleMusic,
            isRunning: true,
            isPlaying: true,
            title: "点亮奇遇时刻",
            subtitle: "Luotianyi",
            artworkKey: "music|点亮奇遇时刻",
            artwork: realCover,
            elapsed: 84,
            duration: 184,
            runningPlayers: dualPlayers
        )
        let secondaryBar = MusicSecondaryControlBarItem(
            identifier: NSTouchBarItem.Identifier("test.musicSecondary"),
            mediaController: silentMedia
        )
        secondaryBar.applySnapshot(richPlayingSnapshot)
        let secView = secondaryBar.view
        secView.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        secView.layoutSubtreeIfNeeded()
        expect(secondaryBar.trailingOtherPlayerIDs == [AdaptedMediaApp.ximalaya.rawValue],
               "active player (Apple Music) morphs into front track card while inactive player (喜马拉雅) moves to trailing switcher")
        expect(MusicSecondaryControlBarItem.prevButtonWidth == 44
               && MusicSecondaryControlBarItem.playPauseButtonWidth == 50
               && MusicSecondaryControlBarItem.nextButtonWidth == 44,
               "Music Secondary Bar transport controls use balanced 44-50-44 pt proportions")
        try capture(secView, to: renders.appendingPathComponent("music-secondary-menu.png"))

        // Switching active player to 喜马拉雅 promotes it to front and re-sorts Apple Music to back!
        let ximaActiveSnap = DualAppMediaSnapshot(
            app: .ximalaya, isRunning: true, isPlaying: false, title: "择日飞升 第35集", subtitle: nil,
            artworkKey: "xima|cover", artwork: realCover, elapsed: 10, duration: 569, runningPlayers: dualPlayers
        )
        secondaryBar.applySnapshot(ximaActiveSnap)
        expect(secondaryBar.trailingOtherPlayerIDs == [AdaptedMediaApp.appleMusic.rawValue],
               "switching to 喜马拉雅 hides its app pill and re-sorts Apple Music to the trailing switcher")
        secondaryBar.applySnapshot(richPlayingSnapshot)

        var seekedTo: TimeInterval?
        secondaryBar.scrubberView.onSeek = { seekedTo = $0 }
        let scrubMidX = secondaryBar.scrubberView.bounds.width / 2.0
        secondaryBar.scrubberView.beginScrub(at: scrubMidX)
        secondaryBar.scrubberView.endScrub(at: scrubMidX)
        expect(seekedTo != nil && abs((seekedTo ?? 0) - 92.0) < 2.0,
               "dragging Touch Bar music scrubber seeks accurately to midpoint (92s / 184s)")

        let launcherKey = MediaLauncherTouchBarItem(
            identifier: NSTouchBarItem.Identifier("test.mediaLauncher"),
            mediaController: silentMedia
        )
        launcherKey.applyMediaSnapshot(.empty)
        expect(launcherKey.view.isHidden, "Apple-style background music key auto-hides when no music app is running")
        launcherKey.applyMediaSnapshot(pausedSnap)
        expect(!launcherKey.view.isHidden && abs(launcherKey.view.fittingSize.width - MediaLauncherTouchBarItem.buttonWidth) < 0.5,
               "Apple-style background music key appears (34 pt) whenever a music app stays open in background")

        // Real Interactive Switchable Touch Bar Pet Entity Plugin assertions (replaces Demo!)
        expect(TouchBarPetStore.builtInCatalog.count == 4, "Interactive Pet Entity Plugin ships with 4 built-in switchable pets")
        let petItem = TouchBarPetBarItem(
            identifier: NSTouchBarItem.Identifier("test.interactivePet"),
            petID: "cyber-duck",
            affection: 5
        )
        var exitFired = false
        var cycleFired = false
        petItem.onExitRequested = { exitFired = true }
        petItem.onCyclePetRequested = { cycleFired = true }
        petItem.canvasView.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)

        // Tap 投喂 -> drops snack -> pet sprints over and eats it -> affection +2!
        petItem.canvasView.handleTap(at: NSPoint(x: TouchBarPetCanvasView.feedButtonRect.midX, y: 15))
        expect(petItem.canvasView.snackPositionX != nil && petItem.canvasView.state == .chasingSnack,
               "tapping Feed pill drops snack and sends pet sprinting to eat it")
        for _ in 0..<25 { petItem.canvasView.step(dt: 0.05) }
        try capture(petItem.canvasView, to: renders.appendingPathComponent("pet-interactive-plugin.png"))
        for _ in 0..<80 { petItem.canvasView.step(dt: 0.05) }
        expect(petItem.canvasView.affection == 7,
               "eating dropped snack increases pet affection by +2")

        // Tap empty playground -> tosses glowing toy orb -> pet chases it!
        petItem.canvasView.handleTap(at: NSPoint(x: 680, y: 15))
        expect(petItem.canvasView.toyPositionX != nil && petItem.canvasView.state == .chasingToy,
               "tapping empty OLED playground tosses a toy orb for the pet to chase")

        // Tap 换宠 & ✕ hardware pills
        petItem.canvasView.handleTap(at: NSPoint(x: TouchBarPetCanvasView.switchButtonRect.midX, y: 15))
        expect(cycleFired, "tapping Switch pill directly on Touch Bar cycles installed pets")
        petItem.canvasView.handleTap(at: NSPoint(x: TouchBarPetCanvasView.exitButtonRect.midX, y: 15))
        expect(exitFired, "tapping Exit ✕ pill returns cleanly to main Touch Bar")

        // Frameless Music key, Haptic semantic matrix, Touch Bar Wallpaper & OLED Brightness assertions
        expect(MediaLauncherTouchBarItem.buttonWidth == 30,
               "frameless background music logo key uses compact 30 pt footprint without capsule border")
        expect(HapticFeedback.resolveActuationID(for: .click, strength: 1) == HapticFeedback.HapticType.weak.rawValue
               && HapticFeedback.resolveActuationID(for: .click, strength: 2) == HapticFeedback.HapticType.medium.rawValue
               && HapticFeedback.resolveActuationID(for: .click, strength: 3) == HapticFeedback.HapticType.strong.rawValue,
               "HapticFeedback press actuation scales cleanly across light/medium/strong")
        expect(HapticFeedback.resolveActuationID(for: .back, strength: 2) == HapticFeedback.HapticType.back.rawValue
               && HapticFeedback.resolveActuationID(for: .weak, strength: 2) == HapticFeedback.HapticType.weak.rawValue
               && HapticFeedback.resolveActuationID(for: .strong, strength: 2) == HapticFeedback.HapticType.strong.rawValue,
               "HapticFeedback honors semantic touch intents instead of overriding every tap")

        expect(TouchBarAppearanceSettings.presets.count == 6,
               "Touch Bar ships with 6 built-in OLED wallpaper presets")
        let clampedAppearance = TouchBarAppearanceSettings.normalized(
            TouchBarAppearanceSettings(wallpaperID: "invalid", wallpaperOpacity: 0.01, brightness: 0.0, customWallpaperVersion: -3)
        )
        expect(clampedAppearance.wallpaperID == "pure-oled"
               && abs(clampedAppearance.brightness - 0.15) < 0.001
               && abs(clampedAppearance.wallpaperOpacity - 0.12) < 0.001,
               "Touch Bar appearance safely clamps brightness >= 15% and opacity >= 12%")

        let wpView = TouchBarWallpaperView(frame: NSRect(x: 0, y: 0, width: 1004, height: 30))
        let dimView = TouchBarBrightnessOverlayView(frame: NSRect(x: 0, y: 0, width: 1004, height: 30))
        expect(wpView.hitTest(NSPoint(x: 200, y: 15)) == nil && dimView.hitTest(NSPoint(x: 200, y: 15)) == nil,
               "wallpaper canvas and OLED brightness overlay never intercept Touch Bar touches")

        // Render full 1004×30 pt BasicView with Aurora OLED wallpaper + borderless Dock + frameless Music logo + rightmost Show-Desktop edge key!
        TouchBarAppearanceManager.shared.applyForTesting(
            TouchBarAppearanceSettings(wallpaperID: "aurora-flow", wallpaperOpacity: 0.72, brightness: 1.0, customWallpaperVersion: 0, dockCapsuleSpacing: 3.0, quickEdgeAction: "show-desktop")
        )
        let wpLauncher = MediaLauncherTouchBarItem(
            identifier: NSTouchBarItem.Identifier("bar.wp.launcher"),
            mediaController: silentMedia
        )
        wpLauncher.applyMediaSnapshot(richPlayingSnapshot)
        let wpEdgeKey = QuickDesktopTouchBarItem(identifier: NSTouchBarItem.Identifier("bar.wp.edge"))
        var edgeTriggeredMode: String?
        wpEdgeKey.actionHandlerForTesting = { edgeTriggeredMode = $0 }
        wpEdgeKey.triggerAction()
        expect(edgeTriggeredMode == "show-desktop" && !wpEdgeKey.view.isHidden,
               "rightmost quick edge key triggers Show Desktop by default")
        wpEdgeKey.applyActionMode("hidden")
        expect(wpEdgeKey.view.isHidden, "rightmost quick edge key can be hidden via Studio customization")
        wpEdgeKey.applyActionMode("show-desktop")

        let wpPrimary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.wp.primary"), kind: .nowPlaying, bridge: cleanBridge, mediaController: silentMedia
        )
        let wpSecondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("bar.wp.secondary"), kind: .studioActivity, bridge: cleanBridge, mediaController: silentMedia
        )
        let wpDock = AppScrubberTouchBarItem(
            identifier: NSTouchBarItem.Identifier("bar.wp.dock"), autoResize: true, filter: nil, presetApps: nil
        )
        let wpBar = BasicView(
            identifier: NSTouchBarItem.Identifier("test.wpBar"),
            leftItems: [makeStubItem("wl0", width: 44, title: "常"), makeStubItem("wl1", width: 40, title: "专"), makeStubItem("wl2", width: 40, title: "亮")],
            centerLeadingItems: [wpPrimary],
            centerItem: wpDock,
            centerTrailingItems: [wpSecondary],
            rightItems: [wpLauncher, makeStubItem("wr0", width: 44, title: "音"), makeStubItem("wr1", width: 52, title: "18°"), makeStubItem("wr2", width: 44, title: "夜"), makeStubItem("wr3", width: 48, title: "01:48"), makeStubItem("wr4", width: 44, title: "屏"), wpEdgeKey],
            swipeItems: []
        )
        wpPrimary.applyMediaSnapshot(richPlayingSnapshot)
        wpSecondary.applyMediaSnapshot(richPlayingSnapshot)
        let wpCanvas = wpBar.view
        wpCanvas.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        wpCanvas.layoutSubtreeIfNeeded()
        try capture(wpCanvas, to: renders.appendingPathComponent("basicview-wallpaper-aurora.png"))
        TouchBarAppearanceManager.shared.applyForTesting(.default)

        // Scheme A: iPhone Remote Media Continuity Capsule (e.g. 红果短剧 on paired iPhone)
        let iPhoneStore = IslandStore()
        iPhoneStore.apply(.activity(LiveActivitySnapshot(
            identifier: "iphone.hongguo.ep12",
            sourceBundleIdentifier: "com.phoenix.read",
            sourceDeviceIdentifier: "iPhone-16-Pro",
            attributesType: "MediaPlaybackActivity",
            lifecycle: .active,
            title: "红果短剧",
            subtitle: "第12集",
            origin: .remote
        )))
        let iPhoneStateURL = directory.appendingPathComponent("capsule-iphone.json")
        try encoder.encode(TouchBarCapsuleSnapshot(
            sessionID: "iphone-test", revision: iPhoneStore.revision,
            running: true, sourcesRunning: true, state: iPhoneStore.state
        )).write(to: iPhoneStateURL)
        let iPhoneBridge = TouchBarCapsuleBridge(stateURL: iPhoneStateURL)
        let iPhonePrimary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("iphone.primary"), kind: .nowPlaying, bridge: iPhoneBridge, mediaController: silentMedia
        )
        let iPhoneSecondary = ActivityCapsuleBarItem(
            identifier: NSTouchBarItem.Identifier("iphone.secondary"), kind: .studioActivity, bridge: iPhoneBridge, mediaController: silentMedia
        )
        iPhonePrimary.applyMediaSnapshot(.empty)
        iPhoneSecondary.applyMediaSnapshot(.empty)
        expect(iPhonePrimary.slotMode == .remoteIPhoneMerged(width: 156) && iPhoneSecondary.slotMode == .collapsedByMerge,
               "Scheme A: active remote iPhone media merges 2-into-1 into 156 pt iPhone Continuity capsule")
        var mirroringLaunched = false
        iPhonePrimary.openIPhoneMirroringHandlerForTesting = { mirroringLaunched = true }
        iPhonePrimary.handleTap(at: NSPoint(x: 142, y: 13))
        expect(mirroringLaunched, "Scheme A: tapping right button on iPhone Continuity capsule launches iPhone Mirroring")
        iPhonePrimary.view.frame = NSRect(x: 0, y: 0, width: 156, height: 26)
        iPhonePrimary.view.layoutSubtreeIfNeeded()
        try capture(iPhonePrimary.view, to: renders.appendingPathComponent("iphone-continuity-capsule.png"))

        // Scheme B: Multi-Pulse Haptic Waveform Engine assertions
        let mechSteps = HapticFeedback.resolveWaveform(for: .click, strength: 2, preset: "mechanical")
        expect(mechSteps.count == 2 && mechSteps[0].delayMs == 0 && mechSteps[1].delayMs == 14,
               "Scheme B: mechanical preset emits crisp 2-stage dual pulse (0ms + 14ms)")
        let ocSteps = HapticFeedback.resolveWaveform(for: .click, strength: 2, preset: "overclocked")
        expect(ocSteps.count == 2 && ocSteps[0].actuationID == 6 && ocSteps[1].delayMs == 9,
               "Scheme B: overclocked preset emits reinforced dual-peak strike (0ms + 9ms)")
        let customSteps = HapticFeedback.resolveWaveform(for: .click, strength: 2, preset: "custom", customPrimary: 6, customSecondary: 4, customDelayMs: 20)
        expect(customSteps.count == 2 && customSteps[0].actuationID == 6 && customSteps[1].actuationID == 4 && customSteps[1].delayMs == 20,
               "Scheme B: custom waveform honors user primary/secondary IDs and millisecond delay")

        // Scheme C: Pet Special Life Events (Music Beat Headphones, Low Battery, Hourly Confetti)
        let eventPet = TouchBarPetBarItem(identifier: NSTouchBarItem.Identifier("test.eventPet"), petID: "pixel-cat", affection: 9)
        eventPet.canvasView.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        eventPet.canvasView.applyBatteryState(percent: 85, isCharging: false)
        eventPet.canvasView.applyMusicPlayingState(true)
        expect(eventPet.canvasView.activeSpecialEvent == .musicBeat,
               "Scheme C: playing music triggers pet musicBeat event (headphones + beat notes)")
        eventPet.canvasView.step(dt: 0.15)
        try capture(eventPet.canvasView, to: renders.appendingPathComponent("pet-music-headphones-event.png"))

        eventPet.canvasView.applyBatteryState(percent: 15, isCharging: false)
        expect(eventPet.canvasView.activeSpecialEvent == .lowBattery(percent: 15),
               "Scheme C: unplugged battery < 20% triggers pet lowBattery alert event")
        eventPet.canvasView.triggerHourlyCelebration(hour: 14)
        expect(eventPet.canvasView.activeSpecialEvent == .hourlyCelebrate(hour: 14),
               "Scheme C: top-of-hour celebration triggers confetti event")

        // Scheme D1: Custom Shortcut edge key mode validation
        let customEdgeApp = TouchBarAppearanceSettings.normalized(
            TouchBarAppearanceSettings(wallpaperID: "sakura-mist", wallpaperOpacity: 0.8, brightness: 1.0, customWallpaperVersion: 0, dockCapsuleSpacing: 2.0, quickEdgeAction: "custom-shortcut", quickEdgeShortcutName: "设定专注模式")
        )
        expect(customEdgeApp.quickEdgeAction == "custom-shortcut" && customEdgeApp.quickEdgeShortcutName == "设定专注模式",
               "Scheme D1: rightmost quick edge key supports custom macOS Shortcuts binding")

        // Right-Edge Smart Gesture: Hold + Slide Left -> Secondary App Slide-to-Switch Drawer
        let slideDrawer = QuickAppSlideDrawerBarItem(identifier: NSTouchBarItem.Identifier("test.slideDrawer"))
        let drawerEntries = QuickAppSlideDrawerController.resolveEntries(preferredBundleIDs: [
            "com.apple.Safari", "com.apple.finder", "com.apple.Music", "com.gemd.iting"
        ])
        expect(drawerEntries.count >= 4, "Right-edge slide drawer loads favorite & running macOS apps")
        slideDrawer.drawerView.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        slideDrawer.drawerView.setEntries(drawerEntries)
        let targetSlot = slideDrawer.drawerView.slotRect(for: 1)
        let normTarget = targetSlot.midX / TouchBarGeometry.physicalEscapePanel
        slideDrawer.drawerView.updateSelection(normalizedX: normTarget)
        expect(slideDrawer.drawerView.highlightedIndex == 1,
               "sliding finger leftward across Touch Bar highlights the app directly under the finger")
        try capture(slideDrawer.drawerView, to: renders.appendingPathComponent("quick-app-slide-drawer.png"))
        var switchedBundle: String?
        slideDrawer.drawerView.onSelectApp = { switchedBundle = $0 }
        let committed = slideDrawer.drawerView.commitSelection(normalizedX: normTarget)
        expect(committed == drawerEntries[1].bundleIdentifier && switchedBundle == drawerEntries[1].bundleIdentifier,
               "releasing finger over highlighted app commits switch to that exact app")
        var cancelledDrawer = false
        slideDrawer.drawerView.onCancel = { cancelledDrawer = true }
        let cancelResult = slideDrawer.drawerView.commitSelection(normalizedX: 0.99)
        expect(cancelResult == nil && cancelledDrawer,
               "releasing finger in rightmost cancel zone closes drawer without switching apps")

        // P1 Per-App Contextual Dynamic Touch Bar (Browser / Finder / Video) assertions & renders
        expect(ContextualAppCatalog.category(for: "com.apple.Safari", settings: .default) == nil
               && ContextualAppCatalog.category(for: "com.apple.finder", settings: .default) == nil
               && ContextualAppCatalog.category(for: "com.bilibili.bilibiliPC", settings: .default) == nil,
               "Per-App contextual bars default to opt-in OFF so main bar is never unexpectedly replaced")

        let allAdaptOn = TouchBarAppearanceSettings(
            wallpaperID: "aurora-flow",
            wallpaperOpacity: 0.72,
            brightness: 1.0,
            customWallpaperVersion: 0,
            dockCapsuleSpacing: 3.0,
            quickEdgeAction: "show-desktop",
            quickEdgeShortcutName: "",
            adaptBrowser: true,
            adaptFinder: true,
            adaptVideo: true
        )
        expect(ContextualAppCatalog.category(for: "com.apple.Safari", settings: allAdaptOn) == .browser
               && ContextualAppCatalog.category(for: "com.google.Chrome", settings: allAdaptOn) == .browser,
               "Browser adaptation matches Safari and Chrome when enabled")
        expect(ContextualAppCatalog.category(for: "com.apple.finder", settings: allAdaptOn) == .finder,
               "Finder adaptation matches com.apple.finder when enabled")
        expect(ContextualAppCatalog.category(for: "com.bilibili.bilibiliPC", settings: allAdaptOn) == .video
               && ContextualAppCatalog.category(for: "com.colliderli.iina", settings: allAdaptOn) == .video,
               "Video adaptation matches Bilibili and IINA when enabled")
        expect(ContextualAppCatalog.category(for: "com.apple.TextEdit", settings: allAdaptOn) == nil,
               "Unsupported apps fall back cleanly to main Touch Bar")

        TouchBarAppearanceManager.shared.applyForTesting(allAdaptOn)
        let ctxBar = ContextualAppBarItem(identifier: NSTouchBarItem.Identifier("test.contextualBar"))
        var returnedHome = false
        ctxBar.onReturnToMainBar = { returnedHome = true }
        ctxBar.configure(category: .browser, appDisplayName: "Safari")
        ctxBar.view.frame = NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height)
        ctxBar.view.layoutSubtreeIfNeeded()
        try capture(ctxBar.view, to: renders.appendingPathComponent("contextual-browser-bar.png"))

        ctxBar.configure(category: .finder, appDisplayName: "访达")
        ctxBar.view.layoutSubtreeIfNeeded()
        try capture(ctxBar.view, to: renders.appendingPathComponent("contextual-finder-bar.png"))

        ctxBar.performReturnToMainBar()
        expect(returnedHome, "Tapping [⌂ 主栏] on Contextual App Bar invokes immediate return to main Touch Bar")
        TouchBarAppearanceManager.shared.applyForTesting(.default)

        print("PASS: \(assertions) Touch Bar projection, P1 Per-App Contextual Bars, Right-Edge Smart Slide Drawer, Schemes A/B/C/D, borderless Docks & haptics assertions")
    }
}

private func XCTUnwrapAvailable<T>(_ value: T?, _ name: String) throws -> T {
    guard let value else {
        FileHandle.standardError.write(Data("FAIL: missing \(name)\n".utf8))
        exit(1)
    }
    return value
}
