#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <unistd.h>

int main(void) {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/TCC.framework"];
        NSError *error = nil;
        NSLog(@"loaded=%d error=%@", [bundle loadAndReturnError:&error], error);
        for (NSString *name in @[@"tcc_events_subscribe", @"tcc_events_filter_create_with_criteria", @"tcc_events_unsubscribe"]) {
            NSLog(@"%@=%p", name, dlsym(RTLD_DEFAULT, name.UTF8String));
        }
        pause();
    }
    return 0;
}
