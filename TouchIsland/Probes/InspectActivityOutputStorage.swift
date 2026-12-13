import Foundation
import ObjectiveC
import Darwin

let frameworkPath = "/System/Library/PrivateFrameworks/SessionCore.framework/SessionCore"
let outputClientClassName = "_TtC11SessionCoreP33_0305B71F931612257040B50ABDE1CB866Client"
guard dlopen(frameworkPath, RTLD_NOW) != nil,
      let clientClass = NSClassFromString(outputClientClassName) else {
    fputs("OUTPUT_CLASS_UNAVAILABLE\n", stderr)
    exit(1)
}
var ivarCount: UInt32 = 0
if let ivars = class_copyIvarList(clientClass, &ivarCount) {
    defer { free(ivars) }
    for index in 0..<Int(ivarCount) {
        let ivar = ivars[index]
        let name = ivar_getName(ivar).map { String(cString: $0) } ?? ""
        let type = ivar_getTypeEncoding(ivar).map { String(cString: $0) } ?? ""
        print("IVAR \(name) \(type) offset=\(ivar_getOffset(ivar))")
    }
}
var methodCount: UInt32 = 0
if let methods = class_copyMethodList(clientClass, &methodCount) {
    defer { free(methods) }
    for index in 0..<Int(methodCount) {
        let method = methods[index]
        let encoding = method_getTypeEncoding(method).map { String(cString: $0) } ?? ""
        print("METHOD \(NSStringFromSelector(method_getName(method))) \(encoding)")
    }
}
