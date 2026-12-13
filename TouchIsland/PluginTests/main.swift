import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let directory = root.appendingPathComponent("plugin-integration", isDirectory: true)
try? FileManager.default.removeItem(at: directory)
let manifest = try CapsulePluginManifest.load(from: root.appendingPathComponent("TouchIsland/Plugins/capsule-plugin.json"))
let plugin = CapsulePluginController(manifest: manifest, directory: directory)

let media = LiveActivitySnapshot(
    identifier: "plugin.media",
    sourceBundleIdentifier: "com.apple.mediaremoteagent",
    attributesType: "MediaRemoteActivity",
    lifecycle: .active,
    origin: .local,
    updatedAt: Date()
)
plugin.apply(.activity(media))
plugin.apply(.access(AccessSnapshot(attributions: [
    AccessAttribution(
        identifier: "mic:com.moonshot.kimichat",
        bundleIdentifier: "com.moonshot.kimichat",
        displayName: "Kimi",
        service: "mic",
        isActive: true
    ),
    AccessAttribution(
        identifier: "aud:com.example.player",
        bundleIdentifier: "com.example.player",
        displayName: "Player",
        service: "aud",
        isActive: true
    )
])))

let stateURL = directory.appendingPathComponent("capsule-state.json")
let eventsURL = directory.appendingPathComponent("capsule-events.jsonl")
let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
let snapshot = try decoder.decode(CapsulePluginSnapshot.self, from: Data(contentsOf: stateURL))
require(snapshot.plugin.id == manifest.id, "editor loads the declared capsule plugin")
require(snapshot.slots.count == 2, "snapshot always exposes exactly two slot records")
require(snapshot.slots[0].kind == "critical_hardware" && snapshot.slots[0].priority == 1000, "microphone occupies primary slot")
require(snapshot.slots[1].kind == "media" && snapshot.slots[1].priority == 800, "media occupies secondary slot")
require(snapshot.sources.count == 3, "unselected passive hardware remains visible in source inspector")
require(snapshot.sources.first(where: { $0.kind == "secondary_hardware" })?.selectedSlot == nil, "source inspector records a waiting source")
require(snapshot.recentEvents.count == 2, "state changes append real plugin events")
require(snapshot.recentEvents[1].before[0].kind == "media", "event stores the pre-change capsule assignment")
require(snapshot.recentEvents[1].after[0].kind == "critical_hardware", "event stores the post-change capsule assignment")

let lines = try String(contentsOf: eventsURL, encoding: .utf8).split(separator: "\n")
require(lines.count == 2, "JSONL stream contains one object per state change")
for line in lines {
    let event = try decoder.decode(CapsulePluginEvent.self, from: Data(line.utf8))
    require(!event.id.isEmpty && !event.detail.isEmpty, "stream event is complete and decodable")
}

plugin.perform(.tap(.primary))
plugin.perform(.tap(.secondary))
var interaction = try decoder.decode(CapsulePluginSnapshot.self, from: Data(contentsOf: stateURL))
require(interaction.state.presentations[.primary] == .compact, "second Touch Bar tap collapses the first slot")
require(interaction.state.presentations[.secondary] == .expanded, "Touch Bar tap expands the second dynamic slot")
require(interaction.recentEvents.last?.source == "touchbar", "interaction event returns through the plugin stream")
plugin.perform(.collapse)
plugin.perform(.performActivityAction("media.playPause"))
interaction = try decoder.decode(CapsulePluginSnapshot.self, from: Data(contentsOf: stateURL))
require(interaction.state.presentations.values.allSatisfy { $0 == .compact }, "collapse command restores both compact slots")
require(interaction.recentEvents.last?.detail == "media.playPause", "media control is recorded without changing source ownership")
let interactionLines = try String(contentsOf: eventsURL, encoding: .utf8).split(separator: "\n")
require(interactionLines.count == 6, "Touch Bar commands append to the same JSONL stream")
let beforeInvalidOpen = interaction.state
plugin.perform(.performActivityAction("openBundle:com.example.not-installed"))
interaction = try decoder.decode(CapsulePluginSnapshot.self, from: Data(contentsOf: stateURL))
require(interaction.state == beforeInvalidOpen, "invalid exact-source action never changes capsule activity state")
require(interaction.recentEvents.last?.detail.contains("未打开其他程序") == true,
        "an uninstalled exact-source bundle is rejected without opening a fallback app")
let finalLines = try String(contentsOf: eventsURL, encoding: .utf8).split(separator: "\n")
require(finalLines.count == 7, "exact-source action is recorded in the same JSONL stream")

print("PASS: capsule plugin manifest, snapshots, source weights, Touch Bar commands and JSONL event stream")
