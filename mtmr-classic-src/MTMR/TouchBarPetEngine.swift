import Cocoa
import CoreGraphics
import IOKit.ps

extension Notification.Name {
    static let mtmrStudioPetChanged = Notification.Name("local.mtmr.studio.pet-changed")
    static let mtmrStudioPetPreview = Notification.Name("local.mtmr.studio.pet-preview")
    static let mtmrStudioPetEnterMode = Notification.Name("local.mtmr.studio.pet-enter")
    static let mtmrStudioPetExitMode = Notification.Name("local.mtmr.studio.pet-exit")
    static let mtmrStudioPetFeed = Notification.Name("local.mtmr.studio.pet-feed")
    static let mtmrStudioPetCycle = Notification.Name("local.mtmr.studio.pet-cycle")
    static let mtmrStudioPetCelebrate = Notification.Name("local.mtmr.studio.pet-celebrate")
}

/// Real Touch Bar Pet Entity Plugin manifest.
/// Supports built-in pets plus user-installed JSON plugins inside:
/// `~/Library/Application Support/MTMR Studio Activities/Plugins/TouchBarPets/*.json`
struct TouchBarPetManifest: Equatable, Codable {
    let id: String
    let name: String
    let emoji: String
    let subtitle: String
    let category: String
    let version: String
    let accentHex: String
    let snackLabel: String
    let speechBubble: String
    let speed: Double
    let animations: [String]
    let customImagePath: String?

    init(
        id: String, name: String, emoji: String, subtitle: String, category: String,
        version: String, accentHex: String, snackLabel: String, speechBubble: String,
        speed: Double, animations: [String], customImagePath: String? = nil
    ) {
        self.id = id; self.name = name; self.emoji = emoji; self.subtitle = subtitle
        self.category = category; self.version = version; self.accentHex = accentHex
        self.snackLabel = snackLabel; self.speechBubble = speechBubble
        self.speed = speed; self.animations = animations; self.customImagePath = customImagePath
    }
}

struct TouchBarPetSettings: Equatable, Codable {
    var enabled: Bool
    var idleSeconds: Int
    var activePetID: String
    var affectionByPet: [String: Int]

    static let `default` = TouchBarPetSettings(
        enabled: true,
        idleSeconds: 30,
        activePetID: "pixel-cat",
        affectionByPet: ["pixel-cat": 3, "neon-shiba": 1, "bouncy-slime": 1, "cyber-duck": 1]
    )

    static var settingsURL: URL {
        URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("pet-settings.json")
    }

    static var stateURL: URL {
        URL(fileURLWithPath: appSupportDirectory).appendingPathComponent("pet-state.json")
    }

    enum CodingKeys: String, CodingKey {
        case enabled, idleSeconds, activePetID, affectionByPet
    }

    init(enabled: Bool, idleSeconds: Int, activePetID: String, affectionByPet: [String: Int] = [:]) {
        self.enabled = enabled
        self.idleSeconds = max(5, min(600, idleSeconds))
        self.activePetID = activePetID
        self.affectionByPet = affectionByPet
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        let rawIdle = try c.decodeIfPresent(Int.self, forKey: .idleSeconds) ?? 30
        idleSeconds = max(5, min(600, rawIdle))
        activePetID = try c.decodeIfPresent(String.self, forKey: .activePetID) ?? "pixel-cat"
        affectionByPet = try c.decodeIfPresent([String: Int].self, forKey: .affectionByPet) ?? [:]
    }

    static func load(from url: URL = settingsURL) -> TouchBarPetSettings {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(TouchBarPetSettings.self, from: data) else {
            return .default
        }
        let validID = TouchBarPetStore.manifest(for: decoded.activePetID)?.id ?? "pixel-cat"
        return TouchBarPetSettings(
            enabled: decoded.enabled,
            idleSeconds: decoded.idleSeconds,
            activePetID: validID,
            affectionByPet: decoded.affectionByPet
        )
    }

    func save(to url: URL = settingsURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

enum TouchBarPetStore {
    static var pluginDirectory: URL {
        URL(fileURLWithPath: appSupportDirectory)
            .appendingPathComponent("Plugins", isDirectory: true)
            .appendingPathComponent("TouchBarPets", isDirectory: true)
    }

    static let builtInCatalog: [TouchBarPetManifest] = [
        TouchBarPetManifest(
            id: "pixel-cat",
            name: "像素橘猫",
            emoji: "🐱",
            subtitle: "散步打盹冒 zZ，点地丢逗猫球，投喂小鱼干亲密度 +2",
            category: "builtin",
            version: "1.0.0",
            accentHex: "#FF9F43",
            snackLabel: "小鱼干",
            speechBubble: "喵~",
            speed: 36,
            animations: ["walk", "sit", "sleep", "jump", "chase", "eat"]
        ),
        TouchBarPetManifest(
            id: "neon-shiba",
            name: "霓虹小柴",
            emoji: "🐕",
            subtitle: "摇尾小跑追逐萤火虫，滑指跟跑，投喂骨头冒星光",
            category: "builtin",
            version: "1.0.0",
            accentHex: "#F7B731",
            snackLabel: "脆骨头",
            speechBubble: "汪!",
            speed: 46,
            animations: ["trot", "chase", "sit", "jump", "eat"]
        ),
        TouchBarPetManifest(
            id: "bouncy-slime",
            name: "果冻史莱姆",
            emoji: "🟢",
            subtitle: "Q 弹挤压拉伸跳动，轻戳弹跳吐泡，投喂能量晶成长",
            category: "builtin",
            version: "1.0.0",
            accentHex: "#2ED573",
            snackLabel: "能量晶",
            speechBubble: "啵~",
            speed: 32,
            animations: ["hop", "squish", "nap", "jump", "eat"]
        ),
        TouchBarPetManifest(
            id: "cyber-duck",
            name: "赛博像素鸭",
            emoji: "🐥",
            subtitle: "戴霓虹墨镜巡航，拍拍嘎嘎冒音符，投喂面包屑冲刺",
            category: "builtin",
            version: "1.0.0",
            accentHex: "#FFD32A",
            snackLabel: "面包屑",
            speechBubble: "嘎♪",
            speed: 40,
            animations: ["waddle", "dash", "nap", "jump", "eat"]
        ),
    ]

    /// Loads built-in pets plus any drop-in `*.json` pet plugin manifests in `Plugins/TouchBarPets/`.
    static var catalog: [TouchBarPetManifest] {
        var result = builtInCatalog
        let dir = pluginDirectory
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where file.pathExtension == "json" {
                guard file.lastPathComponent != "installed-pets.json",
                      let data = try? Data(contentsOf: file),
                      let manifest = try? JSONDecoder().decode(TouchBarPetManifest.self, from: data),
                      !result.contains(where: { $0.id == manifest.id }) else { continue }
                result.append(manifest)
            }
        }
        return result
    }

    static func ensurePluginDirectory() {
        let dir = pluginDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let indexURL = dir.appendingPathComponent("installed-pets.json")
        if !FileManager.default.fileExists(atPath: indexURL.path) {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(builtInCatalog) {
                try? data.write(to: indexURL, options: .atomic)
            }
        }
    }

    static func manifest(for id: String) -> TouchBarPetManifest? {
        catalog.first(where: { $0.id == id })
    }

    static func nextPetID(after currentID: String) -> String {
        let all = catalog
        guard !all.isEmpty else { return "pixel-cat" }
        guard let idx = all.firstIndex(where: { $0.id == currentID }) else { return all[0].id }
        return all[(idx + 1) % all.count].id
    }
}

/// Real Switchable & Interactive Touch Bar Pet Entity Plugin Controller.
/// Supports BOTH:
/// 1) Persistent Interactive Entity Mode (user switches Touch Bar into Pet Mode & plays directly on Touch Bar until tapping ✕ or exiting in Studio)
/// 2) Idle Auto-Switch Mode (activates after `idleSeconds` of system inactivity and wakes on mouse/keyboard resume)
final class TouchBarIdlePetController: NSObject, NSTouchBarDelegate {
    enum PresentationMode: String {
        case off
        case idle
        case entity
    }

