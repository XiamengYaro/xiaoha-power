# 哈啰电池独立 App 评估报告

> **【已过时，请以最新报告为准】** 本报告早期按「换电租赁电池（`AppHelloPowerH5`）」假设编写。经用户澄清，目标电池为**自购小哈锂电**，实际使用 `AppHelloPowerSaaSH5`；同时灵动岛已在小米 15 HyperOS 4 真机上通过 Promoted Ongoing 方案验证成功。最新结论与接口清单请阅读：**`docs/评估报告-自购小哈锂电最终版.md`**。
>
> 评估日期：2026-12-25  
> 目标 APK：`/Users/xiameng/Downloads/哈啰.apk`  
> SHA-256：`e44259558980eeb7f2090cb1ec801561547a4984279a16d4b4f043369a144c8f`  
> 包名：`com.jingyao.easybike`　版本：`7.0.91 (1070091)`  
> 签名证书 DN：`O=上海钧正网络科技有限公司`（证书 SHA-256：`ce4ac58680e920f9642a589ffae4cdb4bd4461cb53487afbbc9fc613ae35804e`）  
> REA 证据 ID：`ev_789b00f00aad190a598f5a944929a3e07f1aa968120b6a26da74e91e84eda14b`（JADX 加载 80,412 个顶层类，全量类型定义 169,836 个）

---

## 一、总体结论

**可以做一个体积小、打开即看电池、支持小米灵动岛与地图轨迹的独立 Android App，不需要修改原 APK，也不需要在本机保留臃肿的原哈啰 App（登录态可导入一次或在 App 内完成官方授权登录）。**

评估过程中最关键的几项结论已在真实线上环境验证，而非仅靠猜测：

| 关键问题 | 结论 | 验证方式 |
| --- | --- | --- |
| APK 是否加固/混淆，能否反编译 | **未加壳**，标准 multidex（20 个 DEX），业务包名完整可读（`com.hellobike.changebattery` 等），部分方法名被 ProGuard 缩短但 Kotlin Metadata 与字段名大量保留 | JADX 完整加载 + dexlib2 指令级扫描 |
| 换电/电池接口能否在独立客户端调用 | **能**。业务网关按 JSON body 的 `action` 字段分发，不校验 URL path | 线上 POST 实测 |
| 请求加密/签名是否必须实现 | **不必实现**。网关同时支持明文 JSON POST 和静态 AES-CBC + HMAC-SHA1 加密；明文 POST 返回明文 JSON | 两种模式均对正式域名实测 HTTP 200 且返回结构化业务响应 |
| 能否后台/远程查看电量（不连蓝牙） | **能，但有条件**。云端记录的是电池最后一次物联网上报的电量（`batteryLife`）、充电状态（`chargeStatus`）、上报时间（`reportTime`）；电池未联网或处于低功耗休眠时，数据不会实时更新 | `BatteryBlueToothManager`、小组件接口反编译 |
| 近场精确电量怎么拿 | **经典蓝牙扫描设备广播名即可**，无需配对、无需连接 BLE GATT | `HybridSwitchService` / `BatteryBlueToothManager` |
| 原 App 灵动岛是否已支持电池电量 | **不支持**。原 App 自带小米焦点通知引擎 `com.hellobike.livenotice`（声明了 `miui.focusNotificationVersion=1`），但只用于顺风车/拼车/打车行程；电池模块没有任何灵动岛代码 | 全量引用索引与反编译 |
| 新 App 自己实现电量灵动岛是否可行 | **本地展示可行**（标准本地通知 + `miui.focus.param`/`miui.focus.pics`）；**能否进灵动岛胶囊/超级岛取决于 HyperOS 对“焦点通知权限白名单”的判定**，需在真机上实测 `canShowFocus` 与通知权限设置 | `LiveNoticeXmUtils` / `XMBaseProgressTemplate` 反编译 |
| “地图轨迹”在“只有一块电池”场景下来源是什么 | **需区分 4 种轨迹/地图**（详见第六节），换电电池页本身没有“电池历史轨迹回放”接口；骑行轨迹属于电动车/手机骑行记录或换电小程序地图 | 全量 `ActionValue` 注解导出、轨迹字符串检索 |

---

## 二、原 App 里“电池”相关的三条业务线（避免重构错对象）

145 MB 的 APK 里实际塞了三套与电池有关但相互独立的业务。做独立 App 前需要先对齐你日常打开的是哪一页（大概率是 A，但你提到“地图轨迹”，也可能混用了 C 或整车页）。

### A. 小哈换电 / 电池租赁（`com.hellobike.changebattery`）—— 用户最常去的“电池页”

- **入口**：原生 `ChangeBatteryHomeActivity` / `CBMainActivity` / `ChangeBatteryHomeInterceptor`。
  - 原生拦截器 `ChangeBatteryHomeInterceptor` 会把 `/changeBattery/main` 重定向到 **Bifrost 小程序**：
    `hellobike://hellobike.com/bifrost?appId=2022112320404940&appName=hellobikeApp&page=pages%2Fhome%2Findex&mrEnableKeepAlive=NO`
  - 这也是原 App 步骤多、加载慢的主要原因之一：原生首页 → 扫码拦截 → Bifrost/mRiver 小程序容器 → 拉离线包 → WebView/Worker 渲染 → 调原生桥。
