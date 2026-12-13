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
    fputs("STATUS_UNAVAILABLE: cannot initialize read-only domain\n", stderr)
    exit(1)
}

typealias ObserveFunction = @convention(c) (
    AnyObject,
    Selector,
    @escaping (AnyObject?) -> Void
) -> AnyObject?

let selector = NSSelectorFromString("observeDataWithBlock:")
guard let method = class_getInstanceMethod(domainClass, selector) else {
    fputs("STATUS_UNAVAILABLE: observer method absent\n", stderr)
    exit(2)
}
let observe = unsafeBitCast(method_getImplementation(method), to: ObserveFunction.self)
let observation = observe(domain, selector, { data in
    print("STATUS_UPDATE \(String(describing: data))")
})
print("OBSERVER \(String(describing: observation))")

DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
    let data = domain.perform(Selector("data"))?.takeUnretainedValue()
    print("STATUS_FINAL \(String(describing: data))")
    domain.perform(Selector("invalidate"))
    exit(0)
}
RunLoop.main.run()
