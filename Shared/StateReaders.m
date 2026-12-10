#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <notify.h>
#import <dispatch/dispatch.h>
#include <stdint.h>
#include <string.h>
int32_t cc_local_ringer(uint64_t *output) {
    if (!output) return -1;
    int token = 0;
    uint32_t status = notify_register_check("com.apple.springboard.ringerstate", &token);
    if (status != NOTIFY_STATUS_OK) return (int32_t)status;
    status = notify_get_state(token, output);
    notify_cancel(token);
    return (int32_t)status;
}
int32_t cc_local_airplane(void) {
    @try {
        static void *handle = NULL;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ handle = dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY | RTLD_LOCAL); });
        if (!handle) return -1;
        Class cls = NSClassFromString(@"RadiosPreferences");
        SEL sel = NSSelectorFromString(@"airplaneMode");
        if (!cls) return -1;
        Method m = class_getInstanceMethod(cls, sel);
        if (!m || method_getNumberOfArguments(m) != 2) return -1;
        char *type = method_copyReturnType(m);
        if (!type) return -1;
        BOOL ok = strcmp(type, @encode(BOOL)) == 0;
        free(type);
        if (!ok) return -1;
        id object = [[cls alloc] init];
        if (!object || ![object respondsToSelector:sel]) return -1;
        BOOL (*read)(id,SEL) = (BOOL (*)(id,SEL))method_getImplementation(m);
        return read(object,sel) ? 1 : 0;
    } @catch (__unused NSException *exception) { return -1; }
}

/* Read-only candidate observed in Lab; no entitlement manipulation.
 * A returned boolean is not proof of runtime semantic correctness. */
int32_t cc_local_whitepoint(void) {
    @try {
        static void *handle = NULL;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ handle = dlopen("/System/Library/PrivateFrameworks/AccessibilityUtilities.framework/AccessibilityUtilities", RTLD_LAZY | RTLD_LOCAL); });
        if (!handle) return -1;
        Class cls = NSClassFromString(@"AXSettings");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        Method factory = cls ? class_getClassMethod(cls, shared) : NULL;
        if (!factory || method_getNumberOfArguments(factory) != 2) return -1;
        char *ret = method_copyReturnType(factory);
        BOOL valid = ret && ret[0] == '@';
        free(ret);
        if (!valid) return -1;
        id (*getInstance)(id, SEL) = (id (*)(id, SEL))method_getImplementation(factory);
        id obj = getInstance(cls, shared);
        SEL selector = NSSelectorFromString(@"reduceWhitePointEnabled");
        Method reader = obj ? class_getInstanceMethod([obj class], selector) : NULL;
        if (!reader || method_getNumberOfArguments(reader) != 2) return -1;
        ret = method_copyReturnType(reader);
        valid = ret && strcmp(ret, @encode(BOOL)) == 0;
        free(ret);
        if (!valid) return -1;
        BOOL (*read)(id, SEL) = (BOOL (*)(id, SEL))method_getImplementation(reader);
        return read(obj, selector) ? 1 : 0;
    } @catch (__unused NSException *exception) { return -1; }
}
