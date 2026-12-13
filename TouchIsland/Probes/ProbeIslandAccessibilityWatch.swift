import Cocoa
import ApplicationServices

let duration = CommandLine.arguments.dropFirst().first.flatMap(TimeInterval.init) ?? 90
guard AXIsProcessTrustedWithOptions([
    kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
] as CFDictionary) else {
    fputs("ACCESSIBILITY_PERMISSION_REQUIRED\n", stderr)
    exit(3)
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value as AnyObject?
}

func text(_ element: AXUIElement, _ name: String) -> String {
    switch attribute(element, name) {
    case let value as String: return value
    case let value as NSNumber: return value.stringValue
    case let value as NSURL: return value.absoluteString ?? ""
    default: return ""
    }
}

let fields = [
    "AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXValue",
    "AXIdentifier", "AXRoleDescription", "AXPosition", "AXSize", "AXURL"
]

func describe(_ element: AXUIElement, depth: Int, lines: inout [String], count: inout Int) {
    guard depth <= 12, count < 2000 else { return }
    count += 1
    let description = fields.map { "\($0)=\(text(element, $0))" }.joined(separator: " | ")
    lines.append("\(String(repeating: "  ", count: depth))\(description)")
    for name in ["AXChildren", "AXVisibleChildren", "AXWindows", "AXRows", "AXCells"] {
        guard let children = attribute(element, name) as? [AXUIElement] else { continue }
        for child in children { describe(child, depth: depth + 1, lines: &lines, count: &count) }
    }
}

func sample() -> String {
    var lines: [String] = []
    var count = 0
    for bundleIdentifier in ["com.apple.controlcenter", "com.apple.systemuiserver"] {
        for application in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
            lines.append("PROCESS \(bundleIdentifier) \(application.processIdentifier)")
            describe(AXUIElementCreateApplication(application.processIdentifier), depth: 0, lines: &lines, count: &count)
        }
    }
    return lines.joined(separator: "\n")
}

let start = Date()
var previous = ""
let timer = Timer(timeInterval: 0.5, repeats: true) { _ in
    let current = sample()
    guard current != previous else { return }
    previous = current
    print("\nSAMPLE \(ISO8601DateFormatter().string(from: Date()))")
    print(current)
    fflush(stdout)
}
RunLoop.main.add(timer, forMode: .common)
print("WATCH_STARTED \(ISO8601DateFormatter().string(from: start)) duration=\(duration)")
DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
    print("WATCH_FINISHED \(ISO8601DateFormatter().string(from: Date()))")
    exit(0)
}
RunLoop.main.run()
