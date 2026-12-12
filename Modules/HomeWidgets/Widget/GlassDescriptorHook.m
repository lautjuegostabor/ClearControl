// Original GrimoireWidget implementation. No third-party executable or source is embedded.
// Private WidgetKit descriptor API: optional at runtime, confined to this extension.
#import "GlassDescriptorHook.h"
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>
#import <stdbool.h>
#import <string.h>
#import <stdlib.h>
#import <stdint.h>

static NSString * const GWKind = @"GrimoireWidget";
static NSString * const GWAlbumKind = @"GrimoireWidgetAlbum";
// Blur requests the host material (style 2). Glass is a separate native SwiftUI
// composition probe over the transparent descriptor (style 1). No wallpaper image.
extern int32_t GWReadAppearance(uint64_t *revision);
extern void GWReportAppearance(int32_t mode,uint64_t revision,int32_t outcome);
typedef NS_ENUM(NSInteger, GWAppearance) {
    GWAppearanceSystem=0, GWAppearanceClear=1, GWAppearanceBlur=2, GWAppearanceGlass=3
};
static BOOL GWActiveMode(NSInteger mode) { return mode>=GWAppearanceClear && mode<=GWAppearanceGlass; }

static BOOL GWMethodMatches(Method m, char result, unsigned int count) {
    if (!m || method_getNumberOfArguments(m) != count) return NO;
    char *type = method_copyReturnType(m);
    BOOL ok = type && type[0] == result && !(result == '@' && type[1] == '?');
    free(type);
    return ok;
}
static BOOL GWObjectArg(Method m, unsigned int index, BOOL block) {
    if (!m || method_getNumberOfArguments(m) <= index) return NO;
    char *type = method_copyArgumentType(m,index);
    BOOL ok = type && type[0] == '@' && ((type[1] == '?') == block);
    free(type);
    return ok;
}
static char GWScalarArg(id object, SEL selector, BOOL booleanOnly) {
    Method m = class_getInstanceMethod(object_getClass(object),selector);
    if (!GWMethodMatches(m,'v',3)) return 0;
    char *type = method_copyArgumentType(m,2);
    char c = type && type[0] && !type[1] ? type[0] : 0;
    free(type);
    if (booleanOnly) return c == 'B' || c == 'c' ? c : 0;
    return c && strchr("cCsSiIlLqQ",c) ? c : 0;
}
static void GWSetScalar(id object, SEL selector, char encoding, NSInteger value) {
    // Respect the actual ObjC scalar ABI, including BOOL and NSInteger encodings.
    switch (encoding) {
        case 'B': ((void(*)(id,SEL,bool))objc_msgSend)(object,selector,value != 0); break;
        case 'c': ((void(*)(id,SEL,signed char))objc_msgSend)(object,selector,(signed char)value); break;
        case 'C': ((void(*)(id,SEL,unsigned char))objc_msgSend)(object,selector,(unsigned char)value); break;
        case 's': ((void(*)(id,SEL,short))objc_msgSend)(object,selector,(short)value); break;
        case 'S': ((void(*)(id,SEL,unsigned short))objc_msgSend)(object,selector,(unsigned short)value); break;
        case 'i': ((void(*)(id,SEL,int))objc_msgSend)(object,selector,(int)value); break;
        case 'I': ((void(*)(id,SEL,unsigned int))objc_msgSend)(object,selector,(unsigned int)value); break;
        case 'l': ((void(*)(id,SEL,long))objc_msgSend)(object,selector,(long)value); break;
        case 'L': ((void(*)(id,SEL,unsigned long))objc_msgSend)(object,selector,(unsigned long)value); break;
        case 'q': ((void(*)(id,SEL,long long))objc_msgSend)(object,selector,(long long)value); break;
        case 'Q': ((void(*)(id,SEL,unsigned long long))objc_msgSend)(object,selector,(unsigned long long)value); break;
    }
}

