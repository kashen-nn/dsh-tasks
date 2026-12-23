// Not Boring Weather 3.54 — skin unlock dylib v5 (ALL 15 skins)
//
// 继承 v4 的验证事实:
//   SharedAppState 读取 NSUserDefaults(suiteName: group.com.andyworks.userData)
//     key "sharedAppData"; CodingKeys: shownRedeemGift, authToken, skinAndy,
//     skinOpal, skinPresstube, skinChroma (+ 扩展全皮肤 key)
//   SkinReceipt = { productIdentifier: String, purchaseDate: Date }
//   JSONDecoder date 策略 = deferredToDate (自 2001-01-01 秒)
//   PersistentState: "simple-weather-appstate" 里 hasRedeemedAndy / hasRedeemedMonster
//   LiveContainer 用 dlopen 加载 -> 注入路径用 @loader_path, 不依赖 LC_LOAD_DYLIB 路径
//
// v5 新增:
//   1) 全 15 个皮肤 key 写入 sharedAppData + 双 suite + standardUserDefaults
//   2) NSJSONSerialization swizzle: 任何含 "sku":"SKNx..." 的 Theme JSON 解码时
//      把 "edition" 强制改为 "common" -> 覆盖 rare/legendary/artist/secret 全部皮肤
//   3) NSUserDefaults boolForKey:/objectForKey: 兜底: hasMembership / canWearSkins /
//      hasSubscription / hasRedeemed* 返回 YES

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSData *gFakeShared = nil;

static NSArray<NSString *> *NBAllSkinKeys(void) {
    return @[
        @"skinAndy", @"skinCedar", @"skinChroma", @"skinKarat", @"skinMonster",
        @"skinOpal", @"skinPresstube", @"skinBricks", @"skinDepth", @"skinGraphite",
        @"skinGuava", @"skinNormal", @"skinPersimmon", @"skinSesame", @"skinWireframe"
    ];
}

static NSArray<NSString *> *NBAllThemeIds(void) {
    return @[
        @"andy", @"bricks", @"cedar", @"chroma", @"depth", @"graphite", @"guava",
        @"karat", @"monster", @"normal", @"opal", @"persimmon", @"presstube",
        @"sesame", @"wireframe"
    ];
}

static NSArray<NSString *> *NBBoolKeys(void) {
    return @[
        @"hasMembership", @"canWearSkins", @"hasSubscription", @"isSubscriber",
        @"hasRedeemedAndy", @"hasRedeemedMonster", @"hasSuperBoring", @"shownRedeemGift"
    ];
}

static NSData *NBMakeFakeShared(void) {
    NSNumber *ts = @915345600.0;   // ~2030-01-01, seconds since 2001-01-01
    NSString *prod = @"com.andyworks.weather.super.premium";
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    m[@"shownRedeemGift"] = @NO;
    m[@"authToken"] = [NSNull null];
    for (NSString *k in NBAllSkinKeys()) {
        m[k] = @{ @"productIdentifier": prod, @"purchaseDate": ts };
    }
    NSError *e = nil;
    NSData *d = [NSJSONSerialization dataWithJSONObject:m options:0 error:&e];
    if (e) NSLog(@"[NB] JSON err %@", e);
    return d;
}

static void NBPatchPersistentState(NSUserDefaults *w) {
    NSData *raw = [w dataForKey:@"simple-weather-appstate"];
    if (!raw) return;
    id obj = [NSJSONSerialization JSONObjectWithData:raw
                                            options:NSJSONReadingMutableContainers
                                              error:nil];
    if (![obj isKindOfClass:[NSMutableDictionary class]]) return;
    NSMutableDictionary *mm = (NSMutableDictionary *)obj;
    mm[@"hasRedeemedAndy"] = @YES;
    mm[@"hasRedeemedMonster"] = @YES;
    mm[@"hasMembership"] = @YES;
    mm[@"canWearSkins"] = @YES;
    mm[@"hasSubscription"] = @YES;
    mm[@"currentThemeId"] = mm[@"currentThemeId"] ?: @"monster";
    NSData *nd = [NSJSONSerialization dataWithJSONObject:mm options:0 error:nil];
    if (nd) {
        [w setObject:nd forKey:@"simple-weather-appstate"];
        [w synchronize];
        NSLog(@"[NB] patched PersistentState hasRedeemed* / membership");
    }
}

