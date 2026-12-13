#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static BOOL Interesting(NSString *name) {
    NSString *lower = name.lowercaseString;
    for (NSString *term in @[@"activity", @"live", @"privacy", @"monitor", @"access", @"event", @"server", @"identity", @"observer", @"record"]) {
        if ([lower containsString:term]) return YES;
    }
    return NO;
}

static void DumpMethods(Class cls, BOOL classMethods) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(classMethods ? object_getClass(cls) : cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        printf("    %s%s [%s]\n", classMethods ? "+" : "-", sel_getName(method_getName(methods[i])), method_getTypeEncoding(methods[i]));
    }
    free(methods);
}

int main(void) {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/TCC.framework"];
        NSError *error = nil;
        BOOL loaded = [bundle loadAndReturnError:&error];
        NSLog(@"TCC loaded=%d error=%@", loaded, error);
        int count = objc_getClassList(NULL, 0);
        Class *classes = (__unsafe_unretained Class *)malloc(sizeof(Class) * (size_t)count);
        count = objc_getClassList(classes, count);
        for (int i = 0; i < count; i++) {
            Class cls = classes[i];
            const char *image = class_getImageName(cls);
            if (!image || !strstr(image, "/TCC.framework/")) continue;
            NSString *name = NSStringFromClass(cls);
            printf("CLASS %s\n", name.UTF8String);
            if (Interesting(name)) {
                DumpMethods(cls, YES);
                DumpMethods(cls, NO);
            }
        }
        free(classes);
    }
    return 0;
}