static NSInteger GWDescriptorMode(id obj, Class descriptorClass, Class controlClass, NSInteger requested) {
    if (!obj || !descriptorClass || ![obj isKindOfClass:descriptorClass]) return NO;
    if (controlClass && [obj isKindOfClass:controlClass]) return NO;
    SEL kind = NSSelectorFromString(@"kind");
    if (!GWMethodMatches(class_getInstanceMethod(object_getClass(obj),kind),'@',2)) return NO;
    id value = ((id(*)(id,SEL))objc_msgSend)(obj,kind);
    if (![value isKindOfClass:NSString.class]) return GWAppearanceSystem;
    // The independent glass album uses the existing native material route (style 2).
    if ([value isEqualToString:@"GrimoireWidgetSmallInfoGlass"] ||
        [value isEqualToString:@"GrimoireWidgetAlbumGlass"] ||
        [value isEqualToString:@"GrimoireWidgetAlbumGlassOval"] ||
        [value isEqualToString:@"GrimoireWidgetMedium04Glass"]) return GWAppearanceBlur;
    if ([value isEqualToString:@"GrimoireWidgetSmallInfoCrystal"] ||
        [value isEqualToString:@"GrimoireWidgetMedium04Clear"] ||
        [value isEqualToString:@"GrimoireWidgetCrystalMedium"] ||
        [value isEqualToString:@"GrimoireWidgetCrystalSmall"] ||
        [value isEqualToString:@"GrimoireWidgetAlbumCrystal"] ||
        [value isEqualToString:@"GrimoireWidgetAlbumCrystalOval"] ||
        [value isEqualToString:@"GrimoireWidgetMedium04Crystal"]) return GWAppearanceClear;
    if ([value isEqualToString:GWAlbumKind] || [value isEqualToString:@"GrimoireWidgetNative"] ||
        [value isEqualToString:@"GrimoireWidgetNativeMedium"]) return GWAppearanceClear;
    if ([value isEqualToString:GWKind] || [value isEqualToString:@"GrimoireWidgetMedium"])
        return requested == GWAppearanceBlur ? GWAppearanceClear : requested; // legacy selection only
    return GWAppearanceSystem;
}

// Always style an independent copy. Never leave a partially modified original on error.
static id GWStyledCopy(id descriptor, Class descriptorClass, NSInteger mode) {
    if (!GWActiveMode(mode) || ![descriptor respondsToSelector:@selector(mutableCopyWithZone:)]) return nil;
    id copy = [descriptor mutableCopy];
    if (!copy || copy == descriptor || ![copy isKindOfClass:descriptorClass]) return nil;
    SEL setters[] = {NSSelectorFromString(@"setBackgroundRemovable:"),
                     NSSelectorFromString(@"setTransparent:"),
                     NSSelectorFromString(@"setSupportsVibrantContent:"),
                     NSSelectorFromString(@"setPreferredBackgroundStyle:")};
    char encodings[4];
    for (NSUInteger i=0;i<4;i++) {
        encodings[i]=GWScalarArg(copy,setters[i],i<3);
        if (!encodings[i] && (i!=2 || mode==GWAppearanceBlur)) return nil;
    }
    // setTransparent: can reset style/vibrancy. Match the observed Clear path:
    // leave vibrancy untouched for Clear and the independent SwiftUI glass probe.
    NSInteger style = mode==GWAppearanceBlur ? 2 : 1;
    GWSetScalar(copy,setters[0],encodings[0],1);
    GWSetScalar(copy,setters[1],encodings[1],1);
    if (mode==GWAppearanceBlur) GWSetScalar(copy,setters[2],encodings[2],1);
    GWSetScalar(copy,setters[3],encodings[3],style);
    NSNumber *readback=[copy valueForKey:@"preferredBackgroundStyle"];
    if (![readback isKindOfClass:NSNumber.class] || readback.integerValue!=style) return nil;
    // ChronoServices mutable descriptors copy back to their immutable class.
    // This preserves the expected secure coding class on the XPC boundary.
    id frozen=[copy copy];
    if (!frozen || frozen==descriptor || ![frozen isKindOfClass:descriptorClass]) return nil;
    NSNumber *frozenStyle=[frozen valueForKey:@"preferredBackgroundStyle"];
    if (![frozenStyle isKindOfClass:NSNumber.class] || frozenStyle.integerValue!=style) return nil;
    return frozen;
}

@interface GWGlassArchiveDelegate : NSObject <NSKeyedArchiverDelegate>
@property(nonatomic,assign) Class descriptorClass;
@property(nonatomic,assign) Class controlClass;
@property(nonatomic) BOOL failed;
@property(nonatomic) NSInteger mode;
@property(nonatomic) NSUInteger replacements;
@property(nonatomic,strong) NSMapTable *copies;
@property(nonatomic,strong) NSHashTable *replacementObjects;
@end
@implementation GWGlassArchiveDelegate
- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object {
    (void)archiver;
    if (!object || self.failed) return object;
    @try {
        if ([self.replacementObjects containsObject:object]) return object;
        NSInteger mode=GWDescriptorMode(object,self.descriptorClass,self.controlClass,self.mode);
        if (!GWActiveMode(mode)) return object;
        id existing=[self.copies objectForKey:object];
        if (existing) return existing;
        id copy=GWStyledCopy(object,self.descriptorClass,mode);
        if (!copy) {self.failed=YES;return object;}
        [self.copies setObject:copy forKey:object];
        [self.replacementObjects addObject:copy];
        self.replacements++;
        return copy;
    } @catch (NSException *exception) {
        (void)exception;
        self.failed=YES;
        return object;
    }
}
@end


 // Reconstruct the widget descriptor collection explicitly using the original result
 // coder. Preserve other keys (including controls, activities and future fields).
 // Keep the previous object-substitution path only for unrecognized schemas.