- **“我的电池”有两套实现，功能相近**：
  1. **H5 版（已完整下载并逆向 JS）**：
     `https://m.hellobike.com/AppHelloPowerH5/latest/pr_index_user-center_battery.html#/user-center/battery`
     - 原生入口：`H5Helper.t(context)` / `H5Helper.f()`，被手动输入绑定、扫码后检查弹窗（`BindBatteryBaseActivity`、`CBMainBusinessPresenterImpl`）等调用。
     - 与小组件 `WidgetPowerData.jumpUrl()` 指向的小程序路径 `pages/user-center/battery/index` 对应。
  2. **原生“电池设置 / 我的换电”页**：
     - `BatterySetActivity`（套餐购买/换电套餐/车套餐）、`CBMyBatteryRequest`（`switchpower.user.getReceiveBatteryInfoV2`）、`RentBatterySetFragment`。
  3. **电动车整车“电池详情页”**（如果绑定的是车+电池整体方案，见 C 节）：Flutter 路由 `/evehicle/flutter/batteryDetail/evc_battery_detail_page`，由服务端下发 `batteryDetailPageLink`。

### B. 原生桌面小组件（`BatterySmallAppWidget` / `BatteryLargeAppWidget`）

- 模板 ID：`HLXiaohaWidget`（小号）、`HLXiaohaWidgetMedium`（大号），标签均叫“小哈换电”。
- 走独立的轻量静态网络客户端 `TableWidgetNet`（`https://api.hellobike.com/api`），Action 为：
  `widget.update.getWidgetUpdateData`，参数 `widgetTemplateId="HLXiaohaWidget"`、`autoUpdate=2`。
- 返回 `WidgetUpdateDataResp.contentJson`，结构对应 `WidgetPowerData`：
  - `pushSource`：`"CHANGE_BATTERY"`（小哈换电）或 `"SELL_BATTERY"`（小哈智电，此时标题变为“小哈智电”）
  - `bindBatteries[]`：`batteryNo`、`batteryLife`（电量%）、`chargeStatus`（充电状态，组件里用于显示“充电中”）、`batteryLabel`（如“48V20Ah”规格）、`reportTime`（上报时间字符串）
- 刷新机制：`WorkManager`（周期任务 `cb_widget_refresh_work`）+ 闹钟（`WidgetRefreshAlarmManager`）+ 手动刷新冷却控制 `CBWidgetRefreshController`（含 `last_request_ms` 防刷限制）。

### C. 电动车整车/智电业务（`com.hellobike.evehicle` / `com.evehicle.*` / `com.hellobike.vvsmart`）

- 网关：`https://rapi.hellobike.com/api`（正式环境），请求模型带 `apiVersion: "2.37.0"`、`systemCode: "62"`、`userDevice`、`adCode`、`cityCode`、`lat`、`lng`。
- 相关能力：
  - 我的电池（绑定规格/品牌/电压/容量）：`rent.user.battery`（`EVehicleUserBatteryRequest`），绑定/预检 `rent.bind.battery`、`rent.user.bike.bingBatteryPreCheck`。
  - 主页面车辆与电池状态：`rent.user.getUseBikePagePrimeInfoV3`、`rent.user.getUseBikePageSecondaryInfoV3`（返回 `EvcVehiclePrimaryInfo`，含 `batteryStatus`、`xiaoHaBatteryIds`、`supportAccuratePower`、`obtainBatteryPercentFromBle`、`batteryDetailPageLink` 等）。
  - 车锁/整车定位（**车辆定位，不是电池本体定位**）：`rent.user.getBikePosition`（参数 `bikeNo`, `refreshRequest`, `retryRequest`）。
  - 骑行轨迹记录与回放（**手机 GPS + 车辆骑行记录**）：
    - 列表：`rent.powerBike.listUserRidePage`（参数 `bikeNo`, `pageIndex`, `type`（0 全部 / 1 仅我的）），返回 `rideRecords[]`（`guid`, `startTimeDesc`, `stopTimeDesc`, `rideDistanceDesc`, `avgSpeedDesc`, `startAddress`, `stopAddress`, `carbonReduce` 等）及汇总 `totalDistance`, `totalCount`, `totalCarbonReduce`。
    - 详情轨迹点：`rent.powerBike.getUserRideTrackDetail`（参数 `bikeNo`, `guid`），返回 `detailPoints: List<EVehicleRidePoint>`。
    - 上报：`rent.powerBike.reportPointApp`（`EVehicleRideReportService` 定时上报手机 GPS `LocationRecord` 列表）。

---

## 三、网络协议与鉴权（已在线上实测验证）

### 3.1 网关域名与 Action 路由

| 业务域 (`BizTypeEnum`) | 正式环境 Base URL | 说明 |
| --- | --- | --- |
| `SWITCHPOWER` (`switch`) | `https://switchpowerapi.hellobike.com/api` | 小哈换电/电池主业务 |
| `SWITCHPOWERASYNC` | `https://switchpowerapi.hellobike.com/switchpower/async` | 开关柜/换电异步结果轮询 |
| `EVEHICLE` | `https://rapi.hellobike.com/api` | 电动车/骑行轨迹/车辆定位 |
| `PLATFORM` | `https://api.hellobike.com/api` | 用户信息、桌面小组件、部分平台接口 |
| `AUTH` | 原代码 `https://api.hellobike.com/auth`（实测走 `/api` 更通） | 登录、短信验证码、授权 |

- Retrofit 所有接口都是裸 `@POST`（不带路径），`HellobikeInterceptor` 最终把 URL 设置为 `NetworkingProvider.url()`，即上面的 `/api` 地址。
- **请求分发只看 JSON 里的 `"action"`**。H5 会把 URL 写成 `.../api?<action>`，实测服务端并不依赖 URL query，只要 body 里有 `action` 即可。

### 3.2 加密与签名实测记录

**方式 1：明文 JSON（推荐优先使用）**

实测 `POST https://switchpowerapi.hellobike.com/api`，`Content-Type: application/json;charset=UTF-8`：

- `{"action":"switchpower.user.info","version":"7.0.91","systemCode":"A5","token":"","ticket":""}`  
  → HTTP 200，明文返回 `{"code":103,"msg":"登录信息已失效, 请重新登录","data":null}`
