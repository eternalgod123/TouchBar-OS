import Foundation

private func firstCapture(_ pattern: String, in line: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(line.startIndex..<line.endIndex, in: line)
    guard let match = regex.firstMatch(in: line, range: range),
          let valueRange = Range(match.range(at: 1), in: line) else { return nil }
    return String(line[valueRange])
}

private func activityLifecycle(_ rawValue: String) -> ActivityLifecycle? {
    switch rawValue {
    case "pending": return .pending
    case "active": return .active
    case "stale": return .stale
    case "ended": return .ended
    case "dismissed": return .dismissed
    default: return nil
    }
}

/// Converts observable system diagnostics into source-neutral events.
/// It never invents content that is not present in the event.
struct SystemActivityParser {
    private var activities: [String: LiveActivitySnapshot] = [:]
    private var updateSequence: [String: UInt64] = [:]
    private var sequence: UInt64 = 0

    mutating func parseActivityLine(_ line: String) -> [IslandSourceEvent] {
        if line.contains("Activity dismissed:") {
            guard let identifier = firstCapture(
                "Activity dismissed: ([0-9A-Fa-f-]{36})",
                in: line
            ) else { return [] }
            return removeActivity(identifier: identifier)
        }

        if line.contains("Activity payload updated:") {
            guard let identifier = firstCapture(
                "Activity payload updated: ([0-9A-Fa-f-]{36})",
                in: line
            ), var snapshot = activities[identifier] else { return [] }
            snapshot.updatedAt = Date()
            return upsert(snapshot)
        }

        if line.contains("Starting activity: id:") {
            guard let identifier = firstCapture(
                "Starting activity: id: ([0-9A-Fa-f-]{36})",
                in: line
            ) else { return [] }
            let sources = contentSources(in: line)
            guard let bundleIdentifier = sourceBundleIdentifier(in: line) else { return [] }
            let remoteDevice = firstCapture("deviceID: remote\\(\"([^\"]+)\"\\)", in: line)
            let existing = activities[identifier]
            let origin: ActivityOrigin
            if remoteDevice != nil || sources.contains("sync") {
                origin = .remote
            } else if line.contains("deviceID: local") {
                origin = .local
            } else {
                origin = existing?.origin ?? .unknown
            }
            var snapshot = existing ?? LiveActivitySnapshot(
                identifier: identifier,
                sourceBundleIdentifier: bundleIdentifier,
                attributesType: "",
                lifecycle: .active
            )
            snapshot.sourceBundleIdentifier = bundleIdentifier
            snapshot.sourceDeviceIdentifier = remoteDevice ?? snapshot.sourceDeviceIdentifier
            snapshot.lifecycle = .active
            snapshot.origin = origin
            snapshot.contentSources = sources
            snapshot.updatedAt = Date()
            return upsert(snapshot)
        }

        guard line.contains("ActivityKit.SubscribedActivity"),
              let identifier = firstCapture(
                "SubscribedActivity\\(identifier: \"([0-9A-Fa-f-]{36})\"",
                in: line
              ),
              let rawState = firstCapture("ActivityKit\\.ActivityState\\.([A-Za-z]+)", in: line),
              let lifecycle = activityLifecycle(rawState),
              let bundleIdentifier = firstCapture("requester: ([A-Za-z0-9._-]+)", in: line) else {
            return []
        }

        if lifecycle == .ended || lifecycle == .dismissed {
            return removeActivity(identifier: identifier)
        }

        let sources = contentSources(in: line)
        let existing = activities[identifier]
        var snapshot = existing ?? LiveActivitySnapshot(
            identifier: identifier,
            sourceBundleIdentifier: bundleIdentifier,
            attributesType: "",
            lifecycle: lifecycle
        )
        snapshot.sourceBundleIdentifier = bundleIdentifier
        snapshot.attributesType = firstCapture(
            "attributesType: Attributes type: ([A-Za-z0-9_.]+)",
            in: line
        ) ?? snapshot.attributesType
        snapshot.lifecycle = lifecycle
        snapshot.contentSources = sources
        if sources.contains("sync") {
            snapshot.origin = .remote
        }
        snapshot.updatedAt = Date()
        return upsert(snapshot)
    }

