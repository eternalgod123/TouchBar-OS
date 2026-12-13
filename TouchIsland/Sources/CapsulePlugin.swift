import Cocoa
import Foundation

struct CapsulePluginManifest: Equatable, Codable {
    var id: String
    var name: String
    var version: String
    var entryPoint: String
    var capabilities: [String]

    static func load(from url: URL) throws -> CapsulePluginManifest {
        try JSONDecoder().decode(CapsulePluginManifest.self, from: Data(contentsOf: url))
    }
}

struct CapsuleSlotTrace: Equatable, Codable {
    var slot: String
    var presentation: String
    var identity: String
    var kind: String
    var priority: Int
    var source: String
    var origin: String?
    var lifecycle: String?
    var title: String?
}

struct CapsuleSourceTrace: Equatable, Codable {
    var identity: String
    var kind: String
    var priority: Int
    var source: String
    var origin: String?
    var lifecycle: String
    var selectedSlot: String?
}

struct CapsulePluginEvent: Equatable, Codable {
    var id: String
    var revision: UInt64
    var timestamp: Date
    var event: String
    var source: String
    var detail: String
    var before: [CapsuleSlotTrace]
    var after: [CapsuleSlotTrace]
}

struct CapsulePluginSnapshot: Equatable, Codable {
    var plugin: CapsulePluginManifest
    var sessionID: String
    var revision: UInt64
    var updatedAt: Date
    var running: Bool
    var sourcesRunning: Bool
    var status: String
    var slots: [CapsuleSlotTrace]
    var sources: [CapsuleSourceTrace]
    var recentEvents: [CapsulePluginEvent]
    var state: IslandState
}

/// Editor-facing plugin adapter. The IslandStore and realtime parsers remain unchanged.
/// All editor views and future Touch Bar bridges consume this same snapshot.
final class CapsulePluginController {
    let manifest: CapsulePluginManifest
    let directory: URL
    private(set) var snapshot: CapsulePluginSnapshot

    private let store = IslandStore()
    private var realtimeSource: RealtimeIslandSource?
    private var microphoneModeController: MicrophoneModeController?
    private var recentEvents: [CapsulePluginEvent] = []
    private var isRunning = false
    private var status = "胶囊插件已加载，等待启动。"
    private let sessionID = UUID().uuidString

    private var stateURL: URL { directory.appendingPathComponent("capsule-state.json") }
    private var eventsURL: URL { directory.appendingPathComponent("capsule-events.jsonl") }

    init(manifest: CapsulePluginManifest, directory: URL) {
        self.manifest = manifest
        self.directory = directory
        let state = IslandState()
        self.snapshot = CapsulePluginSnapshot(
            plugin: manifest,
            sessionID: sessionID,
            revision: 0,
            updatedAt: Date(),
            running: false,
            sourcesRunning: false,
            status: status,
            slots: [],
            sources: [],
            recentEvents: [],
            state: state
        )
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            NSLog("Capsule plugin initialization failed: \(error.localizedDescription)")
        }
        snapshot.slots = Self.slotTraces(state)
        snapshot.sources = Self.sourceTraces(state)
        persistSnapshot()
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        do {
            try Data().write(to: eventsURL)
        } catch {
            NSLog("Capsule event stream reset failed: \(error.localizedDescription)")
        }
        recordLifecycle(event: "plugin.started", source: manifest.id, detail: "胶囊插件与实时状态流已启动。")

        let source = RealtimeIslandSource()
        source.onEvent = { [weak self] event in self?.apply(event) }
        source.onStatus = { [weak self] message in
            self?.recordLifecycle(event: "source.status", source: "system", detail: message)
        }
        realtimeSource = source
        source.start()