@interface GWGlassResultArchiver : NSKeyedArchiver
@property(nonatomic,assign) Class descriptorClass;
@property(nonatomic,assign) Class controlClass;
@property(nonatomic) NSInteger mode;
@property(nonatomic) BOOL foundCollection;
@property(nonatomic) BOOL failed;
@property(nonatomic) NSUInteger replacements;
@end
@implementation GWGlassResultArchiver
- (void)encodeObject:(id)object forKey:(NSString *)key {
    if (!self.foundCollection && [key isEqualToString:@"widgetDescriptors"] &&
        [object isKindOfClass:NSArray.class]) {
        self.foundCollection=YES;
        NSMutableArray *widgets=[NSMutableArray arrayWithCapacity:[object count]];
        for (id descriptor in (NSArray *)object) {
            id next=descriptor;
            NSInteger mode=GWDescriptorMode(descriptor,self.descriptorClass,self.controlClass,self.mode);
            if (GWActiveMode(mode)) {
                // A descriptor that cannot be copied must not remove the native
                // material of every other widget in this known collection.
                // Never modify the original; retain it if its own copy fails.
                id styled=nil;
                @try { styled=GWStyledCopy(descriptor,self.descriptorClass,mode); }
                @catch (NSException *exception) { (void)exception; }
                if (styled) {
                    next=styled;
                    self.replacements++;
                } else {
                    NSLog(@"Grimoire widget material: independent descriptor copy failed (requested style %ld)",(long)(mode==GWAppearanceBlur?2:1));
                }
            }
            [widgets addObject:next];
        }
        [super encodeObject:self.failed ? object : [widgets copy] forKey:key];
        return;
    }
    [super encodeObject:object forKey:key];
}
@end

static id GWDecodeResult(NSData *bytes, Class resultClass) {
    NSError *error=nil;
    NSKeyedUnarchiver *reader=[[NSKeyedUnarchiver alloc] initForReadingFromData:bytes error:&error];
    if (!reader || error) return nil;
    reader.requiresSecureCoding=YES;
    id patched=[(id<NSCoding>)[resultClass alloc] initWithCoder:reader];
    [reader finishDecoding];
    return patched && !reader.error && object_getClass(patched)==resultClass ? patched : nil;
}

// Preserve the complete original result schema by letting its own coder serialize
// all fields; replace only matching widget descriptors with independent copies.
// No file, wallpaper image, network request, entitlement, or background timer.
static id GWPatchResult(id original, Class resultClass, Class descriptorClass, Class controlClass, NSInteger mode) {
    if (!original || !resultClass || !descriptorClass ||
        object_getClass(original) != resultClass) return original;
    @try {
        Method encoder=class_getInstanceMethod(resultClass,@selector(encodeWithCoder:));
        Method decoder=class_getInstanceMethod(resultClass,@selector(initWithCoder:));
        if (!GWMethodMatches(encoder,'v',3) || !GWObjectArg(encoder,2,NO) ||
            !GWMethodMatches(decoder,'@',3) || !GWObjectArg(decoder,2,NO)) return original;
        GWGlassResultArchiver *direct=[[GWGlassResultArchiver alloc] initRequiringSecureCoding:YES];
        direct.descriptorClass=descriptorClass;
        direct.controlClass=controlClass;
        direct.mode=mode;
        [(id<NSCoding>)original encodeWithCoder:direct];
        [direct finishEncoding];
        if (direct.foundCollection) {
            if (direct.failed || !direct.replacements) return original;
            return GWDecodeResult(direct.encodedData,resultClass) ?: original;
        }
        GWGlassArchiveDelegate *delegate=[GWGlassArchiveDelegate new];
        delegate.descriptorClass=descriptorClass;
        delegate.controlClass=controlClass;
        delegate.mode=mode;
        NSPointerFunctionsOptions identity=NSPointerFunctionsStrongMemory|NSPointerFunctionsObjectPointerPersonality;
        delegate.copies=[[NSMapTable alloc] initWithKeyOptions:identity valueOptions:identity capacity:2];
        delegate.replacementObjects=[[NSHashTable alloc] initWithOptions:identity capacity:2];
        NSKeyedArchiver *archive=[[NSKeyedArchiver alloc] initRequiringSecureCoding:YES];
        archive.delegate=delegate;
        [(id<NSCoding>)original encodeWithCoder:archive];
        [archive finishEncoding];
        if (delegate.failed || delegate.replacements==0) return original;
        return GWDecodeResult(archive.encodedData,resultClass) ?: original;
    } @catch (NSException *exception) {
        (void)exception;
        return original;
    }
}