static void NBWriteAll(NSString *tag) {
    NSData *fake = gFakeShared;
    if (!fake) return;
    NSArray *suites = @[@"group.com.andyworks.userData",
                        @"group.com.andyworks.weather",
                        @"group.com.andyworks.weather-revenuecat"];
    for (NSString *s in suites) {
        NSUserDefaults *u = [[NSUserDefaults alloc] initWithSuiteName:s];
        if (!u) { NSLog(@"[NB] suite %@ nil", s); continue; }
        [u setObject:fake forKey:@"sharedAppData"];
        [u setObject:tag forKey:@"nbprobe"];
        for (NSString *k in NBBoolKeys()) [u setBool:YES forKey:k];
        [u synchronize];
        NSLog(@"[NB] wrote sharedAppData -> %@", s);
    }
    NSUserDefaults *sd = [NSUserDefaults standardUserDefaults];
    [sd setObject:fake forKey:@"sharedAppData"];
    [sd setObject:tag forKey:@"nbprobe"];
    for (NSString *k in NBBoolKeys()) [sd setBool:YES forKey:k];
    [sd synchronize];
    NSLog(@"[NB] wrote sharedAppData -> standardUserDefaults");
    NBPatchPersistentState([[NSUserDefaults alloc] initWithSuiteName:@"group.com.andyworks.weather"]);
    NBPatchPersistentState(sd);
}

// ---------- NSUserDefaults swizzle ----------
@interface NSUserDefaults (NBUnlock5)
- (id)NB5_dataForKey:(NSString *)key;
- (id)NB5_objectForKey:(NSString *)key;
- (BOOL)NB5_boolForKey:(NSString *)key;
- (void)NB5_setObject:(id)value forKey:(NSString *)key;
@end

@implementation NSUserDefaults (NBUnlock5)

- (id)NB5_dataForKey:(NSString *)key {
    id real = [self NB5_dataForKey:key];
    if (key && [key isEqualToString:@"sharedAppData"] && gFakeShared) {
        NSLog(@"[NB] swizzle dataForKey sharedAppData -> fake");
        return gFakeShared;
    }
    return real;
}

- (id)NB5_objectForKey:(NSString *)key {
    if (key && [NBBoolKeys() containsObject:key]) return @YES;
    return [self NB5_objectForKey:key];
}

- (BOOL)NB5_boolForKey:(NSString *)key {
    if (key && [NBBoolKeys() containsObject:key]) return YES;
    return [self NB5_boolForKey:key];
}

- (void)NB5_setObject:(id)value forKey:(NSString *)key {
    if (key && [key isEqualToString:@"sharedAppData"] && gFakeShared) {
        NSLog(@"[NB] swizzle setObject sharedAppData blocked");
        return;
    }
    [self NB5_setObject:value forKey:key];
}

@end

// ---------- NSJSONSerialization swizzle: Theme edition -> common ----------
@interface NSJSONSerialization (NBUnlock5)
+ (id)NB5_JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)opt error:(NSError **)error;
@end

static id NBForceCommonEdition(id obj) {
    if ([obj isKindOfClass:[NSMutableArray class]]) {
        NSMutableArray *arr = (NSMutableArray *)obj;
        for (NSUInteger i = 0; i < arr.count; i++) arr[i] = NBForceCommonEdition(arr[i]);
        return arr;
    }
    if ([obj isKindOfClass:[NSMutableDictionary class]]) {
        NSMutableDictionary *d = (NSMutableDictionary *)obj;
        NSString *sku = d[@"sku"];
        if ([sku isKindOfClass:[NSString class]] && [sku hasPrefix:@"SKNx"]) {
            if (![d[@"edition"] isEqualToString:@"common"]) {
                NSLog(@"[NB] theme %@ edition %@ -> common", sku, d[@"edition"]);
            }
            d[@"edition"] = @"common";
        }
        for (NSString *k in [d allKeys]) {
            id sub = d[k];
            if ([sub isKindOfClass:[NSMutableDictionary class]] ||
                [sub isKindOfClass:[NSMutableArray class]]) {
                d[k] = NBForceCommonEdition(sub);
            }
        }
        return d;
    }
    return obj;
}

