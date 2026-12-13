import Cocoa

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

func walk(_ element: AXUIElement, _ path: String, _ depth: Int = 0) {
    guard depth <= 12 else { return }
    let role = attribute(element, kAXRoleAttribute) as? String ?? ""
    let title = attribute(element, kAXTitleAttribute) as? String ?? ""
    let description = attribute(element, kAXDescriptionAttribute) as? String ?? ""
    let value = attribute(element, kAXValueAttribute) as? String ?? ""
    let help = attribute(element, kAXHelpAttribute) as? String ?? ""
    let text = [title, description, value, help].joined(separator: " ")
    if text.contains("键盘") || text.contains("鼠标") || text.contains("豆包") || text.contains("Kimi") {
        print("\(path) role=\(role) title=\(title) description=\(description) value=\(value) help=\(help)")
    }
    let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    for (index, child) in children.enumerated() {
        walk(child, "\(path)/\(index)", depth + 1)
    }
}

for pid in [pid_t(1253), pid_t(1254), pid_t(4221), pid_t(1109), pid_t(9550), pid_t(1071)] {
    print("PROCESS \(pid)")
    let application = AXUIElementCreateApplication(pid)
    walk(application, "app")
}
