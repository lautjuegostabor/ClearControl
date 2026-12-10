#import "LabReaders.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#import <notify.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
#include <string.h>

// Diagnostic only. No setters, fake identifiers, cross-container reads or modified entitlements.
// Every Objective-C invocation is restricted to a compiled allow-list and verified at runtime.
static const char *unqual(const char *t) {
    while (*t && strchr("rnNoORV", *t)) ++t;
    return t;
}
static Class loadClass(const char *framework, NSString *name) {
    if (!dlopen(framework, RTLD_LAZY | RTLD_LOCAL)) return Nil;
    return NSClassFromString(name);
}
static NSInvocation *invocation(id target, NSString *name, NSUInteger argc) {
    if (!target) return nil;
    SEL sel = NSSelectorFromString(name);
    NSMethodSignature *sig = [target methodSignatureForSelector:sel];
    if (!sig || sig.numberOfArguments != argc + 2 || ![target respondsToSelector:sel]) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target=target; inv.selector=sel;
    return inv;
}
static id object0(id target, NSString *name) {
    NSInvocation *inv=invocation(target,name,0);
    if (!inv || unqual(inv.methodSignature.methodReturnType)[0]!='@') return nil;
    [inv invoke];
    __unsafe_unretained id val=nil; [inv getReturnValue:&val];
    return val;
}
static id objectString(id target, NSString *name, NSString *arg) {
    NSInvocation *inv=invocation(target,name,1);
    if (!inv || unqual(inv.methodSignature.methodReturnType)[0]!='@' ||
        unqual([inv.methodSignature getArgumentTypeAtIndex:2])[0]!='@') return nil;
    id a=arg; [inv setArgument:&a atIndex:2]; [inv invoke];
    __unsafe_unretained id val=nil; [inv getReturnValue:&val]; return val;
}
static id objectError(id target, NSString *name, NSString **reason) {
    NSInvocation *inv=invocation(target,name,1);
    if (!inv || unqual(inv.methodSignature.methodReturnType)[0]!='@' ||
        strcmp(unqual([inv.methodSignature getArgumentTypeAtIndex:2]),"^@")!=0) {
        *reason=@"unavailable:selector/ABI"; return nil;
    }
    NSError *__autoreleasing error=nil;
    NSError *__autoreleasing *ptr=&error;
    [inv setArgument:&ptr atIndex:2]; [inv invoke];
    __unsafe_unretained id val=nil; [inv getReturnValue:&val];
    if (error) { *reason=[NSString stringWithFormat:@"error:%@/%ld",error.domain,(long)error.code]; return nil; }
    if (!val) *reason=@"unknown:sin respuesta";
    return val;
}
static NSString *scalar(id target, NSString *name) {
    NSInvocation *inv=invocation(target,name,0);
    if (!inv) return @"unavailable:selector";
    const char *t=unqual(inv.methodSignature.methodReturnType);
    NSUInteger n=inv.methodSignature.methodReturnLength;
    if (*t=='@') {
        [inv invoke]; __unsafe_unretained id val=nil; [inv getReturnValue:&val];
        if ([val isKindOfClass:NSNumber.class]) return [NSString stringWithFormat:@"ok:%@",val];
        if ([val isKindOfClass:NSString.class]) return [NSString stringWithFormat:@"ok:%@",[(NSString *)val substringToIndex:MIN((NSUInteger)80,[(NSString *)val length])]];
        return val?@"unknown:tipo no escalar":@"unknown:nil";
    }
    if (n==0 || n>8 || !strchr("BcCsSiIlLqQ",*t)) return @"unavailable:ABI no escalar";
    uint64_t raw=0; [inv invoke]; [inv getReturnValue:&raw];
    if (*t=='B') return [NSString stringWithFormat:@"ok:%u",(unsigned)(raw&1)];
    if (strchr("csilq",*t)) {
        int64_t signedValue = n==1?(int8_t)raw:n==2?(int16_t)raw:n==4?(int32_t)raw:(int64_t)raw;
        return [NSString stringWithFormat:@"ok:%lld",(long long)signedValue];
    }
    return [NSString stringWithFormat:@"ok:%llu",(unsigned long long)raw];
}
static id newObject(Class cls) { return cls?[[cls alloc] init]:nil; }
static id singleton(Class cls) {
    id obj=object0(cls,@"sharedInstance");
    if (!obj) obj=object0(cls,@"sharedManager");
    return obj;
}
#define P(name) "/System/Library/PrivateFrameworks/" name ".framework/" name
#define F(name) "/System/Library/Frameworks/" name ".framework/" name