@implementation NSJSONSerialization (NBUnlock5)
+ (id)NB5_JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)opt error:(NSError **)error {
    NSJSONReadingOptions useOpt = opt | NSJSONReadingMutableContainers;
    id obj = [self NB5_JSONObjectWithData:data options:useOpt error:error];
    if (obj && data.length < 65536) {
        return NBForceCommonEdition(obj);
    }
    return obj;
}
@end

static void NBSwizzleInstance(Class cls) {
    if (!cls) return;
    Method o1 = class_getInstanceMethod(cls, @selector(dataForKey:));
    Method s1 = class_getInstanceMethod(cls, @selector(NB5_dataForKey:));
    if (o1 && s1) method_exchangeImplementations(o1, s1);
    Method o2 = class_getInstanceMethod(cls, @selector(setObject:forKey:));
    Method s2 = class_getInstanceMethod(cls, @selector(NB5_setObject:forKey:));
    if (o2 && s2) method_exchangeImplementations(o2, s2);
    Method o3 = class_getInstanceMethod(cls, @selector(objectForKey:));
    Method s3 = class_getInstanceMethod(cls, @selector(NB5_objectForKey:));
    if (o3 && s3) method_exchangeImplementations(o3, s3);
    Method o4 = class_getInstanceMethod(cls, @selector(boolForKey:));
    Method s4 = class_getInstanceMethod(cls, @selector(NB5_boolForKey:));
    if (o4 && s4) method_exchangeImplementations(o4, s4);
}

static void NBSwizzleJSON(void) {
    Class cls = [NSJSONSerialization class];
    Method o = class_getClassMethod(cls, @selector(JSONObjectWithData:options:error:));
    Method s = class_getClassMethod(cls, @selector(NB5_JSONObjectWithData:options:error:));
    if (o && s) {
        method_exchangeImplementations(o, s);
        NSLog(@"[NB] swizzle NSJSONSerialization +JSONObjectWithData:options:error:");
    }
}

static void NBMark(NSString *msg) {
    NSLog(@"[NB] %@", msg);
    NSString *p = [[NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject] stringByAppendingPathComponent:@"nbunlock.log"];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], msg];
    NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
    if (![fm fileExistsAtPath:p]) { [d writeToFile:p atomically:YES]; }
    else {
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:p];
        [fh seekToEndOfFile]; [fh writeData:d]; [fh closeFile];
    }
}


// ---------- v7: NSUserDefaults(suiteName:) fallback + logging ----------
@interface NSUserDefaults (NBUnlock7)
- (instancetype)NB7_initWithSuiteName:(NSString *)suiteName;
@end

@implementation NSUserDefaults (NBUnlock7)
- (instancetype)NB7_initWithSuiteName:(NSString *)suiteName {
    NBMark([NSString stringWithFormat:@"initWithSuiteName:\"%@\"", suiteName ?: @"(nil)"]);
    NSUserDefaults *u = [self NB7_initWithSuiteName:suiteName];
    if (!u) {
        NBMark([NSString stringWithFormat:@"suite \"%@\" init returned nil -> fallback standard", suiteName ?: @"(nil)"]);
        return (id)[NSUserDefaults standardUserDefaults];
    }
    return u;
}
@end

static void NBSwizzleSuite(void) {
    Method o = class_getInstanceMethod([NSUserDefaults class], @selector(initWithSuiteName:));
    Method s = class_getInstanceMethod([NSUserDefaults class], @selector(NB7_initWithSuiteName:));
    if (o && s) { method_exchangeImplementations(o, s); NBMark(@"swizzle initWithSuiteName:"); }
}


// ---------- v8: NSUserDefaults key logging ----------
@interface NSUserDefaults (NBUnlock8)
- (id)NB8_objectForKey:(NSString *)k;
- (void)NB8_setObject:(id)v forKey:(NSString *)k;
- (void)NB8_setBool:(BOOL)v forKey:(NSString *)k;
@end

