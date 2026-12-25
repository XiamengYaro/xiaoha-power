<div align="center">

# 小哈锂电 (xiaoha-power)

[![Stars](https://img.shields.io/github/stars/XiamengYaro/xiaoha-power?style=for-the-badge&logo=data:image/svg%2bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZlcnNpb249IjEiIHdpZHRoPSIxNiIgaGVpZ2h0PSIxNiI+PHBhdGggZD0iTTggLjI1YS43NS43NSAwIDAgMSAuNjczLjQxOGwxLjg4MiAzLjgxNSA0LjIxLjYxMmEuNzUuNzUgMCAwIDEgLjQxNiAxLjI3OWwtMy4wNDYgMi45Ny43MTkgNC4xOTJhLjc1MS43NTEgMCAwIDEtMS4wODguNzkxTDggMTIuMzQ3bC0zLjc2NiAxLjk4YS43NS43NSAwIDAgMS0xLjA4OC0uNzlsLjcyLTQuMTk0TC44MTggNi4zNzRhLjc1Ljc1IDAgMCAxIC40MTYtMS4yOGw0LjIxLS42MTFMNy4zMjcuNjY4QS43NS43NSAwIDAgMSA4IC4yNVoiIGZpbGw9IiNlYWM1NGYiLz48L3N2Zz4=&logoSize=auto&label=stars&labelColor=444444&color=eac54f)](https://github.com/XiamengYaro/xiaoha-power/)
![GitHub Release](https://img.shields.io/github/v/release/XiamengYaro/xiaoha-power?label=release&logo=github&style=for-the-badge)
[![Issues](https://img.shields.io/github/issues/XiamengYaro/xiaoha-power?style=for-the-badge&label=issues&labelColor=444444&color=1F883D&logo=github)](https://github.com/XiamengYaro/xiaoha-power/issues)
[![Pull requests](https://img.shields.io/github/issues-pr/XiamengYaro/xiaoha-power?style=for-the-badge&label=pull%20requests&labelColor=444444&color=1F883D&logo=github)](https://github.com/XiamengYaro/xiaoha-power/pulls)
![GitHub Downloads (all assets, all releases)](https://img.shields.io/github/downloads/XiamengYaro/xiaoha-power/total?style=for-the-badge)
![Platform](https://img.shields.io/badge/Android-arm64-34C759?style=for-the-badge&labelColor=444444)

[最新版本下载](https://github.com/XiamengYaro/xiaoha-power/releases/latest) |
[提交问题](https://github.com/XiamengYaro/xiaoha-power/issues/new/choose)

</div>

小哈锂电（`xiaoha-power`）是面向**自购小哈锂电池**（非换电租赁）重构的轻量独立 Android 客户端（包名 `com.xiaoha.power`，源码位于 `app/`，基于 Flutter + Kotlin 原生桥）。打开即显示当前电池电量，**平时和充电时均支持小米灵动岛显示电量**。

> **独立客户端声明**：本项目为个人独立开发的第三方工具，**与哈啰出行 / 小哈官方无关联**。所有登录凭证仅保存在本机，不会上传至任何第三方服务器。

## 核心功能与特性

- **小米灵动岛与后台保活**
  - **平时与充电双态**：平时常驻显示「电量 XX%」，充电时自动切换为「充电 XX%」；展开卡片显示型号、健康度、剩余容量、位置与进度条，点击跳回 App。
  - **可配置策略**：支持独立开关、平时/充电刷新间隔（滑块实时调节）、低电量提醒与阈值、低性能模式（关闭底栏液态玻璃特效）以及自启动/电池优化白名单跳转。
- **电池数据与实时状态**
  - **首页总览**：电量环、充电状态、上报时间、电池型号、编号、健康度、剩余容量、循环次数、唤醒状态、预估续航、能耗、累计里程与异常预警信息。
  - **四大详情页签**：电池 / 状态（总压、电流、MOS/环境/T1/T2 温度、单体电压柱状图与压差/高低压高亮）/ 参数（BMS 保护参数）/ 控制（充电限流、充放电 MOS，均需唤醒与输入确认文字的强确认弹窗）。
- **高德地图与轨迹寻电**
  - **历史轨迹**：高德矢量底图 + 轨迹折线与点位、官方时长档位（2/4/8 小时）、最后上报时间与超 24 小时提示、点击点位查询地址。
  - **寻电功能**：支持响铃寻电（确认弹窗 + 防连点 + 状态轮询）与调起高德 App / 网页导航寻电。
- **检测报告、价值评估与账号**
  - **检测报告**：「立即检测」生成新报告与「历史检测」原生列表，详情页展示总分、五维评分、电池档案、安全故障项以及电压/电流/温度-SOC 曲线。
  - **价值评估与售后**：原生展示预估回收价值、原价与检测费；预约回收、寄回管理、解绑、回收订单支持内嵌官方页面或外部浏览器打开。
  - **登录与多电池**：内置官方 `AppAuthH5` 登录页自动提取 `h5_auth_userInfo_pro` Cookie 中的凭证并同步原生层；支持手动粘贴凭证、切换账号下多块已购电池及手动指定电池编号。
- **兼容性说明**
  - 云端数据（电量、状态、参数、轨迹、报告、灵动岛）按后端返回字段动态解析，无硬编码型号或电压/容量，**同一套哈啰/小哈锂电云端体系的电池均可直接使用**。
  - 蓝牙近场精确电量扫描（`BtScanner.kt`）当前匹配 `HB` / `HBB + 电池编号 + SOC` 命名规则，其他广播命名格式的型号将回退使用云端电量。

## 平台支持

| 平台 | 系统 / 架构 | 支持情况 | 环境要求 / 说明 |
|---|---|---|---|
| Android | 小米 HyperOS / Android 17 (arm64) | ✓ 完整支持 | 已在小米 15（`dada`）实机验证灵动岛与全部云端功能 |
| Android | 其他 Android 设备 (arm64) | △ 理论能跑，酌情支持 | 云端功能正常；灵动岛依赖系统对 Promoted Ongoing / 实时活动的支持 |
| iOS / 桌面端 | / | ✗ 不支持 | 当前仅维护 Android 端 |

**✓ 完整支持**：会尽量提供支持并持续修复兼容性问题，请先确保使用最新版本。

**△ 理论能跑，酌情支持**：通常可以运行，但无法保证所有系统级特性（如灵动岛）正常。

**✗ 不支持**：当前未提供构建或适配。

## 构建与测试

```bash
cd app
flutter pub get

# 运行静态分析与测试
dart analyze
flutter test

# 构建 Release APK
flutter build apk --release --target-platform android-arm64
```

构建说明：
- `compileSdk` 设为 **37**（Android 17 的 `setRequestPromotedOngoing` / `ProgressStyle` 位于 API 37）。
- Release 包默认使用 debug keystore 签名，方便开发期覆盖安装不丢数据；如需长期自用签名，可在 `app/android/key.properties` 中配置自有 keystore。

## 使用建议（小米灵动岛）

1. 首次安装后，在「设置与灵动岛」打开灵动岛开关，并按提示允许「通知权限」。
2. 在「设置与灵动岛」中点击「关闭电池优化」并在系统弹窗选允许；点击「开启小米自启动权限」允许「小哈锂电」自启动，避免 HyperOS 后台冻结导致定时刷新推迟。
3. 灵动岛在**桌面、其他 App 上方、锁屏外**自动显示大岛胶囊；在「小哈锂电」App 前台页面内，HyperOS 会将其收起为小岛态，属系统原生规则。

## AI 辅助开发声明

本项目的开发、问题修复、测试编写与文档整理过程中使用了 **Antigravity** 辅助开发工具，所用模型为 **Gemini Neon / Helium**，相关变更均通过本地构建与测试验证。

## 许可证

本项目暂未指定开源许可证（All Rights Reserved），仅限个人学习与交流使用。

## 统计数据

[![Star History Chart](https://api.star-history.com/svg?repos=XiamengYaro/xiaoha-power&type=Date)](https://www.star-history.com/#XiamengYaro/xiaoha-power&Date)

## 贡献者

感谢每一位参与 `xiaoha-power` 构建、反馈与测试的开发者：

[![](https://contrib.rocks/image?repo=XiamengYaro/xiaoha-power)](https://github.com/XiamengYaro/xiaoha-power/graphs/contributors)
