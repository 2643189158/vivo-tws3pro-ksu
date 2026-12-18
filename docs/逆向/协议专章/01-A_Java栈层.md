# A. vivo 蓝牙 Java 栈全量反编译与 缺口 定论（纯静态）

> 适用范围：`com.android.bluetooth.vivo.*` 服务栈 + 配套 App/协议层。本轮全程电脑侧静态解析，未连接/读取任何手机，未 adb/root/hook/抓包。
>
> **来源可信度分级（三源）**
>
> | 源 | 内容 | 完整性 | 可复核强度 |
> |---|---|---|---|
> | S1 intact vivoTwsApp.apk（TWS_classes/2/3/4.dex，CRC32+adler32 通过） | vivo 耳机配套 App、VIPC/GAIA/VSCP 协议类、双连/降噪/音效业务 | 方法体可被 androguard 完整解析 | 强：字段、方法签名、指令、字符串常量均可复核 |
> | S2 intact OPlus ColorOS 参考栈（Bluetooth.apk / oplus_bluetooth_common_ext.jar / WirelessSettings.apk，校验通过） | AOSP+ColorOS 基线：metadata DB、A2dpCodecConfig、ActiveDeviceManager/DualModeManager 等 | 方法体可解析 | 强（作为对照基线，非 vivo 本体） |
> | S3 损坏 vivo APEX 提取物（part_vivo_stack_java / part_vivo_native/work/apex_x 下 classes*.dex、framework-bluetooth.jar、service-bluetooth.jar，CRC/adler 不符、class_data 损坏） | vivo 服务栈 `com.android.bluetooth.vivo.*` 598+ 类 | 仅类名/方法名/字段名/字符串常量可解析；**方法体不可复核** | 弱：凡引用“方法做什么”均由名称/字符串邻近推断，已逐条标注 |
>
> 解析工具：Python 3.13 + androguard 4.1.4。jadx 本轮**不可用**：`tools/jadx-win.zip`（24,083,631 B）缺 End-of-Central-Directory，为未下载完/损坏包；`tools/jadx/` 未解压；系统无 `java`。故全程未用 jadx，方法体反编译来自 androguard。证据文件见 `deep/evidence/A01…A14`。

---

## 1. vivo 私有包类清单（`com.android.bluetooth.vivo.*`，按子系统分组）

> 外层类共 **158**（去重后；含内部类总计 6001）。完整逐项清单见 `evidence/A12_vivo_class_inventory.md`。下列为 S3 名字表取证，方法体强度弱。

### 1.1 LeAudio / 音频中枢
- `com/android/bluetooth/vivo/VivoLeAudioManager`（+ `-IA` 接口/桥）
- `com/android/bluetooth/vivo/btvcd/BtVcdLea`（+ `-IA`）
- `com/android/bluetooth/vivo/btvcd/BtVcdCsip`（CSIP 集合协调）

### 1.2 双设备 / 双连
- `com/android/bluetooth/vivo/DualPhoneInterconnection`
- `com/android/bluetooth/vivo/DualPhoneAppleGattServer`
- （App 侧双连管理在 S1：`Loj/a;` DualConnectionManager、`Lcn/o;`、`Lcn/e;`、`com/vivo/tws/dualconnection/*`）

### 1.3 Broadcast / WifiAudio
- `com/android/bluetooth/vivo/VivoPublicBroadcast`（+ `-IA`）
- `com/android/bluetooth/vivo/BroadcastReconnect`（+ `-IA`）
- `com/android/bluetooth/vivo/WifiAudio`（+ `-IA`）、`WifiAudioNotification`
- `com/android/bluetooth/vivo/btvcd/VcdWifiAudio`

### 1.4 游戏 / 场景
- `com/android/bluetooth/vivo/GameModeManager`（+ `-IA`）
- `com/android/bluetooth/vivo/btvcd/BtVcdScene`
- `com/android/bluetooth/vivo/WechatVoipControl`、`VoipDynamicChecker`

### 1.5 录音 / KTV / 麦克风
- `com/android/bluetooth/vivo/MicDeviceInfoServer`
- `com/android/bluetooth/vivo/RecordPlayer`
- `com/android/bluetooth/vivo/A2dpDynamicRouter`、`DynamicAbsVolumeManager`