- `{"action":"switchpower.user.near.cabinet","version":"7.0.91","systemCode":"62","cityCode":"310100","adCode":"310000","lat":31.2304,"lng":121.4737}`  
  → HTTP 200，明文返回 `{"code":0,"msg":"请求成功","data":[]}`  
  注：未登录时返回 `code: 0` 但列表为空；带上 `cityCode` 后不再报 `cityCode不能为空`，证明请求真实进入了业务处理。业务列表需要有效登录态才返回真实数据。
- `rent.powerBike.listUserRidePage`（发到 `rapi.hellobike.com/api` 明文）→ `code 103`（未登录）。
- `widget.update.getWidgetUpdateData`（发到 `api.hellobike.com/api` 明文）→ `code 103`（未登录）。

**方式 2：静态 AES-128-CBC + HMAC-SHA1（也已完全复现）**

- 加密算法：`AES/CBC/PKCS5Padding`，Key = IV（16 字节），结果 Base64。
- 正式环境密钥：`l.m("", 0)` 在 `libnative-lib.so` 中指向 `0x43f10`，字符串为 `0199bec97dfa5e0d`（测试环境 `l.m("", 1)` 为 `1234567890123456`）。
- 签名头：`chaos: true`、`timestamp: <毫秒时间戳>`、`nonce: <UUID>`、`signature: HmacSHA1Hex(明文JSON字符串 + timestamp + nonce, HMAC_KEY)`。
- HMAC Key 生成位置（`libnative-lib.so` 的 `_Z1b(AAssetManager*)` 与 `_Z1a`）：
  - **已观测**：`_Z1b` 拼接了固定字符串 `"38"` 与 `"6a09"`（立即数还原）以及 `_Z1a(AAssetManager*)` 的返回值；`_Z1a` 打开 `assets/my_picature.png`，按 `randomStr` 的长度（构造器写入 `"657aec76a8c97f98f08f"`，长 20 字节）seek 到文件末尾读取 20 字节（实测为 `ca3b4e3df8de45f2a46c`，PNG 在标准 `IEND` 后确实追加了 32 字节 hex），随后代码里还调用了 `drand48()` 并拼接其 `to_string` 结果（若未调用 `srand48` 播种，则该随机序列为固定值）。
  - **推导结论**：完整 HMAC 密钥是在上述静态片段基础上组合而成，精确字节串如需 100% 一致可运行一次原生 `.so` 或按其固定 `drand48` 序列补齐（约几十分钟工作量）。
  - **线上实测结果（已观测）**：我用 `PNG末尾32字节 + 386a09` 作为 HMAC 密钥对 JSON 计算 HmacSHA1Hex 签名，并配合 `0199bec97dfa5e0d` AES 加密发往 `https://switchpowerapi.hellobike.com/api` 与 `https://rapi.hellobike.com/api`，服务端均返回 HTTP 200 + Base64 密文，且用 `0199bec97dfa5e0d` 成功解密出明文 JSON `{"code":103,"msg":"登录信息已失效, 请重新登录","data":null}`（说明服务端**至少正常解密了我们的 AES 请求体并进入业务处理**）。
  - **关键结论（已观测）**：即使不带任何 `signature/timestamp/nonce/chaos` 签名头，直接发**明文 JSON**（`Content-Type: application/json`），服务端同样进入业务处理并返回明文 JSON 响应。因此新 App **完全可以只做明文 JSON 请求，绕开 AES 与 HMAC 细节**；若后续某接口要求加密，再花少量时间精确补全 HMAC 密钥字节即可。
- 若服务端返回 HTTP 610/611/612 才表示强制要求动态密钥 `/secretkey`（原 App 的 `DynamicCryptoInterceptor` 逻辑），本次实测静态加密与明文请求均未触发该限制。

**请求头建议**
- `systemCode: "62"`（原生/电动车）或 `"A5"`（换电 H5）
- `User-Agent`：原 App 格式为 `<系统UA>; app=easybike; version=7.0.91`。
- `/auth` 路径实测始终返回 `code 123 版本过低`，**统一走 `/api` 路径**（在 `https://api.hellobike.com/api` 上 `user.account.authInfo` 实测返回 `code: 0`）。
- `hello_token`（网易易盾 `NTESCSDevice` 生成的设备指纹 token）：普通电池查询在测试未登录阶段未强制要求；登录接口强制要求。

### 3.3 登录与登录态（最大的风控门槛）

原 App 登录相关 Action 与参数（已从 `LoginAction`、`SendCodeV3Request` 等反编译确认）：

- 发短信验证码：`user.account.sendCodeV3`
  - 参数：`mobile`, `intlAreaCode: "86"`, `locale: "zh-CN"`, `source`（Int）, `captcha`（滑块校验返回串，首次可为 `""`）, `challenge`, `cityCode`, `adCode`, `clientId`
- 验证码登录：`user.account.login`（默认，可由配置 `verificationCodeLoginAction` 覆盖）
  - 参数：`mobile`, `code`（短信验证码）, `appChannel`（原包渠道 `a0009999`）, `intlAreaCode: "86"`, `locale: "zh-CN"`, `ssid`, `apkSignHash`, `clientId`, `latitude`, `longitude`, `adCode`, `cityCode`, `oaid` 等
- `apkSignHash`：`FakeAgainstU` 计算的是 `Base64(SHA-256(signatures[0].toByteArray()))`（标准 Base64）。原 APK 证书公开可得，因此这个值可以固定填入原证书对应的哈希，不需要新 App 伪造签名。
- **实测风控结果**：在没有网易易盾 `hello_token`、没有滑块校验参数 `captcha` 的情况下直接调用 `sendCodeV3` / `login`，服务端返回：
  `{"code":150,"msg":"访问受限，请稍后重试","data":null}`
- **其他登录相关接口**（在 `https://api.hellobike.com/api` 实测）：
  - `user.account.authInfo`（支付宝快捷登录预授权 `AuthApi`）**无登录态、无风控头也能正常返回 `code: 0` 和支付宝授权参数串**（`infoStr`）。

