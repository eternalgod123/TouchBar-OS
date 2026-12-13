import Foundation

private var checks = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

private func activity(
    id: String = "activity-1",
    title: String = "标题",
    lifecycle: ActivityLifecycle = .active,
    origin: ActivityOrigin = .remote,
    updatedAt: Date? = nil
) -> LiveActivitySnapshot {
    LiveActivitySnapshot(
        identifier: id,
        sourceBundleIdentifier: "com.kylin.readnew",
        sourceDeviceIdentifier: origin == .remote ? "remote-device" : nil,
        attributesType: "SSBookLiveActivityAttributes",
        lifecycle: lifecycle,
        title: title,
        subtitle: nil,
        artworkURL: nil,
        origin: origin,
        updatedAt: updatedAt
    )
}

private func media(
    id: String = "media-1",
    lifecycle: ActivityLifecycle = .active,
    origin: ActivityOrigin = .local,
    updatedAt: Date? = nil
) -> LiveActivitySnapshot {
    LiveActivitySnapshot(
        identifier: id,
        sourceBundleIdentifier: "com.apple.mediaremoteagent",
        sourceDeviceIdentifier: origin == .remote ? "remote-device" : nil,
        attributesType: "MediaRemoteActivity",
        lifecycle: lifecycle,
        origin: origin,
        updatedAt: updatedAt
    )
}

private func attribution(
    _ id: String,
    service: String,
    bundle: String = "com.example.app"
) -> AccessAttribution {
    AccessAttribution(
        identifier: id,
        bundleIdentifier: bundle,
        displayName: id,
        service: service,
        isActive: true
    )
}

// MARK: - Generic two-slot interaction and source independence

let store = IslandStore()
store.apply(.activity(activity()))
expect(store.state.presentations[.primary] == .compact, "new activity starts compact")
expect(store.state.content(for: .primary)?.activity?.identifier == "activity-1", "activity occupies a generic slot")

store.perform(.tap(.primary))
expect(store.state.presentations[.primary] == .expanded, "touch expands a dynamic capsule")

store.apply(.activity(activity(title: "新标题")))
expect(store.state.activity?.title == "新标题", "content update reaches the model")
expect(store.state.presentations[.primary] == .expanded, "content update preserves local expansion")

store.apply(.access(AccessSnapshot(attributions: [attribution("keyboard", service: "keyboard")])))
expect(store.state.presentations[.secondary] == .compact, "secondary hardware receives the second slot")
expect(store.state.presentations[.primary] == .expanded, "access update does not alter activity expansion")
expect(store.state.content(for: .secondary)?.access?.attributions.first?.service == "keyboard", "second slot contains low-priority hardware")

store.perform(.tap(.secondary))
expect(store.state.presentations[.secondary] == .expanded, "second dynamic capsule expands")
expect(store.state.presentations[.primary] == .compact, "only one capsule remains expanded")

store.apply(.access(AccessSnapshot(attributions: [
    attribution("keyboard", service: "keyboard"),
    attribution("location", service: "location", bundle: "com.example.other")
])))
expect(store.state.presentations[.secondary] == .expanded, "hardware update preserves local expansion")
expect(store.state.access?.attributions.count == 2, "access update reaches the model")

store.perform(.collapse)
expect(store.state.presentations[.secondary] == .compact, "outside tap collapses without hiding")

store.apply(.access(AccessSnapshot(attributions: [])))
expect(store.state.presentations[.secondary] == .hidden, "empty access state releases its slot")
expect(store.state.activity?.title == "新标题", "access changes do not erase activity")
expect(store.state.presentations[.primary] == .compact, "remaining activity retains its slot")

store.apply(.activity(activity(lifecycle: .dismissed)))
expect(store.state.presentations[.primary] == .hidden, "dismissal hides activity")
expect(store.state.activity == nil, "dismissal clears the source cache")

store.apply(.activity(activity(id: "activity-2")))
store.apply(.activityRemoved(identifier: "another-activity"))
expect(store.state.activity?.identifier == "activity-2", "stale removal cannot erase current activity")

store.apply(.sourceUnavailable(.liveActivity))
expect(store.state.activity == nil, "source failure does not leave fabricated activity content")
expect(store.state.visibleKinds.isEmpty, "source failure releases empty visual slots")

