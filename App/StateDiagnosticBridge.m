#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <notify.h>
#include <stdint.h>
#include <string.h>

int32_t cc_diagnostic_local_ringer(uint64_t *output) {
    if (!output) return -1;
    int token = 0;
    uint32_t status = notify_register_check("com.apple.springboard.ringerstate", &token);
    if (status != NOTIFY_STATUS_OK) return (int32_t)status;
    status = notify_get_state(token, output);
    notify_cancel(token);
    return (int32_t)status;
}

// Historical non-jailbroken reader, strictly read-only. Any missing method,
// incompatible signature or Objective-C exception produces unknown, not false.
int32_t cc_diagnostic_airplane(void) {
    @try {
        void *handle = dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY | RTLD_LOCAL);
        if (!handle) return -1;
        Class cls = NSClassFromString(@"RadiosPreferences");
        SEL sel = NSSelectorFromString(@"airplaneMode");
        if (!cls) return -1;
        Method m = class_getInstanceMethod(cls, sel);
        if (!m || method_getNumberOfArguments(m) != 2) return -1;
        char *type = method_copyReturnType(m);
        if (!type) return -1;
        BOOL compatible = (strcmp(type, @encode(BOOL)) == 0);
        free(type);
        if (!compatible) return -1;
        id object = [[cls alloc] init];
        if (!object || ![object respondsToSelector:sel]) return -1;
        BOOL (*read)(id, SEL) = (BOOL (*)(id, SEL))method_getImplementation(m);
        return read(object, sel) ? 1 : 0;
    } @catch (__unused NSException *e) { return -1; }
}
