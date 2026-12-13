import Cocoa
import ObjectiveC

for path in [
    "/System/Library/PrivateFrameworks/SystemStatus.framework",
    "/System/Library/PrivateFrameworks/SystemStatusServer.framework",
] {
    try? Bundle(path: path)?.loadAndReturnError()
}

guard let handleClass = NSClassFromString("STStatusDomainXPCServerHandle") as? NSObject.Type,
      let handle = handleClass.perform(Selector("sharedMachServiceServerHandle"))?.takeUnretainedValue(),
      let domainClass = NSClassFromString("STDataAccessStatusDomain") as? NSObject.Type,
      let allocated = domainClass.perform(Selector("alloc"))?.takeUnretainedValue(),
      let domain = allocated.perform(Selector("initWithServerHandle:"), with: handle)?.takeUnretainedValue() else {
    print("domain unavailable")
    exit(1)
}

func read(_ object: AnyObject, _ selectorName: String) -> AnyObject? {
    return object.perform(Selector(selectorName))?.takeUnretainedValue()
}
print("domain=\(String(describing: read(domainClass, "statusDomainName")))")
DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
    let data = read(domain, "data")
    print("data=\(String(describing: data))")
    if let data = data {
        for key in ["activeAttributionData", "recentAttributionData", "dataAccessAttributions", "attributedEntities", "unsatisfiedMinimumOnTimeAttributionData"] {
            print("\(key)=\(String(describing: read(data, key)))")
        }
    }
    domain.perform(Selector("invalidate"))
    exit(0)
}
RunLoop.main.run()