### 1.6 Codec / 编解码
- `com/android/bluetooth/vivo/AptxLLHQCodecConfig`
- `com/android/bluetooth/vivo/NotifyCodec`（+ `-IA`）
- `com/android/bluetooth/vivo/SbcLowLatancy`（+ `-IA`）

### 1.7 电量 / 佩戴 / 耳机特性
- `com/android/bluetooth/vivo/VivoBatteryHelper`（+ `-IA`）、`TwsBatteryObserver`（+ `-IA`）
- `com/android/bluetooth/vivo/VivoEarphoneFeature`（+ `-IA`）、`VivoEarphoneTws`（+ `-IA`）、`EarphoneInfoServer`
- `com/android/bluetooth/vivo/VivoAutoPlayManager`、`OsmoAudioManager`、`BtFeatureList`

### 1.8 GATT / 外设
- `com/android/bluetooth/vivo/CameraGatt`、`VivoGattService`
- `com/android/bluetooth/vivo/AppleWatch`、`AppleWatchGattServer`、`WatchInfoServer`
- `com/android/bluetooth/vivo/AccountSynchronizerGattManager`
- `com/android/bluetooth/vivo/btvcd/BtVcdGatt`（+ `-IA`）

### 1.9 metadata / 存储
- `com/android/bluetooth/vivo/storage/Pbapdata`、`PbapdataDao`、`PbapdataDao_Impl`、`PbapdataDatabase`、`PbapdataDatabase_Impl`、`PbapdataManager`、`PbapdataMeta`、`PbapContact`
- `com/android/bluetooth/vivo/storage/HandOffVdfsTools`（+ `-IA`）
- `com/android/bluetooth/vivo/ProfileConnectRemindActivity`

### 1.10 账号同步
- `AccountSynchronizer`、`AccountSynchronizerImpl`（+ `-IA`）、`AccountSynchronizerBase`、`AccountSynchronizerBackupString`、`AccountSynchronizerStringService`、`AccountSynchronizerUtils`

### 1.11 btvcd 通道（VCD：各 profile 镜像/回调）
- 通道根：`VCD`、`btvcd/BtVcdAdapter`、`BtVcdStack`、`BtVcdCommon`、`BtVcdUtils`、`BtVcdRfc`（+ `-IA`）、`BtVcdTimer`（+ `-IA`）、`BtVcdDelay`、`BtVcdSpp`
- Profile：`BtVcdA2dp`、`BtVcdAcl`、`BtVcdAvrcp`、`BtVcdHeadset`（+ `-IA`）、`BtVcdHidHost`（+ `-IA`）、`BtVcdMap`、`BtVcdPbap`、`BtVcdEarphone`（+ `-IA`）
- 链路质量：`BtVcdMtkBqr`（+ `-IA`）、`BtVcdQcomBqr`（+ `-IA`）、`BluetoothMtkBqrAnalyse`

### 1.12 框架 / 连接管理 / 日志
- 适配器与设备：`VivoBluetoothAdapterImpl`、`IVivoBluetoothAdapter`、`VivoDeviceManager`（+ `-IA`）、`VivoBondManager`、`VivoScanManager`、`VivoScanPolicy`、`VivoAdvertiseManager`、`LeTxPowerController`、`TxController`
- 回调/AIDL：`IBtCallback`、`IBtCallbackService`、`VivoBtCallbackManager`、`VivoBtCallbackService`
- 监控：`VivoAppMonitor`（+ `-IA`）、`VivoBluetoothMonitor`、`VivoSelfieMonitor`、`VivoStatProxy`、`VivoAdvStats`
- 其它：`AntennaController`、`BluetoothSarManager`、`BluetoothSocketProxy`、`CarKitInfoServer`、`DeviceInformation`、`FloatingWindow`、`GaiaConnectedDevice`、`InterfaceParameters`、`IotDeviceListServer`、`NotificationTriggerHelper`、`PageScanManager`、`PowerLevelCtl`、`PowerOffFindingManager`、`RemoteBondedDevice`、`ThreadManager`、`TwsAncObserver`、`TwsMultiConnectionObserver`、`TwsQueryUtils`、`AudioDataUtil`、`AudioPlayer`、`AbsFakeVolume`、`FingerprintInsets`、`VivoOppManager`、`VivoWifiState`、`VivoUtil`、`VivoThreadPoolUtils`、`VivoEvt`、`VivoBluetoothTrcManager`（+ `-IA`）、`VivoHidHostService`
- 日志：`Log`、`VivoBtClLogsHelper`、`btcllog/Constants`、`btcllog/VivoBtClLogsAnalyzer`（+ `-IA`）、`btcllog/VivoBtClLogsConfig`（+ `-IA`）