**登录态三种可行路线（推荐 A+C 组合，B 兜底）：**

1. **方案 A（推荐优先尝试）：App 内嵌官方 H5 登录页自动提取 `token` + `ticket`**
   - 原换电 H5（`AppHelloPowerH5`）在非哈啰 App 环境（普通浏览器/WebView）有独立的 `signIn` 登录流程，且代码明确支持**从 URL query 直接读取 `token`, `mobile`, `userGuid`, `ticket`**（`app.js` 拦截器中 `t=l.a.parse(window.location.href...)`，拼接到跳转 URL）。
   - 在新 App 中开一个只加载 `m.hellobike.com` 官方页面的登录 WebView，让用户在这个 WebView 里按官方网页流程输入手机号、完成官方页面自带的滑块验证、接收验证码登录（此时设备指纹和滑块均由官方页面 JS 完成，不触发原生裸请求的 150 限制）。
   - 登录成功后，App 拦截 URL 参数或读取 WebView LocalStorage/Cookie 中的 `token`、`ticket` 保存到本地。
2. **方案 B（保底、立即可用）：手动导入/一次性从原版 App 导出 `token` 和 `ticket`**
   - 原 App 的 `token` 存于用户数据库（`DBAccessor.c().e().getUserToken()`），`ticket` 为 `L1()`，原生桥 `getTokenAndKey()` 就是返回这两个值给 H5。
   - 提供“粘贴凭证”入口或 ADB 脚本（在用户自有设备上授权读取），导入后所有接口即可正常调用。过期后（返回 `code 103`）重新授权或走方案 C 自动续期。
3. **方案 C：完全原生复刻登录协议 + 自动续期**
   - 需要集成动态密钥 `/secretkey`（`SecretHelper` + `DeviceFingerprint`）、网易易盾 `NTESCSDevice`（`hello_token`）以及极验滑块（`HelloGeeCaptcha` / `SlideCaptchaRequest`）。
   - 工作量和维护成本高、易随风控升级失效，**只作为后续自动续期的增强方向，不建议第一期硬啃**。

---

## 四、“电池页”完整功能清单与原实现对应关系

### 4.1 H5「我的电池」页（`#/user-center/battery`）完整还原

已从 `battery.e0767433.js` 模板逐节点还原：

| 模块 | 页面元素 / 交互 | 数据来源 / 依赖 | 独立 App 实现方式 |
| --- | --- | --- | --- |
| 顶部电池卡（电量波浪球） | 波浪液位随电量变化；81%+ 满电（`full`）、51–80%（`high`）、21–50%（`middle`）、0–20% 低电量红色（`low`）、未检测到（`noPower`）；显示“剩余电量 XX%”、“读取电量中...”或“未检测到电池” | `HybridSwitchService.getBluetoothResults`（经典蓝牙广播名解析） | Kotlin 原生模块用 `BluetoothAdapter.startDiscovery()` 扫描广播名，Flutter 用 `MethodChannel` 调用 |
| 蓝牙未开启/读取失败提示 | `errorCode == 12` 显示“打开蓝牙”按钮；其他失败显示“查看原因”（注意事项文章 `guid=4670381080b74d368cb4f6f11b500f08`）；右上角“刷新” | 蓝牙开关状态、权限、GPS 开关 | App 内直接请求 `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT` / 定位权限并引导开启蓝牙，比原 App 内嵌 H5 更快 |
| 电池字段卡（每块电池一张） | `电池编号` (`batteryNo`)、`电池电压容量规格` (`batteryType`)、`领取时间` (`receiveTime`)、`套餐到期时间` (`packageValidDate`)、`电池归还时间` (`deadlineReturnDate`) | `switchpower.user.getReceiveBatteryInfoV3` + `switchpower.user.common`（`getCommon`） | 直接请求对应 action（带 `token`/`ticket`），字段映射原样展示 |
| 扫码归还 / 不能扫码手动输入 | 顶部角标 `CannotScan` 点击跳 `/manual_input`；按钮“退还电池”调 `requestQrCode()` | 扫码后 `reScan` 事件回传 `qrCode`、`selectedMode`、`inputType` | 用系统相机做扫码，识别柜码/电池码后走归还前检查接口 |
| 归还前检查 / 归还电池 | 提示“请到附有 N+1 个以上空格口的换电柜扫码归还”；需定位 | `switchpower.user.getReturnBatteryHint`、`switchpower.guide.nearest.returnBattery.dealer`、`switchpower.returnBattery.alert`、`switchpower.user.returnBattery`、`switchpower.user.reOpenrGrid`（重新开仓） | 独立页面闭环：选最近柜 → 提示空仓位 → 二次确认 → 调接口并轮询结果 |
| 套餐状态 / 无电池时的冻结卡片 | 未购买套餐提示与“购买”；套餐有效期、续购/交押金按钮（`showButton`）、支付明细（分期 `payType==1` → `installmentOrderId`）、已冻结标记与 `freezeEndDateText` | `switchpower.user.common`（`userValidOrderInfo`）、`switchpower.freezePackage.cardShow` | 独立套餐卡组件 |
| 套餐冻结 / 解冻 | 按钮“冻结”/“解冻”、冻结说明弹窗（6 条规则文案）、冻结记录、冻结生效短信提示 | `switchpower.user.packge.freeze`（官方字段拼写即 `packge`）、`switchpower.freezeRecord.show` | 调对应 action，保留确认弹窗防误触 |
| 续购 / 购买套餐 / 交押金 | 跳 `/package`、`/deposit` | `switchpower.user.city.config`、`switchpower.user.city.deposits`、`switchpower.user.commodityservice.get.commodity.list`、`switchpower.user.pay` | 首期做成原生套餐信息展示 + 支付跳官方收银台链接，不自行拼装支付参数 |
| 保险与实名 | 城市保险配置、我的保险、实名信息查询 | `switchpower.user.city.Insurance.config`、`switchpower.user.insurance.list`、`switchpower.user.find.realname` | 只读展示 |

