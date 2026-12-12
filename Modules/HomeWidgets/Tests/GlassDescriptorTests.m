#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <stdint.h>
int32_t GWReadAppearance(uint64_t *revision) { if (revision) *revision=0; return 0; }
void GWReportAppearance(int32_t mode,uint64_t revision,int32_t outcome) { (void)mode;(void)revision;(void)outcome; }
extern id GWTestPatchMode(id,Class,Class,Class,NSInteger);
extern id GWTestPatch(id,Class,Class,Class);
extern NSArray<NSNumber *> *GWTestMaterialReadback(id);
extern BOOL GWTestFetchSignature(Method);
extern BOOL GWTestInstall(Class,SEL,IMP,IMP *);
static void check(BOOL ok,NSString *message) {
    if (!ok) {NSLog(@"FAIL: %@",message);exit(1);}
}

@interface GWTestDescriptor : NSObject <NSSecureCoding,NSCopying,NSMutableCopying>
@property(copy) NSString *kind;
@property BOOL backgroundRemovable;
@property BOOL transparent;
@property BOOL supportsVibrantContent;
@property NSInteger preferredBackgroundStyle;
@end
@interface GWTestMutableDescriptor : GWTestDescriptor @end
@implementation GWTestDescriptor
+ (BOOL)supportsSecureCoding{return YES;}
- (void)encodeWithCoder:(NSCoder *)c {
    [c encodeObject:self.kind forKey:@"kind"];
    [c encodeBool:self.backgroundRemovable forKey:@"remove"];
    [c encodeBool:self.transparent forKey:@"transparent"];
    [c encodeBool:self.supportsVibrantContent forKey:@"vibrant"];
    [c encodeInteger:self.preferredBackgroundStyle forKey:@"style"];
}
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self=[super init])) {
        _kind=[c decodeObjectOfClass:NSString.class forKey:@"kind"];
        _backgroundRemovable=[c decodeBoolForKey:@"remove"];
        _transparent=[c decodeBoolForKey:@"transparent"];
        _supportsVibrantContent=[c decodeBoolForKey:@"vibrant"];
        _preferredBackgroundStyle=[c decodeIntegerForKey:@"style"];
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    GWTestDescriptor *d=[[[self class] allocWithZone:zone] init];
    d.kind=self.kind;d.backgroundRemovable=self.backgroundRemovable;
    d.transparent=self.transparent;d.supportsVibrantContent=self.supportsVibrantContent;
    d.preferredBackgroundStyle=self.preferredBackgroundStyle;return d;
}
- (id)mutableCopyWithZone:(NSZone *)zone {
    GWTestDescriptor *d=[[GWTestMutableDescriptor allocWithZone:zone] init];
    d.kind=self.kind;d.backgroundRemovable=self.backgroundRemovable;
    d.transparent=self.transparent;d.supportsVibrantContent=self.supportsVibrantContent;
    d.preferredBackgroundStyle=self.preferredBackgroundStyle;return d;
}
@end
@implementation GWTestMutableDescriptor
- (id)copyWithZone:(NSZone *)zone {
    GWTestDescriptor *d=[[GWTestDescriptor allocWithZone:zone] init];
    d.kind=self.kind;d.backgroundRemovable=self.backgroundRemovable;
    d.transparent=self.transparent;d.supportsVibrantContent=self.supportsVibrantContent;
    d.preferredBackgroundStyle=self.preferredBackgroundStyle;return d;
}
@end
@interface GWTestControl : GWTestDescriptor @end
@implementation GWTestControl @end
@interface GWTestNoCopy : GWTestDescriptor @end
@implementation GWTestNoCopy
- (id)mutableCopyWithZone:(NSZone *)zone {(void)zone;return self;}
@end
@interface GWTestThrow : GWTestDescriptor @end
@implementation GWTestThrow
- (id)mutableCopyWithZone:(NSZone *)zone { GWTestThrow *d=[[GWTestThrow allocWithZone:zone] init];d.kind=self.kind;return d; }
- (void)setPreferredBackgroundStyle:(NSInteger)style {(void)style;[NSException raise:@"Test" format:@"setter refused"];}
@end
@interface GWTestResult : NSObject <NSSecureCoding>
@property(copy) NSArray *widgetDescriptors;
@property(copy) NSArray *activityDescriptors;
@property(copy) NSArray *controlDescriptors;
@property(copy) NSString *futureField;
@end
@implementation GWTestResult
+ (BOOL)supportsSecureCoding{return YES;}
- (void)encodeWithCoder:(NSCoder *)c{
    [c encodeObject:self.widgetDescriptors forKey:@"widgetDescriptors"];
    [c encodeObject:self.activityDescriptors forKey:@"activityDescriptors"];
    [c encodeObject:self.controlDescriptors forKey:@"controlDescriptors"];
    [c encodeObject:self.futureField forKey:@"futureField"];
}
- (instancetype)initWithCoder:(NSCoder *)c{
    if((self=[super init])){
        NSSet *allowed=[NSSet setWithArray:@[NSArray.class,GWTestDescriptor.class,GWTestControl.class,GWTestNoCopy.class,GWTestThrow.class,NSString.class]];
        _widgetDescriptors=[c decodeObjectOfClasses:allowed forKey:@"widgetDescriptors"];
        _activityDescriptors=[c decodeObjectOfClasses:allowed forKey:@"activityDescriptors"];
        _controlDescriptors=[c decodeObjectOfClasses:allowed forKey:@"controlDescriptors"];
        _futureField=[c decodeObjectOfClass:NSString.class forKey:@"futureField"];
    }return self;
}
@end
// Alternate key verifies the compatibility fallback without changing the result class.
@interface GWTestAlternateResult : GWTestResult @end
@implementation GWTestAlternateResult
- (void)encodeWithCoder:(NSCoder *)c {
    [c encodeObject:self.widgetDescriptors forKey:@"alternateWidgets"];
    [c encodeObject:self.activityDescriptors forKey:@"activityDescriptors"];
    [c encodeObject:self.controlDescriptors forKey:@"controlDescriptors"];
    [c encodeObject:self.futureField forKey:@"futureField"];
}
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self=[super init])) {
        self.widgetDescriptors=[c decodeObjectOfClasses:[NSSet setWithArray:@[NSArray.class,GWTestDescriptor.class,NSString.class]] forKey:@"alternateWidgets"];
        self.activityDescriptors=[c decodeObjectOfClass:NSArray.class forKey:@"activityDescriptors"];
        self.controlDescriptors=[c decodeObjectOfClasses:[NSSet setWithArray:@[NSArray.class,GWTestControl.class,NSString.class]] forKey:@"controlDescriptors"];
        self.futureField=[c decodeObjectOfClass:NSString.class forKey:@"futureField"];
    }
    return self;
}
@end
@interface GWTestServer : NSObject
- (void)fetch:(void(^)(id))completion;
- (void)bad:(id)object;
@end
@implementation GWTestServer
- (void)fetch:(void(^)(id))completion {completion(@"ok");}
- (void)bad:(id)object {(void)object;}
@end
@interface GWTestInherited : GWTestServer @end
@implementation GWTestInherited @end
static void replacement(id self,SEL cmd,void(^cb)(id)){(void)self;(void)cmd;cb(@"replacement");}
static GWTestDescriptor *descriptor(Class cls,NSString *kind){GWTestDescriptor*d=[cls new];d.kind=kind;return d;}
static GWTestResult *result(NSArray *widgets,NSArray *controls) {
    GWTestResult*r=[GWTestResult new];r.widgetDescriptors=widgets;r.controlDescriptors=controls;
    r.activityDescriptors=@[];r.futureField=@"keep this field";return r;
}
static id patch(GWTestResult *r){return GWTestPatch(r,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class);}
int main(void){@autoreleasepool{
    GWTestDescriptor *own=descriptor(GWTestDescriptor.class,@"GrimoireWidget");
    GWTestDescriptor *other=descriptor(GWTestDescriptor.class,@"OtherWidget");
    GWTestDescriptor *control=descriptor(GWTestControl.class,@"GrimoireWidget");
    GWTestResult *original=result(@[own,other],@[control]);
    check(GWTestPatchMode(original,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,0)==original,@"system returns identical result");
    check(GWTestPatchMode(original,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,99)==original,@"unknown mode returns identical result");
    GWTestDescriptor *album=descriptor(GWTestDescriptor.class,@"GrimoireWidgetAlbum");
    GWTestDescriptor *native=descriptor(GWTestDescriptor.class,@"GrimoireWidgetNative");
    GWTestDescriptor *glassAlbum=descriptor(GWTestDescriptor.class,@"GrimoireWidgetAlbumGlass");
    GWTestDescriptor *oval=descriptor(GWTestDescriptor.class,@"GrimoireWidgetAlbumGlassOval");
    GWTestDescriptor *m04clear=descriptor(GWTestDescriptor.class,@"GrimoireWidgetMedium04Clear");
    GWTestDescriptor *m04glass=descriptor(GWTestDescriptor.class,@"GrimoireWidgetMedium04Glass");
    GWTestDescriptor *medium=descriptor(GWTestDescriptor.class,@"GrimoireWidgetMedium");
    GWTestDescriptor *crystal=descriptor(GWTestDescriptor.class,@"GrimoireWidgetCrystalMedium");
    GWTestResult *mixed=result(@[own,album,native,other,glassAlbum,oval,m04clear,m04glass,medium,crystal],@[control]);
    for (NSInteger mode=0;mode<=3;mode++) {
        GWTestResult *styled=GWTestPatchMode(mixed,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,mode);
        GWTestDescriptor *old=styled.widgetDescriptors[0];
        GWTestDescriptor *a=styled.widgetDescriptors[1];
        GWTestDescriptor *n=styled.widgetDescriptors[2];
        check(a.transparent && a.backgroundRemovable && a.preferredBackgroundStyle==1,@"album fixed clear in all modes");
        check(n.transparent && n.backgroundRemovable && n.preferredBackgroundStyle==1,@"native fixed clear in all modes");
        check(old.preferredBackgroundStyle==(mode==0?0:1),@"original appearance selection retained");
        check(!((GWTestDescriptor *)styled.widgetDescriptors[3]).transparent,@"foreign unchanged");
        GWTestDescriptor *ga=styled.widgetDescriptors[4];
        check(ga.transparent && ga.backgroundRemovable && ga.supportsVibrantContent && ga.preferredBackgroundStyle==2,@"glass album uses native material regardless of global selection");
        for (NSUInteger i=5;i<8;i++) {
            GWTestDescriptor *candidate=styled.widgetDescriptors[i];
            check(candidate.transparent && candidate.backgroundRemovable && candidate.preferredBackgroundStyle==(i==6?1:2),@"new kind uses its fixed material");
            check(!((GWTestDescriptor *)mixed.widgetDescriptors[i]).transparent,@"new input descriptors unchanged");
        }
        GWTestDescriptor *md=styled.widgetDescriptors[8];
        check(md.preferredBackgroundStyle==(mode==0?0:1),@"Medium uses same global appearance as Small");
        GWTestDescriptor *cm=styled.widgetDescriptors[9];
        check(cm.transparent && cm.backgroundRemovable && cm.preferredBackgroundStyle==1,@"Crystal fixed Clear in every global mode");
        check(!crystal.transparent,@"Crystal input descriptor unchanged");
        check(!album.transparent && !native.transparent && !glassAlbum.transparent,@"original descriptors not mutated");
    }
    // Each added kind is independent of the global selection.
    NSArray *newCrystalKinds=@[@"GrimoireWidgetCrystalSmall",@"GrimoireWidgetAlbumCrystal",@"GrimoireWidgetAlbumCrystalOval",@"GrimoireWidgetMedium04Crystal",@"GrimoireWidgetSmallInfoCrystal",@"GrimoireWidgetNativeMedium"];
    NSArray *nativeMaterialKinds=@[@"GrimoireWidgetSmallInfoGlass",@"GrimoireWidgetAlbumGlass",@"GrimoireWidgetAlbumGlassOval",@"GrimoireWidgetMedium04Glass"];
    for (NSArray *kinds in @[newCrystalKinds,nativeMaterialKinds]) {
        NSInteger expected = kinds == newCrystalKinds ? 1 : 2;
        for (NSString *kind in kinds) {
            GWTestDescriptor *input=descriptor(GWTestDescriptor.class,kind);
            GWTestResult *single=result(@[input,other],@[control]);
            for (NSInteger mode=0;mode<=3;mode++) {
                GWTestResult *output=GWTestPatchMode(single,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,mode);
                GWTestDescriptor *candidate=output.widgetDescriptors[0];
                check(candidate.transparent && candidate.backgroundRemovable && candidate.preferredBackgroundStyle==expected,kind);
                check(!input.transparent && !((GWTestDescriptor *)output.widgetDescriptors[1]).transparent,@"original and foreign descriptors unchanged");
                if (expected==2) check(candidate.supportsVibrantContent,@"Blur keeps vibrancy");
            }
        }
    }
    for (NSString *kind in @[@"GrimoireWidgetSmallInfoColor",@"GrimoireWidgetSmallInfoPastel"]) {
        GWTestDescriptor *helloColor=descriptor(GWTestDescriptor.class,kind);
        for (NSInteger mode=0;mode<=3;mode++) {
            GWTestResult *colorResult=result(@[helloColor],@[]);
            GWTestResult *out=GWTestPatchMode(colorResult,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,mode);
            check(!((GWTestDescriptor *)out.widgetDescriptors[0]).transparent,@"Hello Color preserves system descriptor");
        }
    }
    GWTestResult *clear=GWTestPatchMode(original,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,1);
    GWTestDescriptor *c=clear.widgetDescriptors[0];
    check(c.transparent && c.backgroundRemovable && !c.supportsVibrantContent && c.preferredBackgroundStyle==1,@"clear style");
    GWTestResult *glass=GWTestPatchMode(original,GWTestResult.class,GWTestDescriptor.class,GWTestControl.class,3);
    GWTestDescriptor *g=glass.widgetDescriptors[0];
    check(g.transparent && g.backgroundRemovable && g.preferredBackgroundStyle==1,@"glass probe requests transparent host, not Blur");
    check([g class]==GWTestDescriptor.class,@"mutable subclass converted back to immutable class");
    GWTestResult *changed=patch(original);
    check(changed!=original,@"new result");
    GWTestDescriptor *d=changed.widgetDescriptors[0];
    check(d.backgroundRemovable && d.transparent && d.preferredBackgroundStyle==1,@"retired global blur resolves to clear");
    check(g.preferredBackgroundStyle==d.preferredBackgroundStyle,@"legacy selection does not restore Blur");
    check(!own.transparent && own.preferredBackgroundStyle==0,@"original unchanged");
    check(!((GWTestDescriptor*)changed.widgetDescriptors[1]).transparent,@"unrelated widget");
    check(!((GWTestDescriptor*)changed.controlDescriptors[0]).transparent,@"control unchanged");
    check([changed.futureField isEqualToString:original.futureField],@"unknown field preserved");
    GWTestAlternateResult *alternate=[GWTestAlternateResult new];
    alternate.widgetDescriptors=@[own,other];alternate.activityDescriptors=@[];alternate.controlDescriptors=@[control];
    alternate.futureField=@"compatibility field";
    GWTestAlternateResult *alt=GWTestPatchMode(alternate,GWTestAlternateResult.class,GWTestDescriptor.class,GWTestControl.class,2);
    check(alt!=alternate && [alt class]==GWTestAlternateResult.class,@"alternate schema fallback");
    check(((GWTestDescriptor *)alt.widgetDescriptors[0]).preferredBackgroundStyle==1,@"fallback styles own widget");
    check(!((GWTestDescriptor *)alt.widgetDescriptors[1]).transparent,@"fallback leaves other widget unchanged");
    check([alt.futureField isEqualToString:@"compatibility field"],@"fallback preserves additional fields");
    GWTestResult *noTarget=result(@[other],@[control]);
    check(patch(noTarget)==noTarget,@"no matching widget");
    // A known widgetDescriptors array can preserve one failing original without
    // dropping successfully styled siblings, including independent Glass kinds.
    GWTestDescriptor *failed=descriptor(GWTestNoCopy.class,@"GrimoireWidgetSmallInfoGlass");
    GWTestResult *noCopy=result(@[own,failed,glassAlbum,m04glass,other],@[control]);
    GWTestResult *partial=patch(noCopy);
    check(partial!=noCopy && partial.widgetDescriptors.count==5,@"independent fallback preserves collection");
    check(((GWTestDescriptor *)partial.widgetDescriptors[0]).preferredBackgroundStyle==1,@"ordinary sibling preserved");
    check(!((GWTestDescriptor *)partial.widgetDescriptors[1]).transparent,@"failed descriptor stays original");
    check(((GWTestDescriptor *)partial.widgetDescriptors[2]).preferredBackgroundStyle==2,@"album glass sibling retains native material");
    check(((GWTestDescriptor *)partial.widgetDescriptors[3]).preferredBackgroundStyle==2,@"medium glass sibling retains native material");
    check(!((GWTestDescriptor *)partial.widgetDescriptors[4]).transparent && !((GWTestDescriptor *)partial.controlDescriptors[0]).transparent,@"unrelated and controls untouched");
    check([partial.futureField isEqualToString:noCopy.futureField],@"unknown field preserved");
    check(!own.transparent && !failed.transparent && !glassAlbum.transparent && !m04glass.transparent,@"original descriptors untouched");
    GWTestResult *throws=result(@[own,descriptor(GWTestThrow.class,@"GrimoireWidget"),m04glass],@[]);
    GWTestResult *partialThrow=patch(throws);
    check(partialThrow!=throws && partialThrow.widgetDescriptors.count==3 && !own.transparent,@"exception isolated");
    check(!((GWTestDescriptor *)partialThrow.widgetDescriptors[1]).transparent,@"throwing descriptor retains original");
    check(((GWTestDescriptor *)partialThrow.widgetDescriptors[2]).preferredBackgroundStyle==2,@"exception does not discard native material sibling");
    GWTestDescriptor *helloProbe=descriptor(GWTestDescriptor.class,@"GrimoireWidgetSmallInfoGlass");
    GWTestResult *observation=result(@[helloProbe,glassAlbum,m04glass],@[]);
    check([GWTestMaterialReadback(observation) isEqual:@[@1,@1,@0,@1]],@"readback before styling, absent oval stays unknown");
    GWTestResult *styledObservation=patch(observation);
    check([GWTestMaterialReadback(styledObservation) isEqual:@[@3,@3,@0,@3]],@"readback decoded style 2, independent of order");
    check([GWTestMaterialReadback(observation) isEqual:@[@1,@1,@0,@1]],@"diagnostic does not mutate original");
    GWTestResult *onlyFailed=result(@[failed],@[]);
    check(patch(onlyFailed)==onlyFailed,@"no successful copies returns original");
    check(GWTestPatch(original,NSObject.class,GWTestDescriptor.class,GWTestControl.class)==original,@"unknown result class");
    check(GWTestPatch(original,GWTestResult.class,Nil,GWTestControl.class)==original,@"missing descriptor class");
    check(GWTestFetchSignature(class_getInstanceMethod(GWTestServer.class,@selector(fetch:))),@"block ABI accepted");
    check(!GWTestFetchSignature(class_getInstanceMethod(GWTestServer.class,@selector(bad:))),@"object ABI refused");
    IMP saved=NULL;
    check(!GWTestInstall(GWTestInherited.class,@selector(fetch:),(IMP)replacement,&saved) && !saved,@"no superclass patch");
    check(!GWTestInstall(GWTestServer.class,@selector(bad:),(IMP)replacement,&saved) && !saved,@"invalid hook refused");
    check(GWTestInstall(GWTestServer.class,@selector(fetch:),(IMP)replacement,&saved) && saved,@"valid hook installed");
    __block int calls=0;
    [[GWTestServer new] fetch:^(id v){check([v isEqual:@"replacement"],@"replacement callback");calls++;}];
    check(calls==1,@"one callback");
    check(GWTestInstall(GWTestServer.class,@selector(fetch:),(IMP)replacement,&saved),@"idempotent");
    method_setImplementation(class_getInstanceMethod(GWTestServer.class,@selector(fetch:)),saved);
    NSLog(@"Glass descriptor checks passed: copy, style, unrelated widgets, controls, preservation, fallback and ABI.");
}return 0;}