let frame = IslandBridgeFrame(revision: store.revision, state: store.state)
let encoded = try JSONEncoder().encode(frame)
let decoded = try JSONDecoder().decode(IslandBridgeFrame.self, from: encoded)
expect(decoded == frame, "Touch Bar bridge frame survives Codable transport")

// MARK: - Real diagnostic formats

var parser = SystemActivityParser()
let redFruitID = "11111111-1111-4111-8111-111111111111"
let startingEvents = parser.parseActivityLine(
    "Starting activity: id: \(redFruitID); state: active; deviceID: remote(\"TEST-DEVICE\"); contentSources: [process(com.kylin.readnew), sync]; lastUpdated: now"
)
if case .activity(let snapshot)? = startingEvents.first {
    expect(snapshot.identifier == redFruitID, "real activity identifier reaches the adapter")
    expect(snapshot.sourceBundleIdentifier == "com.kylin.readnew", "real source application reaches the adapter")
    expect(snapshot.origin == .remote, "remote device and sync source are preserved")
    expect(snapshot.title == nil && snapshot.artworkURL == nil, "metadata never fabricates title or artwork")
} else {
    expect(false, "starting activity produces an activity event")
}

let descriptorEvents = parser.parseActivityLine(
    "Sending activity changes: ActivityKit.SubscribedActivity(identifier: \"\(redFruitID)\", state: ActivityKit.ActivityState.active, descriptor: ActivityKit.ActivityDescriptor(attributesType: Attributes type: SSBookLiveActivityAttributes, requester: com.kylin.readnew, contentSources: [process(com.kylin.readnew), sync]))"
)
if case .activity(let snapshot)? = descriptorEvents.first {
    expect(snapshot.attributesType == "SSBookLiveActivityAttributes", "generic attributes type is decoded")
    expect(snapshot.updatedAt != nil, "real update receives an observation timestamp")
} else {
    expect(false, "descriptor updates the existing activity")
}

let accessEvent = parser.parseAccessLine(
    "Sorted active attributions from SystemStatus update: [[aud] Tapline (io.github.belugaming.Tapline), [loc] 天气 (com.apple.weather)]"
)
if case .access(let snapshot)? = accessEvent {
    expect(snapshot.attributions.count == 2, "real access list supports multiple sources")
    expect(snapshot.attributions[0].service == "aud", "access service type is preserved")
    expect(snapshot.attributions[1].displayName == "天气", "localized source name is preserved")
    expect(snapshot.criticalHardware == nil, "audio output and location are not critical hardware")
    expect(snapshot.secondaryHardware?.attributions.count == 2, "ordinary hardware remains available at secondary weight")
} else {
    expect(false, "access diagnostics produce an access snapshot")
}

let otherID = "22222222-2222-4222-8222-222222222222"
let otherEvents = parser.parseActivityLine(
    "Starting activity: id: \(otherID); state: active; deviceID: local; contentSources: [process(com.example.local)]"
)
if case .activity(let snapshot)? = otherEvents.first {
    expect(snapshot.identifier == otherID && snapshot.origin == .local, "most recent local activity becomes current")
} else {
    expect(false, "a second activity is tracked")
}

let removalEvents = parser.parseActivityLine("Activity dismissed: \(otherID)")
expect(removalEvents.count == 1, "computer dismissal does not replace the independent phone source")
let phoneEvents = parser.parseActivityLine("Activity payload updated: \(redFruitID)")
if case .activity(let snapshot)? = phoneEvents.first {
    expect(snapshot.identifier == redFruitID && snapshot.origin == .remote, "phone activity survives a local activity dismissal")
} else {
    expect(false, "phone activity remains independently available")
}

if case .access(let snapshot)? = parser.parseAccessLine(
    "Sorted active attributions from SystemStatus update: []"
) {
    expect(snapshot.attributions.isEmpty, "empty real access state is preserved")
} else {
    expect(false, "empty access diagnostics produce a snapshot")
}

// MARK: - Parser media priority within each source channel