> AIDL/服务接口：`IVivoBluetoothAdapter`、`IBtCallback`、`IBtCallbackService` 为跨进程接口声明；实现体在 S3 损坏 dex，方法签名仅可取到声明层。

---

## 2. 关键类方法签名与反编译片段（强证据来自 S1）

### 2.1 VIPC 命令派发入口（App → 耳机侧设置）
- 类：`com.vivo.vipc.SettingsServer`
- 方法：`handleCommand(Lcom/vivo/tws/command/TwsVipcPacket; Ljava/lang/String;)Lcom/vivo/vipc/databus/request/Response;`
- 派发方式：**按 string equals 匹配 VIPC 消息名**，赋内部局部 case 号（默认 -1）；`getSchema()` = `"settings_feature"`。
- 证据：`evidence/A09_command_dispatch.txt`、`evidence/A10_vipc_dispatch_table.json`。

```
# SettingsServer.handleCommand 控制流（反编译指令摘要）
v8 = -1
if (packet.name.equals("get_dual_connection_enable"))      v8 = 55
else if (packet.name.equals("get_hq_current_codec"))        v8 = 56
else if (packet.name.equals("set_hq_codec_index"))          v8 = 57
else if (packet.name.equals("set_dual_connection_enable"))   v8 = 58
else if (packet.name.equals("get_theme_tone_flash"))       v8 = 59
else if (packet.name.equals("update_settings"))             v8 = 60
else if (packet.name.equals("send_broadcast_find"))        v8 = 61
else if (packet.name.equals("set_audio_effect"))           v8 = 62
else if (packet.name.equals("set_long_press"))              v8 = 63
else if (packet.name.equals("request_health_auth_permission")) v8 = 64
else if (packet.name.equals("fetch_scanner_effect"))        v8 = 66
else if (packet.name.equals("show_deep_x_dialog"))          v8 = 68
else if (packet.name.equals("set_hearing_notice_sound"))    v8 = 69
else if (packet.name.equals("delete_dual_connection_device")) v8 = 71
else if (packet.name.equals("fetch_effect"))                 v8 = 72
else if (packet.name.equals("set_wear_monitor"))            v8 = 74
else if (packet.name.equals("set_low_latency_gaming"))       v8 = 75
else if (packet.name.equals("set_theme_tone"))              v8 = 76
else if (packet.name.equals("set_ear_effect"))              v8 = 77
```

> case 号为 App 进程内派发编号，**不是**空中 GAIA command id。A10 中 64/65、66/67、69/70、72/73 重复为寄存器复用噪声，已在上表去重（判定：同名 equals 只保留首个命中分支）。

### 2.2 协议层枚举（S1，强）
证据：`evidence/A01_protocol_enums.txt`。

**`com.vivo.conn.protocol.gaia.rfcomm.Flag`（RFCOMM 帧头标志字节，枚举字段 `mask: I`）**

| 枚举 | mask | 位 |
|---|---|---|
| `CHECKSUM` | 1 | bit0 |
| `LENGTH_EXTENSION` | 2 | bit1 |

方法：`buildValue(Z checksum, Z lengthExt): I`；`isRaised(I flag): Z`；`getMask(): I`。仅这 2 位被定义，其余位未使用（未在枚举中出现）。

**报文类型 `gaia.v3.V3PacketType` / `vscp.PacketType`**

| 值 | 类型 |
|---|---|
| 0 | COMMAND |
| 1 | NOTIFICATION |
| 2 | RESPONSE |
| 3 | ERROR |