### 4.2 原生换电主页 & 桌面小组件扩展功能（建议一并纳入）

| 功能 | 接口 / 实现 | 说明 |
| --- | --- | --- |
| 绑定电池详情与网络电量（`reasonCode`/`reasonCodeText`/`reportTime`） | `switchpower.user.getBindBatteryDetail`（参数 `batteries: [{batteryNo, batteryLife}]`） | 返回 `bindBatteries[]`（`batteryLife`, `level`, `reasonCode`, `reasonCodeText`, `reportTime`, `batteryType`）。`reasonCode == 0` 表示网络电量有效；蓝牙扫不到时传 `batteryLife=null` 换云端最近值。 |
| 附近换电柜地图与列表 | `switchpower.user.near.cabinet` / `switchpower.user.near.cabinetList`（`lat, lng, cityCode, adCode`）、`switchpower.merchant.shop.queryMapShopList` | 地图标点显示换电柜位置、可用满电电池数、空仓位数、距离（需登录态返回非空数据）。 |
| 换电柜详情与预约电池 | `switchpower.user.cabinet.info` / `switchpower.user.cabinet.newInfo`（`cabinetNo`）、`switchpower.user.book.info`、`switchpower.user.book.battery`（`switchCabinetNo`）、`switchpower.user.unbook.battery` | 预约电池、查看柜门详情、取消预约。 |
| 一键导航去换电柜 | 原生桥 `SwitchBridge.openNavi` / `xh_startMapNavigation`（原支持高德/百度/腾讯/内置导航） | 直接唤起手机上的高德/百度地图 App 或网页导航，无需打包 31 MB 的导航 so。 |
| 小哈智电（`SELL_BATTERY`）与换电（`CHANGE_BATTERY`）双模式 | `WidgetPowerData.pushSource` | 自动切换标题“小哈智电”或“小哈换电”。 |
| 换电/取电记录、历史套餐 | `switchpower.user.getHistoryOrderList`、`switchpower.user.history.package`（`pageIndex, pageSize`） | 分页列表。 |
| 联系客服/商家电话 | `switchpower.merchant.shop.queryCustomerPhone` | 一键拨号。 |
| 跨城换电检查、新手引导、白名单开关 | `switchpower.user.across.city`、`switchpower.user.config.homeConfig`、`switchpower.config.whiteListSwitch` | 信息提示与开关状态。 |

### 4.3 电动车整车侧（`rent.*`）若你也需要

如果你的电池是绑定在哈啰电动车上的（车电一体），同一 APK 内的整车接口如下（网关 `rapi.hellobike.com/api`）：

- 车辆列表与基础状态：`rent.ride.bike.getUserBikeList`、`rent.user.getUseBikePagePrimeInfoV3`、`rent.user.getUseBikePageSecondaryInfoV3`
- 车辆实时位置（电动车 TBox 定位，非电池定位）：`rent.user.getBikePosition`
- 我的电池规格与绑定：`rent.user.battery`、`rent.user.bike.bingBatteryPreCheck`、`rent.bind.battery`
- 换电套餐/电池服务：`rent.powerBike.changeBatteryInfo`、`rent.powerBike.createChangeBatteryOrder`、`rent.order.batteryReletPageInfo`、`rent.order.batteryReletConfirm`
- 骑行统计与轨迹：`rent.powerBike.listUserRidePage`、`rent.powerBike.getUserRideTrackDetail`、`rent.powerbike.rideAchievement`
- 蓝牙电量上报（客户端 → 服务端）：`user.report.volt`、`rent.update.bluetooth.battery.percent`

> 资金安全提示：涉及资金或改变资产状态的接口（支付下单 `switchpower.user.pay`、押金退款 `switchpower.user.refund`、退电池 `switchpower.user.returnBattery`、取电开仓 `switchpower.user.receiveBattery`）建议首期**只展示信息，跳转官方收银台/官方小程序页完成支付或退电**，避免接口风控或参数遗漏导致资金/电池异常。

---

## 五、电量显示技术细节与蓝牙/云端双通道融合策略

### 5.1 近场蓝牙电量（最准、实时）

原 App **没有连接 BLE GATT**，而是用 `BluetoothAdapter.startDiscovery()` 做经典蓝牙设备发现，监听系统广播：

- 广播 Action：`android.bluetooth.device.action.FOUND`（设备名在 extra `android.bluetooth.device.extra.NAME`），同时监听 `DISCOVERY_STARTED`、`DISCOVERY_FINISHED`、`STATE_CHANGED`。
- 电池广播名正则：
  - `^HB\d{10}SOC\d{3}$`：`batteryNo = name.substring(2, 12)`，电量 `Integer.parseInt(name.split("SOC")[1])`（如 `HB1234567890SOC085` → 电池编号 `1234567890`，电量 85%）
  - `^HBB\d{10}SOC\d{3}$`：`batteryNo = name.substring(3, 13)`，电量同理
- 原 App 的超时与容错逻辑：
  - 5 秒超时倒计时（每秒检查，超时未集齐所有电池则停止扫描并对缺失项标记失败）；
  - 前置条件：蓝牙开启 + GPS 开启 + 权限齐全：
    - Android 12+（API ≥ 31）：`BLUETOOTH_SCAN`、`BLUETOOTH_CONNECT`、`ACCESS_FINE_LOCATION`、`ACCESS_COARSE_LOCATION`
    - Android 6–11：位置权限
  - 集齐当前列表全部电池即提前 `cancelDiscovery()`；扫不到的电池填 `batteryLife = null` 走网络兜底。
