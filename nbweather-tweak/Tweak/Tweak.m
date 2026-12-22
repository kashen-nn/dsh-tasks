// Not Boring Weather 3.54 — skin unlock dylib v4
//
// v3 诊断结论: 设备 plist 里没有 nbprobe -> dylib 未加载 (LiveContainer 以 dlopen 方式
// 加载 app, LC_LOAD_DYLIB 的 @executable_path 指向 LiveContainer 自身 -> 找不到).
// v4: 注入路径改用 @loader_path (始终= app 二进制所在目录).
// 同时把 fake sharedAppData 写到所有可能的 UserDefaults 落点 + swizzle 兜底.
//
// 数据事实:
//   SharedAppState 读取: NSUserDefaults(suiteName: USER_GROUP_NAME=group.com.andyworks.userData)
//     key "sharedAppData" (Swift 小字符串 0x7041646572616873)
//     若 suite 不可用 -> fallback 到 standardUserDefaults()  (0x1005a2dc4)
//   CodingKeys: shownRedeemGift, authToken, skinAndy, skinOpal, skinPresstube, skinChroma
//   SkinReceipt = { productIdentifier: String, purchaseDate: Date }
//   JSONDecoder 默认 date 策略 = deferredToDate (自 2001-01-01 秒)

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSData *gFakeShared = nil;

static NSData *NBMakeFakeShared(void) {
    NSNumber *ts = @915345600.0;   // ~2030-01-01, seconds since 2001-01-01
    NSString *prod = @"com.andyworks.weather.super.premium";
    NSArray *skins = @[@"skinAndy", @"skinOpal", @"skinPresstube", @"skinChroma"];
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    m[@"shownRedeemGift"] = @NO;
    m[@"authToken"] = [NSNull null];
    for (NSString *k in skins) {
        m[k] = @{ @"productIdentifier": prod, @"purchaseDate": ts };
    }
    NSError *e = nil;
    NSData *d = [NSJSONSerialization dataWithJSONObject:m options:0 error:&e];
    if (e) NSLog(@"[NB] JSON err %@", e);
    return d;
}

static void NBWriteAll(NSString *tag) {
    NSData *fake = gFakeShared;
    if (!fake) return;
    NSArray *suites = @[@"group.com.andyworks.userData",
                        @"group.com.andyworks.weather"];
    for (NSString *s in suites) {
        NSUserDefaults *u = [[NSUserDefaults alloc] initWithSuiteName:s];
        if (!u) { NSLog(@"[NB] suite %@ nil", s); continue; }
        [u setObject:fake forKey:@"sharedAppData"];
        [u setObject:tag forKey:@"nbprobe"];
        [u synchronize];
        NSLog(@"[NB] wrote sharedAppData -> %@", s);
    }
    // standard defaults 兜底 (0x1005a2dc4 fallback 路径)
    NSUserDefaults *sd = [NSUserDefaults standardUserDefaults];
    [sd setObject:fake forKey:@"sharedAppData"];
    [sd setObject:tag forKey:@"nbprobe"];
    [sd synchronize];
    NSLog(@"[NB] wrote sharedAppData -> standardUserDefaults");

    // PersistentState: hasRedeemedAndy / hasRedeemedMonster
    NSUserDefaults *w = [[NSUserDefaults alloc] initWithSuiteName:@"group.com.andyworks.weather"];
    NSData *raw = [w dataForKey:@"simple-weather-appstate"];
    if (raw) {
        id obj = [NSJSONSerialization JSONObjectWithData:raw
                                                options:NSJSONReadingMutableContainers
                                                  error:nil];
        if ([obj isKindOfClass:[NSMutableDictionary class]]) {
            NSMutableDictionary *mm = (NSMutableDictionary *)obj;
            mm[@"hasRedeemedAndy"] = @YES;
            mm[@"hasRedeemedMonster"] = @YES;
            NSData *nd = [NSJSONSerialization dataWithJSONObject:mm options:0 error:nil];
            if (nd) {
                [w setObject:nd forKey:@"simple-weather-appstate"];
                [w synchronize];
                NSLog(@"[NB] patched PersistentState hasRedeemed*");
            }
        }
    }
}

@interface NSUserDefaults (NBUnlock4)
- (id)NB4_dataForKey:(NSString *)key;
- (void)NB4_setObject:(id)value forKey:(NSString *)key;
@end

@implementation NSUserDefaults (NBUnlock4)

- (id)NB4_dataForKey:(NSString *)key {
    id real = [self NB4_dataForKey:key];
    if (key && [key isEqualToString:@"sharedAppData"] && gFakeShared) {
        NSLog(@"[NB] swizzle dataForKey sharedAppData -> fake");
        return gFakeShared;
    }
    return real;
}

- (void)NB4_setObject:(id)value forKey:(NSString *)key {
    if (key && [key isEqualToString:@"sharedAppData"] && gFakeShared) {
        NSLog(@"[NB] swizzle setObject sharedAppData blocked");
        return;
    }
    [self NB4_setObject:value forKey:key];
}

@end

static void NBSwizzle(Class cls) {
    if (!cls) return;
    Method o1 = class_getInstanceMethod(cls, @selector(dataForKey:));
    Method s1 = class_getInstanceMethod(cls, @selector(NB4_dataForKey:));
    if (o1 && s1) method_exchangeImplementations(o1, s1);
    Method o2 = class_getInstanceMethod(cls, @selector(setObject:forKey:));
    Method s2 = class_getInstanceMethod(cls, @selector(NB4_setObject:forKey:));
    if (o2 && s2) method_exchangeImplementations(o2, s2);
}

__attribute__((constructor)) static void nb_init(void) {
    @autoreleasepool {
        NSLog(@"[NB] v4 constructor start");
        gFakeShared = NBMakeFakeShared();
        NBWriteAll(@"v4");
        NBSwizzle([NSUserDefaults class]);
        Class c = object_getClass([NSUserDefaults standardUserDefaults]);
        if (c && c != [NSUserDefaults class]) NBSwizzle(c);
        NSLog(@"[NB] v4 constructor done");
    }
}