**错误状态**
- `gaia.v1v2.V1V2ErrorStatus`：NO_STATUS=-2，UNKNOWN=-1，SUCCESS=2，COMMAND_NOT_SUPPORTED=3，NOT_AUTHENTICATED=4，INSUFFICIENT_RESOURCES=5，AUTHENTICATING=6，INVALID_PARAMETER=7，INCORRECT_STATE=8，IN_PROGRESS=9。
- `gaia.v3.V3ErrorStatus`：FEATURE_NOT_SUPPORTED=1，COMMAND_NOT_SUPPORTED=2，NOT_AUTHENTICATED=3，INSUFFICIENT_RESOURCES=4，AUTHENTICATING=5，INVALID_PARAMETER=6，INCORRECT_STATE=7，IN_PROGRESS=8，FEATURE_SPECIFIC=255；framework 范围 0..127。

### 2.3 V3 命令头打包字（S1，强）
证据：`evidence/A03_frame_aux.txt` `Lqf/c;`。

类 `Lqf/c;`（V3 命令描述子）字段：

| 字段 | 类型 | 含义 |
|---|---|---|
| `a` | I | feature id |
| `b` | `V3PacketType` | 报文类型 |
| `c` | I | command id |
| `d` | I | 打包字（header word） |

构造与解包位划分（`<init>(I d)` 反编译指令）：

```
a = (d & 0xFE00) >> 9        # feature, bits 23..9
b = V3PacketType.valueOf((d & 0x180) >> 7)   # type, bits 8..7
c = d & 0x7F                 # command, bits 6..0
# 反向打包：d = (a << 9) | (b.getValue() << 7) | c
```

`toString()` 标签：`"Command{type=..., feature=..., command=...}"`。
- 命令号字段宽度：低 7 位（0x7F）；类型 2 位；feature 15 位。

### 2.4 V3 包体类（S1，强）
证据：`evidence/A03_frame_aux.txt`。

| 类 | 继承 | 字段 | 说明 |
|---|---|---|---|
| `Lnf/a;` | Object | `a: I` | 基类：vendor/版本选择字 |
| `Lqf/d;`（V3Packet） | `Lnf/a;` | `c: Lqf/c;`（命令头），`d: [B`（payload） | 通用 V3 包；`toString()`=`"V3Packet{version=V3, vendor=..., command=...}"` |
| `Lqf/a;` | `Lqf/d;` | — | 普通命令/响应包 |
| `Lqf/b;` | `Lqf/d;` | `e: V3ErrorStatus` | 错误包；构造时从 payload 首字节解出错误状态 |

### 2.5 RFCOMM 传输帧装配 / 解析（S1，强）
证据：`evidence/A02_packet_impl.txt`。

- 装配：`Ln7/k;.b(J version, [B payload): [B`
- 解析：`Lof/b;.m0([B):V`；头状态对象 `Lof/a;`（`a: B`=Flag，`b: I`=长度，`c: [B`=payload 缓冲）。

装配观察到的字节序：

| 偏移 | 字段 | 取值/宽度 |
|---|---|---|
| [0] | 同步字 | `0xFF`（`-1` 写入） |
| [1] | version | 1 字节（入参 long→int） |
| [2] | Flag | 1 字节，`Flag.buildValue(checksum, lengthExt)` |
| [3] | 长度 | 普通：1 字节 `fs/b.F`；长度扩展：4 字节 `fs/b.D`（putInt） |
| [3 或 4] 起 | payload | 整块裸拷贝 `fs/b.e([B, src, len, dst, off)` |
| 尾部 | 校验和 | `CHECKSUM` 置位时追加（算法/宽度见 §3 未定项） |

解析状态机 `m0`：状态 c=0 同步(`-1`)→1 version→2 Flag→3 长度（`LENGTH_EXTENSION` 时 `fs/b.n` 读 16 位拼长度，否则 1 字节）；`CHECKSUM` 时预期长度 +=8。

### 2.6 业务命令落点（消息名 → Java 类·方法，S1）
证据：`evidence/A05_string_xref.json`，`query_strings.py` 逐条命中。