var priorityParser = SystemActivityParser()
let mediaID = "33333333-3333-4333-8333-333333333333"
let priorityOtherID = "44444444-4444-4444-8444-444444444444"
let mediaEvents = priorityParser.parseActivityLine(
    "Starting activity: id: \(mediaID); state: active; deviceID: local; contentSources: [process(com.apple.mediaremoteagent)]"
)
if case .activity(let snapshot)? = mediaEvents.first {
    expect(snapshot.isMediaActivity, "MediaRemote activity is classified as media")
    expect(snapshot.presentationPriority > activity().presentationPriority, "media outranks an ordinary activity")
} else {
    expect(false, "media activity becomes visible")
}
let lowerPriorityUpdate = priorityParser.parseActivityLine(
    "Starting activity: id: \(priorityOtherID); state: active; deviceID: local; contentSources: [process(com.example.other)]"
)
expect(lowerPriorityUpdate.isEmpty, "newer ordinary activity cannot displace current media")
let mediaRemoval = priorityParser.parseActivityLine("Activity dismissed: \(mediaID)")
if case .activity(let snapshot)? = mediaRemoval.last {
    expect(snapshot.identifier == priorityOtherID, "ordinary activity returns after media ends")
} else {
    expect(false, "media removal exposes the remaining activity")
}

// MARK: - Dynamic priority: critical hardware > media > activity > passive hardware

let dynamicStore = IslandStore()
let now = Date()
dynamicStore.apply(.activity(media(updatedAt: now)))
expect(dynamicStore.state.content(for: .primary)?.isMedia == true, "media occupies the primary slot when alone")
expect(dynamicStore.state.content(for: .secondary) == nil, "one activity does not fabricate a second capsule")

dynamicStore.apply(.access(AccessSnapshot(attributions: [
    attribution("audio-output", service: "aud"),
    attribution("screen", service: "screen", bundle: "com.example.screen")
])))
expect(dynamicStore.state.content(for: .primary)?.isMedia == true, "audio output and screen cannot displace media")
expect(dynamicStore.state.content(for: .secondary)?.access?.attributions.count == 2, "passive hardware uses the remaining slot")

dynamicStore.apply(.activity(activity(id: "remote.activity", origin: .remote, updatedAt: now.addingTimeInterval(1))))
expect(dynamicStore.state.content(for: .primary)?.isMedia == true, "media remains primary above ordinary activity")
expect(dynamicStore.state.content(for: .secondary)?.activity?.identifier == "remote.activity", "ordinary activity outranks passive hardware")
expect(dynamicStore.state.slots.count == 2, "no more than two capsules are allocated")
expect(dynamicStore.state.access?.secondaryHardware != nil, "unselected passive hardware remains cached")

dynamicStore.perform(.tap(.secondary))
expect(dynamicStore.state.presentations[.secondary] == .expanded, "ordinary activity can expand before hardware arrives")

dynamicStore.apply(.access(AccessSnapshot(attributions: [
    attribution("microphone", service: "mic", bundle: "com.moonshot.kimichat"),
    attribution("audio-output", service: "aud"),
    attribution("screen", service: "screen", bundle: "com.example.screen")
])))
dynamicStore.apply(.microphone(MicrophoneSnapshot(
    activeMode: .voiceIsolation,
    preferredMode: .voiceIsolation,
    updatedAt: now
)))
expect(dynamicStore.state.content(for: .primary)?.isCriticalHardware == true, "microphone becomes the primary capsule")
expect(dynamicStore.state.content(for: .secondary)?.isMedia == true, "media remains visible beside the microphone")
expect(dynamicStore.state.microphone?.activeMode == .voiceIsolation, "public microphone mode reaches the mirror state")
expect(dynamicStore.state.computerActivity?.isMediaActivity == true, "media source remains recorded while hardware is active")
expect(dynamicStore.state.activity?.identifier == "remote.activity", "third activity remains cached without taking a slot")
expect(dynamicStore.state.slots.count == 2, "microphone plus media still produces exactly two capsules")
expect(dynamicStore.state.presentations[.primary] == .compact, "new microphone does not force expansion")
expect(dynamicStore.state.presentations[.secondary] == .compact, "new higher-priority content collapses displaced content")

// Expansion follows the same activity if ranking moves it to the other slot.
let movingStore = IslandStore()
movingStore.apply(.activity(media(updatedAt: now)))
movingStore.perform(.tap(.primary))
movingStore.apply(.access(AccessSnapshot(attributions: [
    attribution("microphone", service: "mic", bundle: "com.moonshot.kimichat")
])))
expect(movingStore.state.presentations[.primary] == .compact, "incoming critical hardware stays compact")
expect(movingStore.state.presentations[.secondary] == .expanded, "expanded media follows its content to the second slot")

