// Not Boring Weather 3.54 — skin unlock dylib v3
//
// 真机 plist 证据 (group.com.andyworks.*):
//   - group.com.andyworks.weather : 'simple-weather-appstate' = PersistentState JSON
//       { hasRedeemedAndy: false, ... }   <- 没有 hasRedeemedMonster
//   - group.com.andyworks.weather-revenuecat : entitlements = {}  (无订阅)
//   - group.com.andyworks.userData : 不存在 (SharedAppState 的 suite)
//
// 结论: 皮肤状态 SharedAppState (key 'sharedAppData') 永远解不出来 -> canWearSkins = false
//
// v3 策略: 不做 swizzle, constructor 里直接写数据 + 写探针
//   1) group.com.andyworks.userData / sharedAppData  <- 伪造 SharedAppState JSON
//      (CodingKeys 只有 shownRedeemGift, authToken, skinAndy/Opal/Presstube/Chroma)
//   2) group.com.andyworks.weather / simple-weather-appstate
//      -> 把 hasRedeemedAndy / hasRedeemedMonster 改成 true (保留其它字段)
//   3) group.com.andyworks.weather / nbprobe = "v3"  <- 只要这个出现就证明 dylib 加载了

#import <Foundation/Foundation.h>

static NSData *NBMakeFakeSharedAppData(void) {
    // Swift JSONDecoder 默认 date 策略 = deferredToDate（自 2001-01-01 秒数）
    NSNumber *ts = @915345600.0;
    NSArray *prods = @[
        @"com.andyworks.weather.super.premium",
        @"com.andyworks.weather.super",
        @"com.andyworks.weather.skin",
    ];
    // CodingKeys 只有这 4 个皮肤字段
    NSArray *skins = @[@"skinAndy", @"skinOpal", @"skinPresstube", @"skinChroma"];
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    state[@"shownRedeemGift"] = @NO;
    state[@"authToken"] = [NSNull null];
    for (NSString *k in skins) {
        state[k] = @{ @"productIdentifier": prods[0], @"purchaseDate": ts };
    }
    NSError *e = nil;
    NSData *d = [NSJSONSerialization dataWithJSONObject:state options:0 error:&e];
    if (e) NSLog(@"[NB] JSON err %@", e);
    return d;
}

__attribute__((constructor)) static void nb_init(void) {
    @autoreleasepool {
        NSLog(@"[NB] v3 constructor start");

        // ---- 1) 写 SharedAppState (userData suite) ----
        NSUserDefaults *u = [[NSUserDefaults alloc] initWithSuiteName:@"group.com.andyworks.userData"];
        NSData *fake = NBMakeFakeSharedAppData();
        if (u && fake) {
            [u setObject:fake forKey:@"sharedAppData"];
            [u setObject:@YES forKey:@"nbprobe"];
            [u synchronize];
            NSLog(@"[NB] wrote sharedAppData (%lu bytes) to userData suite",
                  (unsigned long)fake.length);
        }

        // ---- 2) 改 PersistentState 的两个 hasRedeemed 标记 ----
        NSUserDefaults *w = [[NSUserDefaults alloc] initWithSuiteName:@"group.com.andyworks.weather"];
        if (w) {
            [w setObject:@"v3" forKey:@"nbprobe"];
            NSData *raw = [w dataForKey:@"simple-weather-appstate"];
            if (raw) {
                id obj = [NSJSONSerialization JSONObjectWithData:raw
                                                        options:NSJSONReadingMutableContainers
                                                          error:nil];
                if ([obj isKindOfClass:[NSMutableDictionary class]]) {
                    NSMutableDictionary *m = (NSMutableDictionary *)obj;
                    m[@"hasRedeemedAndy"] = @YES;
                    m[@"hasRedeemedMonster"] = @YES;
                    NSData *nd = [NSJSONSerialization dataWithJSONObject:m options:0 error:nil];
                    if (nd) {
                        [w setObject:nd forKey:@"simple-weather-appstate"];
                        NSLog(@"[NB] patched appstate hasRedeemedAndy/Monster=true");
                    }
                }
            }
            [w synchronize];
        }
        NSLog(@"[NB] v3 constructor done");
    }
}
