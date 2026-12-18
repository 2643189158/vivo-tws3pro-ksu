# vivo TWS 3 Pro → ColorOS 17（一加 13）底层移植成果包

本目录是「逆向 + 真机取证 + 可落地代码」的交付物，目标：把 vivo TWS 3 Pro 在 ColorOS 17 手机上的底层体验（aptX Lossless 握手、LC3 / LE Audio、双链路、私有 SPP/GAIA 控制面、HFP 私有 AT、电量/佩戴/ANC 通道）拉到与 vivo 原生设备近乎一致的形态。

所有代码只作为**参考实现/脚本**交付，不修改你现有的任何代码，不刷机，不写系统分区。

> 说明：本仓库与 Release 只发布研究产出，**不提供可刷入的模块安装包**。下文提到的 `07_实现模块/` 是移植成果包内的归档目录，里面的成品 zip 仅作历史记录；要复现请按仓库 README 的「构建」自行用 `tools/pack.py` 组包、自行承担风险。

> **可运行成品在 `07_实现模块/`**：KernelSU 模块 `vivotws_ksu 0.2.40-test` 已在一加 13（PJZ110 / ColorOS 17）真机安装运行，含当时的 zip（约 96 MB，归档记录，不再分发）与完整源码（HookRuntime/AudioRoute/LeReconnect/LeDiscovery/VolumeSync + native + 20 个模块脚本 + WebUI）。LE Audio/LC3 真机已连接（`mLeAudioConnectedDeviceNum: 1`、group `CODEC_CONFIGURED`），aptX-adaptive 协商带 Lossless 位（`specific3=8192`、`specific4=0x0A000000`），并实现关盒保护、电量/音量同步、GAIA SPP 桥接。详见 `07_实现模块/README_实现说明.md` 与 `00_成果总览.md`。

---

## 目录结构

| 路径 | 内容 |
|---|---|
| `00_成果总览.md` | 一页结论：真机现状、底层能力落点、成品模块与代码映射 |
| `07_实现模块/` | **可运行 KernelSU 模块成品（zip）+ 完整 Java/native/脚本源码 + 实现说明** |
| `01_coloros_hooks/` | ColorOS 17 侧 hook 参考代码（Kotlin / Java）：双模闸门、LEA 单一开关状态机、能力探测、崩溃点修正 |
| `02_lc3_leaudio/` | LC3 / LE Audio：LC3 155-octet 配置注入脚本、PACS 能力校验、路由/播放态判定、ServiceLe 注入 awk |
| `03_lossless/` | aptX Lossless / Adaptive 握手：specific3 / specific4 位语义、vendor LTV 表、改写入点与代码片段 |
| `04_gaia_spp/` | 私有 SPP/GAIA：帧结构、vendor=27 命令号全集、双连响应号、Python 帧编解码与真机探针脚本 |
| `05_tools/` | 抓包解析工具：`.cfa`(btsnoop) 解码、HCI 字典、`parse_btsnoop.py` |
| `06_docs/` | 主逆向文档副本（`vivo双链路移植-逆向成果.md`）+ 真机帧解码事实表（`P1_frames.md`） |

---

## 快速对照：底层能力 → 落点

