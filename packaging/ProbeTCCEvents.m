#import <Foundation/Foundation.h>
#import <xpc/xpc.h>
#import <dlfcn.h>

typedef void (*TCCSubscribe)(const char *, void *, dispatch_queue_t, void (^)(void *, xpc_object_t));
typedef void (*TCCUnsubscribe)(const char *);
typedef void (*TCCRelease)(void *);
typedef void *(*TCCGetObject)(void *);
typedef uint64_t (*TCCGetValue)(void *);
typedef const char *(*TCCGetIdentifier)(void *);
typedef void *(*TCCServiceForName)(const char *);
typedef void *(*TCCFilterCreate)(xpc_object_t);

int main(void) {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/TCC.framework"];
        NSError *error = nil;
        if (![bundle loadAndReturnError:&error]) {
            NSLog(@"load error=%@", error);
            return 2;
        }
        TCCSubscribe subscribe = (TCCSubscribe)dlsym(RTLD_DEFAULT, "tcc_events_subscribe");
        TCCUnsubscribe unsubscribe = (TCCUnsubscribe)dlsym(RTLD_DEFAULT, "tcc_events_unsubscribe");
        TCCRelease release = (TCCRelease)dlsym(RTLD_DEFAULT, "tcc_release");
        if (!subscribe || !unsubscribe || !release) return 3;

        TCCFilterCreate createFilter = (TCCFilterCreate)dlsym(RTLD_DEFAULT, "tcc_events_filter_create_with_criteria");
        TCCGetObject getIdentity = (TCCGetObject)dlsym(RTLD_DEFAULT, "tcc_authorization_record_get_subject_identity");
        TCCGetObject getService = (TCCGetObject)dlsym(RTLD_DEFAULT, "tcc_authorization_record_get_service");
        TCCGetValue getAuthValue = (TCCGetValue)dlsym(RTLD_DEFAULT, "tcc_authorization_record_get_authorization_value");
        TCCGetIdentifier getIdentifier = (TCCGetIdentifier)dlsym(RTLD_DEFAULT, "tcc_identity_get_identifier");
        TCCServiceForName serviceForName = (TCCServiceForName)dlsym(RTLD_DEFAULT, "tcc_service_singleton_for_name");
        if (!createFilter || !getIdentity || !getService || !getAuthValue || !getIdentifier) return 4;

        xpc_object_t services = xpc_array_create(NULL, 0);
        xpc_array_set_string(services, XPC_ARRAY_APPEND, "kTCCServiceListenEvent");
        xpc_array_set_string(services, XPC_ARRAY_APPEND, "kTCCServicePostEvent");
        void *filter = createFilter(services);
        if (!filter) return 5;

        void *listenService = serviceForName ? serviceForName("kTCCServiceListenEvent") : NULL;
        void *postService = serviceForName ? serviceForName("kTCCServicePostEvent") : NULL;
        __block NSUInteger eventCount = 0;
        const char *name = "MTMR Studio read-only TCC probe";
        dispatch_queue_t queue = dispatch_queue_create("studio.tcc-probe", DISPATCH_QUEUE_SERIAL);
        subscribe(name, filter, queue, ^(void *record, xpc_object_t eventID) {
            @autoreleasepool {
                eventCount += 1;
                void *identity = record ? getIdentity(record) : NULL;
                const char *identifier = identity ? getIdentifier(identity) : NULL;
                void *service = record ? getService(record) : NULL;
                const char *serviceName = service == listenService ? "kTCCServiceListenEvent" :
                    service == postService ? "kTCCServicePostEvent" : "unresolved";
                NSLog(@"EVENT number=%lu service=%s subject=%s authValue=%llu eventID=%p",
                      (unsigned long)eventCount, serviceName, identifier ?: "unresolved",
                      (unsigned long long)(record ? getAuthValue(record) : 0), eventID);
            }
        });
        release(filter);
        NSLog(@"observer installed for keyboard/mouse authorization changes only");

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            unsubscribe(name);
            NSLog(@"observer removed; events=%lu", (unsigned long)eventCount);
            CFRunLoopStop(CFRunLoopGetMain());
        });
        CFRunLoopRun();
    }
    return 0;
}