        let microphoneController = MicrophoneModeController()
        microphoneController.onChange = { [weak self] microphone in
            self?.apply(.microphone(microphone))
        }
        microphoneModeController = microphoneController
        microphoneController.start()
        persistSnapshot()
    }

    func stop() {
        guard isRunning else { return }
        realtimeSource?.stop()
        realtimeSource = nil
        microphoneModeController?.stop()
        microphoneModeController = nil
        isRunning = false
        recordLifecycle(event: "plugin.stopped", source: manifest.id, detail: "胶囊插件已停止；状态流保留。")
    }

    /// Touch Bar interactions return through this one command entry. Source caches and slot ranking
    /// stay in IslandStore; opening an app or changing a microphone mode never fabricates activity state.
    func perform(_ command: IslandBridgeCommand) {
        let before = Self.slotTraces(store.state)
        store.perform(command)
        var eventName = "interaction.command"
        var detail = "Touch Bar 命令已接收。"

        switch command {
        case .tap(let kind):
            eventName = "interaction.tap"
            detail = "slot=\(kind.rawValue) presentation=\(store.state.presentations[kind]?.rawValue ?? "hidden")"
        case .collapse:
            eventName = "interaction.collapse"
            detail = "Touch Bar 已收起展开面板。"
        case .openSourceActivity:
            eventName = "interaction.openSource"
            detail = "旧版打开来源命令；未指定槽位，因此不执行。"
        case .performActivityAction(let action):
            eventName = "interaction.action"
            detail = action
            if action == "microphoneModes" {
                microphoneModeController?.showSystemModeSelector()
                detail = "已请求打开 macOS 原生麦克风模式选择器。"
            } else if action.hasPrefix("openSource:") {
                let rawSlot = String(action.dropFirst("openSource:".count))
                if let kind = IslandKind(rawValue: rawSlot) {
                    detail = openSource(in: kind)
                } else {
                    detail = "来源槽位无效，未打开应用。"
                }
            } else if action.hasPrefix("openBundle:") {
                detail = openSource(bundleIdentifier: String(action.dropFirst("openBundle:".count)))
            }
        }

        record(
            event: eventName,
            source: "touchbar",
            detail: detail,
            before: before,
            after: Self.slotTraces(store.state)
        )
    }

    private func openSource(in kind: IslandKind) -> String {
        guard let content = store.state.content(for: kind) else { return "槽位已空闲，未打开应用。" }
        let bundleIdentifier: String?
        if let activity = content.activity {
            bundleIdentifier = activity.sourceBundleIdentifier
        } else {
            bundleIdentifier = content.access?.attributions.first(where: {
                $0.isActive && $0.bundleIdentifier != nil
            })?.bundleIdentifier
        }
        guard let bundleIdentifier else { return "未找到可打开的本机来源应用。" }
        return openSource(bundleIdentifier: bundleIdentifier)
    }

    /// Kept internal so adapter tests can verify that an exact source row returns through this path.
    func openSource(bundleIdentifier: String) -> String {
        let identifier = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty, identifier == bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
            return "来源标识无效或应用未安装，未打开其他程序：\(bundleIdentifier)。"
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { NSLog("Capsule source open failed: \(error.localizedDescription)") }
        }
        return "已请求打开指定来源应用：\(identifier)。"
    }

    /// Also used by deterministic integration tests; production events come from RealtimeIslandSource.
    func apply(_ event: IslandSourceEvent) {
        let before = Self.slotTraces(store.state)
        store.apply(event)
        let after = Self.slotTraces(store.state)
        let description = Self.describe(event)
        record(
            event: description.event,
            source: description.source,
            detail: description.detail,
            before: before,
            after: after
        )
    }

    private func recordLifecycle(event: String, source: String, detail: String) {
        if event == "source.status" { status = detail }
        let traces = Self.slotTraces(store.state)
        record(event: event, source: source, detail: detail, before: traces, after: traces)
    }

    private func record(
        event: String,
        source: String,
        detail: String,
        before: [CapsuleSlotTrace],
        after: [CapsuleSlotTrace]
    ) {
        let item = CapsulePluginEvent(
            id: UUID().uuidString,
            revision: store.revision,
            timestamp: Date(),
            event: event,
            source: source,
            detail: detail,
            before: before,
            after: after
        )
        recentEvents.append(item)
        if recentEvents.count > 100 { recentEvents.removeFirst(recentEvents.count - 100) }
        appendEvent(item)
        persistSnapshot()
    }

    private func appendEvent(_ event: CapsulePluginEvent) {
        do {
            var data = try Self.encoder.encode(event)
            data.append(0x0A)
            if !FileManager.default.fileExists(atPath: eventsURL.path) {
                try data.write(to: eventsURL)
            } else {
                let handle = try FileHandle(forWritingTo: eventsURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            }
        } catch {
            NSLog("Capsule event append failed: \(error.localizedDescription)")
        }
    }

    private func persistSnapshot() {
        snapshot = CapsulePluginSnapshot(
            plugin: manifest,
            sessionID: sessionID,
            revision: store.revision,
            updatedAt: Date(),
            running: isRunning,
            sourcesRunning: realtimeSource?.isRunning == true,
            status: status,
            slots: Self.slotTraces(store.state),
            sources: Self.sourceTraces(store.state),
            recentEvents: recentEvents,
            state: store.state
        )
        do {
            try Self.encoder.encode(snapshot).write(to: stateURL, options: .atomic)
        } catch {
            NSLog("Capsule snapshot write failed: \(error.localizedDescription)")
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func slotTraces(_ state: IslandState) -> [CapsuleSlotTrace] {
        IslandKind.allCases.map { kind in
            guard let content = state.content(for: kind) else {
                return CapsuleSlotTrace(
                    slot: kind.rawValue,
                    presentation: IslandPresentation.hidden.rawValue,
                    identity: "empty:\(kind.rawValue)",
                    kind: "empty",
                    priority: 0,
                    source: "none",
                    origin: nil,
                    lifecycle: nil,
                    title: nil
                )
            }
            return CapsuleSlotTrace(
                slot: kind.rawValue,
                presentation: state.presentations[kind]?.rawValue ?? "hidden",
                identity: content.identity,
                kind: contentKind(content),
                priority: content.presentationPriority,
                source: contentSource(content),
                origin: content.activity?.origin.rawValue,
                lifecycle: content.activity?.lifecycle.rawValue,
                title: content.activity?.title
            )
        }
    }

    private static func sourceTraces(_ state: IslandState) -> [CapsuleSourceTrace] {
        var candidates: [IslandSlotContent] = []
        if let activity = state.activity { candidates.append(.activity(activity)) }
        if let activity = state.computerActivity { candidates.append(.activity(activity)) }
        if let access = state.access?.criticalHardware { candidates.append(.hardware(access)) }
        if let access = state.access?.secondaryHardware { candidates.append(.secondaryHardware(access)) }
        return candidates.map { content in
            CapsuleSourceTrace(
                identity: content.identity,
                kind: contentKind(content),
                priority: content.presentationPriority,
                source: contentSource(content),
                origin: content.activity?.origin.rawValue,
                lifecycle: content.activity?.lifecycle.rawValue ?? "active",
                selectedSlot: state.slots.first(where: { $0.value.identity == content.identity })?.key.rawValue
            )
        }
        .sorted { first, second in
            if first.priority != second.priority { return first.priority > second.priority }
            return first.identity < second.identity
        }
    }

    private static func contentKind(_ content: IslandSlotContent) -> String {
        switch content {
        case .activity(let activity): return activity.isMediaActivity ? "media" : "activity"
        case .hardware: return "critical_hardware"
        case .secondaryHardware: return "secondary_hardware"
        }
    }

    private static func contentSource(_ content: IslandSlotContent) -> String {
        if let activity = content.activity { return activity.sourceBundleIdentifier }
        return content.access?.attributions.map {
            $0.bundleIdentifier ?? $0.displayName
        }.joined(separator: ",") ?? "none"
    }

    private static func describe(_ event: IslandSourceEvent) -> (event: String, source: String, detail: String) {
        switch event {
        case .activity(let activity):
            return (
                "activity.updated",
                activity.sourceBundleIdentifier,
                "origin=\(activity.origin.rawValue) lifecycle=\(activity.lifecycle.rawValue) priority=\(activity.presentationPriority)"
            )
        case .activityRemoved(let identifier):
            return ("activity.removed", identifier, "来源活动已移除，重新分配两个胶囊。")
        case .access(let access):
            let services = access.attributions.map(\.service).joined(separator: ",")
            return (
                "hardware.updated",
                "com.apple.controlcenter",
                "critical=\(access.criticalHardware?.attributions.count ?? 0) secondary=\(access.secondaryHardware?.attributions.count ?? 0) services=\(services)"
            )
        case .microphone(let microphone):
            return (
                "microphone.updated",
                "AVCaptureDevice",
                "active=\(microphone.activeMode.rawValue) preferred=\(microphone.preferredMode.rawValue)"
            )
        case .sourceUnavailable(let source):
            return ("source.unavailable", source.rawValue, "该来源不可用，其余来源继续运行。")
        }
    }

    deinit {
        stop()
    }
}
