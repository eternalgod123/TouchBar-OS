import Cocoa
import UniformTypeIdentifiers
import WebKit

final class StudioAppDelegate: NSObject, NSApplicationDelegate, WKUIDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var server: Process?
    private var capsulePlugin: CapsulePluginController?
    private let port = 7187
    private let engineIdentifier = "app.mtmr.studio.activities.engine"
    private let supportDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MTMR Studio Activities", isDirectory: true)

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        preparePreviewPreset()
        startCapsulePlugin()
        startCapsuleCommandListener()
        launchTouchBarEngine()
        createWindow()
        startStudioServer()
        loadWhenReady(attempt: 0)
    }

    private var engineURL: URL? {
        Bundle.main.url(forResource: "MTMR Enhanced", withExtension: "app")
    }

    private func preparePreviewPreset() {
        guard let preset = Bundle.main.url(forResource: "activity-prototype", withExtension: "json", subdirectory: "Studio") else {
            showFatalError("应用包中缺少双胶囊预设。")
            return
        }
        let destination = supportDirectory.appendingPathComponent("items.json")
        do {
            try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.copyItem(at: preset, to: destination)
            }
        } catch {
            showFatalError("无法准备独立测试配置：\(error.localizedDescription)")
        }
    }

    private func startCapsulePlugin() {
        guard let manifestURL = Bundle.main.url(
            forResource: "capsule-plugin",
            withExtension: "json",
            subdirectory: "Studio"
        ) else {
            showFatalError("应用包中缺少实时胶囊插件清单。")
            return
        }
        do {
            let manifest = try CapsulePluginManifest.load(from: manifestURL)
            let plugin = CapsulePluginController(manifest: manifest, directory: supportDirectory)
            capsulePlugin = plugin
            plugin.start()
        } catch {
            showFatalError("无法加载实时胶囊插件：\(error.localizedDescription)")
        }
    }

    private func startCapsuleCommandListener() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(receiveCapsuleCommand(_:)),
            name: .touchIslandCapsuleCommand,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func receiveCapsuleCommand(_ notification: Notification) {
        guard let payload = notification.userInfo?["payload"] as? String else { return }
        let data = Data(payload.utf8)
        do {
            let command = try JSONDecoder().decode(IslandBridgeCommand.self, from: data)
            DispatchQueue.main.async { [weak self] in
                self?.capsulePlugin?.perform(command)
            }
        } catch {
            NSLog("Invalid Touch Bar capsule command: \(error.localizedDescription)")
        }
    }

    private func launchTouchBarEngine() {
        guard let engineURL = engineURL else {
            showFatalError("应用包中缺少 MTMR Enhanced。")
            return
        }
        // The preview has its own engine identity; the stable app's files are never replaced.
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: engineIdentifier)
            + NSRunningApplication.runningApplications(withBundleIdentifier: "com.toxblh.mtmr")
        for app in running where app.bundleURL != engineURL {
            app.terminate()
        }
        if running.contains(where: { $0.bundleURL == engineURL && !$0.isTerminated }) {
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.environment = [
            "MTMR_STUDIO_SUPPORT_DIRECTORY": supportDirectory.path,
            "MTMR_STUDIO_DEFAULTS_DOMAIN": engineIdentifier,
        ]
        configuration.activates = false
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: engineURL, configuration: configuration) { _, error in
            if let error = error { NSLog("MTMR Engine: \(error.localizedDescription)") }
        }
    }

    private func startStudioServer() {
        guard let script = Bundle.main.url(forResource: "server", withExtension: "py", subdirectory: "Studio") else {
            showFatalError("应用包中缺少 Studio 服务。")
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [script.path, "--host", "127.0.0.1", "--port", String(port)]
        process.currentDirectoryURL = script.deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["MTMR_STUDIO_ENGINE"] = engineURL?.path
        environment["MTMR_STUDIO_SUPPORT_DIRECTORY"] = supportDirectory.path
        environment["MTMR_STUDIO_DEFAULTS_DOMAIN"] = engineIdentifier
        process.environment = environment
        let logURL = supportDirectory.appendingPathComponent("studio-server.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        if let log = try? FileHandle(forWritingTo: logURL) {
            log.seekToEndOfFile()
            process.standardOutput = log
            process.standardError = log
        }
        do {
            try process.run()
            server = process
        } catch {
            showFatalError("无法启动 Studio：\(error.localizedDescription)")
        }
    }

    private func createWindow() {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.uiDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground")

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "TouchBar OS"
        window.minSize = NSSize(width: 920, height: 640)
        window.backgroundColor = NSColor(calibratedRed: 0.086, green: 0.086, blue: 0.09, alpha: 1)
        window.contentView = webView
        window.center()
        window.setFrameAutosaveName("TouchBar OS Main Window")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func loadWhenReady(attempt: Int) {
        let base = URL(string: "http://127.0.0.1:\(port)")!
        URLSession.shared.dataTask(with: base.appendingPathComponent("api/state")) { [weak self] data, response, _ in
            guard let self = self else { return }
            let ready = (response as? HTTPURLResponse)?.statusCode == 200 && data != nil
            DispatchQueue.main.async {
                if ready {
                    self.webView.load(URLRequest(url: base))
                } else if attempt < 30 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        self.loadWhenReady(attempt: attempt + 1)
                    }
                } else {
                    self.showFatalError("Studio 服务未能启动，请查看应用支持目录中的 studio-server.log。")
                }
            }
        }.resume()
    }

    private func showFatalError(_ message: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "TouchBar OS 无法启动"
            alert.informativeText = message
            alert.runModal()
        }
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 TouchBar OS", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 TouchBar OS", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - WKUIDelegate (Enables native macOS Finder file picker for wallpaper & custom pet uploads)

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.allowedContentTypes = [.image, .png, .jpeg, .heic, .tiff, .gif, .webP]
        panel.prompt = "选择图片"
        panel.beginSheetModal(for: window) { response in
            completionHandler(response == .OK ? panel.urls : nil)
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = "TouchBar OS"
        alert.informativeText = message
        alert.beginSheetModal(for: window) { _ in completionHandler() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        capsulePlugin?.stop()
        capsulePlugin = nil
        server?.terminate()
    }
}

@main
@MainActor
struct StudioMain {
    static func main() {
        let application = NSApplication.shared
        let delegate = StudioAppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        application.run()
    }
}