    private let petItemIdentifier = NSTouchBarItem.Identifier("app.mtmr.studio.interactivePetPlugin")
    private var settings: TouchBarPetSettings = TouchBarPetSettings.load()
    private var checkTimer: Timer?
    private var petItem: TouchBarPetBarItem?
    private(set) var presentationMode: PresentationMode = .off

    var isPresentingPet: Bool { presentationMode != .off }
    var onEnterIdlePet: ((NSTouchBarDelegate, NSTouchBarItem.Identifier) -> Void)?
    var onExitIdlePet: (() -> Void)?

    func start() {
        TouchBarPetStore.ensurePluginDirectory()
        reloadSettings()
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(handleSettingsChanged), name: .mtmrStudioPetChanged, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleEnterEntityMode), name: .mtmrStudioPetEnterMode, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleEnterEntityMode), name: .mtmrStudioPetPreview, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleExitEntityMode), name: .mtmrStudioPetExitMode, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleFeedRequested), name: .mtmrStudioPetFeed, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleCycleRequested), name: .mtmrStudioPetCycle, object: nil, suspensionBehavior: .deliverImmediately)
        dnc.addObserver(self, selector: #selector(handleCelebrateRequested), name: .mtmrStudioPetCelebrate, object: nil, suspensionBehavior: .deliverImmediately)

        checkTimer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        checkTimer = timer
        persistLiveState()
    }

    func stop() {
        checkTimer?.invalidate()
        checkTimer = nil
        DistributedNotificationCenter.default().removeObserver(self)
        if isPresentingPet {
            dismissPet()
        }
    }

    func reloadSettings() {
        settings = TouchBarPetSettings.load()
        petItem?.applyPet(
            id: settings.activePetID,
            affection: settings.affectionByPet[settings.activePetID] ?? 1
        )
        if !settings.enabled && presentationMode == .idle {
            dismissPet()
        }
        persistLiveState()
    }

    /// Switches the Touch Bar into persistent Interactive Entity Pet Mode (replaces the old 10s preview Demo).
    func enterEntityMode() {
        reloadSettings()
        presentPet(mode: .entity)
    }

    func cycleActivePet() {
        let nextID = TouchBarPetStore.nextPetID(after: settings.activePetID)
        settings.activePetID = nextID
        if settings.affectionByPet[nextID] == nil {
            settings.affectionByPet[nextID] = 1
        }
        settings.save()
        petItem?.applyPet(id: nextID, affection: settings.affectionByPet[nextID] ?? 1, celebrateSwitch: true)
        persistLiveState()
    }

    func feedActivePet() {
        if !isPresentingPet {
            enterEntityMode()
        }
        petItem?.canvasView.dropSnack()
    }

    @objc private func handleSettingsChanged() {
        DispatchQueue.main.async { [weak self] in self?.reloadSettings() }
    }

    @objc private func handleEnterEntityMode() {
        DispatchQueue.main.async { [weak self] in self?.enterEntityMode() }
    }

    @objc private func handleExitEntityMode() {
        DispatchQueue.main.async { [weak self] in self?.dismissPet() }
    }

    @objc private func handleFeedRequested() {
        DispatchQueue.main.async { [weak self] in self?.feedActivePet() }
    }

    @objc private func handleCycleRequested() {
        DispatchQueue.main.async { [weak self] in self?.cycleActivePet() }
    }

    @objc private func handleCelebrateRequested() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !self.isPresentingPet { self.enterEntityMode() }
            self.petItem?.canvasView.triggerHourlyCelebration(hour: Calendar.current.component(.hour, from: Date()))
        }
    }

    private func currentIdleSeconds() -> TimeInterval {
        let anyInput = CGEventType(rawValue: ~0) ?? .mouseMoved
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    private func tick() {
        let idle = currentIdleSeconds()
        switch presentationMode {
        case .entity:
            // Persistent Interactive Entity Mode stays active until user explicitly taps ✕ or switches back in Studio.
            return
        case .idle:
            if !settings.enabled || idle < 0.6 {
                dismissPet()
            }
        case .off:
            guard settings.enabled, idle >= TimeInterval(settings.idleSeconds) else { return }
            presentPet(mode: .idle)
        }
    }

    private func presentPet(mode: PresentationMode) {
        if petItem == nil {
            let item = TouchBarPetBarItem(
                identifier: petItemIdentifier,
                petID: settings.activePetID,
                affection: settings.affectionByPet[settings.activePetID] ?? 1
            )
            item.onExitRequested = { [weak self] in
                self?.dismissPet()
            }
            item.onCyclePetRequested = { [weak self] in
                self?.cycleActivePet()
            }
            item.onAffectionChanged = { [weak self] petID, newAffection in
                guard let self else { return }
                self.settings.affectionByPet[petID] = newAffection
                self.settings.save()
                self.persistLiveState()
            }
            petItem = item
        } else {
            petItem?.applyPet(
                id: settings.activePetID,
                affection: settings.affectionByPet[settings.activePetID] ?? 1
            )
        }
        petItem?.startAnimation()
        let wasOff = (presentationMode == .off)
        presentationMode = mode
        persistLiveState()
        if wasOff {
            onEnterIdlePet?(self, petItemIdentifier)
        }
    }

    func dismissPet() {
        petItem?.stopAnimation()
        guard presentationMode != .off else { return }
        presentationMode = .off
        persistLiveState()
        onExitIdlePet?()
    }

    private func persistLiveState() {
        let activeManifest = TouchBarPetStore.manifest(for: settings.activePetID) ?? TouchBarPetStore.builtInCatalog[0]
        let payload: [String: Any] = [
            "pluginId": "local.mtmr.touchbar-pets",
            "version": "1.0.0",
            "mode": presentationMode.rawValue,
            "isActive": isPresentingPet,
            "activePetID": settings.activePetID,
            "activePetName": activeManifest.name,
            "affection": settings.affectionByPet[settings.activePetID] ?? 1,
            "affectionByPet": settings.affectionByPet,
            "installedCount": TouchBarPetStore.catalog.count,
            "pluginDir": TouchBarPetStore.pluginDirectory.path,
            "updatedAt": Date().timeIntervalSince1970,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) {
            try? data.write(to: TouchBarPetSettings.stateURL, options: .atomic)
        }
    }

    func touchBar(_: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        identifier == petItemIdentifier ? petItem : nil
    }
}