// Independent observation of the actual outgoing descriptor result. Never change
// the object or invoke a guessed getter. The result's own coder is the same
// known interface used by the material patch. Unknown schemas stay unknown.
#if !defined(GW_GLASS_TESTING)
extern void GWReportFixedMaterial(int32_t kindIndex, int32_t before, int32_t after, int32_t source);
#endif
@interface GWMaterialReadbackArchiver : NSKeyedArchiver
@property(nonatomic,copy) NSArray *observedDescriptors;
@end
@implementation GWMaterialReadbackArchiver
- (void)encodeObject:(id)object forKey:(NSString *)key {
    if ([key isEqualToString:@"widgetDescriptors"] && [object isKindOfClass:NSArray.class])
        self.observedDescriptors=[object copy];
    [super encodeObject:object forKey:key];
}
@end

// 0 = absent/unknown, 1 = observed style 0, 2 = style 1, 3 = style 2,
// 4 = other style, 5 = conflicting duplicate entries, 6 = missing getter.
static NSArray<NSNumber *> *GWMaterialReadback(id result) {
    NSMutableArray<NSNumber *> *values=[@[@0,@0,@0,@0] mutableCopy];
    if (!result) return values;
    @try {
        if (!GWMethodMatches(class_getInstanceMethod(object_getClass(result),@selector(encodeWithCoder:)),'v',3))
            return values;
        GWMaterialReadbackArchiver *reader=[[GWMaterialReadbackArchiver alloc] initRequiringSecureCoding:YES];
        [(id<NSCoding>)result encodeWithCoder:reader];
        NSArray *descriptors=reader.observedDescriptors;
        // This diagnostic does not require serialized bytes or an additional decode.
        NSArray *kinds=@[@"GrimoireWidgetSmallInfoGlass",@"GrimoireWidgetAlbumGlass",
                         @"GrimoireWidgetAlbumGlassOval",@"GrimoireWidgetMedium04Glass"];
        for (id descriptor in descriptors) {
            SEL key=NSSelectorFromString(@"kind");
            if (!GWMethodMatches(class_getInstanceMethod(object_getClass(descriptor),key),'@',2)) continue;
            id kind=((id(*)(id,SEL))objc_msgSend)(descriptor,key);
            NSUInteger index=[kinds indexOfObject:kind ?: @""];
            if (index==NSNotFound) continue;
            NSInteger value=6;
            @try {
                SEL style=NSSelectorFromString(@"preferredBackgroundStyle");
                if ([descriptor respondsToSelector:style]) {
                    id number=[descriptor valueForKey:@"preferredBackgroundStyle"];
                    if ([number isKindOfClass:NSNumber.class]) {
                        NSInteger raw=[number integerValue];
                        value=raw>=0 && raw<=2 ? raw+1 : 4;
                    }
                }
            } @catch (NSException *exception) { (void)exception; }
            if (values[index].integerValue && values[index].integerValue!=value) value=5;
            values[index]=@(value);
        }
    } @catch (NSException *exception) { (void)exception; }
    return values;
}

typedef void (^GWCompletion)(id);
typedef void (*GWFetchIMP)(id,SEL,GWCompletion);
static GWFetchIMP GWOriginalAll=NULL;
static GWFetchIMP GWOriginalCurrent=NULL;