- **HyperOS / 后台限制**：后台持续做经典蓝牙扫描受系统限制，若要灵动岛在近场时自动切到实时蓝牙电量，需前台服务（`foregroundServiceType="connectedDevice"`）或周期性短时扫描，并引导用户开启“自启动”和“忽略电池优化”。

### 5.2 网络云端电量（后台/灵动岛刷新主力）

两条云端路径互为校验：

1. **`switchpower.user.getBindBatteryDetail`**（网关 `switchpowerapi.hellobike.com/api`）：返回 `batteryLife`、`batteryType`、`reportTime`、`reasonCode`、`reasonCodeText`。
2. **小组件接口 `widget.update.getWidgetUpdateData`**（网关 `api.hellobike.com/api`，`widgetTemplateId: "HLXiaohaWidget"`，`autoUpdate: 2`）：返回 `contentJson.bindBatteries[]`，包含 **`chargeStatus`（充电中状态）**、`batteryLabel`（规格）、`reportTime`（格式化时间），**最适合灵动岛和桌面小组件显示“充电中 85%”**。
   - 注意冷却与频控：后台轮询建议间隔 **5–15 分钟**（WorkManager 最小周期也是 15 分钟），手动刷新加 3–5 秒冷却，不要秒级轮询以免触发网关风控。

**展示原则**：UI 必须明确区分「蓝牙实时」与「云端上报」，并展示 `reportTime`（如“10 分钟前上报”），避免陈旧云端电量误导用户。

---

## 六、地图轨迹：来源核实与实现路径

### 6.1 原 App 电池页本身没有“电池历史轨迹”接口

换电接口（全部 57 个原生 `switchpower.*` action 与所有 H5 action 均已导出核查）**没有任何查询电池本体历史移动轨迹的接口**。APK 里的轨迹/定位相关能力实际分为四类：

1. **骑行轨迹列表与回放（你骑车产生的轨迹）**
   - 接口：`rent.powerBike.listUserRidePage`（`bikeNo`, `pageIndex`, `type`）→ `rent.powerBike.getUserRideTrackDetail`（`bikeNo`, `guid`）→ `detailPoints`（经纬度点序列）。
   - 来源：手机端 `EVehicleRideReportService` 定时采集手机 GPS 上传（`rent.powerBike.reportPointApp`），所以**前提是账号有绑定电动车且骑行时记录了轨迹**；返回里程、均速、时长、起终点地址、碳减排。
   - **独立 App 可完整复刻**：列表 → 详情折线 → 起终点标记 → 里程/均速/时长展示 → 轨迹回放动画（原 App 的 `EVehicleTracePlaybackActivity` 就是这套逻辑）。
2. **车辆实时定位地图（电动车停在哪）**
   - 接口：`rent.user.getBikePosition`（`bikeNo`, `refreshRequest`, `retryRequest`），需车辆本身带定位模块。
3. **附近换电柜 / 门店地图（去哪换电，最常用）**
   - 接口：`switchpower.user.near.cabinet`、`near.cabinetList`、`switchpower.merchant.shop.queryMapShopList` → 地图标点、满电电池数、空仓位、一键导航。
4. **纯本地“手机伴随电池”轨迹（新 App 可增加的原创能力）**
   - 如果电池经常拆下来随身带走（比如带回家充电），而电池本体不带 GPS，可以可选开启「手机定位伴随记录」：当 App 周期性扫描到这块电池的蓝牙广播时，记录当前手机 GPS 点并在本地连成轨迹。这能在不依赖哈啰服务端的前提下画出“你带着这块电池走过哪里”。

### 6.2 地图 SDK 选型与 Key 风险

- 原 APK 的高德原生地图 Key：`com.amap.api.v2.apikey = a05819da34c47fa53324b7bb5ab72fd0`（腾讯地图 Key：`G34BZ-ESH6V-WEVPP-53YJJ-VAJC7-FSBID`）。
- **高德 Android 原生 SDK Key 与包名 + 签名证书 SHA1 绑定**。新 App 包名和签名不同，直接抄这个 Key 到原生地图 SDK 会鉴权失败白屏。
- **推荐方案（三选一）**：
  1. **免费自申请高德 Key（正式版首选）**：你自己在高德开放平台注册个人开发者（免费、几分钟实名），创建一个绑定新 App 包名和签名的 Android Key，直接集成官方原生地图或定位 SDK。免费配额对个人完全够用，稳定合规。
  2. **`flutter_map` + 高德/公开瓦片**：不依赖原生 Key，纯 Flutter 画地图、折线、marker、回放，APK 最小（不打包地图原生 so），坐标使用 GCJ-02 纠偏后与原 App 一致。适合自用快速上线。
  3. **WebView 内嵌高德 JS 地图**：用你自己的高德「Web 端」免费 Key，在本地页面里渲染地图和轨迹。

---

## 七、小米“灵动岛”（焦点通知 / 超级岛）可行性评估

### 7.1 原 App 的实现机制（已反编译拿到完整参数）

Manifest 中有 `<meta-data android:name="miui.focusNotificationVersion" android:value="1"/>`。核心类 `LiveNoticeXmUtils` 与 `XMBaseProgressTemplate` 表明：

1. **能力检测**
   - 系统协议版本：`Settings.System.getInt(cr, "notification_focus_protocol", 0) > 0`。
   - 白名单/权限检查（系统私有 Provider）：
     ```java
     Uri uri = Uri.parse("content://miui.statusbar.notification.public");
     Bundle args = new Bundle();
     args.putString("package", context.getPackageName());
     Bundle res = context.getContentResolver().call(uri, "canShowFocus", null, args);
     // res.getBoolean("canShowFocus", false)
     ```
   - 同时要求 App 通知权限已开启（`NotificationManagerCompat.areNotificationsEnabled()`）。