| 底层能力 | 载体 | 本包对应文件 |
|---|---|---|
| **可运行实现（真机已装）** | KernelSU 模块 `vivotws_ksu 0.2.40-test` | `07_实现模块/vivo-iqoo-coloros17-ksu-v0.2.40-test.zip`、`07_实现模块/source/` |
| 双链路判定 | `OplusDualModeManagerImpl.isSupportDualConnection` / `Utils.isDualModeAudioEnabled` | `07_实现模块/source/java/.../HookRuntime.java`（实际 hook）、`01_coloros_hooks/HookDispatch.java`（研究参考） |
| LEA 单一开关（默认 OFF，手动切 ON） | `LeaState` 四态机 | `01_coloros_hooks/LeaSwitchStateMachine.kt` |
| LEA 拉起入口收口 | `OplusLeAudioPhonePolicyExt` / `oplusHandleLeAudioActiveDeviceChanged` | `01_coloros_hooks/HookDispatch.java` |
| ACL 闸门 | `acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists` @`0xc82fbc` | `01_coloros_hooks/HookDispatch.java`（native 段） |
| 启动崩溃修正 | `OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids` `add-int/lit8 -0x4` | `01_coloros_hooks/HookDispatch.java` 注释 + 6.8 节 |
| 能力探测 | `CapabilityProfile`（phone + bud 两段 JSON） | `01_coloros_hooks/CapabilityProfile.kt` |
| LC3 48k/10ms/155oct（124 kbps） | `audio_set_configurations_qcom.json` + `audio_set_scenarios_qcom.json` bind-mount | `02_lc3_leaudio/lc3_155_inject.sh` |
| LC3 7.5ms 档 | `Two-OneChan-SnkAse-Lc3_48_1_Low_Latency` | 同上 `lc3_155_inject.sh 75` |
| 确认耳机接受该档 | PACS sink PAC 解析 | `02_lc3_leaudio/pac_check.awk` |
| 确认 LEA 真的在出声 | ASCS/ISO 播放态解析 | `02_lc3_leaudio/route_check.awk` |
| 耳机缺 LEA 服务记录 | `ServiceLe` 注入 `1844/1846/184e/1850` | `02_lc3_leaudio/servicele_merge.awk` |
| aptX Lossless 握手位 | `specific3=8192`(bit13) / `specific4=0x0A000000`(bit25+bit27) | `03_lossless/APTX_LOSSLESS.md`、`03_lossless/AptxLosslessHook.java` |
| 私有 SPP 控制面 | GAIA_NEO UUID `00000837-d102-11e1-9b23-00025b00a5a5`，RFCOMM ch11/12；**真机已双向收发 GAIA 帧** | `04_gaia_spp/gaia_frame.py`、`04_gaia_spp/GAIA_OPCODES.md` |
| GAIA 试探（全部能力枚举） | 校验算法 xor8 实锤；命令↔处理函数全表；只读扫描 34 个命令有回包 | `04_gaia_spp/gaia_frame.py`（帧库/校验/扫描计划）、`04_gaia_spp/GaiaProbe.java` + `GaiaFrame.java`（app_process 探针，实测跑通） |
| HFP 私有 AT / 电量 | `AT+BIEV`、`+VLWEAR`、`AT+VGM/VGS`、`AT+VIVOMULTIPOINT` | `04_gaia_spp/GAIA_OPCODES.md` §HFP |
| 抓包解析 | `.cfa` → HCI → L2CAP → RFCOMM → 明文 | `05_tools/decode_cfa.py`、`05_tools/bluetooth_hci.py`、`05_tools/parse_btsnoop.py` |

---

## 已确证 vs 需真机试探

**已确证（静态 + 真机双取证）**

- vivo 中枢类 `com.android.bluetooth.vivo.VivoLeAudioManager` 的完整方法集与上下文状态机；让位落点是 metadata DB 的 per-profile `connection_policy`（ALLOWED=100 / FORBIDDEN=0）。
- ColorOS 侧把 A2DP/HFP 的 policy 从 100 改成 0、拆共享 ACL → LE Audio CIS 随之终止；`deviceDualModeSupport=false`、`isSupportDualConnectionInternal` 读本地 SharedPreferences（key=设备地址，默认 false）；native 闸门 `0xc82fbc`。
- A2DP 实测 `aptX-adaptive`（mCodecType=16），24bit/STEREO，`specific3=0x2000`、`specific4=0x0A000000`（真机协商记录 48k/44.1k 档均有）；`07_实现模块` 通过 `enable_r22()` 打开 `persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support=true` 并在 `AudioRoute.apply()` 写入 `specific3=8192`。真机当前已由 LE Audio 接管（`LeAudioService isConnected: true`、`mLeAudioConnectedDeviceNum: 1`、Active group gID 1 `CODEC_CONFIGURED`、PAC contexts `0x009F`）；系统 `Dual mode audio` 属性仍显示 `false`，实际切换由模块的 LE policy / 关盒保护 / 桥接层完成。
- LE Audio / LC3 LTV 全表、两条 CIS、LC3 48k/10ms/SDU 155；码率换算 100→80k、155→124k、7.5ms/155→165k。
- aptX-LE vendor 配置：`LeX = 255/10/429`、`Le = 255/10/1`、`LC3 = 6/0/0`；原始采样率码 `06/08/0A`。
- SPP：UUID `00000837-d102-11e1-9b23-00025b00a5a5`、RFCOMM ch11/12、81 条连接、ch11 收 1687B/79 帧、ch12 收 13649B/85 帧、tx 138B/14 帧。
- 帧布局：同步字 `0xFF`（VSCP 封装 `0x21`），头 8B，总长 = payload + 8 + checksum；Flag bit0 CHECKSUM / bit1 LENGTH_EXTENSION；无 seq/ack；无 TLV。
- vendor=27 命令号 15 个（305/306/307/308/311/312/324/336/370/379/578/280/272/561/4100）及九类功能落点。
- 六版固件均为 APPUHDR5 容器（3Pro: QCC517x；TWS3: QCC517x；TWS4: QCC308x），LDAC/TMAS/MCS/CSIP 仅 TWS4，六版均无 180F BAS。
- 真机：vivo TWS App（`com.android.vivo.tws.vivotws`）在 ColorOS 17 上可用——已连接、L 95%/R 98%、噪声控制三档、DeepX；`DualConnectionActivity` 空白页。