// Each private method is v@:@? and the observed completion takes one object.
// Do not install if WidgetKit changes the method's visible runtime signature.
static BOOL GWFetchSignature(Method method) {
    return GWMethodMatches(method,'v',3) && GWObjectArg(method,2,YES);
}
static void GWForward(GWFetchIMP original,id self,SEL command,GWCompletion completion) {
    if (!original) return; // impossible after successful installation
    if (!completion) {original(self,command,completion);return;}
    NSObject *gate=[NSObject new];
    __block BOOL completed=NO;
    original(self,command,^(id result){
        @synchronized(gate) {
            if (completed) return;
            completed=YES;
        }
        id patched=result;
        uint64_t revision=0;
        int32_t mode=GWReadAppearance(&revision);
        @try {
            patched=GWPatchResult(result,
                NSClassFromString(@"_TtC9WidgetKit21DescriptorFetchResult"),
                NSClassFromString(@"CHSWidgetDescriptor"),
                NSClassFromString(@"CHSControlDescriptor"),mode);
        } @catch (NSException *exception) { (void)exception; patched=result; }
        GWReportAppearance(mode,revision,mode==GWAppearanceSystem ? 0 : (patched!=result ? 1 : 2));
        completion(patched);
#if !defined(GW_GLASS_TESTING)
        // Observation runs after delivering the original completion and cannot
        // veto a working widget. It does not imply acceptance by SpringBoard.
        @try {
            NSArray<NSNumber *> *before=GWMaterialReadback(result);
            NSArray<NSNumber *> *after=patched==result ? before : GWMaterialReadback(patched);
            int32_t source=command==NSSelectorFromString(@"getAllCurrentDescriptorsWithCompletion:")?1:2;
            for (int32_t i=0;i<4;i++) {
                // Do not replace a real observation with an unrelated/empty fetch.
                if (before[i].intValue || after[i].intValue)
                    GWReportFixedMaterial(i,before[i].intValue,after[i].intValue,source);
            }
        } @catch (NSException *exception) { (void)exception; }
#endif
    });
}
static void GWAll(id self,SEL cmd,GWCompletion completion) {GWForward(GWOriginalAll,self,cmd,completion);}
static void GWCurrent(id self,SEL cmd,GWCompletion completion) {GWForward(GWOriginalCurrent,self,cmd,completion);}

static BOOL GWInstall(Class cls,SEL selector,IMP replacement,GWFetchIMP *saved) {
    if (!cls) return NO;
    if (*saved) return YES;
    // Do not modify an inherited implementation or any other class.
    unsigned int count=0; Method *methods=class_copyMethodList(cls,&count);
    Method found=NULL;
    for (unsigned int i=0;i<count;i++) if (method_getName(methods[i])==selector) {found=methods[i];break;}
    free(methods);
    if (!GWFetchSignature(found)) return NO;
    IMP previous=method_getImplementation(found);
    if (!previous || previous==replacement) return NO;
    *saved=(GWFetchIMP)previous;
    method_setImplementation(found,replacement);
    return YES;
}

int GWGlassDescriptorHookAvailable(void) {
    @synchronized(GWGlassArchiveDelegate.class) { return GWOriginalAll != NULL || GWOriginalCurrent != NULL; }
}
static void GWAttemptInstall(void) {
    if (@available(iOS 27.0,*)) {
        @synchronized(GWGlassArchiveDelegate.class) {
            Class server=NSClassFromString(@"_TtCC9WidgetKit24WidgetExtensionXPCServer14ExportedObject");
            GWInstall(server,NSSelectorFromString(@"getAllCurrentDescriptorsWithCompletion:"),(IMP)GWAll,&GWOriginalAll);
            GWInstall(server,NSSelectorFromString(@"getCurrentDescriptorsWithCompletion:"),(IMP)GWCurrent,&GWOriginalCurrent);
        }
    }
}
#if !defined(GW_GLASS_TESTING)
__attribute__((constructor)) static void GWEarlyInstall(void) {
    // No Swift preference access or IPC before the extension initializes.
    @autoreleasepool { GWAttemptInstall(); }
}
#endif
void GWInstallGlassDescriptorHook(void) {
    GWAttemptInstall();
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dispatch_async(dispatch_get_main_queue(), ^{ GWAttemptInstall(); }); });
}

#if defined(GW_GLASS_TESTING)
id GWTestPatch(id original,Class result,Class desc,Class control) {return GWPatchResult(original,result,desc,control,GWAppearanceBlur);}
id GWTestPatchMode(id original,Class result,Class desc,Class control,NSInteger mode) {return GWPatchResult(original,result,desc,control,mode);}
NSArray<NSNumber *> *GWTestMaterialReadback(id result) { return GWMaterialReadback(result); }
BOOL GWTestFetchSignature(Method method) {return GWFetchSignature(method);}
BOOL GWTestInstall(Class cls,SEL sel,IMP replacement,IMP *saved) {
    GWFetchIMP previous=(GWFetchIMP)*saved;
    BOOL installed=GWInstall(cls,sel,replacement,&previous);
    *saved=(IMP)previous;
    return installed;
}
#endif
