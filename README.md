# vivo / iQOO TWS for ColorOS 17

在跑 ColorOS 17 的一加等机型上，把 vivo / iQOO TWS 耳机重新接回 OriginOS 那套耳机控制面板：降噪切换、手势、电量、测温、连接动画，以及 LE Audio / LC3 的调试入口。

当前版本 **v0.2.33-test**（versionCode 45），是一个 KernelSU 模块，安装即生效，不需要整机重启。

```
机型   一加 13（PJZ110）
系统   ColorOS 17 / Android 17（SDK 37）
架构   arm64-v8a
权限   KernelSU（需要 root）
```

> 目前仍是测试版：跨系统 OTA、开机后首次启动、长时间后台稳定性都还没有验证完。

## 已实测功能

记录来自最近的实机测试，逐版本可能有细微差异，以 Release 为准。

| 功能 | 状态 |
|---|---|
| 蓝牙 → 已配对设备 → 耳机功能 | 已进入真实系统页面；首次载入偶尔需要退出重进，或刷新 WirelessSettings 进程 |
| 左右耳电量 / 盒电量 | 已读取；耳机不回传时盒电量显示不了实时值 |
| 降噪 / 关闭 / 通透 | 已发送成功，听感测试正常 |
| 手势（左/右双击、捏按） | 可读取；写入已被桥接层接受，实际回读仍需逐项确认 |
| 测温 | 已能触发实际测量，会提示先佩戴五分钟以上 |
| 持续测温 | 打开、回读开启、恢复关闭均正常 |
| 佩戴检测 | 读取正常，写入尚未实测 |
| 抗风噪 / 游戏低延迟 | GAIA 通用查询无状态回包，目前只读提示 |
| 手机原生 A2DP | 实测 aptX Adaptive 48 kHz / 24 bit，可选能力含 96 kHz、AAC、SBC |
| BLE / LE Audio | 能连上并发现 ASCS(0x184E)、PACS(0x1850)；这不等于 LC3 音频流已建立 |

## 安装

1. 从 [Releases](../../releases) 下载最新的 `vivo-iqoo-coloros17-ksu-vX-test.zip`。
2. 在 KernelSU 管理器里刷入。
3. 刷入过程中会要求确认：**15 秒内按一次音量减（−）**。这一步会清空手机里所有蓝牙配对记录并重启蓝牙，耳机、手表、车机都要重新配对，不可撤销。
4. 装完直接生效，不用重启。回到系统蓝牙设置重新配对耳机，再进「耳机功能」查看面板。

模块没生效时，先在 KernelSU 管理器里禁用再启用（会重置注入熔断），然后重进蓝牙设置。

## 工作原理

- 模块把 `bridge.apk`（GAIA 协议桥）、`popup.apk`（连接动画 Activity）和 OriginOS 配套应用装成普通用户应用，并把设备协议定义 `device.dcpkg` 塞进桥接应用的数据目录。
- 通过独立 ART hook 引擎把 `bootstrap.dex` 与 `libdexkit.so` 注入 `com.oplus.melody` 和 `com.oplus.wirelesssettings`，在这两个系统应用里接管耳机条目，转发到桥接应用。**没有注册 LSPosed 模块**，也不替换蓝牙/音频 HAL、APEX 或固件。
- `monitor.sh` 常驻守护，负责进程存活、电量与链路回读、日志轮转；`caseguard.sh` 做进程级熔断：一分钟内同一目标最多注入三次，超限暂停，重新激活模块即重置。
- 连接动画是独立 Activity，用的是 ROM 里对应机型的开/盖素材，**不是 OriginOS 系统弹窗**。

## WebUI 诊断

模块自带 KernelSU WebUI（`module/webroot`），打开「耳机诊断」可以看到：

- 设备与链路摘要、当前编码、BLE / GATT 缓存、LC3 相关状态
- 电量、降噪、手势的实时回读
- 可筛选的原始日志，以及几个常用动作按钮

日志也直接读：`adb shell su -c 'cat /data/adb/vivotws_ksu/monitor.log'`

## 目录结构

```
module/
├── module.prop          模块信息（KernelSU 读取）
├── customize.sh         安装脚本：音量减确认、清配对、激活
├── activate.sh          激活：铺脚本、装应用、注入目标进程、拉起守护
├── service.sh           开机完成后延迟激活
├── action.sh            管理器里点「操作」时手动激活
├── monitor.sh           常驻守护：进程、电量/链路回读、日志
├── caseguard.sh         注入熔断与恢复
├── discover.sh/.awk     目标进程与设备的发现
├── lc3.sh               LC3 / LE 编码相关检查
├── reconnect.sh         重连与连接动画触发
├── diagnostics.sh       WebUI 后端：采集诊断数据、写日志
├── cleanup.sh           清理自身缓存
├── webroot/             WebUI（index.html + app.js）
└── licenses/            第三方组件许可原文
```

音频适配的边界很清楚：不替换一加原生 Bluetooth APK、蓝牙/音频 HAL、APEX、DSP 固件，也不改系统全局蓝牙配置。TWS 3 Pro 标称的 55 ms 延迟取决于手机侧适配，BLE / GATT 能连上不等于达到这个指标。

## 构建

仓库只放源码和脚本，`module/payload/` 下的二进制不进 git（体积大，且含厂商 APK）。要自己打包，需要先备好 `payload/`：

```
module/payload/
├── bridge.apk            GAIA 协议桥
├── popup.apk             连接动画
├── origin.apk            OriginOS 配套应用
├── device.dcpkg          设备协议定义
├── bootstrap.dex         注入用 dex
├── injector              注入器
├── libcaseguard.so
├── libdexkit.so
├── libvivotws_ksu.so
└── initial.preferences_pb
```

然后从 `module/` 目录打包成 zip（注意保留 LF 换行，脚本用 `/system/bin/sh` 执行），结构即 zip 根目录下的 `module.prop` + 脚本 + `webroot/` + `payload/`。

## 已知限制

- 只覆盖 arm64-v8a / SDK 37 的组合，换机型或跨大版本 OTA 都没保证。
- vivo 官方 App 与 GAIA 桥同时占用控制通道可能让请求超时，不建议同时开。
- 少数查询（抗风噪、游戏低延迟、耳机专有编码）设备无状态回包，界面只能给只读提示。
- 刷入会清空全部蓝牙配对，这是为了避开旧的配对缓存，属于有意设计。

## 第三方组件

`module/licenses/` 里是随模块分发的第三方许可原文：AndKittyInjector、ART-Resolver、Dobby、LSPlant、xz-embedded。使用或再分发时请一并保留。

## 免责声明

改系统进程注入属于高风险操作，仅供个人测试与研究。刷机、配对丢失、设备异常等后果由使用者自行承担，请先备份重要数据。