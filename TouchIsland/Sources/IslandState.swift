import Foundation

extension Notification.Name {
    /// Distributed, local-only command channel from the MTMR engine to the Studio plugin.
    static let touchIslandCapsuleCommand = Notification.Name("local.touchisland.dynamic-capsules.command")
}

/// The two visual slots are independent from the sources that fill them.
enum IslandKind: String, Codable, Hashable, CaseIterable {
    case primary
    case secondary
}

enum IslandSourceKind: String, Codable {
    case access
    case liveActivity
}

enum IslandPresentation: String, Codable {
    case hidden
    case compact
    case expanded
}

enum ActivityLifecycle: String, Codable {
    case pending
    case active
    case stale
    case ended
    case dismissed
}

enum ActivityOrigin: String, Codable {
    case local
    case remote
    case unknown
}

enum MicrophoneMode: String, Codable {
    case standard
    case wideSpectrum
    case voiceIsolation
    case unknown
}

struct MicrophoneSnapshot: Equatable, Codable {
    var activeMode: MicrophoneMode
    var preferredMode: MicrophoneMode
    var updatedAt: Date
}

struct LiveActivitySnapshot: Equatable, Codable {
    var identifier: String
    var sourceBundleIdentifier: String
    var sourceDeviceIdentifier: String?
    var attributesType: String
    var lifecycle: ActivityLifecycle
    var title: String?
    var subtitle: String?
    var artworkURL: URL?
    var origin: ActivityOrigin
    var updatedAt: Date?
    var contentSources: [String]
    var availableActions: [String]

    init(
        identifier: String,
        sourceBundleIdentifier: String,
        sourceDeviceIdentifier: String? = nil,
        attributesType: String,
        lifecycle: ActivityLifecycle,
        title: String? = nil,
        subtitle: String? = nil,
        artworkURL: URL? = nil,
        origin: ActivityOrigin = .unknown,
        updatedAt: Date? = nil,
        contentSources: [String] = [],
        availableActions: [String] = []
    ) {
        self.identifier = identifier
        self.sourceBundleIdentifier = sourceBundleIdentifier
        self.sourceDeviceIdentifier = sourceDeviceIdentifier
        self.attributesType = attributesType
        self.lifecycle = lifecycle
        self.title = title
        self.subtitle = subtitle
        self.artworkURL = artworkURL
        self.origin = origin
        self.updatedAt = updatedAt
        self.contentSources = contentSources
        self.availableActions = availableActions
    }

    /// MediaRemote represents the system Now Playing source rather than one player app.
    /// Note: macOS process names in ActivityKit logs are often truncated to 15 chars ("mediaremoteagen").
    var isMediaActivity: Bool {
        let source = sourceBundleIdentifier.lowercased()
        let type = attributesType.lowercased()
        return source == "mediaremoteagent"
            || source == "mediaremoteagen"
            || source.hasPrefix("mediaremoteagen")
            || source == "com.apple.mediaremoteagent"
            || type.contains("mediaremote")
            || type.contains("nowplaying")
    }

    var presentationPriority: Int {
        switch lifecycle {
        case .active:
            return isMediaActivity ? 800 : 600
        case .stale:
            return isMediaActivity ? 400 : 300
        case .pending, .ended, .dismissed:
            return 0
        }
    }
}

struct AccessAttribution: Equatable, Codable {
    var identifier: String
    var bundleIdentifier: String?
    var displayName: String
    var service: String
    var isActive: Bool

    /// Microphone and camera can preempt media; passive output and display state cannot.
    var isCriticalHardware: Bool {
        switch service.lowercased() {
        case "mic", "microphone", "cam", "camera":
            return true
        default:
            return false
        }
    }
}

struct AccessSnapshot: Equatable, Codable {
    var attributions: [AccessAttribution]

    var hasVisibleContent: Bool {
        attributions.contains { $0.isActive } || !attributions.isEmpty
    }

    var criticalHardware: AccessSnapshot? {
        let items = attributions.filter { $0.isActive && $0.isCriticalHardware }
        return items.isEmpty ? nil : AccessSnapshot(attributions: items)
    }

    var secondaryHardware: AccessSnapshot? {
        let items = attributions.filter { !$0.isCriticalHardware && ($0.isActive || !attributions.isEmpty) }
        return items.isEmpty ? nil : AccessSnapshot(attributions: items)
    }
}

/// One displayable candidate. Candidates compete for at most two visual slots.
enum IslandSlotContent: Equatable, Codable {
    case activity(LiveActivitySnapshot)
    case hardware(AccessSnapshot)
    case secondaryHardware(AccessSnapshot)

    var activity: LiveActivitySnapshot? {
        if case .activity(let activity) = self { return activity }
        return nil
    }

    var access: AccessSnapshot? {
        switch self {
        case .activity:
            return nil
        case .hardware(let snapshot), .secondaryHardware(let snapshot):
            return snapshot
        }
    }

    var isActivity: Bool { activity != nil }
    var isMedia: Bool { activity?.isMediaActivity == true }
    var isCriticalHardware: Bool {
        if case .hardware = self { return true }
        return false
    }

    var identity: String {
        switch self {
        case .activity(let activity):
            return "activity:\(activity.identifier)"
        case .hardware:
            return "hardware:critical"
        case .secondaryHardware:
            return "hardware:secondary"
        }
    }

    var presentationPriority: Int {
        switch self {
        case .activity(let activity):
            return activity.presentationPriority
        case .hardware:
            return 1_000
        case .secondaryHardware:
            return 100
        }
    }

    var updatedAt: Date {
        activity?.updatedAt ?? .distantPast
    }

