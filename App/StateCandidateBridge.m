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
int32_t cc_candidate_wifi(void) {
    @try { return cc_bool(cc_shared(@"/System/Library/PrivateFrameworks/WiFiKit.framework/WiFiKit",@"WFClient"),@"powered"); }
    @catch (__unused NSException *e) { return -1; }
}
int32_t cc_candidate_whitepoint(void) {
    @try { return cc_bool(cc_shared(@"/System/Library/PrivateFrameworks/AccessibilityUtilities.framework/AccessibilityUtilities",@"AXSettings"),@"reduceWhitePointEnabled"); }
    @catch (__unused NSException *e) { return -1; }
}
static id cc_telephony_read(NSString *name) {
    if (!dlopen("/System/Library/Frameworks/CoreTelephony.framework/CoreTelephony", RTLD_LAZY|RTLD_LOCAL)) return nil;
    Class cls=NSClassFromString(@"CoreTelephonyClient");
    SEL sel=NSSelectorFromString(name);
    Method m=cls?class_getInstanceMethod(cls,sel):NULL;
    if (!m || method_getNumberOfArguments(m)!=3) return nil;
    char *ret=method_copyReturnType(m), *arg=method_copyArgumentType(m,2);
    BOOL compatible=ret && ret[0]=='@' && arg && (strstr(arg,"^@")!=NULL);
    free(ret);free(arg);
    if (!compatible) return nil;
    id client=[[cls alloc] init];
    if (!client) return nil;
    NSError *error=nil;
    id (*fn)(id,SEL,NSError *__autoreleasing *)=(id (*)(id,SEL,NSError *__autoreleasing *))method_getImplementation(m);
    id value=fn(client,sel,&error);
    return error ? nil : value;
}
int32_t cc_candidate_hotspot(void) {
    @try {
        id status=cc_telephony_read(@"getTetheringStatusSync:");
        if (!status || ![status respondsToSelector:NSSelectorFromString(@"asserted")]) return -1;
        id value=[status valueForKey:@"asserted"];
        return [value isKindOfClass:[NSNumber class]] ? ([value boolValue] ? 1 : 0) : -1;
    } @catch (__unused NSException *e) { return -1; }
}
int32_t cc_candidate_data(void) {
    @try {
        // Connectivity availability is not the global cellular-data switch.
        // Retain the settings-specific read as a candidate only; nil/error/ABI
        // mismatch stays unknown. No production promotion without device evidence.
        id status=cc_telephony_read(@"getDataSettingsSync:");
        Class expected=NSClassFromString(@"CTDataSettings");
        if (!status || !expected || ![status isKindOfClass:expected]) return -1;
        return cc_bool(status,@"isCellularDataEnabled");
    } @catch (__unused NSException *e) { return -1; }
}
int32_t cc_candidate_airdrop(void) {
    @try {
        id value=CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("DiscoverableMode"), CFSTR("com.apple.sharingd")));
        if ([value isKindOfClass:[NSNumber class]]) {
            int v=[value intValue]; return v>=0 && v<=2 ? v : -1;
        }
        if ([value isKindOfClass:[NSString class]]) {
            NSString *v=[value lowercaseString];
            if ([v isEqualToString:@"off"]) return 0;
            if ([v isEqualToString:@"contactsonly"]) return 1;
            if ([v isEqualToString:@"everyone"]) return 2;
        }
        return -1;
    } @catch (__unused NSException *e) { return -1; }
}

int32_t cc_candidate_nightshift(void) {
    @try {
        if (!dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",RTLD_LAZY|RTLD_LOCAL)) return -1;
        Class cls=NSClassFromString(@"CBBlueLightClient");
        SEL sel=NSSelectorFromString(@"getBlueLightStatus:");
        Method m=cls?class_getInstanceMethod(cls,sel):NULL;
        if(!m || method_getNumberOfArguments(m)!=3) return -1;
        char *ret=method_copyReturnType(m), *arg=method_copyArgumentType(m,2);
        BOOL ok=ret && strcmp(ret,@encode(BOOL))==0 && arg && arg[0]=='^' && arg[1]=='{';
        NSUInteger size=0,align=0;
        if(ok) {
            const char *fields=strchr(arg,'=');
            ok=fields && ((strncmp(fields+1,"BBB",3)==0)||(strncmp(fields+1,"ccc",3)==0));
            if(ok) NSGetSizeAndAlignment(arg+1,&size,&align);
            // Exact 24B156 trace copies 32 + 8 bytes on success.
            // A 32-byte declared layout must not be accepted as compatible.
            ok=ok && size==40 && align<=8;
        }
        free(ret);free(arg);
        if(!ok) return -1;
        id client=[[cls alloc] init];
        if(!client) return -1;
        union { uint64_t align; unsigned char data[64]; } buffer;
        memset(&buffer,0,sizeof(buffer));
        BOOL (*fn)(id,SEL,void *)=(BOOL (*)(id,SEL,void *))method_getImplementation(m);
        if(!fn(client,sel,buffer.data) || buffer.data[0]>1 || buffer.data[1]>1) return -1;
        return buffer.data[0]+2*buffer.data[1]; // active / enabled; keep distinct
    } @catch (__unused NSException *e) { return -1; }
}
