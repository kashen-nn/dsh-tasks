// Not Boring Weather 3.54 — skin unlock dylib
// Hook -[NSUserDefaults dataForKey:] for key "sharedAppData" (real Swift storage key,
// Swift small-string inline constant 0x7041646572616873) and return a fake
// SharedAppState JSON where all 7 skin receipts are present -> canWearSkins = true.
//
// Key facts from static analysis (zword):
//   suite: group.com.andyworks.weather   (NSUserDefaults suiteName)
//   key:   "sharedAppData"               (NOT "simple-weather-appstate")
//   SharedAppState Codable: shownRedeemGift(Bool), authToken(String?), 7 x SkinReceipt?
//   SkinReceipt: {productIdentifier:String, purchaseDate:Date}
//   JSONDecoder default date strategy = deferredToDate (seconds since 2001-01-01)
//   app reads via dataForKey:, writes via setObject:forKey:
//
// Pure Objective-C runtime + Foundation. arm64, injected via LC_LOAD_DYLIB.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSData *gFakeState = nil;

static NSData *NBMakeFakeAppState(void) {
    // Swift JSONDecoder default date strategy = deferredToDate = seconds since 2001-01-01.
    NSNumber *ts = @915345600.0;                  // ~2030-01-01
    NSString *prod = @"com.andyworks.weather.super.premium";
    NSArray *skins = @[@"skinAndy", @"skinOpal", @"skinPresstube", @"skinChroma",
                       @"skinMonster", @"skinKarat", @"skinCedar"];
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    state[@"shownRedeemGift"] = @NO;
    state[@"authToken"] = [NSNull null];
    for (NSString *k in skins) {
        state[k] = @{ @"productIdentifier": prod, @"purchaseDate": ts };
    }
    NSError *err = nil;
    NSData *json = [NSJSONSerialization dataWithJSONObject:state options:0 error:&err];
    if (err || !json) { NSLog(@"[NB] JSON error: %@", err); return nil; }
    return json;
}

static const char *kFakeKey = "sharedAppData";

@implementation NSUserDefaults (NBUnlock)

- (id)NB_dataForKey:(NSString *)key {
    id real = [self NB_dataForKey:key];
    if (key && [key isEqualToString:@(kFakeKey)] && gFakeState) {
        NSLog(@"[NB] inject fake sharedAppData (%lu bytes)", (unsigned long)gFakeState.length);
        return gFakeState;
    }
    return real;
}

- (void)NB_setObject:(id)value forKey:(NSString *)key {
    if (key && [key isEqualToString:@(kFakeKey)]) {
        NSLog(@"[NB] block overwrite of sharedAppData");
        return;
    }
    [self NB_setObject:value forKey:key];
}

@end

static void NBSwizzleClass(Class cls) {
    if (!cls) return;
    Method o1 = class_getInstanceMethod(cls, @selector(dataForKey:));
    Method s1 = class_getInstanceMethod(cls, @selector(NB_dataForKey:));
    if (o1 && s1) method_exchangeImplementations(o1, s1);

    Method o2 = class_getInstanceMethod(cls, @selector(setObject:forKey:));
    Method s2 = class_getInstanceMethod(cls, @selector(NB_setObject:forKey:));
    if (o2 && s2) method_exchangeImplementations(o2, s2);
}

__attribute__((constructor)) static void nb_init(void) {
    @autoreleasepool {
        gFakeState = NBMakeFakeAppState();
        Class base = [NSUserDefaults class];
        NBSwizzleClass(base);
        // NSUserDefaults is a class cluster: also swizzle the concrete class
        Class realCls = object_getClass([NSUserDefaults standardUserDefaults]);
        if (realCls && realCls != base) NBSwizzleClass(realCls);
        NSLog(@"[NB] loaded: swizzled %@ + %@, fake=%lu bytes",
              NSStringFromClass(base), NSStringFromClass(realCls),
              (unsigned long)gFakeState.length);
    }
}