| VIPC / 消息名 | 类 | 方法签名 |
|---|---|---|
| `set_anc_mode` | `com.vivo.service.settings.EarbudSettingsFetcher`；`com.vivo.vipc.SettingsServer` | `fetchEarbudsSettingsFromCommand(String, String)V`；`handleCommand(...)` |
| `set_noise_mode` | `com.android.vivo.tws.vivotws.skills.NoiseSkillImpl`；`NoiseSkillShortcut` | `processSettingEvent(c, j, EarbudSettings, String, I)V`；`perform()` |
| `set_listening_mode` | `EarbudSettingsFetcher`；`com.vivo.tws.conn.service.n`；`SettingsServer` | `fetchEarbudsSettingsFromCommand`；`o(c, j, EarbudSettings, String, I)V` |
| `set_audio_effect` | `androidx.appfunctions.o`；`TwsProvider` | `invoke(Object)Object` |
| `set_audio_effect_with_customized_sound` | `androidx.appfunctions.o` | `invoke(Object)Object` |
| `set_spatial_audio` | `EarbudSettingsFetcher`；`com.vivo.tws.conn.service.p` | `fetchEarbudsSettingsFromCommand`；`o(...)V` |
| `set_low_latency_gaming` | `EarbudSettingsFetcher`；`SettingsServer`；`hp.z` | `fetchEarbudsSettingsFromCommand`；`g(Preference, Object)Z` |
| `set_dual_connection_enable` | `cn.o`；`cn.e`；`com.vivo.tws.settings.wifiaudio.g` | `w(Z)V`；`onClick(DialogInterface, I)V`；`d(I)V` |
| `get_dual_connection_enable` | `SettingsServer`；`oj.a` | `handleCommand(...)`；`handleEarbudResponse(...)` |
| `delete_dual_connection_device` | `SettingsServer`；`cn.*` | `handleCommand(...)` |
| `set_wear_monitor` | `EarbudSettingsFetcher`；`com.vivo.tws.appfunctions.screenadapter.c`；`SettingsServer` | `fetchEarbudsSettingsFromCommand`；`invoke(Object)Object` |
| `set_volume_auto_adapt_switch` | `androidx.media3.exoplayer.s`；`EarbudSettingsFetcher`；`SettingsServer` | `p(SimpleEarInfo)V`；`fetchEarbudsSettingsFromCommand` |
| `setCodecIndexToEarbud` | `yp.b` | `f(I)V` |
| `setPhoneLHDC` | `com.vivo.service.connection.profile.A2dpHelper` | `setPhoneLHDC(BluetoothDevice)V` |
| `set_theme_tone` | `lyq.i`；`SettingsServer` | `f(BluetoothDevice, I, I, I, I, lq.a, DownloadThemeInfo)V` |
| `set_ear_effect` | `com.vivo.service.settings.c`；`SettingsServer` | `c(String, [B)V` |
| `FIND_EARPHONE`（通道 `twsconn_find_earphone`） | `IConnApiService$ServiceId` | 枚举常量 |
| 回调 `noise_control_changed` / `listening_mode_changed` / `audio_effect_changed` / `low_latency_gaming_changed` / `monitor_changed` / `ear_state_changed` / `dual_connection_changed` / `hq_codec_index_changed` | `TwsProvider`、`EarbudSettingsFetcher.receive*Ack`、`com.vivo.service.settings.c`、`aq.h` | 见 A05 xref |

### 2.7 OTA 传输层（S1）
`TransferOpCode`：SESSION_REQ=0，SYNC_REQ=1，START_TRANSFER_REQ=2，TRANSFER_DATA=3，VALIDATION_REQ=4，TRANSFER_ABORT_REQ=5；响应 = 请求 + 0x80（0x81…0x86）。OTA 完整性 MD5。证据：前序 `part_vivo_app/evidence/10_vivo_command_keys.md`。

---

## 3. GAIA / VSCP 帧结构：Java 侧定论与未定边界