- **GAIA 真机实测（2026-12-16 新增）**：
  - `app_process`（root）反射 `IBluetoothManager` binder + 私有 `BluetoothAdapter` 构造 + 反射 `BluetoothSocket` 构造，成功自建 NEO RFCOMM 并真实收发帧（细节见 `GAIA_OPCODES.md` §6）。
  - 帧尾校验算法 = **校验字节前整帧逐字节 XOR（含 0xFF 同步字）**；错误校验字节会被耳机立刻断 RFCOMM；`d4`/`d7` 双帧验证。
  - 命令↔响应处理函数完整分发表（`handleEarbudResponse` 的 11 个 switch/sparse 表逐项展开）；命令字符串→命令号表（`fetchEarbudsSettingsFromCommand` 字节码）。
  - 语义修正：**304=set_noise_mode**（payload `[noiseMode, reduceNoiseModel, transparentEffect(,4B通透微调)]`）、**305=手势设置**（`[5,left,right]` 长按 / `[6,left,right]` 三击 / `[7,4B]` 头戴手势）、**313=set_spatial_audio**；**560=降噪/通透状态**（真机回 `00 01 03 01`）、**561=手势状态**、**562=贴合测试状态**（回 `00 03 00 00 00`）。
  - 只读查询扫描：34 个命令有回包（539=`DPD2206A`+`QCC5171`、533=序列号 `301DA702HK00000`、592、569、572、578…详见 §3.4）。
  - 外层 version=4 帧照常被接受并回 v3 响应 → V4 不是链路级加密门；日常控制面不需要 V4 握手。

**仍需真机/后续确认的项**

- 写类命令（304/305/336/268/313 等）本轮未实际下发修改（避免改用户耳机设置），payload 结构已由 App 字节码逐字段解出。
- V4 应用层安全包（ECDH/AES-GCM）的真实握手未触发（控制面不依赖）。
- 耳机静态 SDP channel=1 与现场 ch11/12 的映射（运行时 DLCI 由 SDP 解析分配）。

---

## 真机探针使用（一次性，测完清理）

```sh
# 1) 编译（PC 端 JDK17 + r8.jar → classes.dex；stub 在 vivo_port_research/probe/stub）
#    javac --release 8 -d out <stubs> GaiaFrame.java GaiaProbe.java
#    java -cp r8.jar com.android.tools.r8.D8 --release --min-api 30 --output dex <classes...>
adb push dex/classes.dex /data/local/tmp/gaia_probe.dex
adb push frames.txt /data/local/tmp/gaia_frames.txt     # 每行 "<hex> [wait_ms]"，# 注释
# 2) 停掉 vivo 官方 App，避免它的流量混进请求/响应配对
adb shell 'su -c "rm -f /data/local/tmp/gaia_probe.log; am force-stop com.android.vivo.tws.vivotws"'
# 3) 运行（root app_process 即可，无需 APK 壳；MAC 必须大写）
adb shell 'su -c "CLASSPATH=/data/local/tmp/gaia_probe.dex timeout -k 2 60 app_process /data/local/tmp com.vivo.port.gaia.GaiaProbe a4:90:ce:1d:cd:af file /data/local/tmp/gaia_frames.txt"'
# 模式：one | quick | file <path> | full
# 4) 拉日志（JSONL）→ 用 probe/parse_query2.py 或 gaia_frame.py parse 解读
adb pull /data/local/tmp/gaia_probe.log
# 5) 清理
adb shell 'su -c "rm -f /data/local/tmp/gaia_probe.dex /data/local/tmp/gaia_frames.txt /data/local/tmp/gaia_probe.log"'
```

**实测说明（2026-12-16）**：`app_process`（root）默认 `BluetoothAdapter.getDefaultAdapter()==null`（`BluetoothServiceManager is null`），`GaiaProbe` 已内置绕法：`Looper.prepareMainLooper()` → 取 `bluetooth_manager` binder → 反射 `BluetoothAdapter(IBluetoothManager, null)` → 反射 `getBluetoothService()` → 反射 `BluetoothSocket(adapter, device, 1, true, true, -1, ParcelUuid(NEO_UUID))` → `connect()`；`getRemoteDevice` 的 MAC 必须大写（`A4:90:CE:1D:CD:AF`）。实测会话可稳定收发，异常回退路径（`createRfcommSocketToServiceRecord`）在 app_process 下不可用。

安全边界：OTA 写/擦除/校验类（0–5 与 0x81–0x86）只发空载荷探边界，不带固件数据；不触发恢复出厂、清配对、DFU；一出现断连/重启立即停止该类命令。

---

## 来源与复核

- 主文档：`06_docs/vivo双链路移植-逆向成果.md`（7 章，1038 行）。
- 真机帧解码：`06_docs/P1_frames.md`（21,268 条 HCI 记录、16 帧交叉验算）。
- 原始证据：`vivo_port_research/deep/`（A–E 五路深挖 + `evidence/`）、`vivo_port_research/live/`（frames/P2/P1_frames）、`vivo_port_research/part_*`。
- 复现脚本：`vivo_port_research/deep/tools/B01–B12`、`vivo_port_research/live/tools/`、`vivo_port_research/tools/erofs.py`。