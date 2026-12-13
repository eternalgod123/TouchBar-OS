import Cocoa
import ObjectiveC

for path in [
    "/System/Library/PrivateFrameworks/SystemStatus.framework",
    "/System/Library/PrivateFrameworks/SystemStatusServer.framework",
] {
    if let bundle = Bundle(path: path) {
        do {
            try bundle.loadAndReturnError()
            print("loaded=\(path)")
        } catch {
            print("load failed=\(path) \(error.localizedDescription)")
        }
    }
}

func methods(of cls: AnyClass, classMethods: Bool) -> [String] {
    var count: UInt32 = 0
    let target = classMethods ? object_getClass(cls) : cls
    guard let list = class_copyMethodList(target, &count) else { return [] }
    defer { free(list) }
    return (0..<Int(count)).compactMap { NSStringFromSelector(method_getName(list[$0])) }.sorted()
}

let count = Int(objc_getClassList(nil, 0))
let classes = UnsafeMutablePointer<AnyClass>.allocate(capacity: max(count, 1))
defer { classes.deallocate() }
let actual = Int(objc_getClassList(AutoreleasingUnsafeMutablePointer(classes), Int32(count)))
for index in 0..<actual {
    let cls = classes[index]
    let name = NSStringFromClass(cls)
    guard name.hasPrefix("ST") || name.contains("SystemStatus") else { continue }
    guard name.contains("Attribution") || name.contains("DataAccess") || name.contains("LocalStatusServer") || name.contains("StatusDomain") || name.contains("Privacy") || name.contains("Sensor") else { continue }
    print("CLASS \(name)")
    print("  class: \(methods(of: cls, classMethods: true).joined(separator: ", "))")
    print("  instance: \(methods(of: cls, classMethods: false).joined(separator: ", "))")
}
