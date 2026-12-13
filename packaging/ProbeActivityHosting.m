#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static BOOL Interesting(NSString *name) {
    NSString *lower = name.lowercaseString;
    for (NSString *term in @[@"activity", @"live", @"remote", @"host", @"alert", @"descriptor", @"session"]) {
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
        NSArray<NSString *> *frameworks = @[@"ActivityUIServices", @"ChronoUIServices", @"ChronoServices", @"SessionCore"];
        for (NSString *framework in frameworks) {
            NSString *path = [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework", framework];
            NSError *error = nil;
            BOOL loaded = [[NSBundle bundleWithPath:path] loadAndReturnError:&error];
            printf("FRAMEWORK %s loaded=%d error=%s\n", framework.UTF8String, loaded, error.description.UTF8String ?: "");
        }
        int count = objc_getClassList(NULL, 0);
        Class *classes = (__unsafe_unretained Class *)malloc(sizeof(Class) * (size_t)count);
        count = objc_getClassList(classes, count);
        for (int i = 0; i < count; i++) {
            Class cls = classes[i];
            const char *image = class_getImageName(cls);
            if (!image) continue;
            NSString *imageName = @(image);
            BOOL matches = NO;
            for (NSString *framework in frameworks) {
                if ([imageName containsString:[NSString stringWithFormat:@"/%@.framework/", framework]]) {
                    matches = YES;
                    break;
                }
            }
            if (!matches) continue;
            NSString *name = NSStringFromClass(cls);
            if (!Interesting(name)) continue;
            printf("CLASS %s\n", name.UTF8String);
            DumpMethods(cls, YES);
            DumpMethods(cls, NO);
        }
        free(classes);
    }
    return 0;
}