    mutating func parseAccessLine(_ line: String) -> IslandSourceEvent? {
        let marker = "Sorted active attributions from SystemStatus update:"
        guard let markerRange = line.range(of: marker) else { return nil }
        let payload = String(line[markerRange.upperBound...])
        guard let regex = try? NSRegularExpression(
            pattern: "\\[([A-Za-z]+)\\]\\s+(.+?)\\s+\\(([A-Za-z0-9._-]+)\\)"
        ) else { return nil }
        let range = NSRange(payload.startIndex..<payload.endIndex, in: payload)
        var seen = Set<String>()
        var attributions: [AccessAttribution] = []
        for match in regex.matches(in: payload, range: range) {
            guard let serviceRange = Range(match.range(at: 1), in: payload),
                  let nameRange = Range(match.range(at: 2), in: payload),
                  let bundleRange = Range(match.range(at: 3), in: payload) else { continue }
            let service = String(payload[serviceRange]).lowercased()
            let bundleIdentifier = String(payload[bundleRange])
            let rawName = String(payload[nameRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let identifier = "\(service):\(bundleIdentifier)"
            guard seen.insert(identifier).inserted else { continue }
            attributions.append(AccessAttribution(
                identifier: identifier,
                bundleIdentifier: bundleIdentifier,
                displayName: rawName == "<private>" ? bundleIdentifier : rawName,
                service: service,
                isActive: true
            ))
        }
        return .access(AccessSnapshot(attributions: attributions))
    }

    private func contentSources(in line: String) -> [String] {
        guard let value = firstCapture("contentSources: \\[([^\\]]+)\\]", in: line) else {
            return []
        }
        return value.split(separator: ",").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func sourceBundleIdentifier(in line: String) -> String? {
        firstCapture("process\\(([A-Za-z0-9._-]+)\\)", in: line)
    }

    private mutating func upsert(_ snapshot: LiveActivitySnapshot) -> [IslandSourceEvent] {
        sequence += 1
        activities[snapshot.identifier] = snapshot
        updateSequence[snapshot.identifier] = sequence
        let phone = snapshot.origin == .remote
        guard let current = currentActivity(phone: phone),
              current.identifier == snapshot.identifier else { return [] }
        return [.activity(current)]
    }

    private mutating func removeActivity(identifier: String) -> [IslandSourceEvent] {
        guard let removed = activities[identifier] else { return [] }
        let phone = removed.origin == .remote
        let removedCurrent = currentActivity(phone: phone)?.identifier == identifier
        activities.removeValue(forKey: identifier)
        updateSequence.removeValue(forKey: identifier)
        var events: [IslandSourceEvent] = [.activityRemoved(identifier: identifier)]
        if removedCurrent, let current = currentActivity(phone: phone) {
            events.append(.activity(current))
        }
        return events
    }

    private func currentActivity(phone: Bool) -> LiveActivitySnapshot? {
        activities.values
            .filter {
                ($0.origin == .remote) == phone
                    && ($0.lifecycle == .active || $0.lifecycle == .stale)
            }
            .max { first, second in
                if first.presentationPriority != second.presentationPriority {
                    return first.presentationPriority < second.presentationPriority
                }
                return (updateSequence[first.identifier] ?? 0) < (updateSequence[second.identifier] ?? 0)
            }
    }
}

private final class LogPipeline {
    private let process = Process()
    private let output = Pipe()
    private var buffer = Data()

    var isRunning: Bool { process.isRunning }

    func start(
        predicate: String,
        queue: DispatchQueue,
        onLine: @escaping (String) -> Void,
        onFailure: @escaping (String) -> Void
    ) throws {
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "stream", "--style", "compact", "--info", "--debug",
            "--predicate", predicate
        ]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { process in
            if process.terminationStatus != 0 {
                onFailure("系统事件流异常退出，状态码 \(process.terminationStatus)。")
            }
        }
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            queue.async { [self] in
                buffer.append(data)
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let lineData = buffer.prefix(upTo: newline)
                    buffer.removeSubrange(...newline)
                    let line = String(decoding: lineData, as: UTF8.self)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !line.isEmpty {
                        onLine(line)
                    }
                }
            }
        }
        try process.run()
    }

    func stop() {
        output.fileHandleForReading.readabilityHandler = nil
        process.terminationHandler = nil
        if process.isRunning {
            process.terminate()
        }
    }
}

/// Realtime research source. Public ActivityKit does not enumerate other apps;
/// this source deliberately exposes only metadata actually observed on this Mac.
final class RealtimeIslandSource {
    var onEvent: (IslandSourceEvent) -> Void = { _ in }
    var onStatus: (String) -> Void = { _ in }
    var isRunning: Bool {
        activityPipeline?.isRunning == true && accessPipeline?.isRunning == true
    }

    private let parserQueue = DispatchQueue(label: "local.touchisland.realtime.parser")
    private var parser = SystemActivityParser()
    private var activityPipeline: LogPipeline?
    private var accessPipeline: LogPipeline?

    func start() {
        stop()
        var failures: [String] = []

        do {
            let pipeline = LogPipeline()
            try pipeline.start(
                predicate: "(subsystem == \"com.apple.activitykit\" AND (category == \"activityManager\" OR category == \"outputClient\")) OR (subsystem == \"com.apple.chrono\" AND category == \"activity\")",
                queue: parserQueue,
                onLine: { [weak self] line in
                    guard let self else { return }
                    let events = self.parser.parseActivityLine(line)
                    for event in events {
                        DispatchQueue.main.async {
                            self.onEvent(event)
                        }
                    }
                },
                onFailure: { [weak self] message in
                    DispatchQueue.main.async { self?.onStatus(message) }
                }
            )
            activityPipeline = pipeline
        } catch {
            failures.append("实时活动通道不可用：\(error.localizedDescription)")
            DispatchQueue.main.async {
                self.onEvent(.sourceUnavailable(.liveActivity))
            }
        }

        do {
            let pipeline = LogPipeline()
            try pipeline.start(
                predicate: "subsystem == \"com.apple.controlcenter\" AND category == \"sensor-indicators\"",
                queue: parserQueue,
                onLine: { [weak self] line in
                    guard let self,
                          let event = self.parser.parseAccessLine(line) else { return }
                    DispatchQueue.main.async {
                        self.onEvent(event)
                    }
                },
                onFailure: { [weak self] message in
                    DispatchQueue.main.async { self?.onStatus(message) }
                }
            )
            accessPipeline = pipeline
        } catch {
            failures.append("访问状态通道不可用：\(error.localizedDescription)")
            DispatchQueue.main.async {
                self.onEvent(.sourceUnavailable(.access))
            }
        }

        if failures.isEmpty {
            onStatus("菜单栏镜像运行中；等待新的活动或系统状态变化。")
        } else {
            onStatus(failures.joined(separator: " "))
        }
    }

    func stop() {
        activityPipeline?.stop()
        accessPipeline?.stop()
        activityPipeline = nil
        accessPipeline = nil
    }

    deinit {
        stop()
    }
}