// Inspect ONLY this process's own signature. Absence/error is never converted to a permission grant.
static NSString *entitlement(NSString *key) {
    void *h=dlopen(F("Security"),RTLD_LAZY|RTLD_LOCAL);
    if(!h) return @"unavailable:Security";
    CFTypeRef (*create)(CFAllocatorRef)=dlsym(h,"SecTaskCreateFromSelf");
    CFTypeRef (*copy)(CFTypeRef,CFStringRef,CFErrorRef *)=dlsym(h,"SecTaskCopyValueForEntitlement");
    if(!create||!copy) return @"unavailable:SecTask";
    CFTypeRef task=create(kCFAllocatorDefault); if(!task) return @"unknown:SecTask";
    CFErrorRef error=NULL; CFTypeRef value=copy(task,(__bridge CFStringRef)key,&error); CFRelease(task);
    if(error) { CFRelease(error); if(value) CFRelease(value); return @"unknown:consulta entitlement"; }
    if(!value) return @"ok:ausente";
    BOOL present=!(CFGetTypeID(value)==CFBooleanGetTypeID() && !CFBooleanGetValue(value));
    CFRelease(value); return present?@"ok:presente":@"ok:false";
}
static NSString *nightShift(void) {
    Class cls=loadClass(P("CoreBrightness"),@"CBBlueLightClient");
    id client=newObject(cls);
    NSInvocation *inv=invocation(client,@"getBlueLightStatus:",1);
    if(!inv) return @"unavailable:CBBlueLightClient";
    const char *ret=unqual(inv.methodSignature.methodReturnType);
    const char *arg=unqual([inv.methodSignature getArgumentTypeAtIndex:2]);
    if(strcmp(ret,@encode(BOOL))!=0 || arg[0]!='^' || arg[1]!='{') return @"unavailable:ABI Night Shift";
    const char *fields=strchr(arg,'=');
    if(!fields || (strncmp(fields+1,"BBB",3)!=0 && strncmp(fields+1,"ccc",3)!=0)) return @"unavailable:estructura Night Shift";
    NSUInteger size=0,align=0; NSGetSizeAndAlignment(arg+1,&size,&align);
    if(size!=40||align>8) return @"unavailable:tamaño Night Shift";
    union { uint64_t alignment; unsigned char bytes[64]; } buffer={0};
    void *ptr=buffer.bytes; [inv setArgument:&ptr atIndex:2]; [inv invoke]; BOOL ok=NO; [inv getReturnValue:&ok];
    if(!ok || buffer.bytes[0]>1 || buffer.bytes[1]>1) return @"unknown:respuesta Night Shift";
    return [NSString stringWithFormat:@"raw:b0=%u b1=%u (40 bytes; active/enabled candidatos)",buffer.bytes[0],buffer.bytes[1]];
}
static NSString *telephony(BOOL tethering) {
    Class cls=loadClass(F("CoreTelephony"),@"CoreTelephonyClient");
    id client=newObject(cls); if(!client) return @"unavailable:CoreTelephonyClient";
    NSString *reason=@"unknown:sin respuesta";
    id obj=objectError(client,tethering?@"getTetheringStatusSync:":@"getDataSettingsSync:",&reason);
    if(!obj) return reason;
    if(!tethering) {
        if(![obj isKindOfClass:NSClassFromString(@"CTDataSettings")]) return @"unknown:tipo CTDataSettings";
        return scalar(obj,@"isCellularDataEnabled");
    }
    NSMutableArray *values=[NSMutableArray array];
    for(NSString *name in @[@"asserted",@"inoperative",@"carrierEnabled",@"connectionStatus",@"connectionAvailabilityStatus"]) {
        [values addObject:[NSString stringWithFormat:@"%@=%@",name,scalar(obj,name)]];
    }
    return [@"raw:" stringByAppendingString:[values componentsJoinedByString:@"; "]];
}
static NSString *focus(void) {
    Class cls=loadClass(P("DoNotDisturb"),@"DNDStateService");
    NSString *own=NSBundle.mainBundle.bundleIdentifier;
    if(!own.length) return @"unavailable:bundle";
    // No Apple client identifier, impersonation, or special entitlement.
    id service=objectString(cls,@"serviceForClientIdentifier:",own);
    if(!service) return @"unavailable:servicio con identidad propia";
    NSString *reason=@"unknown:sin respuesta";
    id state=objectError(service,@"queryCurrentStateWithError:",&reason);
    if(!state) return reason;
    return [NSString stringWithFormat:@"raw:active=%@ mode=%@",scalar(state,@"isActive"),scalar(state,@"activeModeIdentifier")];
}
static NSString *airdrop(void) {
    Class cls=loadClass(P("SharingUI"),@"SFAirDropDiscoveryController");
    id service=object0(cls,@"sharedController"); if(!service) service=singleton(cls);
    if(!service) return @"unavailable:sin lector singleton autorizado";
    NSString *v=scalar(service,@"discoverableMode");
    if([v hasPrefix:@"unavailable:"]) v=scalar(service,@"discoveryMode");
    return v;
}