### 3.1 已定论（强证据，S1）
1. **同步字**：`0xFF`（首字节）。
2. **版本字节**：紧跟同步字，1 字节。
3. **Flag 位**：bit0=`CHECKSUM`，bit1=`LENGTH_EXTENSION`；无其它已定义位。
4. **长度字段**：未扩展时 1 字节；`LENGTH_EXTENSION` 置位时走宽长度（装配侧 `putInt` 4 字节；解析侧 `fs/b.n` 读 16 位拼接——装配/解析宽度在 Java 内观察到不一致，需对包复核，见 §6 未定项）。
5. **V3 命令头打包字位划分**：feature bits23..9、type bits8..7、command bits6..0（§2.3）。
6. **payload**：本通用帧层为裸字节块；TLV/定长由各命令 payload 内部约定，帧层本身不做 TLV 封装。

### 3.2 未在 Java 定位（如实标注，不补造）
- **seq / ack 位**：头中未观察到序列号/确认位字段。
- **校验和算法与位宽**：`CHECKSUM` 仅为标志位；计算走抽象 supplier（`checksumSupplier`），算法类未在 Java 层命中，疑似 native。尾部追加宽度未在装配指令中定死。
- **加密 / 鉴权 / 密钥交换**：仅见错误状态枚举 `NOT_AUTHENTICATED / AUTHENTICATING`；握手包结构、密钥协商算法未在 Java 定位。
- **TLV 还是定长**：帧层不区分；各 command 的 payload 布局在更下层 service/native。

---

## 4. 命令 opcode 表

### 4.1 双设备 over-air 响应命令号（S1，从 `oj.a.handleEarbudResponse` 控制流重建）
证据：`evidence/A14_dual_link_opcodes.md`、`evidence/A13_cmd_ids.txt`。

| 命令（业务名） | 数值 | 十六进制 | 类·方法 | 强度 |
|---|---|---|---|---|
| `COMMAND_GET_DUAL_CONNECTION_ENABLE`（回：使能开关） | 330 | 0x14A | `Loj/a;.handleEarbudResponse(Ljc/a;)Z` | 强 |
| 回：双连连接中状态 | 585 | 0x249 | 同上 | 中 |
| `COMMAND_SET_DUAL_CONNECTION_DEVICES_STATE`（回：设备清单/连接态） | 332 | 0x14C | 同上 | 中 |
| `COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT`（回：连接结果） | 333 | 0x14D | 同上 | 强 |
| 回：本机 MAC/名称（配对用） | 607 | 0x25F | 同上 | 中 |
| 回：本机 MAC/名称（第二形态） | 608 | 0x260 | 同上 | 弱 |

### 4.2 其余命令：Java 层只见消息名，未见数值 opcode
> 下列命令的 **GAIA feature_id / command_id 数值未在 Java 常量层出现**。派发靠字符串通道名；数值构造在下层 `com.vivo.service.settings.c` / `conn.service` 或 native `.so`。表内“数值”列如实标注「未在 Java 取到」。

| 功能 | 命令名 | Java 落点（类·方法） | 数值 opcode |
|---|---|---|---|
| ANC/通透 | `set_anc_mode` | `EarbudSettingsFetcher.fetchEarbudsSettingsFromCommand` | 未在 Java 取到 |
| ANC/通透 | `set_noise_mode` | `NoiseSkillImpl.processSettingEvent` | 未在 Java 取到 |
| 通透 | `set_listening_mode` | `conn.service.n.o(...)` | 未在 Java 取到 |
| EQ/音效 | `set_audio_effect` | `appfunctions.o.invoke` | 未在 Java 取到 |
| 音效 | `set_audio_effect_with_customized_sound` | `appfunctions.o.invoke` | 未在 Java 取到 |
| 空间音频 | `set_spatial_audio` | `conn.service.p.o(...)` | 未在 Java 取到 |
| 低延迟游戏 | `set_low_latency_gaming` | `EarbudSettingsFetcher`；`hp.z.g` | 未在 Java 取到 |
| 双连（请求） | `set_dual_connection_enable` | `cn.o.w(Z)V` | 未在 Java 取到 |
| 双连（删除） | `delete_dual_connection_device` | `SettingsServer.handleCommand` | 未在 Java 取到 |
| 双连（拒绝） | `GAIA_DUAL_LINK_REJECT` | App 字符串表无命中 | 未在 Java 取到 |
| 编码 | `setCodecIndexToEarbud` | `yp.b.f(I)V` | 未在 Java 取到 |
| 编码 | `setPhoneLHDC` | `A2dpHelper.setPhoneLHDC(BluetoothDevice)V` | 未在 Java 取到 |
| 编码 | `get_hq_current_codec` / `fetchHqCodecConfig/Index` | `SettingsServer`；`aq.h.a(Response)`；`EarbudSettingsFetcher.receiveHqCodecIndex` | 未在 Java 取到 |
| 查找耳机 | `FindEarphone*` / `twsconn_find_earphone` | `ServiceId.FIND_EARPHONE` | 未在 Java 取到 |
| 佩戴 | `set_wear_monitor` | `EarbudSettingsFetcher`；`screenadapter.c.invoke` | 未在 Java 取到 |
| 音量自适应 | `set_volume_auto_adapt_switch` | `exoplayer.s.p(SimpleEarInfo)V` | 未在 Java 取到 |
| 主题/音色 | `set_theme_tone` | `lyq.i.f(...)` | 未在 Java 取到 |
| 耳效 | `set_ear_effect` | `service.settings.c.c(String,[B)V` | 未在 Java 取到 |