movingStore.apply(.access(AccessSnapshot(attributions: [
    attribution("camera", service: "camera"),
    attribution("microphone", service: "mic", bundle: "com.moonshot.kimichat")
])))
expect(movingStore.state.content(for: .primary)?.access?.attributions.count == 2, "camera and microphone share the critical hardware capsule")
expect(movingStore.state.content(for: .secondary)?.isMedia == true, "camera plus microphone cannot erase media")

movingStore.apply(.access(AccessSnapshot(attributions: [])))
expect(movingStore.state.content(for: .primary)?.isMedia == true, "media returns to primary after critical hardware ends")
expect(movingStore.state.content(for: .secondary) == nil, "idle hardware releases the second capsule")
expect(movingStore.state.presentations[.primary] == .expanded, "media expansion survives hardware priority transitions")

// Three candidates: microphone and media win; remote activity returns when hardware ends.
dynamicStore.apply(.access(AccessSnapshot(attributions: [
    attribution("audio-output", service: "aud"),
    attribution("screen", service: "screen", bundle: "com.example.screen")
])))
expect(dynamicStore.state.content(for: .primary)?.isMedia == true, "media returns to primary when microphone ends")
expect(dynamicStore.state.content(for: .secondary)?.activity?.identifier == "remote.activity", "cached ordinary activity returns before passive hardware")

// Active ordinary activity outranks stale media, because stale media is not known to be playing.
let staleStore = IslandStore()
staleStore.apply(.activity(media(lifecycle: .stale, updatedAt: now)))
staleStore.apply(.activity(activity(id: "active.activity", origin: .remote, updatedAt: now)))
expect(staleStore.state.content(for: .primary)?.activity?.identifier == "active.activity", "active ordinary activity outranks stale media")
expect(staleStore.state.content(for: .secondary)?.isMedia == true, "stale media can still use the second slot")

let passiveOnlyStore = IslandStore()
passiveOnlyStore.apply(.access(AccessSnapshot(attributions: [attribution("screen", service: "screen")])))
expect(passiveOnlyStore.state.content(for: .primary)?.access != nil, "passive hardware appears when no higher-weight source exists")
passiveOnlyStore.apply(.activity(media()))
expect(passiveOnlyStore.state.content(for: .primary)?.isMedia == true, "later media immediately preempts passive hardware")
expect(passiveOnlyStore.state.content(for: .secondary)?.access != nil, "preempted passive hardware moves to secondary")

// MARK: - Optional real log regression

if CommandLine.arguments.count > 1 {
    let capturedLog = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    var replayParser = SystemActivityParser()
    var redFruitIDs = Set<String>()
    var sawRemoteRedFruit = false
    var sawAttributes = false
    var sawDismissal = false
    var sawAccess = false
    var preservedUnknownContent = true

    for rawLine in capturedLog.split(separator: "\n") {
        let line = String(rawLine)
        for event in replayParser.parseActivityLine(line) {
            switch event {
            case .activity(let snapshot):
                if snapshot.sourceBundleIdentifier == "com.kylin.readnew" {
                    redFruitIDs.insert(snapshot.identifier)
                    sawRemoteRedFruit = sawRemoteRedFruit || snapshot.origin == .remote
                    sawAttributes = sawAttributes || snapshot.attributesType == "SSBookLiveActivityAttributes"
                    preservedUnknownContent = preservedUnknownContent && snapshot.title == nil && snapshot.subtitle == nil && snapshot.artworkURL == nil
                }
            case .activityRemoved(let identifier):
                sawDismissal = sawDismissal || redFruitIDs.contains(identifier)
            default:
                break
            }
        }
        if case .access(let snapshot)? = replayParser.parseAccessLine(line), !snapshot.attributions.isEmpty {
            sawAccess = true
        }
    }

    expect(!redFruitIDs.isEmpty, "captured system log replay discovers the real Red Fruit activity")
    expect(sawRemoteRedFruit, "captured system log replay preserves the real remote origin")
    expect(sawAttributes, "captured system log replay decodes the real attributes type")
    expect(sawDismissal, "captured system log replay observes the real activity dismissal")
    expect(sawAccess, "captured system log replay decodes real access attributions")
    expect(preservedUnknownContent, "captured content bytes are never replaced with preview fixtures")
}

print("PASS: \(checks) dynamic capsule priority and realtime parser checks")