static NSString *noticeState(const char *name) {
    int token=0; uint64_t state=0;
    uint32_t reg=notify_register_check(name,&token);
    if(reg!=NOTIFY_STATUS_OK) return [NSString stringWithFormat:@"error:register=%u",reg];
    uint32_t st=notify_get_state(token,&state);
    notify_cancel(token);
    if(st!=NOTIFY_STATUS_OK) return [NSString stringWithFormat:@"error:get=%u",st];
    // Registration and zero do not prove a publisher or a Boolean state.
    return [NSString stringWithFormat:@"raw:%llu (publicador no acreditado)",(unsigned long long)state];
}
static NSString *describeReader(Class cls, NSString *name) {
    if(!cls) return @"unavailable:clase";
    Method m=class_getInstanceMethod(cls,NSSelectorFromString(name));
    if(!m) return @"unavailable:selector";
    const char *types=method_getTypeEncoding(m);
    return [NSString stringWithFormat:@"raw:ABI=%s (no invocado)",types?types:"?"];
}

NSString *LabReadPrivate(NSString *key) {
    @try {
        if([key isEqualToString:@"airplane"]) return scalar(newObject(loadClass(P("AppSupport"),@"RadiosPreferences")),@"airplaneMode");
        if([key isEqualToString:@"wifi.power"]) return scalar(singleton(loadClass(P("WiFiKit"),@"WFClient")),@"powered");
        if([key isEqualToString:@"wifi.flags"]) return scalar(singleton(loadClass(P("WiFiKit"),@"WFClient")),@"wifiUIStateFlags");
        if([key isEqualToString:@"wifi.mobile"]) {
            NSString *permission=entitlement(@"com.apple.wifi.manager-access");
            return [NSString stringWithFormat:@"blocked:MobileWiFi requiere permiso; %@",permission];
        }
        if([key isEqualToString:@"bt.power"]) return scalar(singleton(loadClass(P("BluetoothManager"),@"BluetoothManager")),@"powered");
        if([key isEqualToString:@"bt.enabled"]) return scalar(singleton(loadClass(P("BluetoothManager"),@"BluetoothManager")),@"enabled");
        if([key isEqualToString:@"bt.state"]) return scalar(singleton(loadClass(P("BluetoothManager"),@"BluetoothManager")),@"bluetoothState");
        if([key isEqualToString:@"cellular"]) return telephony(NO);
        if([key isEqualToString:@"hotspot"]) return telephony(YES);
        if([key isEqualToString:@"airdrop"]) return airdrop();
        if([key isEqualToString:@"night"]) return nightShift();
        if([key isEqualToString:@"white"]) return scalar(singleton(loadClass(P("AccessibilityUtilities"),@"AXSettings")),@"reduceWhitePointEnabled");
        if([key isEqualToString:@"focus"]) return focus();
        if([key isEqualToString:@"ringer"]) {
            int token=0; uint64_t state=0;
            uint32_t status=notify_register_check("com.apple.springboard.ringerstate",&token);
            if(status!=NOTIFY_STATUS_OK) return [NSString stringWithFormat:@"error:notify_register/%u",status];
            status=notify_get_state(token,&state); notify_cancel(token);
            return status==NOTIFY_STATUS_OK?[NSString stringWithFormat:@"raw:%llu",(unsigned long long)state]:[NSString stringWithFormat:@"error:notify_get_state/%u",status];
        }
        if([key isEqualToString:@"white.helper"]) return scalar(loadClass(P("AccessibilityUtilities"),@"AXTripleClickHelpers"),@"isReduceWhitePointEnabled");
        if([key isEqualToString:@"dark.meta"]) return describeReader(loadClass(P("UIKitServices"),@"UISUserInterfaceStyleMode"),@"modeValue");
        if([key isEqualToString:@"torch.meta"]) return describeReader(loadClass(P("AVFCapture"),@"AVFlashlight"),@"flashlightLevel");
        if([key isEqualToString:@"notice.cell"]) return noticeState("com.apple.ControlCenter.CellularDataState");
        if([key isEqualToString:@"notice.bt"]) return noticeState("com.apple.bluetooth.power-changed");
        if([key isEqualToString:@"notice.tether"]) return noticeState("com.apple.backboardd.tetherStateChanged");
        if([key isEqualToString:@"notice.vpn"]) return noticeState("com.apple.networkextension.statuschanged");
        if([key isEqualToString:@"notice.dark"]) return noticeState("com.apple.darkmode.changed");
        if([key isEqualToString:@"notice.power"]) return noticeState("com.apple.system.lowpowermode");
        if([key isEqualToString:@"notice.ringer"]) return noticeState("com.apple.springboard.RingerSwitchState");
        if([key isEqualToString:@"notice.night"]) return noticeState("com.apple.CoreBrightness.NightShift");
        if([key isEqualToString:@"ent.airdrop"]) return entitlement(@"com.apple.private.airdrop.settings");
        if([key isEqualToString:@"ent.wifi"]) return entitlement(@"com.apple.wifi.manager-access");
        if([key isEqualToString:@"ent.vpn"]) return entitlement(@"com.apple.developer.networking.vpn.api");
        if([key isEqualToString:@"ent.ne"]) return entitlement(@"com.apple.developer.networking.networkextension");
        if([key isEqualToString:@"ent.group"]) return entitlement(@"com.apple.security.application-groups");
        if([key isEqualToString:@"rotation"]) return @"blocked:SpringBoard host; sin interfaz de lectura autorizada acreditada";
        if([key isEqualToString:@"cellular.c"]) {
            void *h=dlopen(F("CoreTelephony"),RTLD_LAZY|RTLD_LOCAL);
            return h&&dlsym(h,"_CTServerConnectionGetCellularDataSettings")?@"blocked:símbolo presente; ABI no acreditada":@"unavailable:símbolo";
        }
        return @"unavailable:lector no registrado";
    } @catch(NSException *ex) {
        return [NSString stringWithFormat:@"error:excepción %@",ex.name];
    }
}
