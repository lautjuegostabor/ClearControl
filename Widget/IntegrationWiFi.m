#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#include <stdint.h>
#include <string.h>

static id cc_shared(NSString *framework, NSString *className) {
    if (!dlopen(framework.UTF8String, RTLD_LAZY | RTLD_LOCAL)) return nil;
    Class cls = NSClassFromString(className);
    SEL sel = NSSelectorFromString(@"sharedInstance");
    Method m = cls ? class_getClassMethod(cls, sel) : NULL;
    if (!m || method_getNumberOfArguments(m) != 2) return nil;
    char *type = method_copyReturnType(m);
    BOOL ok = type && type[0] == '@';
    free(type);
    if (!ok) return nil;
    id (*fn)(id,SEL) = (id (*)(id,SEL))method_getImplementation(m);
    return fn(cls,sel);
}
static int32_t cc_bool(id obj, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    Method m = obj ? class_getInstanceMethod([obj class], sel) : NULL;
    if (!m || method_getNumberOfArguments(m) != 2) return -1;
    char *type = method_copyReturnType(m);
    BOOL ok = type && strcmp(type,@encode(BOOL)) == 0;
    free(type);
    if (!ok) return -1;
    BOOL (*fn)(id,SEL) = (BOOL (*)(id,SEL))method_getImplementation(m);
    return fn(obj,sel) ? 1 : 0;
}
int32_t cc_integration_wifi(void) {
    @try { return cc_bool(cc_shared(@"/System/Library/PrivateFrameworks/WiFiKit.framework/WiFiKit",@"WFClient"),@"powered"); }
    @catch (__unused NSException *e) { return -1; }
}
