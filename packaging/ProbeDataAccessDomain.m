#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import <objc/message.h>

static id Send0(id object, SEL selector) {
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static id Send1(id object, SEL selector, id argument) {
    return ((id (*)(id, SEL, id))objc_msgSend)(object, selector, argument);
}

int main(void) {
    @autoreleasepool {
        NSArray<NSString *> *paths = @[
            @"/System/Library/PrivateFrameworks/SystemStatus.framework",
            @"/System/Library/PrivateFrameworks/SystemStatusServer.framework",
        ];
        for (NSString *path in paths) {
            NSBundle *bundle = [NSBundle bundleWithPath:path];
            NSError *error = nil;
            [bundle loadAndReturnError:&error];
            if (error) { NSLog(@"load error %@ %@", path, error); }
        }

        Class handleClass = objc_getClass("STStatusDomainXPCServerHandle");
        Class domainClass = objc_getClass("STDataAccessStatusDomain");
        NSLog(@"classes=%@ %@", handleClass, domainClass);
        id handle = Send0((id)handleClass, NSSelectorFromString(@"sharedMachServiceServerHandle"));
        NSLog(@"handle=%@", handle);
        id allocated = Send0((id)domainClass, @selector(alloc));
        NSLog(@"allocated=%@", allocated);
        __block id domain = Send1(allocated, NSSelectorFromString(@"initWithServerHandle:"), handle);
        NSLog(@"initialized=%@", domain);
        NSLog(@"handle=%@ domain=%@", handle, domain);
        if (!domain) { return 2; }

        id observer = [^(id updatedData) {
            NSLog(@"UPDATE data=%@", updatedData);
            if (updatedData) {
                NSLog(@"UPDATE active=%@", Send0(updatedData, NSSelectorFromString(@"activeAttributionData")));
                NSLog(@"UPDATE attributions=%@", Send0(updatedData, NSSelectorFromString(@"dataAccessAttributions")));
            }
        } copy];
        Send1(domain, NSSelectorFromString(@"observeDataWithBlock:"), observer);
        NSLog(@"observer installed");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            id data = Send0(domain, NSSelectorFromString(@"data"));
            NSLog(@"data=%@", data);
            for (NSString *key in @[@"activeAttributionData", @"recentAttributionData", @"dataAccessAttributions", @"attributedEntities", @"unsatisfiedMinimumOnTimeAttributionData"]) {
                NSLog(@"%@=%@", key, Send0(data, NSSelectorFromString(key)));
            }
            Send0(domain, @selector(invalidate));
            exit(0);
        });
        CFRunLoopRun();
    }
    return 0;
}