### 4.3 Qualcomm gaiaclient 侧
`com.qualcomm.qti.gaiaclient.core.*`（42 类，S1）未检出 feature_id/command_id 整型常量；空中 GAIA 命令号不在该 Java 层。

---

## 5. codec specific3 / specific4 位定义边界定论

### 5.1 现场能力值（前序取证）
- `mCodecSpecific3 = 8192 = 0x2000`（bit13）
- `mCodecSpecific4 = 167772160 = 0x0A000000`（bit25 + bit27）

### 5.2 Java 层结论（S2 intact OPlus 基线，强）
证据：`evidence/A06_a2dp_codec.txt`。

`com.android.bluetooth.a2dp.A2dpCodecConfig` 只持有：
- `BluetoothCodecConfig[] mCodecConfigPriorities` / `mCodecConfigOffloading`；
- 各 codec 优先级整型字段（Sbc/Aac/Aptx/AptxHd/AptxAdaptive/Ldac/Opus/LhdcV3/Lhdcv5）；
- 仅调 `sameCodecSpecificParameters(BluetoothCodecConfig)` 做整对象比较。

`specific3 / specific4` 是 `android.bluetooth.BluetoothCodecConfig` 的**不透明 int 字段**，由 native/AVDTP 能力透传；**Java 服务层不命名、不划分其位段语义**。未在任何 intact dex 字符串/方法名中检出 `buildCodecSpecific3/4`。

### 5.3 未证实
aptX Adaptive 位段（r2.1 / lossless 等）属 Qualcomm 规范与 native codec 库，Java 层无映射；`0x2000`、`0x0A000000` 各 bit 的 vendor 语义**未在 Java 取证证实**，不得在移植方案中硬编码解释。

---

## 6. metadata DB：Java 读写列与取值域（S2 intact 基线，强）

证据：`evidence/A07_metadata.txt`、`A08_policy_entities.txt`、`A11_schema_props.md`。

Room 表 `metadata`；DAO `com.android.bluetooth.btservice.storage.MetadataDao`（接口 `insert` / `load`）；实体 `Metadata`。INSERT OR REPLACE 全列 64 个（`MetadataDao_Impl$1.createQuery()` 字符串）。

### 6.1 连接策略列（19 个整型 `*_connection_policy`）
`a2dp_`、`a2dp_sink_`、`hfp_`、`hfp_client_`、`hid_host_`、`pan_`、`pbap_`、`pbap_client_`、`map_`、`sap_`、`hearing_aid_`、`hap_client_`、`map_client_`、`le_audio_`、`volume_control_`、`csip_set_coordinator_`、`le_call_control_`、`bass_client_`、`battery_` 各自 `connection_policy`。

- 取值域（AOSP SDK 标准）：`BluetoothDevice.CONNECTION_POLICY_UNKNOWN = -1`，`ALLOWED = 0`，`FORBIDDEN = 1`。

### 6.2 音频策略列（3 个）
`call_establish_audio_policy`、`connecting_time_audio_policy`、`in_band_ringtone_audio_policy`（对应 `AudioPolicyEntity`：`callEstablishAudioPolicy` / `connectingTimeAudioPolicy` / `inBandRingtoneAudioPolicy`）。