/// Full-width 1004×30 pt Interactive OLED Touch Bar Desktop Pet Entity Plugin Item.
final class TouchBarPetBarItem: NSCustomTouchBarItem {
    let canvasView: TouchBarPetCanvasView

    var onExitRequested: (() -> Void)? {
        didSet { canvasView.onExitRequested = onExitRequested }
    }
    var onCyclePetRequested: (() -> Void)? {
        didSet { canvasView.onCyclePetRequested = onCyclePetRequested }
    }
    var onAffectionChanged: ((String, Int) -> Void)? {
        didSet { canvasView.onAffectionChanged = onAffectionChanged }
    }

    init(identifier: NSTouchBarItem.Identifier, petID: String, affection: Int = 1) {
        canvasView = TouchBarPetCanvasView(petID: petID, affection: affection)
        super.init(identifier: identifier)
        let host = NSView(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        host.translatesAutoresizingMaskIntoConstraints = false
        canvasView.translatesAutoresizingMaskIntoConstraints = false
        let brightnessOverlay = TouchBarBrightnessOverlayView(frame: host.bounds)
        brightnessOverlay.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(canvasView)
        host.addSubview(brightnessOverlay)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: TouchBarGeometry.physicalEscapePanel),
            host.heightAnchor.constraint(equalToConstant: TouchBarMetrics.height),
            canvasView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            canvasView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            canvasView.topAnchor.constraint(equalTo: host.topAnchor),
            canvasView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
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

    func applyPet(id: String, affection: Int, celebrateSwitch: Bool = false) {
        canvasView.applyPet(id: id, affection: affection, celebrateSwitch: celebrateSwitch)
    }

    func startAnimation() { canvasView.startAnimation() }
    func stopAnimation() { canvasView.stopAnimation() }
}

final class TouchBarPetCanvasView: NSView {
    enum BehaviorState: Equatable {
        case walking
        case sitting
        case sleeping
        case jumping
        case chasingToy
        case chasingSnack
    }

    enum SpecialEvent: Equatable {
        case none
        case musicBeat
        case lowBattery(percent: Int)
        case hourlyCelebrate(hour: Int)
    }

    static let exitButtonRect = NSRect(x: 4, y: 3, width: 28, height: 24)
    static let switchButtonRect = NSRect(x: 36, y: 3, width: 46, height: 24)
    static let feedButtonRect = NSRect(x: 86, y: 3, width: 46, height: 24)
    static let playgroundMinX: CGFloat = 152

    private(set) var petID: String
    private(set) var affection: Int
    private(set) var state: BehaviorState = .walking
    private(set) var activeSpecialEvent: SpecialEvent = .none
    private(set) var snackPositionX: CGFloat?
    private(set) var toyPositionX: CGFloat?

    var onExitRequested: (() -> Void)?
    var onCyclePetRequested: (() -> Void)?
    var onAffectionChanged: ((String, Int) -> Void)?

    private var timer: Timer?
    private var x: CGFloat = 340
    private var direction: CGFloat = 1
    private var stateTimer: CGFloat = 0
    private var phase: CGFloat = 0
    private var jumpVelocity: CGFloat = 0
    private var yOffset: CGFloat = 0
    private var reactionAlpha: CGFloat = 0
    private var reactionRise: CGFloat = 0
    private var speechText: String?
    private var speechAlpha: CGFloat = 0
    private var fireflyX: CGFloat = 420
    private var fireflyPhase: CGFloat = 0
    private var followTargetX: CGFloat?
    private var customSpriteImage: NSImage?
    private var lastSensorPollAt: TimeInterval = 0
    private var isMusicPlayingLive = false
    private var batteryPercent = 100
    private var isBatteryCharging = true
    private var confettiTimeRemaining: CGFloat = 0
    private var lastCelebratedHour: Int = -1
    private var mediaToken: UUID?