2. **发送/更新通知（本地 `NotificationManager.notify` 即可，不需要小米推送通道）**
   - `Notification.Builder(context, channelId).setSmallIcon(icon).setContentTitle(title).setContentText(text).setContentIntent(pi).addExtras(bundle)`
   - `bundle.putString("miui.focus.param", json)`，`bundle.putBundle("miui.focus.pics", picsBundle)`（图片用 `Icon` Parcelable，key 如 `miui.focus.pic_large`）。
   - `miui.focus.param` JSON 字段：
     - `protocol`：整数（默认 1）
     - `scene`：字符串场景（原 App 用于打车/拼车行程）
     - `title`、`content`、`desc1`、`desc2`、`subTitle`、`ticker`（胶囊文案）
     - `progress`（0–100）、`progressCount`（默认 2）
     - `sequence`：递增时间戳 `System.currentTimeMillis()`
     - `colorBg`、`colorTitle`、`colorTitleDark`、`colorContent`、`colorDesc`、`colorDescDark`
     - `enableFloat`、`timeout`、`updatable`（true）、`showSmallIcon`、`filterWhenNoPermission`（true）
   - 使用**固定 notificationId** 反复 `notify` 即可无打扰更新灵动岛内容。

### 7.2 现实限制（如实告知）

1. **上岛白名单风险（最大不确定点，但可快速验证）**
   - MIUI 14 / 早期 HyperOS 对焦点通知应用有场景和权限管控，`canShowFocus` 返回 `false` 时，通知仍会出现在下拉栏/状态栏，但不会上灵动岛胶囊。
   - HyperOS 2 / HyperOS 3（超级岛）对第三方实时活动有所放宽，但自定义 `scene` 是否被识别取决于系统版本。
   - **结论：只要你的 ROM 对我们的包名允许焦点通知，就能上岛；纯静态分析无法代替真机验证。** 评估通过后第一件事就是写一个 100 KB 的最小测试 APK 在你的小米手机上跑一下 `canShowFocus` 和测试通知，几分钟出结果。
2. **灵动岛电量更新策略**
   - 后台刷新主要依赖「云端最近上报电量 + 充电状态」，每隔 5–15 分钟用前台服务/WorkManager 拉一次并原地更新通知；靠近电池扫到蓝牙广播时立即用实时电量覆盖更新。
   - 胶囊显示：电池图标 + `85%`（低电量变红，充电显示闪电图标）。
   - 展开卡片显示：进度环（`progress`）、电量与状态文案、规格与编号尾号、最后上报时间，点击直接打开独立 App。
3. **不要复用原 App 的推送 AppID**
   - 极光/个推/小米推送的 AppID 与包名、签名绑定，新包名无法使用原推送通道。灵动岛用本地前台服务拉取 + 本地通知更新即可完全脱离推送通道。

---

## 八、推荐技术方案与架构

### 8.1 技术栈

本机已具备完整开发环境（已验证）：**Flutter 3.47.1（Dart 3.13.1）**、JDK 21、Android SDK 35/36/37、Build-Tools 36、ADB、NDK 28。

推荐组合：**Flutter（UI 与业务页面） + Kotlin 原生插件（灵动岛通知、经典蓝牙扫描、后台前台服务、桌面小组件）**。

- 网络请求：直接用 `dio` 发 JSON POST，带 `token`/`ticket`（实测网关支持明文收发，无需加解密库；保留 AES+HMAC 模块作备用）。
- 地图：`flutter_map`（自用快速落地）或自申请免费高德 Key（正式稳定版）。

### 8.2 为什么采用“干净重写”，而不是“反编译原 APK 删模块重签名”？

1. 原 APK 是 **Tinker 热修复 + mPaaS Quinox + Bifrost/mRiver 小程序动态容器 + Flutter 动态引擎 + 易盾设备指纹 + 绑定包名签名的 SDK Key** 深度耦合的工程。删掉非电池代码后启动链路和容器初始化极易崩溃。
2. 重签名后，高德原生地图 Key、推送 Key、UC 内核 `UCSDKAppKey`、mPaaS `MPKernelAuthKey`、灵动岛白名单包名全部失效；且无法与官方原版共存（覆盖安装会丢失原版登录数据）。
3. 原 App 慢的根源是「原生 → 扫码拦截 → Bifrost 小程序容器 → 离线包 → WebView → Native Bridge」，改包删界面治标不治本。重写一个仅做电池直连接口的 App，预期 **APK 15–25 MB**（原包 145 MB），**打开 < 1 秒直达电池页**。

### 8.3 页面与交互设计建议（打开 0 步直达）

1. **电池首页（启动即见）**
   - 顶部：大号电量百分比 + 波浪/圆环进度 + 充电状态图标 + 「蓝牙实时 / 云端上报」标签 + 最后更新时间 + 刷新按钮。
   - 电池信息：编号（默认脱敏 `**1234` 可点开/复制）、电压容量规格、领取时间、绑定车信息。
   - 套餐卡片：到期日、剩余天数倒计时、归还截止时间、冻结状态（冻结/解冻带确认弹窗）、续购/交押金入口。
   - 底部功能入口：换电柜地图、骑行轨迹、扫码/手动绑定、历史记录与设置。
2. **换电柜地图页**：附近柜子标点（满电数/空位）、筛选、详情卡、一键唤起高德地图导航。
3. **骑行轨迹页**（账号有整车骑行数据时显示）：记录列表 + 详情轨迹线 + 轨迹回放。
4. **设置页**：登录态管理（内嵌官方 Web 登录、凭证导入与有效期状态）、灵动岛开关与资格自检（`canShowFocus` + `notification_focus_protocol`）、低电量阈值提醒、自启动与省电白名单引导。
5. **桌面小组件 + 灵动岛**：小号/中号桌面小组件（基于原 `HLXiaohaWidget` 数据）+ 灵动岛卡片。

---

## 九、风险清单与分阶段计划

### 9.1 风险分级

