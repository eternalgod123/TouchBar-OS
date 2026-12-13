import Cocoa
import SwiftUI

final class TouchIslandAppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private let model: IslandViewModel

    override init() {
        let isPreviewUITest = CommandLine.arguments.contains("--self-test-ui")
        model = IslandViewModel(mode: isPreviewUITest ? .preview : .realtime)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let hostingView = NSHostingView(rootView: TouchIslandRootView(model: model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1040, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "TouchIsland"
        window.minSize = NSSize(width: 940, height: 700)
        window.contentView = hostingView
        window.center()
        window.setFrameAutosaveName("TouchIsland Preview")
        window.makeKeyAndOrderFront(nil)
        self.window = window

        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 TouchIsland", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        NSApp.mainMenu = mainMenu
        NSApp.activate(ignoringOtherApps: true)

        if let flagIndex = CommandLine.arguments.firstIndex(of: "--self-test-realtime"),
           CommandLine.arguments.indices.contains(flagIndex + 1) {
            let output = CommandLine.arguments[flagIndex + 1]
            let delay = CommandLine.arguments.indices.contains(flagIndex + 2)
                ? Double(CommandLine.arguments[flagIndex + 2]) ?? 2.5
                : 2.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 6) {
                fputs("REALTIME_TEST_ERROR timed out\n", stderr)
                exit(1)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.verifyRealtimeSource(output: output)
            }
        }

        if let flagIndex = CommandLine.arguments.firstIndex(of: "--self-test-ui"),
           CommandLine.arguments.indices.contains(flagIndex + 1) {
            let output = CommandLine.arguments[flagIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                fputs("UI_TEST_ERROR timed out\n", stderr)
                exit(1)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.verifyWindowClicks(output: output)
            }
        }
    }

    private func verifyRealtimeSource(output: String) {
        guard model.mode == .realtime, model.isRealtimeSourceRunning, model.state.microphone != nil else {
            fputs("REALTIME_TEST_ERROR system channels or public microphone mode are unavailable\n", stderr)
            exit(1)
        }
        let containsPreviewActivity = [model.state.activity, model.state.computerActivity]
            .compactMap { $0 }
            .contains { $0.identifier.hasPrefix("preview.") }
        let containsPreviewAccess = model.state.access?.attributions.contains {
            $0.identifier.hasPrefix("preview.")
        } == true
        guard !containsPreviewActivity, !containsPreviewAccess else {
            fputs("REALTIME_TEST_ERROR preview fixtures leaked into realtime mode\n", stderr)
            exit(1)
        }
        guard let content = window?.contentView else {
            fputs("REALTIME_TEST_ERROR missing window\n", stderr)
            exit(1)
        }
        do {
            try capture(content: content, to: output)
        } catch {
            fputs("REALTIME_TEST_ERROR \(error.localizedDescription)\n", stderr)
            exit(1)
        }
        let primary = model.state.content(for: .primary)?.debugDescription ?? "none"
        let secondary = model.state.content(for: .secondary)?.debugDescription ?? "none"
        print("REALTIME_STATE primary=\(primary) secondary=\(secondary) phone=\(model.state.activity?.identifier ?? "none") computer=\(model.state.computerActivity?.identifier ?? "none") access=\(model.state.access?.attributions.count ?? 0) mic=\(model.state.microphone?.activeMode.rawValue ?? "none")")
        print("PASS: realtime mode launches both system channels without preview fixtures")
        NSApp.terminate(nil)
    }

    private func verifyWindowClicks(output: String) {
        guard let window, let content = window.contentView else {
            fputs("UI_TEST_ERROR missing window\n", stderr)
            exit(1)
        }
        content.layoutSubtreeIfNeeded()
        guard let primaryFrame = IslandViewRegistry.frames[.primary],
              let secondaryFrame = IslandViewRegistry.frames[.secondary] else {
            fputs("UI_TEST_ERROR missing button geometry\n", stderr)
            exit(1)
        }
        let primaryPoint = NSPoint(
            x: primaryFrame.midX,
            y: content.bounds.height - primaryFrame.midY
        )
        let secondaryPoint = NSPoint(
            x: secondaryFrame.midX,
            y: content.bounds.height - secondaryFrame.midY
        )
        print("UI_TEST_TARGETS \(primaryPoint), \(secondaryPoint)")
        sendClick(at: primaryPoint, to: window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            guard self.model.state.presentations[.primary] == .expanded,
                  self.model.state.presentations[.secondary] == .compact else {
                fputs("UI_TEST_ERROR primary click did not expand the left capsule\n", stderr)
                exit(1)
            }
            do {
                try self.capture(content: content, to: output)
            } catch {
                fputs("UI_TEST_ERROR \(error.localizedDescription)\n", stderr)
                exit(1)
            }
            self.sendClick(at: primaryPoint, to: window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self else { return }
                guard self.model.state.presentations[.primary] == .compact else {
                    fputs("UI_TEST_ERROR second primary click did not collapse\n", stderr)
                    exit(1)
                }
                self.sendClick(at: secondaryPoint, to: window)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self else { return }
                    guard self.model.state.presentations[.secondary] == .expanded,
                          self.model.state.presentations[.primary] == .compact else {
                        fputs("UI_TEST_ERROR secondary click did not switch expansion\n", stderr)
                        exit(1)
                    }
                    print("PASS: real window dynamic capsule expand/collapse and expansion switching")
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private func sendClick(at point: NSPoint, to window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            ) else { continue }
            NSApp.sendEvent(event)
        }
    }

    private func capture(content: NSView, to path: String) throws {
        guard let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else {
            throw NSError(domain: "TouchIsland.UITest", code: 1)
        }
        content.cacheDisplay(in: content.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "TouchIsland.UITest", code: 2)
        }
        try data.write(to: URL(fileURLWithPath: path))
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
func renderPreview(to path: String, expanded: IslandKind? = nil) throws {
    let renderer = ImageRenderer(content: TouchIslandRootView(
        model: IslandViewModel(expanded: expanded)
    ))
    renderer.proposedSize = ProposedViewSize(width: 1040, height: 780)
    renderer.scale = 1
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "TouchIsland.Render", code: 1)
    }
    try data.write(to: URL(fileURLWithPath: path))
    print(path)
}

let application = MainActor.assumeIsolated { NSApplication.shared }
@MainActor
func runTouchIsland() {
    if let flagIndex = CommandLine.arguments.firstIndex(of: "--render-preview"),
       CommandLine.arguments.indices.contains(flagIndex + 1) {
        do {
            application.appearance = NSAppearance(named: .darkAqua)
            let mode = CommandLine.arguments.indices.contains(flagIndex + 2)
                ? CommandLine.arguments[flagIndex + 2]
                : ""
            let expanded: IslandKind? = switch mode {
            case "access", "secondary": .secondary
            case "activity", "primary": .primary
            default: nil
            }
            try renderPreview(to: CommandLine.arguments[flagIndex + 1], expanded: expanded)
            exit(0)
        } catch {
            fputs("RENDER_ERROR \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    let delegate = TouchIslandAppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.regular)
    application.run()
}

MainActor.assumeIsolated { runTouchIsland() }
