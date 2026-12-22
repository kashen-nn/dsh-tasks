# NBWeather Unlock (dylib injection)

Not Boring Weather 3.54 皮肤解锁 dylib。原理：hook `-[NSUserDefaults objectForKey:]`，
当读取 `simple-weather-appstate` 时注入伪造的 SharedAppState JSON，把 7 个皮肤
(SkinReceipt) 全部标记为已购买 → `canWearSkins=true` → 全部皮肤可穿。

这绕开了订阅判定（RevenueCat isActive）和 nil 短路问题——皮肤解锁是数据驱动的，
patch isActive 不会生成 SkinReceipt，所以必须注入状态数据。

## 构建
GitHub Actions (macos-14) 自动构建：push 到 main 触发。
- 编译 `Tweak.m` → `libNBUnlock.dylib` (arm64)
- `insert_dylib` 注入 `LC_LOAD_DYLIB` 到主可执行文件
- ad-hoc 重签 + 重打包 → Artifact `nbweather-unlock`

## 为什么不用静态 patch
静态 patch isActive/hasActiveSuperEntitlement 后真机无效，因为：
- `_superEntitlement` / `_singleAppEntitlements` 无购买时为空 → 判定被 nil 短路
- 皮肤走独立数据路径 `SkinReceipt` + `canWearSkins` + `canWear`

## 关键常量
- suite: `group.com.andyworks.weather`
- key: `simple-weather-appstate`
- SkinReceipt: `{productIdentifier:String, purchaseDate:Date}`
- 皮肤字段: skinAndy/skinOpal/skinPresstube/skinChroma/skinMonster/skinKarat/skinCedar