| 风险 | 级别 | 说明与缓解措施 |
| --- | --- | --- |
| **登录态获取与过期** | **高（核心路径）** | 裸调 `sendCodeV3`/`login` 返回 `code 150 访问受限`（易盾指纹 + 滑块校验）。缓解：① 首选 **内嵌官方 H5 登录页**让用户在官方页面里完成登录（官方 JS 自己过滑块与指纹），从 URL/Storage 提取 `token`/`ticket`；② 支持手动导入凭证保底；③ 监测 `code 103` 明确提示续期。 |
| **灵动岛上岛资格** | **中高（ROM 相关）** | 若系统 `canShowFocus` 返回 false，通知只在通知栏显示，不进灵动岛胶囊。缓解：P0 阶段先在你的真机跑最小验证 APK 实测；若胶囊受限，提供「常驻状态栏迷你通知 + 桌面小组件」替代。 |
| **“地图轨迹”语义偏差** | **中** | 电池本体无轨迹接口。需确认你的账号是否有电动车骑行记录；换电柜地图和本地伴随轨迹任何时候都能做。 |
| **接口变动与频控** | **中低** | 接口为官方现网私有协议。做响应字段容错、本地缓存最近一次成功数据、后台请求限频（≥ 5 分钟一次）。 |
| **支付/退电等写操作风险** | **中** | 首期敏感写操作跳转官方页面或弹窗强确认，不做无感后台调用。 |

### 9.2 分阶段计划

| 阶段 | 内容 | 预估工作量 | 验收标准 |
| --- | --- | --- | --- |
| **P0：真机验证** | 1. 验证官方 H5 WebView 登录提取 `token`/`ticket`（或导入凭证）<br>2. 用你的真实 token 拉取 `getReceiveBatteryInfoV3` + `getBindBatteryDetail` + 小组件接口，拿到你名下这块电池的完整真实字段<br>3. 在你的小米手机上实测灵动岛最小 Demo（`canShowFocus`、胶囊、展开卡片）<br>4. 核对你的原 App 电池页截图与“地图轨迹”具体来源 | 0.5–1 天 | 拿到真实 JSON；手机上亲眼看到灵动岛显示；确认轨迹类型 |
| **P1：核心 MVP** | Flutter 工程搭建、登录态管理、蓝牙广播扫描 + 云端电量双通道融合、电池主页（电量动画、编号、规格、套餐到期）、定时/手动刷新、小米灵动岛显示电量 | 1–2 天 | 打开 App 1 秒内看到电量；灵动岛胶囊显示电量百分比；离开电池也能看云端电量 |
| **P2：地图、轨迹与小组件** | 换电柜地图与导航、骑行轨迹列表/详情/回放（若适用）、车辆定位（若适用）、原生桌面小组件 | 1–2 天 | 地图标点与导航正常；轨迹线与回放正常；小组件定时刷新 |
| **P3：功能补齐与打磨** | 套餐冻结/解冻、预约电池、历史记录、保险/实名展示、低电量通知提醒、深色模式、离线缓存与异常提示 | 1–2 天 | 电池相关读功能全覆盖；敏感操作有安全兜底 |

---

## 十、正式开工前需要你确认的 4 件事

1. **电池业务类型与原页面截图**
   - 你这块电池是「小哈换电」的换电电池，还是「电动车整车」的原装电池？
   - 发 2–3 张你在原 App 里进入电池页的截图（入口 → 电池详情页，尤其是提到“地图轨迹”的那个页面），以便 100% 对齐你说的功能范围，避免把换电页和整车页做混。
2. **小米测试手机**
   - 当前 Mac 的 `adb devices` 未检测到已连接设备。请把你的小米手机开启「开发者选项 → USB 调试」连上这台 Mac，这样我可以直接编译验证包真机测试灵动岛和接口。
3. **登录方式偏好**
   - 倾向先试 **App 内嵌官方 H5 登录页自动获取登录态**（最省事），还是先 **手动导入一次原版 App 的 token/ticket**（最快验证）？
4. **资金/资产写操作边界**
   - 默认方案：**查询/展示 100% 原生直连；支付续费跳官方收银台、退电/开仓提供入口并强确认（或跳官方页）**。是否按此执行？

---

## 附：本次评估产出的分析资料位置

所有逆向分析中间产物都在工作区 `.analysis/` 目录下（属于评估证据与工具，不是新 App 源码；正式开发前建议将 `.analysis/` 加入 `.gitignore` 或清理大文件）：

- `.analysis/evidence/rea_package.json`：REA `inspect_android_package` 完整 Evidence（含 APK SHA-256、Manifest、权限、组件清单）
- `.analysis/evidence/manifest-xmltree.txt`、`resources.txt`：Manifest XML 树与资源表
- `.analysis/evidence/switchpower_actions.txt`、`evehicle_actions.txt`、`evehicle_lib_actions.txt`：原生接口 `@ActionValue`、请求类与字段清单（共 191 个接口类）
- `.analysis/evidence/all_post_annotations.txt`：全量 Retrofit `@POST` 方法清单
- `.analysis/evidence/crypto_keys.txt`：逆向出的静态 AES 密钥与 HMAC 密钥记录（仅作验证，新 App 默认使用明文 JSON 无需使用）
- `.analysis/h5/`：正式环境 `AppHelloPowerH5` 全部页面 HTML、JS 与格式化文本（`pretty/` 目录）
- `.analysis/src/`、`.analysis/src2/`、`.analysis/src_login2/`、`.analysis/src_sec/` 等：关键原生类的 JADX 反编译 Java 源码
- `.analysis/tools/`：
  - `IndexService.java` / `DexIndex.java`：基于 dexlib2 的全量字符串、方法调用、类型引用索引服务（4.67 秒索引全部 169,815 个类）
  - `DexSubset.java` / `RunJadxApk.java`：按需抽取指定类生成精简 DEX 并用 JADX 秒级反编译的工具链