### 6.3 其余标量/偏好列
`address`、`last_active_time(J)`、`is_active_a2dp_device(Z)`、`isActiveHfpDevice(Z)`、`preferred_output_only_profile`、`preferred_duplex_profile`、`active_audio_device_policy`、`is_preferred_microphone_for_calls(Z)`、`key_missing_count`、`a2dpSupportsOptionalCodecs`、`a2dpOptionalCodecsEnabled`、`le_audio_unicast_client_input_codec_config_preference_list`、`le_audio_unicast_client_output_codec_config_preference_list`。

### 6.4 二进制元数据列（`CustomizedMetadataEntity`，`[B` BLOB）
`manufacturer_name`、`model_name`、`software_version`、`hardware_version`、`companion_app`、`main_icon`、`is_untethered_headset`、`untethered_left/right/case_icon`、`untethered_left/right/case_battery`、`untethered_left/right/case_charging`、`enhanced_settings_ui_uri`、`device_type`、`main_battery`、`main_charging`、`main_low_battery_threshold`、`untethered_left/right/case_low_battery_threshold`、`spatial_audio`、`fastpair_customized`、`le_audio`、`gmcs_cccd`、`gtbs_cccd`、`exclusive_manager`、`zoomed_in_icon`。

### 6.5 vivo 同名类（S3，弱）
损坏 apex 内存在同名 `btservice.storage.Metadata` / `MetadataDao` / `MetadataDatabase` / `CustomizedMetadataEntity`；方法体不可复核。

### 6.6 未证实（任务假设列）
`ServiceLe`、`LeAudioAutoconnect`、`LeAudioHandlesBin` 等所谓 vivo 私有 DB 列：在 intact schema 与损坏 apex 字符串中**均未检出**，标未证实。

---

## 7. 与 OPlus ColorOS 基线对照（S2 intact，强）

| 能力 | vivo（S3 名字表 + S1 App） | OPlus 基线（S2，可复核） |
|---|---|---|
| LEA 中枢 | `VivoLeAudioManager`、`BtVcdLea`、`BtVcdCsip` | `OplusLeAudioPhonePolicyExt`（`com.oplus.bluetooth.leaudio`） |
| 双模式/双连 | `DualPhoneInterconnection`、`DualPhoneAppleGattServer` | `OplusDualModeManagerImpl`（`AclState`/`LeAudioCallbackImpl`/`PreferenceChangeCallbackImpl`） |
| 活跃设备路由 | `A2dpDynamicRouter`、`OsmoAudioManager` | `OplusActiveDeviceManagerExtImpl`（`AudioModeChangedListener`/Handler） |
| 双连支持属性 | — | `persist.bluetooth.dualconnection.supported`、`persist.bluetooth.enable_dual_mode_audio`、`persist.oplus.dual_connection_preference_enabled` |
| 低延迟 | `SbcLowLatancy`、`GameModeManager` | `persist.bluetooth.a2dp.low_latency(_mode/_v3)`、`persist.bluetooth.ll.lc3_coex_exit_timeout` |
| metadata | `storage.Pbapdata*`（PBAP 私有库） | `btservice.storage.Metadata*`（§6） |

> 移植参照点：OPlus 的 LEA/双连策略类为可复核基线；vivo 同名服务类仅取名字与接口声明，行为需在 native/服务层进一步取证。

---

## 8. 未证实项汇总（不得当作定论使用）

1. 空中 GAIA/VSCP `feature_id`、`command_id` 数值（除 §4.1 双连 6 个响应号）：Java 常量层未见，位于下层 service/native。
2. 帧 seq/ack 位；校验和算法与位宽；加密/鉴权密钥交换结构。
3. specific3/4 各 bit 的 vendor 语义。
4. `ServiceLe` / `LeAudioAutoconnect` / `LeAudioHandlesBin` 等 vivo 私有 DB 列。
5. 蓝牙 APK 包名 / versionName（损坏 manifest 0B）。
6. SPP `0x8207`：六版固件与 App 均无字符串/常量命中；命中的 `8207` 为哈希/行号噪声，ColorOS 抓到的 `8207` 是载荷二进制值，非 UUID/channel 常量。
