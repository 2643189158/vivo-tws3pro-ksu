# vivo / iQOO TWS for ColorOS 17

在跑 ColorOS 17 的一加等机型上，把 vivo / iQOO TWS 耳机重新接回 OriginOS 那套耳机控制面板：降噪切换、手势、电量、测温、连接动画，以及 LE Audio / LC3 的调试入口。

当前版本 **v0.2.70-test**（versionCode 87），是一个 KernelSU 模块，安装即生效，不需要整机重启。

```
机型   一加 13（PJZ110）
系统   ColorOS 17 / Android 17（SDK 37）
架构   arm64-v8a
权限   KernelSU（需要 root）
```

> 目前仍是测试版：跨系统 OTA、开机后首次启动、长时间后台稳定性都还没有验证完。

## 已实测功能

记录来自最近的实机测试，逐版本可能有细微差异，逐版本的结论以 [`docs/版本记录/验收/`](docs/版本记录/验收/README.md) 为准。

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

**仓库和 Release 都不提供预编译的模块包。** 这个模块往系统进程里注入代码，刷入时还会清空全部蓝牙配对，把现成 zip 发出去让别人直接刷，风险由别人承担、出问题也没法复现——所以只发源码，要用就自己构建、自己刷。

1. 按下面的[构建](#构建)备好 `module/payload/`，用 `python tools\pack.py --out build` 组出可刷入的 zip。
2. 在 KernelSU 管理器里刷入这个 zip。
3. 刷入过程中会要求确认：**15 秒内按一次音量减（−）**。这一步会清空手机里所有蓝牙配对记录并重启蓝牙，耳机、手表、车机都要重新配对，不可撤销。
4. 装完直接生效，不用重启。回到系统蓝牙设置重新配对耳机，再进「耳机功能」查看面板。

模块没生效时，先在 KernelSU 管理器里禁用再启用（会重置注入熔断），然后重进蓝牙设置。

自己构建、自己刷入，刷坏了自己救：这条流程会改系统进程、清配对，没有回滚手段。

## 工作原理

- 模块把 `bridge.apk`（GAIA 协议桥）、`popup.apk`（连接动画 Activity）和 OriginOS 配套应用装成普通用户应用，并把设备协议定义 `device.dcpkg` 塞进桥接应用的数据目录。
- 通过独立 ART hook 引擎把 `bootstrap.dex` 与 `libdexkit.so` 注入 `com.oplus.melody` 和 `com.oplus.wirelesssettings`，在这两个系统应用里接管耳机条目，转发到桥接应用。**没有注册 LSPosed 模块**，也不替换蓝牙/音频 HAL、APEX 或固件。
- `monitor.sh` 常驻守护：进程存活、电量与链路回读、日志轮转，并做进程级注入熔断——一分钟内同一目标最多注入三次，超限写 `guard/<进程>.blocked` 暂停，重新激活模块即清空重置。`caseguard.sh` 管的是另一件事：关盒或 LE 断连时向 `com.android.bluetooth` 注入 `libcaseguard.so`，保住已有配对不被清掉。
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
├── monitor.sh           常驻守护：进程、电量/链路回读、日志、注入熔断
├── caseguard.sh         关盒/断连保护：向蓝牙服务注入 libcaseguard.so
├── discover.sh/.awk     目标进程与设备的发现
├── lc3.sh               LC3 / LE 编码相关检查
├── reconnect.sh         重连与连接动画触发
├── diagnostics.sh       WebUI 后端：采集诊断数据、写日志
├── cleanup.sh           清理自身缓存
├── webroot/             WebUI（index.html + app.js）
└── licenses/            第三方组件许可原文

src/
├── java/org/local/vivotws/ksu/   注入运行时（12 个类：HookRuntime、AudioRoute、
│                                 VolumeSync、LeDiscovery、LeReconnect、LiveServices 等）
├── popup/local/vivo/connection/  连接动画与 LE 探测 Activity
└── native/                       ART 符号解析与 hook 引擎、twsrate

docs/                             研究与实现文档（192 个文件，全部随仓库分发）
├── 模块实现/ 设备协议/ 音频链路/  实现与使用说明
├── 版本记录/                     版本演进、当前快照、验收/ 逐版本验收单
├── 实机日志/                     原始日志、抓包与截图
├── 逆向/                         主逆向报告、协议专章/、全量反编译/
├── 双链路共存/                   ColorOS 侧双链路研究
├── 工具脚本/                     现场诊断与组包脚本
└── 资料索引/                     发布资产清单

tools/pack.py                     组包脚本（module/ + payload → 可刷入 zip）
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

然后把 `src/java` 编成注入 dex（JDK 17 + build-tools d8）：

```powershell
$sdk = "C:\path\to\android-build-env"
& "$sdk\jdk-17.0.20.1+1\bin\javac.exe" -encoding UTF-8 --release 11 `
  -cp "$sdk\android-sdk\platforms\android-37.0\android.jar;api.jar" -d route-classes `
  src/java/org/local/vivotws/ksu/*.java
& "$sdk\android-sdk\build-tools\36.0.0\d8.bat" --lib "$sdk\android-sdk\platforms\android-37.0\android.jar" `
  --min-api 31 --output route-dex api.jar route-classes/org/local/vivotws/ksu/*.class
Copy-Item route-dex\classes.dex module\payload\bootstrap.dex
```

最后组包（版本号从 `module/module.prop` 读取）：

```powershell
python tools\pack.py --pair-reset pair-reset.dex --out build
```

`pair-reset.dex`（刷入时清配对的补丁 dex）不在仓库里，取自 Release `archive-20261218` 的同名附件。

## 文档

`docs/` 下是这套模块的研究与实现文档，全部中文。**文字成果全部随仓库分发**（共 192 个文件、144 篇 Markdown，约 5.7 MB），二进制成果（全量反编译包、移植成果包、设备定义 `dcpkg`、抓包、增量 patch）走 [Releases](../../releases) 附件——但**不提供任何可刷入的模块安装包**，模块只能自己从源码构建。

**实现与使用**

- [模块架构与注入流程](docs/模块实现/模块架构与注入流程.md) —— 从刷入到面板出现：安装、激活、守护、注入熔断、Hook 运行时、WebUI 取数，逐脚本对应到具体源码位置。
- [GAIA 与 dcpkg 设备协议](docs/设备协议/GAIA与dcpkg设备协议.md) —— 电量、降噪、手势、测温这些功能在帧级别怎么走，设备定义包的结构与版本演进，以及哪些查询设备根本不回包。
- [LEA 与 LC3 实测](docs/音频链路/LEA与LC3实测.md) —— LE Audio / LC3 各阶段实测到哪一步、码率与延迟的口径，以及与 aptX Adaptive 的对照。
- [版本演进与界面迭代](docs/版本记录/版本演进与界面迭代.md) —— 两条发布线的逐版本差异、耳机面板入口与连接动画的实现取舍。
- [当前状态快照 v0.2.70](docs/版本记录/当前状态-v0.2.70.md) —— 这一版对应哪份产物、相对 v0.2.33 的包内字节差异、源码规模，以及 VCS 音量这条未结的问题。

**版本验收与证据**

- [验收记录](docs/版本记录/验收/README.md) —— 34 篇逐版本验收单与交接文档，开头是一张「版本 → 结论（通过 / 部分通过 / 未通过 / 未验证）」总表；`0.3.x-回滚实验线/` 是已回滚的那条实验线。
- [实机日志](docs/实机日志/README.md) —— LC3 编码、固件版本、QCC 映射、重连断链的原始日志与抓包记录，以及面板、弹窗、更新日志截图；是上面这些验收结论的底稿。
- [工具脚本](docs/工具脚本/README.md) —— 现场用的诊断、组包、ADSP 读取脚本，附与 `tools/pack.py` 的差异说明。

**逆向与协议**

- [vivo 双链路移植逆向成果](docs/逆向/vivo双链路移植-逆向成果.md) —— vivo / iQOO 侧 BR 与 LE 双链路的机制逆向、ColorOS 差异对照、各 codec 传输实现、私有 SPP 协议与 hook 点。
- [协议专章](docs/逆向/协议专章/README.md) —— 55 篇：Java 栈、native、配置策略、固件、SPP / GAIA / VSCP / VIPC 帧格式、真机帧取证与编解码落地。
- [全量反编译](docs/逆向/全量反编译/README.md) —— 37 篇：反编译工程的组织方式与复核结论、系统适配、APK 二进制 XML 解码结果、固件版本记录与差分、A~E 五个方向的缺口闭环。
- [双链路共存](docs/双链路共存/README.md) —— 11 篇 ColorOS 侧研究：框架层仲裁、CSIS/CSIP 取证、电量与提示音路由、OPlus 扩展层与 native 闸门，以及与 vivo 侧报告的对照结论。

**索引**

- [发布资产清单](docs/资料索引/发布资产清单.md) —— 全部二进制成果的绝对路径、大小、SHA256、重复副本判定与 Release 分组方案。

原始取证目录（`vivo_port_research/`、`vivo_full_reverse/`、`coloros_dual_link_research/`）含反编译源码树、ROM 与固件镜像、APK/dex/so，体积数十 GB，按约定不进 git：其中的**文字结论**已全部导入上面的目录，**打包产物**（反编译包、移植成果包、设备定义与抓包）见 Releases 的 `archive-20261218`。各版本模块安装包既不在仓库里也不在 Release 里，它属于「自己用 `tools/pack.py` 组出来」的东西。

## 已知限制

- 只覆盖 arm64-v8a / SDK 37 的组合，换机型或跨大版本 OTA 都没保证。
- vivo 官方 App 与 GAIA 桥同时占用控制通道可能让请求超时，不建议同时开。
- 少数查询（抗风噪、游戏低延迟、耳机专有编码）设备无状态回包，界面只能给只读提示。
- 音量同步还没打通：`VolumeSync` 按 0x1844（SIG 上是 VOCS）取服务再找 0x2B7D，而 0x2B7D 挂在 VCS 0x1843 上，实测日志里只有"发起"没有 `VCS actual=`，所以手机音量能调、耳机侧可能不跟随。细节见 [当前状态快照](docs/版本记录/当前状态-v0.2.70.md)。
- 刷入会清空全部蓝牙配对，这是为了避开旧的配对缓存，属于有意设计。

## 第三方组件

`module/licenses/` 里是随模块分发的第三方许可原文：AndKittyInjector、ART-Resolver、Dobby、LSPlant、xz-embedded。使用或再分发时请一并保留。

## 免责声明

改系统进程注入属于高风险操作，仅供个人测试与研究。刷机、配对丢失、设备异常等后果由使用者自行承担，请先备份重要数据。