    private let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    init(petID: String, affection: Int = 1) {
        self.petID = petID
        self.affection = max(0, affection)
        super.init(frame: NSRect(x: 0, y: 0, width: TouchBarGeometry.physicalEscapePanel, height: TouchBarMetrics.height))
        wantsLayer = true
        allowedTouchTypes = .direct
        layer?.backgroundColor = NSColor.black.cgColor
        loadCustomSpriteIfNeeded()
        mediaToken = DualAppMediaController.shared.observe { [weak self] snap in
            self?.applyMusicPlayingState(snap.isPlaying)
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopAnimation()
        if let mediaToken { DualAppMediaController.shared.removeObserver(mediaToken) }
    }

    func applyPet(id: String, affection: Int, celebrateSwitch: Bool = false) {
        self.petID = id
        self.affection = max(0, affection)
        loadCustomSpriteIfNeeded()
        if celebrateSwitch {
            triggerJoy(bubble: TouchBarPetStore.manifest(for: id)?.speechBubble ?? "Hi!")
        }
        needsDisplay = true
    }

    func applyMusicPlayingState(_ playing: Bool) {
        isMusicPlayingLive = playing
        refreshSpecialEvent()
        needsDisplay = true
    }

    func applyBatteryState(percent: Int, isCharging: Bool) {
        let wasLow = (batteryPercent < 20 && !isBatteryCharging)
        batteryPercent = max(0, min(100, percent))
        isBatteryCharging = isCharging
        if wasLow && isCharging {
            triggerJoy(bubble: "⚡满血!")
        }
        refreshSpecialEvent()
        needsDisplay = true
    }

    func triggerHourlyCelebration(hour: Int) {
        lastCelebratedHour = hour
        confettiTimeRemaining = 10.0
        activeSpecialEvent = .hourlyCelebrate(hour: hour)
        triggerJoy(bubble: "\(hour):00 喝水~")
    }

    private func loadCustomSpriteIfNeeded() {
        if let path = TouchBarPetStore.manifest(for: petID)?.customImagePath,
           !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            customSpriteImage = NSImage(contentsOfFile: path)
        } else {
            customSpriteImage = nil
        }
    }

    private func pollSystemSensorsIfNeeded() {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastSensorPollAt > 5.0 else { return }
        lastSensorPollAt = now

        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                      let cap = desc[kIOPSCurrentCapacityKey] as? Int else { continue }
                let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? ((desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
                applyBatteryState(percent: cap, isCharging: charging)
                break
            }
        }

        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        if let h = comps.hour, let m = comps.minute, m == 0, h != lastCelebratedHour {
            triggerHourlyCelebration(hour: h)
        }
    }

    private func refreshSpecialEvent() {
        if confettiTimeRemaining > 0 {
            return
        }
        if batteryPercent < 20 && !isBatteryCharging {
            activeSpecialEvent = .lowBattery(percent: batteryPercent)
        } else if isMusicPlayingLive {
            activeSpecialEvent = .musicBeat
        } else {
            activeSpecialEvent = .none
        }
    }

    func startAnimation() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.step(dt: 1.0 / 30.0)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        needsDisplay = true
    }

    func stopAnimation() {
        timer?.invalidate()
        timer = nil
    }

    /// Drops a delicious snack onto the OLED playground; the pet immediately sprints over to eat it (+2 affection).
    func dropSnack(at targetX: CGFloat? = nil) {
        let maxX = max(Self.playgroundMinX + 60, bounds.width - 108)
        let chosenX: CGFloat
        if let targetX {
            chosenX = min(maxX, max(Self.playgroundMinX + 16, targetX))
        } else {
            let offset: CGFloat = (x + 120 < maxX) ? 110 : -110
            chosenX = min(maxX, max(Self.playgroundMinX + 16, x + offset))
        }
        snackPositionX = chosenX
        toyPositionX = nil
        followTargetX = nil
        direction = chosenX >= x ? 1 : -1
        state = .chasingSnack
        stateTimer = 0
        HapticFeedback.instance.tap(type: .weak)
        needsDisplay = true
    }

    /// Handles a tap anywhere on the 1004×30 pt Pet Entity Touch Bar (controls OR playground interaction).
    func handleTap(at point: NSPoint) {
        if Self.exitButtonRect.insetBy(dx: -2, dy: -3).contains(point) {
            HapticFeedback.instance.tap(type: .click)
            onExitRequested?()
            return
        }
        if Self.switchButtonRect.insetBy(dx: -2, dy: -3).contains(point) {
            HapticFeedback.instance.tap(type: .click)
            onCyclePetRequested?()
            return
        }
        if Self.feedButtonRect.insetBy(dx: -2, dy: -3).contains(point) {
            dropSnack()
            return
        }
        guard point.x >= Self.playgroundMinX - 10 && point.x <= bounds.width - 96 else { return }

        if abs(point.x - x) <= 28 {
            // Direct petting! Joyful jump + speech bubble + affection +1
            HapticFeedback.instance.tap(type: .click)
            affection += 1
            onAffectionChanged?(petID, affection)
            triggerJoy(bubble: TouchBarPetStore.manifest(for: petID)?.speechBubble ?? "♥")
        } else {
            // Tapped empty playground -> toss a glowing toy ball for the pet to chase & pounce!
            HapticFeedback.instance.tap(type: .weak)
            let clamped = min(bounds.width - 106, max(Self.playgroundMinX + 12, point.x))
            toyPositionX = clamped
            snackPositionX = nil
            followTargetX = nil
            direction = clamped >= x ? 1 : -1
            state = .chasingToy
            stateTimer = 0
            needsDisplay = true
        }
    }

    private func triggerJoy(bubble: String) {
        state = .jumping
        jumpVelocity = 66
        reactionAlpha = 1.0
        reactionRise = 0
        speechText = bubble
        speechAlpha = 1.0
        needsDisplay = true
    }

    override func touchesBegan(with event: NSEvent) {
        guard let touch = event.touches(matching: .began, in: self).first else { return }
        let p = touch.location(in: self)
        if p.x >= Self.playgroundMinX - 10 && p.x <= bounds.width - 96 {
            followTargetX = p.x
        }
    }

    override func touchesMoved(with event: NSEvent) {
        guard let touch = event.touches(matching: .moved, in: self).first else { return }
        let p = touch.location(in: self)
        if p.x >= Self.playgroundMinX && p.x <= bounds.width - 106 {
            followTargetX = p.x
            toyPositionX = nil
            if state != .jumping {
                state = .walking
            }
            direction = p.x >= x ? 1 : -1
        }
    }