static void NBLogKey(NSString *k, const char *op) {
    if (k.length && ([k containsString:@"skin"] || [k containsString:@"Skin"] ||
                     [k containsString:@"state"] || [k containsString:@"State"] ||
                     [k containsString:@"shared"] || [k containsString:@"Shared"] ||
                     [k containsString:@"member"] || [k containsString:@"Member"] ||
                     [k containsString:@"redeem"] || [k containsString:@"Redeem"])) {
        NBMark([NSString stringWithFormat:@"UD %s key=\"%@\"", op, k]);
    }
}

@implementation NSUserDefaults (NBUnlock8)
- (id)NB8_objectForKey:(NSString *)k {
    NBLogKey(k, "objectForKey");
    return [self NB8_objectForKey:k];
}
- (void)NB8_setObject:(id)v forKey:(NSString *)k {
    NBLogKey(k, "setObject");
    [self NB8_setObject:v forKey:k];
}
- (void)NB8_setBool:(BOOL)v forKey:(NSString *)k {
    NBLogKey(k, "setBool");
    [self NB8_setBool:v forKey:k];
}
@end

static void NBSwizzleKeys(void) {
    Class c = [NSUserDefaults class];
    method_exchangeImplementations(class_getInstanceMethod(c, @selector(objectForKey:)),
                                   class_getInstanceMethod(c, @selector(NB8_objectForKey:)));
    method_exchangeImplementations(class_getInstanceMethod(c, @selector(setObject:forKey:)),
                                   class_getInstanceMethod(c, @selector(NB8_setObject:forKey:)));
    method_exchangeImplementations(class_getInstanceMethod(c, @selector(setBool:forKey:)),
                                   class_getInstanceMethod(c, @selector(NB8_setBool:forKey:)));
    NBMark(@"swizzle UD key logging");
}


// ---------- v9: write per-skin keys (skinAndy etc.) as JSONEncoded SkinReceipt data ----------
static NSData *NBReceiptData(void) {
    NSDictionary *d = @{ @"productIdentifier": @"com.andyworks.weather.super.premium",
                         @"purchaseDate": @915345600.0 };
    return [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
}
static void NBWriteSkinKeys(NSString *tag) {
    NSArray<NSString *> *keys = @[@"skinAndy", @"skinOpal", @"skinPresstube", @"skinChroma",
                                  @"skinMonster", @"skinKarat", @"skinCedar", @"skinBricks",
                                  @"skinDepth", @"skinGraphite", @"skinGuava", @"skinNormal",
                                  @"skinPersimmon", @"skinSesame", @"skinWireframe"];
    NSData *rec = NBReceiptData();
    NSMutableArray<NSUserDefaults *> *stores = [NSMutableArray array];
    [stores addObject:[NSUserDefaults standardUserDefaults]];
    for (NSString *s in @[@"group.com.andyworks.userData", @"group.com.andyworks.weather", @"group.com.andyworks.weather-revenuecat"]) {
        NSUserDefaults *u = [[NSUserDefaults alloc] initWithSuiteName:s];
        if (u) [stores addObject:u];
    }
    for (NSUserDefaults *u in stores) {
        for (NSString *k in keys) [u setObject:rec forKey:k];
        [u setBool:NO forKey:@"shownRedeemGift"];
        [u setObject:tag forKey:@"nbprobe9"];
        [u synchronize];
    }
    NBMark([NSString stringWithFormat:@"v9 wrote skin keys to %lu stores", (unsigned long)stores.count]);
}

__attribute__((constructor)) static void nb_init(void) {
    @autoreleasepool {
        NBMark(@"v5 constructor start");
        NSLog(@"[NB] v5 constructor start — all %lu skins", (unsigned long)NBAllThemeIds().count);
        gFakeShared = NBMakeFakeShared();
        NBWriteAll(@"v5");
        NBSwizzleInstance([NSUserDefaults class]);
        Class c = object_getClass([NSUserDefaults standardUserDefaults]);
        if (c && c != [NSUserDefaults class]) NBSwizzleInstance(c);
        NBSwizzleJSON();
        NBSwizzleSuite();
        NBSwizzleKeys();
        NBWriteSkinKeys(@"v9");
        NBMark(@"v9 constructor done");
        NSLog(@"[NB] v5 constructor done");
    }
}
