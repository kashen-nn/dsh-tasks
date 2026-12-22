// Not Boring Weather 3.54 — skin unlock dylib
// Hook -[NSUserDefaults dataForKey:] and inject a fake "simple-weather-appstate"
// blob so Swift's SharedAppState decodes all 7 skin receipts as present -> canWearSkins = true.
// Pure Objective-C runtime + Foundation, no jailbreak frameworks.
// Built arm64, injected via LC_LOAD_DYLIB into simple-weather.app.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSData *gFakeState = nil;

static NSData *NBMakeFakeAppState(void) {
    // Swift JSONDecoder default date strategy = deferredToDate = seconds since 2001-01-01.
    // 2030-01-01 is ~915,345,600 s after 2001-01-01.
    NSNumber *ts = @915345600.0;
    NSString *prod = @"com.andyworks.weather.super.premium";
    NSArray *skins = @[@"skinAndy", @"skinOpal", @"skinPresstube", @"skinChroma",
                       @"skinMonster", @"skinKarat", @"skinCedar"];
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    state[@"shownRedeemGift"] = @NO;
    for (NSString *k in skins) {
        state[k] = @{ @"productIdentifier": prod, @"purchaseDate": ts };
    }
    NSError *err = nil;
    NSData *json = [NSJSONSerialization dataWithJSONObject:state options:0 error:&err];
    if (err || !json) { NSLog(@"[NB] JSON error: %@", err); return nil; }
    return json;
}

@implementation NSUserDefaults (NBUnlock)

// After swizzle: NB_dataForKey is the IMP bound to @selector(dataForKey:).
// Calling NB_dataForKey(self,_cmd,key) invokes the ORIGINAL implementation.
- (id)NB_dataForKey:(NSString *)key {
    id real = [self NB_dataForKey:key];
    if ([key isEqualToString:@"simple-weather-appstate"] && gFakeState) {
        NSLog(@"[NB] inject fake appstate (%lu bytes)", (unsigned long)gFakeState.length);
        return gFakeState;
    }
    return real;
}

@end

__attribute__((constructor)) static void nb_init(void) {
    @autoreleasepool {
        gFakeState = NBMakeFakeAppState();
        Class cls = [NSUserDefaults class];
        Method orig = class_getInstanceMethod(cls, @selector(dataForKey:));
        Method swz  = class_getInstanceMethod(cls, @selector(NB_dataForKey:));
        if (orig && swz) {
            method_exchangeImplementations(orig, swz);
            NSLog(@"[NB] swizzled NSUserDefaults dataForKey:, fake=%@", gFakeState ? @"YES" : @"NO");
        } else {
            NSLog(@"[NB] swizzle failed orig=%p swz=%p", orig, swz);
        }
    }
}
