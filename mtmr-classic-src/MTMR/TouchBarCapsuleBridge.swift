import Cocoa

/// The MTMR engine decodes the plugin's existing snapshot; it never ranks activities itself.
struct TouchBarCapsuleSnapshot: Equatable, Codable {
    let sessionID: String
    let revision: UInt64
    let running: Bool
    let sourcesRunning: Bool
    let state: IslandState
}

/// One file reader and one command channel shared by both Touch Bar slots.
/// The Studio process remains the only owner of the real-time sources and IslandStore.
final class TouchBarCapsuleBridge {
    static let shared = TouchBarCapsuleBridge(
        stateURL: URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("capsule-state.json")
    )

    private let stateURL: URL
    private let commandSink: (IslandBridgeCommand) -> Void
    private let ioQueue = DispatchQueue(label: "app.mtmr.capsule.bridge.io", qos: .utility)
    private var observers: [UUID: (TouchBarCapsuleSnapshot?) -> Void] = [:]
    private var refreshTimer: Timer?
    private var directoryWatcher: DispatchSourceFileSystemObject?
    private var watchedDirectoryFD: Int32 = -1
    private var pendingWatcherWork: DispatchWorkItem?
    private var lastStateFingerprint: (mtime: Int64, size: Int64)?
    private var lastCommand: String?
    private(set) var snapshot: TouchBarCapsuleSnapshot?

    private var receiptURL: URL {
        stateURL.deletingLastPathComponent().appendingPathComponent("capsule-touchbar-adapter.json")
    }

    init(stateURL: URL, commandSink: ((IslandBridgeCommand) -> Void)? = nil) {
        self.stateURL = stateURL
        self.commandSink = commandSink ?? Self.postDistributedCommand
    }

    @discardableResult
    func observe(_ observer: @escaping (TouchBarCapsuleSnapshot?) -> Void) -> UUID {
        let token = UUID()
        observers[token] = observer
        observer(snapshot)
        if observers.count == 1 { start() }
        return token
    }

    func removeObserver(_ token: UUID) {
        observers.removeValue(forKey: token)
        if observers.isEmpty { stop() }
    }

    func send(_ command: IslandBridgeCommand) {
        switch command {
        case .tap(let kind): lastCommand = "tap:\(kind.rawValue)"
        case .collapse: lastCommand = "collapse"
        case .openSourceActivity: lastCommand = "openSourceActivity"
        case .performActivityAction(let action): lastCommand = action
        }
        writeReceipt(sync: true)
        commandSink(command)
    }

    /// Synchronous entry point used by deterministic adapter tests and initial load.
    func refresh() {
        guard let decoded = readSnapshotIfChanged(force: true) else { return }
        publish(decoded, syncReceipt: true)
    }

    private func refreshAsync() {
        ioQueue.async { [weak self] in
            guard let self else { return }
            guard let decoded = self.readSnapshotIfChanged(force: false) else { return }
            DispatchQueue.main.async { [weak self] in
                self?.publish(decoded)
            }
        }
    }

    private func currentFingerprint() -> (mtime: Int64, size: Int64)? {
        var st = stat()
        guard stat(stateURL.path, &st) == 0 else { return nil }
        let mtimeNs = Int64(st.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_mtimespec.tv_nsec)
        return (mtime: mtimeNs, size: Int64(st.st_size))
    }

    /// Returns `nil` when unchanged (skipping JSON decode completely!) or on transient partial read.
    private func readSnapshotIfChanged(force: Bool) -> TouchBarCapsuleSnapshot?? {
        guard let fp = currentFingerprint() else {
            if !force && lastStateFingerprint == nil { return nil }
            lastStateFingerprint = nil
            return .some(nil)
        }
        if !force, let prev = lastStateFingerprint, prev.mtime == fp.mtime, prev.size == fp.size {
            return nil
        }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(
                TouchBarCapsuleSnapshot.self,
                from: Data(contentsOf: stateURL, options: .mappedIfSafe)
            )
            lastStateFingerprint = fp
            return .some(decoded)
        } catch {
            return nil
        }
    }

    private func publish(_ value: TouchBarCapsuleSnapshot?, syncReceipt: Bool = false) {
        guard snapshot != value else { return }
        snapshot = value
        writeReceipt(sync: syncReceipt)
        observers.values.forEach { $0(value) }
    }

    private func writeReceipt(sync: Bool = false) {
        var object: [String: Any] = [
            "processID": ProcessInfo.processInfo.processIdentifier,
            "updatedAt": Date().timeIntervalSince1970,
            "connected": snapshot != nil,
        ]
        if let lastCommand { object["lastCommand"] = lastCommand }
        if let snapshot {
            object["sessionID"] = snapshot.sessionID
            object["revision"] = snapshot.revision
            object["slots"] = IslandKind.allCases.map { kind in
                [
                    "slot": kind.rawValue,
                    "identity": snapshot.state.content(for: kind)?.identity ?? "empty",
                    "presentation": snapshot.state.presentations[kind]?.rawValue ?? "hidden",
                ]
            }
        }
        let targetURL = receiptURL
        let work = {
            do {
                let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
                try data.write(to: targetURL, options: .atomic)
            } catch {
                NSLog("MTMR capsule adapter receipt failed: \(error.localizedDescription)")
            }
        }
        if sync {
            work()
        } else {
            ioQueue.async(execute: work)
        }
    }

    private func start() {
        refresh()
        startDirectoryWatcher()
        // Lightweight fallback timer (stat-only when unchanged); directoryWatcher handles instant updates.
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshAsync()
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func startDirectoryWatcher() {
        stopDirectoryWatcher()
        let dirPath = stateURL.deletingLastPathComponent().path
        let fd = open(dirPath, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedDirectoryFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .extend],
            queue: ioQueue
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.pendingWatcherWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                guard let decoded = self.readSnapshotIfChanged(force: false) else { return }
                DispatchQueue.main.async { [weak self] in
                    self?.publish(decoded)
                }
            }
            self.pendingWatcherWork = work
            self.ioQueue.asyncAfter(deadline: .now() + .milliseconds(45), execute: work)
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.watchedDirectoryFD, fd >= 0 {
                close(fd)
                self?.watchedDirectoryFD = -1
            }
        }
        directoryWatcher = source
        source.resume()
    }

    private func stopDirectoryWatcher() {
        pendingWatcherWork?.cancel()
        pendingWatcherWork = nil
        directoryWatcher?.cancel()
        directoryWatcher = nil
    }

    private func stop() {
        stopDirectoryWatcher()
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    private static func postDistributedCommand(_ command: IslandBridgeCommand) {
        do {
            let data = try JSONEncoder().encode(command)
            let payload = String(decoding: data, as: UTF8.self)
            DistributedNotificationCenter.default().postNotificationName(
                .touchIslandCapsuleCommand,
                object: nil,
                userInfo: ["payload": payload],
                options: [.deliverImmediately, .postToAllSessions]
            )
        } catch {
            NSLog("MTMR capsule command encoding failed: \(error.localizedDescription)")
        }
    }

    deinit {
        stop()
    }
}