    override func touchesEnded(with event: NSEvent) {
        followTargetX = nil
        guard let touch = event.touches(matching: .ended, in: self).first else { return }
        handleTap(at: touch.location(in: self))
    }

    override func touchesCancelled(with _: NSEvent) {
        followTargetX = nil
    }

    override func mouseDown(with event: NSEvent) {
        handleTap(at: convert(event.locationInWindow, from: nil))
    }

    func step(dt: CGFloat) {
        phase += dt * 7.8
        fireflyPhase += dt * 3.4
        stateTimer += dt

        let minX = Self.playgroundMinX
        let maxX = max(minX + 80, bounds.width - 108)
        let baseSpeed = CGFloat(TouchBarPetStore.manifest(for: petID)?.speed ?? 36)

        if reactionAlpha > 0 {
            reactionRise += dt * 16
            reactionAlpha = max(0, reactionAlpha - dt * 1.15)
        }
        if speechAlpha > 0 {
            speechAlpha = max(0, speechAlpha - dt * 0.65)
        }
        if confettiTimeRemaining > 0 {
            confettiTimeRemaining = max(0, confettiTimeRemaining - dt)
            if confettiTimeRemaining == 0 {
                refreshSpecialEvent()
            }
        }
        pollSystemSensorsIfNeeded()

        switch state {
        case .jumping:
            yOffset += jumpVelocity * dt
            jumpVelocity -= 245 * dt
            if yOffset <= 0 {
                yOffset = 0
                jumpVelocity = 0
                state = .walking
                stateTimer = 0
            }
        case .chasingSnack:
            if let target = snackPositionX {
                let delta = target - x
                if abs(delta) <= 8 {
                    x = target
                    snackPositionX = nil
                    affection += 2
                    onAffectionChanged?(petID, affection)
                    HapticFeedback.instance.tap(type: .click)
                    triggerJoy(bubble: "+2 ♥")
                } else {
                    direction = delta >= 0 ? 1 : -1
                    x += direction * (baseSpeed * 2.15) * dt
                }
            } else {
                state = .walking
            }
        case .chasingToy:
            if let target = toyPositionX {
                let delta = target - x
                if abs(delta) <= 9 {
                    x = target
                    toyPositionX = nil
                    affection += 1
                    onAffectionChanged?(petID, affection)
                    HapticFeedback.instance.tap(type: .weak)
                    triggerJoy(bubble: TouchBarPetStore.manifest(for: petID)?.speechBubble ?? "★")
                } else {
                    direction = delta >= 0 ? 1 : -1
                    x += direction * (baseSpeed * 1.95) * dt
                }
            } else {
                state = .walking
            }
        case .walking:
            if let target = followTargetX {
                let delta = target - x
                if abs(delta) > 4 {
                    direction = delta >= 0 ? 1 : -1
                    x += direction * (baseSpeed * 2.2) * dt
                }
            } else {
                x += direction * baseSpeed * dt
                if x <= minX {
                    x = minX
                    direction = 1
                } else if x >= maxX {
                    x = maxX
                    direction = -1
                }
                if stateTimer > 5.8 {
                    state = Int(phase) % 3 == 0 ? .sleeping : .sitting
                    stateTimer = 0
                }
            }
            if petID == "neon-shiba" {
                fireflyX = max(minX + 12, min(maxX - 12, x + direction * (40 + 12 * sin(fireflyPhase))))
            }
        case .sitting:
            if stateTimer > 2.4 {
                state = .walking
                stateTimer = 0
            }
        case .sleeping:
            if stateTimer > 4.2 {
                state = .walking
                stateTimer = 0
            }
        }
        x = min(maxX, max(minX, x))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        dirtyRect.fill()

        // 1. Left tactile plugin control pills: [✕] [换宠] [投喂]
        drawControlPill(Self.exitButtonRect, title: "✕", tint: NSColor(white: 1.0, alpha: 0.16), textColor: .white)
        drawControlPill(Self.switchButtonRect, title: "换宠", tint: NSColor(calibratedRed: 0.14, green: 0.44, blue: 0.92, alpha: 0.46), textColor: .white)
        drawControlPill(Self.feedButtonRect, title: "投喂", tint: NSColor(calibratedRed: 0.96, green: 0.56, blue: 0.16, alpha: 0.46), textColor: .white)

        // Subtle OLED horizon floor across the interactive playground
        NSColor(white: 1.0, alpha: 0.09).setFill()
        NSRect(x: Self.playgroundMinX - 12, y: 2.5, width: max(0, bounds.width - Self.playgroundMinX - 90), height: 0.5).fill()

        // 2. Dropped snack or toy orb
        if let sx = snackPositionX {
            drawSnack(at: sx, y: 4)
        }
        if let tx = toyPositionX {
            let bounce = abs(sin(phase * 1.4)) * 3.5
            NSColor(calibratedRed: 0.35, green: 0.85, blue: 1.0, alpha: 0.32).setFill()
            NSBezierPath(ovalIn: NSRect(x: tx - 5.5, y: 3 + bounce - 1.5, width: 11, height: 11)).fill()
            NSColor(calibratedRed: 0.65, green: 0.95, blue: 1.0, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: NSRect(x: tx - 3, y: 3 + bounce + 1, width: 6, height: 6)).fill()
        }

        // 3. Draw active pet sprite (supports custom PNG sprites from Pet Workshop!)
        let musicBob: CGFloat = (activeSpecialEvent == .musicBeat) ? abs(sin(phase * 1.45)) * 2.2 : 0
        let spriteY = 3 + yOffset + musicBob
        if let customImg = customSpriteImage {
            let drawRect = NSRect(x: x - 11, y: spriteY, width: 22, height: 22)
            customImg.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else {
            switch petID {
            case "neon-shiba":
                drawShiba(at: x, y: spriteY)
            case "bouncy-slime":
                drawSlime(at: x, y: spriteY)
            case "cyber-duck":
                drawCyberDuck(at: x, y: spriteY)
            default:
                drawPixelCat(at: x, y: spriteY)
            }
        }

        // 3b. Scheme C Special Event Overlays (Headphones on music beat / Low-Battery lightning / Hourly Confetti!)
        switch activeSpecialEvent {
        case .musicBeat:
            // Cute glowing mini headphones right on top of the pet + floating ♪ beat note
            let band = NSBezierPath()
            band.appendArc(withCenter: NSPoint(x: x + (direction >= 0 ? 4 : -4), y: spriteY + 14.5), radius: 6.2, startAngle: 15, endAngle: 165)
            NSColor(calibratedRed: 0.25, green: 0.90, blue: 1.0, alpha: 0.95).setStroke()
            band.lineWidth = 1.6
            band.stroke()
            NSColor(calibratedRed: 1.0, green: 0.36, blue: 0.62, alpha: 0.95).setFill()
            NSBezierPath(ovalIn: NSRect(x: x + (direction >= 0 ? -3.2 : -11.2), y: spriteY + 13, width: 3.0, height: 4.5)).fill()
            NSBezierPath(ovalIn: NSRect(x: x + (direction >= 0 ? 8.2 : 0.2), y: spriteY + 13, width: 3.0, height: 4.5)).fill()
            let noteRise = CGFloat((phase * 2.2).truncatingRemainder(dividingBy: 9.0))
            NSString(string: "♪").draw(
                at: NSPoint(x: x + (direction >= 0 ? 13 : -18), y: 15 + noteRise * 0.55),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
                    .foregroundColor: NSColor(calibratedRed: 0.32, green: 0.95, blue: 0.62, alpha: 0.92),
                ]
            )
        case .lowBattery(let pct):
            let pulse = 0.65 + 0.35 * sin(phase * 1.6)
            NSString(string: "⚡\(pct)% 饿了").draw(
                at: NSPoint(x: x + 13, y: 16),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 9.0, weight: .bold),
                    .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.18, alpha: pulse),
                ]
            )
        case .hourlyCelebrate:
            let colors: [NSColor] = [.systemPink, .systemYellow, .systemCyan, .systemGreen, .systemOrange]
            for i in 0..<18 {
                let cx = Self.playgroundMinX + CGFloat((i * 43 + Int(phase * 12)) % Int(max(100, bounds.width - Self.playgroundMinX - 105)))
                let cy = CGFloat(26) - CGFloat((Int(phase * 16) + i * 7) % 24)
                colors[i % colors.count].withAlphaComponent(0.9).setFill()
                NSRect(x: cx, y: cy, width: 2.5, height: 2.5).fill()
            }
        case .none:
            break
        }

        // 4. Floating reaction heart / speech bubble
        if reactionAlpha > 0.02 {
            let symbol = petID == "neon-shiba" ? "★" : (petID == "bouncy-slime" ? "✦" : (petID == "cyber-duck" ? "♪" : "♥"))
            let color = petID == "neon-shiba"
                ? NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.25, alpha: reactionAlpha)
                : (petID == "bouncy-slime"
                    ? NSColor(calibratedRed: 0.35, green: 0.96, blue: 0.72, alpha: reactionAlpha)
                    : (petID == "cyber-duck"
                        ? NSColor(calibratedRed: 0.35, green: 0.86, blue: 1.0, alpha: reactionAlpha)
                        : NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.62, alpha: reactionAlpha)))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
                .foregroundColor: color,
            ]
            NSString(string: symbol).draw(at: NSPoint(x: x - 3, y: 17 + reactionRise * 0.5), withAttributes: attrs)
        }
        if speechAlpha > 0.05, let text = speechText {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.0, weight: .semibold),
                .foregroundColor: NSColor(white: 1.0, alpha: min(1, speechAlpha)),
            ]
            NSString(string: text).draw(at: NSPoint(x: x + 13, y: 17), withAttributes: attrs)
        }

        // 5. Sleeping Zzz bubble
        if state == .sleeping {
            let drift = CGFloat(sin(Double(phase * 0.4))) * 2.0
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 8.5, weight: .semibold),
                .foregroundColor: NSColor(calibratedRed: 0.68, green: 0.82, blue: 1.0, alpha: 0.78),
            ]
            NSString(string: "zZ").draw(at: NSPoint(x: x + 12, y: 16 + drift), withAttributes: attrs)
        }

        // 6. Right status: live affection counter + minimal OLED clock
        let heartAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.64, alpha: 0.92),
        ]
        NSString(string: "♥\(affection)").draw(at: NSPoint(x: bounds.width - 92, y: 9), withAttributes: heartAttrs)

        let timeStr = clockFormatter.string(from: Date())
        let clockAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(white: 1.0, alpha: 0.40),
        ]
        NSString(string: timeStr).draw(at: NSPoint(x: bounds.width - 50, y: 8), withAttributes: clockAttrs)
    }

    private func drawControlPill(_ rect: NSRect, title: String, tint: NSColor, textColor: NSColor) {
        let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        tint.setFill()
        path.fill()
        NSColor(white: 1.0, alpha: 0.24).setStroke()
        path.lineWidth = 0.5
        path.stroke()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: textColor,
        ]
        let ns = NSString(string: title)
        let sz = ns.size(withAttributes: attrs)
        ns.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2), withAttributes: attrs)
    }

    private func drawSnack(at sx: CGFloat, y baseY: CGFloat) {
        let pulse = 1.0 + 0.1 * sin(phase)
        let w = 10 * pulse
        let h = 6 * pulse
        let color: NSColor
        switch petID {
        case "neon-shiba":
            color = NSColor(calibratedRed: 0.98, green: 0.95, blue: 0.86, alpha: 1.0)
        case "bouncy-slime":
            color = NSColor(calibratedRed: 0.38, green: 0.96, blue: 0.85, alpha: 1.0)
        case "cyber-duck":
            color = NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.44, alpha: 1.0)
        default:
            color = NSColor(calibratedRed: 0.45, green: 0.82, blue: 1.0, alpha: 1.0)
        }
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: sx - w / 2, y: baseY, width: w, height: h)).fill()
        // Little fish tail / shine accent
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: sx + w / 2 - 1, y: baseY + h / 2))
        tail.line(to: NSPoint(x: sx + w / 2 + 3.5, y: baseY + h))
        tail.line(to: NSPoint(x: sx + w / 2 + 3.5, y: baseY))
        tail.close()
        tail.fill()
    }

    private func drawPixelCat(at cx: CGFloat, y baseY: CGFloat) {
        let bodyColor = NSColor(calibratedRed: 1.0, green: 0.66, blue: 0.30, alpha: 1.0)
        let creamColor = NSColor(calibratedRed: 1.0, green: 0.93, blue: 0.82, alpha: 1.0)
        let earInner = NSColor(calibratedRed: 1.0, green: 0.55, blue: 0.62, alpha: 1.0)
        let isMoving = (state == .walking || state == .chasingSnack || state == .chasingToy)
        let bob: CGFloat = isMoving ? abs(sin(phase)) * 1.5 : 0
        let dir: CGFloat = direction >= 0 ? 1 : -1

        let tailWave = sin(phase * 0.85) * 3.0
        let tailPath = NSBezierPath()
        tailPath.move(to: NSPoint(x: cx - dir * 9, y: baseY + 6 + bob))
        tailPath.curve(
            to: NSPoint(x: cx - dir * 15, y: baseY + 13 + tailWave * 0.4),
            controlPoint1: NSPoint(x: cx - dir * 13, y: baseY + 5),
            controlPoint2: NSPoint(x: cx - dir * 15, y: baseY + 9 + tailWave * 0.4)
        )
        bodyColor.setStroke()
        tailPath.lineWidth = 2.4
        tailPath.lineCapStyle = .round
        tailPath.stroke()

        let bodyHeight: CGFloat = state == .sleeping ? 7.5 : 10.5
        bodyColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 9, y: baseY + 2 + bob, width: 18, height: bodyHeight), xRadius: 4.5, yRadius: 4.5).fill()
        creamColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 4, y: baseY + 2.5 + bob, width: 8, height: 4.5), xRadius: 2.2, yRadius: 2.2).fill()

        let headX = cx + dir * 6
        let headY = baseY + (state == .sleeping ? 4.5 : 8.5) + bob
        bodyColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: headX - 6, y: headY, width: 12, height: 10.5), xRadius: 4.5, yRadius: 4.5).fill()

        for offset in [-4.0, 2.0] as [CGFloat] {
            let ear = NSBezierPath()
            ear.move(to: NSPoint(x: headX + offset, y: headY + 9))
            ear.line(to: NSPoint(x: headX + offset + 1.5, y: headY + 13.5))
            ear.line(to: NSPoint(x: headX + offset + 3.2, y: headY + 9))
            ear.close()
            bodyColor.setFill()
            ear.fill()

            let inner = NSBezierPath()
            inner.move(to: NSPoint(x: headX + offset + 0.8, y: headY + 9.4))
            inner.line(to: NSPoint(x: headX + offset + 1.5, y: headY + 11.8))
            inner.line(to: NSPoint(x: headX + offset + 2.4, y: headY + 9.4))
            inner.close()
            earInner.setFill()
            inner.fill()
        }

        let blink = Int(phase * 0.5) % 14 == 0
        NSColor(white: 0.08, alpha: 1).setFill()
        let eyeX = headX + dir * 2.2
        if state == .sleeping || blink {
            NSRect(x: eyeX - 2.5, y: headY + 4.8, width: 2.2, height: 0.9).fill()
            NSRect(x: eyeX + 0.8, y: headY + 4.8, width: 2.2, height: 0.9).fill()
        } else {
            NSBezierPath(ovalIn: NSRect(x: eyeX - 2.5, y: headY + 4.2, width: 2.0, height: 2.4)).fill()
            NSBezierPath(ovalIn: NSRect(x: eyeX + 0.8, y: headY + 4.2, width: 2.0, height: 2.4)).fill()
        }

        if state != .sleeping {
            let step = isMoving ? sin(phase * 1.5) * 2.6 : 0
            creamColor.setFill()
            NSBezierPath(roundedRect: NSRect(x: cx - 6 + step, y: baseY, width: 3.4, height: 3.4), xRadius: 1.5, yRadius: 1.5).fill()
            NSBezierPath(roundedRect: NSRect(x: cx + 2.5 - step, y: baseY, width: 3.4, height: 3.4), xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    private func drawShiba(at cx: CGFloat, y baseY: CGFloat) {
        let coat = NSColor(calibratedRed: 0.94, green: 0.67, blue: 0.28, alpha: 1.0)
        let cream = NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.86, alpha: 1.0)
        let dir: CGFloat = direction >= 0 ? 1 : -1
        let isMoving = (state == .walking || state == .chasingSnack || state == .chasingToy)
        let bob: CGFloat = isMoving ? abs(sin(phase * 1.2)) * 1.8 : 0

        if state == .walking && snackPositionX == nil && toyPositionX == nil {
            let fy = baseY + 12 + sin(fireflyPhase * 1.5) * 4.5
            NSColor(calibratedRed: 0.25, green: 0.90, blue: 1.0, alpha: 0.30).setFill()
            NSBezierPath(ovalIn: NSRect(x: fireflyX - 4, y: fy - 4, width: 8, height: 8)).fill()
            NSColor(calibratedRed: 0.55, green: 0.98, blue: 1.0, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: NSRect(x: fireflyX - 1.5, y: fy - 1.5, width: 3, height: 3)).fill()
        }

        coat.setStroke()
        let tail = NSBezierPath(ovalIn: NSRect(x: cx - dir * 13 - 2, y: baseY + 8 + bob, width: 6, height: 6))
        tail.lineWidth = 2.4
        tail.stroke()

        coat.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 10, y: baseY + 2.5 + bob, width: 20, height: 10), xRadius: 4.5, yRadius: 4.5).fill()
        cream.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 6, y: baseY + 2.5 + bob, width: 12, height: 4.5), xRadius: 2.2, yRadius: 2.2).fill()

        let hx = cx + dir * 7
        let hy = baseY + 8 + bob
        coat.setFill()
        NSBezierPath(roundedRect: NSRect(x: hx - 6, y: hy, width: 12, height: 10.5), xRadius: 4.5, yRadius: 4.5).fill()
        cream.setFill()
        NSBezierPath(roundedRect: NSRect(x: hx - 4 + dir * 1.5, y: hy + 0.5, width: 8, height: 5.5), xRadius: 2.5, yRadius: 2.5).fill()

        for offset in [-4.5, 1.5] as [CGFloat] {
            let ear = NSBezierPath()
            ear.move(to: NSPoint(x: hx + offset, y: hy + 9))
            ear.line(to: NSPoint(x: hx + offset + 1.5, y: hy + 14.5))
            ear.line(to: NSPoint(x: hx + offset + 3.4, y: hy + 9))
            ear.close()
            coat.setFill()
            ear.fill()
        }

        NSColor(white: 0.08, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: hx + dir * 2.5 - 1, y: hy + 5.2, width: 2.0, height: 2.2)).fill()
        NSBezierPath(ovalIn: NSRect(x: hx + dir * 4.8 - 1, y: hy + 3.0, width: 2.2, height: 1.8)).fill()

        let step = isMoving ? sin(phase * 1.8) * 3.0 : 0
        cream.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 7 + step, y: baseY, width: 3.6, height: 3.5), xRadius: 1.5, yRadius: 1.5).fill()
        NSBezierPath(roundedRect: NSRect(x: cx + 3.5 - step, y: baseY, width: 3.6, height: 3.5), xRadius: 1.5, yRadius: 1.5).fill()
    }

    private func drawSlime(at cx: CGFloat, y baseY: CGFloat) {
        let isMoving = (state == .walking || state == .chasingSnack || state == .chasingToy)
        let hopPhase = isMoving ? abs(sin(phase * 0.95)) : 0
        let hopY = hopPhase * 5.5
        let stretchX: CGFloat = 1.0 + (state == .sleeping ? 0.22 : (0.18 - hopPhase * 0.26))
        let stretchY: CGFloat = 1.0 / stretchX
        let w: CGFloat = 19 * stretchX
        let h: CGFloat = 14.5 * stretchY
        let rect = NSRect(x: cx - w / 2, y: baseY + hopY, width: w, height: h)

        NSColor(calibratedRed: 0.18, green: 0.88, blue: 0.56, alpha: 0.24).setFill()
        NSBezierPath(roundedRect: rect.insetBy(dx: -3, dy: -2), xRadius: h * 0.65, yRadius: h * 0.65).fill()

        let grad = NSGradient(
            starting: NSColor(calibratedRed: 0.36, green: 0.98, blue: 0.72, alpha: 0.95),
            ending: NSColor(calibratedRed: 0.10, green: 0.74, blue: 0.54, alpha: 0.92)
        )
        let path = NSBezierPath(roundedRect: rect, xRadius: h * 0.52, yRadius: h * 0.52)
        grad?.draw(in: path, angle: -90)

        NSColor(white: 1.0, alpha: 0.45).setFill()
        NSBezierPath(ovalIn: NSRect(x: rect.minX + 3.5, y: rect.maxY - 5.2, width: 5.5, height: 2.5)).fill()

        let dir: CGFloat = direction >= 0 ? 1 : -1
        NSColor(calibratedRed: 0.04, green: 0.22, blue: 0.16, alpha: 0.95).setFill()
        if state == .sleeping {
            NSRect(x: cx + dir * 2 - 4, y: rect.midY, width: 3.0, height: 1.0).fill()
            NSRect(x: cx + dir * 2 + 1.5, y: rect.midY, width: 3.0, height: 1.0).fill()
        } else {
            NSBezierPath(ovalIn: NSRect(x: cx + dir * 2 - 4, y: rect.midY - 1, width: 2.3, height: 3.0)).fill()
            NSBezierPath(ovalIn: NSRect(x: cx + dir * 2 + 1.5, y: rect.midY - 1, width: 2.3, height: 3.0)).fill()
        }
    }

    private func drawCyberDuck(at cx: CGFloat, y baseY: CGFloat) {
        let yellow = NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.18, alpha: 1.0)
        let wing = NSColor(calibratedRed: 0.96, green: 0.72, blue: 0.12, alpha: 1.0)
        let orange = NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.14, alpha: 1.0)
        let visor = NSColor(calibratedRed: 0.18, green: 0.92, blue: 1.0, alpha: 1.0)
        let dir: CGFloat = direction >= 0 ? 1 : -1
        let isMoving = (state == .walking || state == .chasingSnack || state == .chasingToy)
        let waddle = isMoving ? abs(sin(phase * 1.15)) * 1.6 : 0

        // Rounded duck body
        yellow.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 9, y: baseY + 2 + waddle, width: 18, height: 10), xRadius: 5, yRadius: 5).fill()
        // Wing
        wing.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 5 - dir * 1.5, y: baseY + 4 + waddle, width: 8, height: 5), xRadius: 2.5, yRadius: 2.5).fill()

        // Head
        let hx = cx + dir * 5.5
        let hy = baseY + 9 + waddle
        yellow.setFill()
        NSBezierPath(ovalIn: NSRect(x: hx - 5.5, y: hy, width: 11, height: 10.5)).fill()

        // Orange beak
        orange.setFill()
        let beakX = dir > 0 ? hx + 4 : hx - 9
        NSBezierPath(roundedRect: NSRect(x: beakX, y: hy + 2.5, width: 5, height: 3.2), xRadius: 1.4, yRadius: 1.4).fill()

        // Cool cyber neon sunglasses visor
        NSColor(white: 0.08, alpha: 0.95).setFill()
        let visorX = dir > 0 ? hx - 1.5 : hx - 5.5
        NSBezierPath(roundedRect: NSRect(x: visorX, y: hy + 5.2, width: 7.2, height: 3.0), xRadius: 1.2, yRadius: 1.2).fill()
        visor.setFill()
        NSRect(x: visorX + 1.0, y: hy + 6.3, width: 5.2, height: 0.9).fill()

        // Orange webbed feet
        let step = isMoving ? sin(phase * 1.6) * 2.5 : 0
        orange.setFill()
        NSBezierPath(roundedRect: NSRect(x: cx - 5 + step, y: baseY, width: 4.2, height: 2.4), xRadius: 1, yRadius: 1).fill()
        NSBezierPath(roundedRect: NSRect(x: cx + 1.5 - step, y: baseY, width: 4.2, height: 2.4), xRadius: 1, yRadius: 1).fill()
    }
}
