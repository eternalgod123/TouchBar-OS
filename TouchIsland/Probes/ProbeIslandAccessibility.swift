import Cocoa
import ApplicationServices

let trusted = AXIsProcessTrustedWithOptions([
    kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
] as CFDictionary)
print("ACCESSIBILITY_TRUSTED \(trusted)")
guard trusted else { exit(3) }

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: CFTypeRef?
    let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
    guard error == .success else { return nil }
    return value as AnyObject?
}

func text(_ element: AXUIElement, _ name: String) -> String {
    guard let value = attribute(element, name) else { return "" }
    if let value = value as? String { return value }
    if let value = value as? NSNumber { return value.stringValue }
    if let value = value as? NSURL { return value.absoluteString ?? "" }
    return ""
}

var visited = 0
func dumpTree(_ element: AXUIElement, depth: Int = 0) {
    if depth > 9 || visited > 1500 { return }
    visited += 1
    let fields = ["AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXValue", "AXIdentifier", "AXRoleDescription"]
    let description = fields.map { "\($0)=\(text(element, $0))" }.joined(separator: " | ")
    print("\(String(repeating: "  ", count: depth))\(description)")
    guard let children = attribute(element, "AXChildren") as? [AXUIElement] else { return }
    for child in children { dumpTree(child, depth: depth + 1) }
}

for bundleIdentifier in ["com.apple.controlcenter", "com.apple.systemuiserver"] {
    for application in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
        print("PROCESS \(bundleIdentifier) \(application.processIdentifier)")
        let element = AXUIElementCreateApplication(application.processIdentifier)
        var names: CFArray?
        if AXUIElementCopyAttributeNames(element, &names) == .success,
           let names = names as? [String] {
            print("ATTRIBUTES \(names.joined(separator: ","))")
        }
        dumpTree(element)
        for name in ["AXWindows", "AXMenuBar", "AXExtrasMenuBar", "AXVisibleChildren"] {
            guard let value = attribute(element, name) else { continue }
            print("SPECIAL \(name)")
            if let elements = value as? [AXUIElement] {
                for child in elements { dumpTree(child, depth: 1) }
            } else if CFGetTypeID(value) == AXUIElementGetTypeID() {
                dumpTree(value as! AXUIElement, depth: 1)
            }
        }
    }
}