    var debugDescription: String {
        switch self {
        case .activity(let activity):
            return "\(activity.isMediaActivity ? "media" : "activity"):\(activity.identifier)"
        case .hardware(let snapshot):
            return "hardware:\(snapshot.attributions.count)"
        case .secondaryHardware(let snapshot):
            return "secondaryHardware:\(snapshot.attributions.count)"
        }
    }
}

struct IslandState: Equatable, Codable {
    /// Source caches, not fixed phone or computer islands.
    var activity: LiveActivitySnapshot?
    var computerActivity: LiveActivitySnapshot?
    var access: AccessSnapshot?
    var microphone: MicrophoneSnapshot?
    var slots: [IslandKind: IslandSlotContent]
    var presentations: [IslandKind: IslandPresentation]

    var visibleKinds: [IslandKind] {
        IslandKind.allCases.filter { presentations[$0] != .hidden && slots[$0] != nil }
    }

    func content(for kind: IslandKind) -> IslandSlotContent? {
        slots[kind]
    }

    func presentsActivity(_ activity: LiveActivitySnapshot) -> Bool {
        slots.values.contains { $0.activity?.identifier == activity.identifier }
    }

    init() {
        activity = nil
        computerActivity = nil
        access = nil
        microphone = nil
        slots = [:]
        presentations = [.primary: .hidden, .secondary: .hidden]
    }
}

struct IslandBridgeFrame: Equatable, Codable {
    var revision: UInt64
    var state: IslandState
}

enum IslandBridgeCommand: Equatable, Codable {
    case tap(IslandKind)
    case collapse
    case openSourceActivity
    case performActivityAction(String)
}

enum IslandSourceEvent {
    case activity(LiveActivitySnapshot)
    case activityRemoved(identifier: String)
    case access(AccessSnapshot)
    case microphone(MicrophoneSnapshot)
    case sourceUnavailable(IslandSourceKind)
}

/// Owns the independent application's state. It has no dependency on MTMR.
/// Sources are re-ranked after every update; content movement never forces expansion.
final class IslandStore {
    private(set) var state = IslandState()
    private(set) var revision: UInt64 = 0
    var onChange: ((IslandBridgeFrame) -> Void)?

    func apply(_ event: IslandSourceEvent) {
        switch event {
        case .activity(let snapshot):
            let isVisible = snapshot.lifecycle == .active || snapshot.lifecycle == .stale
            if snapshot.origin == .remote {
                state.activity = isVisible ? snapshot : nil
            } else {
                state.computerActivity = isVisible ? snapshot : nil
            }
        case .activityRemoved(let identifier):
            var removed = false
            if state.activity?.identifier == identifier {
                state.activity = nil
                removed = true
            }
            if state.computerActivity?.identifier == identifier {
                state.computerActivity = nil
                removed = true
            }
            guard removed else { return }
        case .access(let snapshot):
            state.access = snapshot
        case .microphone(let snapshot):
            state.microphone = snapshot
        case .sourceUnavailable(let kind):
            switch kind {
            case .access:
                state.access = nil
                state.microphone = nil
            case .liveActivity:
                state.activity = nil
                state.computerActivity = nil
            }
        }
        reassignSlots()
        publish()
    }

    private func reassignSlots() {
        var candidates: [IslandSlotContent] = []
        if let critical = state.access?.criticalHardware {
            candidates.append(.hardware(critical))
        }
        if let computerActivity = state.computerActivity {
            candidates.append(.activity(computerActivity))
        }
        if let activity = state.activity {
            candidates.append(.activity(activity))
        }
        if let secondary = state.access?.secondaryHardware {
            candidates.append(.secondaryHardware(secondary))
        }

        candidates.sort { first, second in
            if first.presentationPriority != second.presentationPriority {
                return first.presentationPriority > second.presentationPriority
            }
            if first.updatedAt != second.updatedAt {
                return first.updatedAt > second.updatedAt
            }
            return first.identity < second.identity
        }

        let previousSlots = state.slots
        let previousPresentations = state.presentations
        var newSlots: [IslandKind: IslandSlotContent] = [:]
        var newPresentations: [IslandKind: IslandPresentation] = [:]

        for (index, kind) in IslandKind.allCases.enumerated() {
            guard candidates.indices.contains(index) else {
                newPresentations[kind] = .hidden
                continue
            }
            let content = candidates[index]
            newSlots[kind] = content
            let previousKind = previousSlots.first(where: {
                $0.value.identity == content.identity
            })?.key
            let previousPresentation = previousKind.flatMap { previousPresentations[$0] }
            newPresentations[kind] = previousPresentation == .expanded ? .expanded : .compact
        }

        state.slots = newSlots
        state.presentations = newPresentations
    }

    func perform(_ command: IslandBridgeCommand) {
        switch command {
        case .tap(let kind):
            guard state.slots[kind] != nil,
                  state.presentations[kind] != .hidden else { return }
            if state.presentations[kind] == .expanded {
                state.presentations[kind] = .compact
            } else {
                state.presentations[kind] = .expanded
                let other: IslandKind = kind == .primary ? .secondary : .primary
                if state.presentations[other] == .expanded {
                    state.presentations[other] = .compact
                }
            }
        case .collapse:
            for kind in IslandKind.allCases where state.presentations[kind] == .expanded {
                state.presentations[kind] = .compact
            }
        case .openSourceActivity, .performActivityAction:
            // Routed by the future interaction service; no local state is fabricated.
            return
        }
        publish()
    }

    private func publish() {
        revision += 1
        onChange?(IslandBridgeFrame(revision: revision, state: state))
    }
}
