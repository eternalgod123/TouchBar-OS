import Cocoa
import ObjectiveC

for path in [
    "/System/Library/PrivateFrameworks/SystemStatus.framework",
    "/System/Library/PrivateFrameworks/SystemStatusServer.framework",
] {
    try? Bundle(path: path)?.loadAndReturnError()
}

guard let handleClass = NSClassFromString("STDynamicAttributionXPCServerHandle") as? NSObject.Type,
      let handle = handleClass.perform(Selector("sharedMachServiceServerHandle"))?.takeUnretainedValue(),
      let monitorClass = NSClassFromString("STDynamicActivityAttributionMonitor") as? NSObject.Type else {
    print("required classes unavailable")
    exit(1)
}

let allocated = monitorClass.perform(Selector("alloc"))?.takeUnretainedValue()
guard let monitor = allocated?.perform(Selector("initWithServerHandle:"), with: handle)?.takeUnretainedValue() else {
    print("monitor unavailable")
    exit(2)
}
monitor.perform(Selector("activate"))
print("monitor activated")

DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
    let attributions = monitor.perform(Selector("currentAttributions"))?.takeUnretainedValue()
    print("attributions=\(String(describing: attributions))")
    if let set = attributions as? NSSet {
        print("count=\(set.count)")
        for item in set.allObjects {
            let object = item as AnyObject
            let bundle = object.perform(Selector("bundleIdentifier"))?.takeUnretainedValue()
            let text = object.perform(Selector("formattedString"))?.takeUnretainedValue()
            let key = object.perform(Selector("localizationKey"))?.takeUnretainedValue()
            let path = object.perform(Selector("clientExecutablePath"))?.takeUnretainedValue()
            print("bundle=\(String(describing: bundle)) text=\(String(describing: text)) key=\(String(describing: key)) path=\(String(describing: path))")
        }
    }
    monitor.perform(Selector("invalidate"))
    exit(0)
}
RunLoop.main.run()
