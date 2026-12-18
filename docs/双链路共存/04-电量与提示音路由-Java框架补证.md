# 现象 A/B 的 Java/框架层静态补证（Bluetooth.apk + oplus_bluetooth_common_ext.jar + 系统服务 jar）

- 机型 PJZ110（一加 13），ColorOS/Android 17，root；对端 vivo TWS 3 Pro，`a4:90:ce:1d:cd:af`。
- 本轮为**只读静态分析**：未改手机、未改 Codex 项目、未覆盖已有文件；已复用前序 `Bluetooth.apk`、`oplus_bluetooth_common_ext.jar` 的 androguard 上下文，并按需只读 pull 设备侧 jar 到工作区解析。
- 结论口径与既有报告 `findings_battery_route.md`（栈日志/native 侧）、`findings_java_ext.md`（双链路仲裁）保持一致；本文只补 Java/框架层可核的类/方法/smali 锚点。
- 证据分级：**【直接证据】**=反汇编原文可核对；**【推断】**=由多条直接证据归纳；**【未证实】**=本轮 Java/反汇编未定位到，需 native 或运行期进一步验证。

## 解析素材清单（工作区中间产物，非交付物）

| jar / apk | 设备路径 | 解析结果 |
|---|---|---|
| Bluetooth.apk | `/system/app/Bluetooth/Bluetooth.apk`（工作区已解压 3 个 dex） | 12166 类，电量/上下文相关类与方法已导出 smali |
| oplus_bluetooth_common_ext.jar | `/system/framework/oplus_bluetooth_common_ext.jar` | 1186 类，OPlus 电量/LEA 通道类已导出 smali |
| services.jar | `/system/framework/services.jar`（44.6 MB，4 dex） | 标准 AOSP 音频服务；OPlus 钩子类已定位 |
| oplus-services.jar | `/system/framework/oplus-services.jar`（30.7 MB） | OPlus 音频路由/服务扩展 |
| oplus-framework.jar | `/system/framework/oplus-framework.jar`（12.5 MB） | 框架侧 AudioManagerExtImpl 等 |
| oplus-subsystem-service.jar / -ext.jar、subsystem-framework.jar | `/system/system_ext/framework/`、`/system/framework/` | 仅射频/IMS/遥测，无音频路由策略类 |
| audiosphere.jar、oplus-virtual-audio-policy.jar、soc_bluetooth_ext.jar | `/system/system_ext/framework/` | 高通 AudioSphere / OPlus VDC 虚拟设备策略 |

> 设备侧确认：`/system_ext/framework/services.jar`、`/system/system_ext/framework/services.jar` **均不存在**（`ls` 报 No such file），无需再查。

---

## 一、现象 A：LE Audio(LC3) 激活时系统不显示耳机电量

### A.1 BAS(GATT 电量服务)客户端在 APK 中的实现与 UUID 门槛

**锚点类/方法**

- `com/android/bluetooth/bas/BatteryService`（BAS profile 服务）
  - `connect(BluetoothDevice): Z`
  - `canConnect(BluetoothDevice): Z`
  - `handleBatteryChanged(BluetoothDevice, int)`
- `com/android/bluetooth/bas/BatteryStateMachine`（GATT 连接状态机）
  - `connectGatt(...)`；GATT 发现服务回调在内部 `BatteryStateMachine$GattCallback`（本轮未逐方法通读）
- `com/android/bluetooth/bas/BassClientService`：广播音频扫描同步（BASS），**与单播电量无关**，勿混淆。

**【直接证据】UUID 缺失即不建 GATT 链**

`BatteryService.connect` 中先用 `AdapterService.getRemoteUuids(device)` 取 UUID，再与 `BluetoothUuid.BATTERY`(0x180F) 做 `Util.arrayContains` 判断；不含则直接返回 false，日志即栈里的 `Cannot connect to ...: Remote does not have Battery UUID`：

```
invoke-virtual ... getRemoteUuids(BluetoothDevice)[Landroid/os/ParcelUuid;
sget-object    v4, Landroid/bluetooth/BluetoothUuid;->BATTERY Landroid/os/ParcelUuid;
invoke-static  v2, v4, Lcom/android/bluetooth/Util;->arrayContains(...)Z
if-nez v2, +00ah
const-string   v0, " : Remote does not have Battery UUID"
```

另有 OPlus 互斥名单闸：`interopGetPlatformString("oplusNotReadBatteryLevel")` + `interopDatabaseMatch(...)`，命中则打印 `Don't connect battery service to this device otherwise it will cause errors` 并拒绝连接（【直接证据】`BatteryService.connect`）。

**【直接证据】BAS 连上后上报的是“BAS 来源”标志**

`BatteryService.handleBatteryChanged` → `AdapterService.setBatteryLevel(device, level, true)`（第 3 参 `fromBas=true`）；HFP 通道该标志为 `false`（见 A.2）。

### A.2 电量字段、赋值来源与合并优先级（APK 侧）

**锚点类/方法**

- `com/android/bluetooth/btservice/RemoteDevices$DeviceProperties`
  - 字段：`mBatteryLevelFromBatteryService`（BAS）、`mLastBatteryLevelFromBatteryService`、`mBatteryLevelFromHfp`（HFP）
  - 方法：`setBatteryLevelFromBatteryService(int)`、`setBatteryLevelFromHfp(int)`、`getBatteryLevel()`
- `com/android/bluetooth/btservice/RemoteDevices`
  - `updateBatteryLevel(BluetoothDevice, int, boolean fromBas)`
  - `resetBatteryLevel(BluetoothDevice, boolean fromBas)`
  - `onHfIndicatorValueChanged(...)` / `onAgBatteryLevelChanged(...)` / `onVendorSpecificHeadsetEvent(...)`
- `com/android/bluetooth/btservice/AdapterService#setBatteryLevel(BluetoothDevice, int, boolean)`

**【直接证据】两个来源分别落不同字段，无“仅经典连接才更新”的传输层判断**

`RemoteDevices.updateBatteryLevel(device, level, fromBas)`：`fromBas==true` → `setBatteryLevelFromBatteryService(level)`；否则 → `setBatteryLevelFromHfp(level)`。方法体内**没有**按 ACL/LE 传输类型或连接状态再门控；来源标志只决定写入哪个字段。

**【直接证据】合并优先级：BAS 当前 > BAS 缓存 > HFP**

`DeviceProperties.getBatteryLevel()`：

```
if (mBatteryLevelFromBatteryService != -1) return 该值;
if (mLastBatteryLevelFromBatteryService != -1) return 该缓存;
return mBatteryLevelFromHfp;
```

即 BAS 从未上报（两者均为 -1）时，才回落到 HFP 缓存值。

**【直接证据】HFP BIEV 入口：indicator id 2 → 写 HFP 字段**

`RemoteDevices.onHfIndicatorValueChanged(device, indicatorId, value)`：

```
const/4 v0, 2
if-ne  v3, v0, +006h
const/4 v3, 0
invoke-virtual ... updateBatteryLevel(device, value, false)   // fromBas=false
```

这与栈日志 `bta_ag_parse_biev_response: BIEV indicator id 2, value 81` → `Updated device ... battery level to 81%` 对齐：**当前 Java 层唯一实际写入电量的通道是经典 HFP BIEV**。

**【直接证据】updateBatteryLevel 的全部调用方（APK 内）**

| 调用方 | 通道 | fromBas |
|---|---|---|
| `RemoteDevices.onHfIndicatorValueChanged` | HFP BIEV | false |
| `RemoteDevices.onAgBatteryLevelChanged` | AG/通话侧指示 | false |
| `RemoteDevices.onVendorSpecificHeadsetEvent` | 厂商私有 HFP 事件 | false |
| `BatteryStateMachine.updateBatteryLevel` → `BatteryService.handleBatteryChanged` | BAS GATT | true |

**未发现任何 `le_audio/LeAudioService` 或 LEA 路径调用 `updateBatteryLevel`/`setBatteryLevel`**（【直接证据】全 APK 方法引用扫描）。

**【未证实】`LeAudioService.readBatteryLevel(BluetoothDevice)`**：仅按 MTK 私有 UUID（`MTK_Battery_Level_UUID`）从 `mGattConnDevMap` 取 GATT 读特征；APK 内无外部调用方，也不回调 `updateBatteryLevel`。本机型为高通平台，该路径是否被 ext/native 触发，本轮未证实。

### A.3 OPlus 电量通道（ext jar）订阅源：只挂经典/厂商私有通道，LEA 不参与

**锚点类/方法**

- `com/oplus/bluetooth/btservice/OplusRemoteDevicesExtImpl`
  - 内部类 `OplusDeviceProperties`（字段 `mBatteryInfo[I]`、`mConnected`、`mLowBatteryNotify`）
  - `notifyBatteryLevelChanged(BluetoothDevice, [I])`
  - `doReportBatteryLevelChanged(BluetoothDevice, [I])`
  - `sendBatteryLevelChangedBroadcast(...)` / `oplusSendBatteryLevelChangedBroadcast(...)`
  - `oplusAclStateChangeCallback(BluetoothDevice, int transport, int state, int reason)`
  - `resetOplusDevicePropertiesOnAclDisconnected(BluetoothDevice, int transport)`
  - `onHfpConnectionStateChanged(...)`
- `com/oplus/bluetooth/btservice/OplusAdapterServiceExtImpl`
  - `updateBatteryLevel(BluetoothDevice, int)`、`storeDeviceBattery(...)`、`getBatteryInfo(...)`
- `com/oplus/bluetooth/leaudio/OplusLeAudioRemoteDevice#haveConnectedLeaDevice(BluetoothDevice)`

**【直接证据】OPlus 电量数组校验与更新**

`OplusDeviceProperties.updateBatteryInfoIfChanged(device, info[])`：要求数组长度 ≥6；元素为 -1/255 视为无效，有效值 `& 0x7f`；与旧值 `Arrays.equals` 相同则跳过。`OplusRemoteDevicesExtImpl.notifyBatteryLevelChanged` 先判低电通知，再更新属性，最后 `doReportBatteryLevelChanged`。

**【直接证据】上报时取左右耳电量最小值，回写标准通道**

`doReportBatteryLevelChanged`：取 `min(左右耳)` → `AdapterService.setBatteryLevel(device, level, false)`（HFP 来源标志）；再向已注册的 extend-feature 回调逐个 `onBatteryLevelChangedCallback(device, info)`。

**【直接证据】ext jar 内 `notifyBatteryLevelChanged`/`updateBatteryLevel` 的调用来源**（全 ext 引用扫描）：

| 调用方类 | 通道性质 |
|---|---|
| `com/oplus/bluetooth/feature/airpods/AirPodsManager` | Apple 私有协议 |
| `com/oplus/bluetooth/feature/atext/OplusThirdPartyEarbudAtHandler` | 第三方耳机 ATEXT 厂商私有事件（`handleBatteryStatusEvent` / `handleMetaInfoReportEvent`） |
| `com/oplus/bluetooth/feature/nativechannel/OplusBtDualSync` | 原生私有通道同步 |

**【推断】** 上述来源均挂在经典链路/厂商私有协议侧；ext jar 内**没有** LEA/LeAudio 电量订阅或回调类（仅 `OplusLeAudioPhonePolicyExt.initBatteryPriority` 涉及“profile 优先级策略”，不是电量上报）。

**【直接证据】ACL 断开即清空缓存，且清空逻辑带 LEA 感知**

- `oplusAclStateChangeCallback`：`state != 0`（已连）→ 清 `mLastBatteryLevelBroadcastTime=0`、`setConnected(true)`；`state == 0`（断开）→ `setConnected(false)` 并调 `resetOplusDevicePropertiesOnAclDisconnected(device, transport)`。
- `resetOplusDevicePropertiesOnAclDisconnected` → `OplusDeviceProperties.reset()`：`mBatteryInfo = null`，并清穿戴/降噪/低电通知等缓存。
- APK 侧 `RemoteDevices.resetBatteryLevel` 同样把 BAS/HFP 电量置 -1；**但先查 LEA 状态**：`IOplusLeAudioRemoteDevice.haveConnectedLeaDevice(device)` 为 true 时打印 `resetBatteryLevel(): haveConnectedLeaDevice, do not reset battery` 并**跳过清空**。
- `haveConnectedLeaDevice` 实现（ext `OplusLeAudioRemoteDevice`）：经 `IOplusAdapterServiceExt.isLeAudioDevice(addr)` 排除后，查 `LeAudioService.getGroupDevices(device)` 且 `getConnectionState(...)==2`(CONNECTED) 才算已连 LEA。

**【推断】** 即：HFP 断开触发清电量时，若 LEA 仍连着则缓存被保留；但这条规则只“保护旧缓存不被清”，**并不新增 LEA 电量来源**。现场“LEA 激活后面板不显示电量”与“Java 层不存在 LEA 电量上报通道”一致；旧 HFP 缓存是否残留/何时被清，取决于断开顺序与 `haveConnectedLeaDevice` 判定，属运行期时序问题（【未证实】具体到本次 81% 缓存的去留）。

### A.4 现象 A 小结（Java/框架层）

1. **【直接证据】** 标准 BAS(GATT 0x180F) 通道：UUID 缺失即拒连（`BatteryService.connect`），本耳机 GATT 侧无 BAS，该通道不可用。
2. **【直接证据】** Java/ext 层电量来源只有 HFP BIEV、AG 指示、厂商私有事件；全 APK/ext 扫描未见 LEA 电量订阅或回调。
3. **【推断】** LEA 激活后经典 HFP 断开，HFP 电量上报中断；Java 层没有第二条 LEA 电量通道补上，面板只能保留旧缓存或置空——与现场“不显示电量”一致。
4. **【未证实】** 私有协议（AT/双同步/AirPods）是否在 LEA 下仍经原生通道上报电量；`LeAudioService.readBatteryLevel` 是否被 native 触发。

---

## 二、现象 B：通知/提示音/铃声不走耳机而走扬声器

### B.1 Java 侧 ContextType 常量与优先级（APK 内直接锚点）

**锚点类**：`com/android/bluetooth/le_audio/PeripheralPolicyManager`（Kotlin，`CONTEXT_TYPE_*` 常量在 `<clinit>` 初始化）。

**【直接证据】ContextType 位定义（与蓝牙 LE Audio 标准一致）**

| 常量 | 位值(hex) | 说明 |
|---|---|---|
| `CONTEXT_TYPE_UNSPECIFIED` | 0x0001 | 未指定 |
| `CONTEXT_TYPE_CONVERSATIONAL` | 0x0002 | 通话/会话 |
| `CONTEXT_TYPE_MEDIA` | 0x0004 | 媒体 |
| `CONTEXT_TYPE_GAME` | 0x0008 | 游戏 |
| `CONTEXT_TYPE_INSTRUCTIONAL` | 0x0010 | 教学/指引 |
| `CONTEXT_TYPE_VOICE_ASSISTANTS` | 0x0020 | 语音助手 |
| `CONTEXT_TYPE_LIVE` | 0x0040 | 直播 |
| `CONTEXT_TYPE_SOUND_EFFECTS` | 0x0080 | 音效 |
| `CONTEXT_TYPE_NOTIFICATIONS` | **0x0100** | 通知 |
| `CONTEXT_TYPE_RINGTONE` | **0x0200** | 铃声 |
| `CONTEXT_TYPE_ALERTS` | **0x0400** | 告警 |
| `CONTEXT_TYPE_EMERGENCY_ALARM` | **0x0800** | 紧急警报 |

**【直接证据】** 现场可用上下文掩码 `0x009F` = 0x0001|0x0002|0x0004|0x0008|0x0010|0x0020|0x0080，即 UNSPEC/CONV/MEDIA/GAME/INSTR/VOICE_ASSIST/SFX；**NOTIF(0x100)/RING(0x200)/ALERTS(0x400)/EMERG(0x800) 位均为 0**，与给定事实一致。

**【直接证据】Java 侧策略按“上下文位 + 优先级”仲裁，不按 AudioAttributes usage 选设备**

- `isStreamTypeAllowed(device, context)`：先取 `getEnabledStreamTypes(device)`，再在 `STREAM_TYPE_CONTEXT_MAP` 中按上下文位与已使能位做 `and`，命中且在允许列表内才放行。
- `getContextPriority(context)` / `getHighestPriorityContext(availableMask)`：在 `CONTEXT_PRIORITIES` 映射内按位匹配取最高优先级。
- `LeAudioService.isGroupAvailableForStream(groupId)`：只校验 descriptor 存在、`mAutoActiveModeEnabled` 开启、`mAvailableContexts != 0`；**Java 层不在此做“某上下文位是否被 available 掩码排除”的逐位判断**。

### B.2 usage → ContextType 映射位置：不在 Java/APK，属 native 栈

**【直接证据】** 全 APK 未定义独立 `AudioContextType` 类；`StreamStartRequestInfo.audioContextType` / `LeAudioStream.audioContextType` 由 native 回调带入 Java；`AudioAttributes.getUsage()` 在 `le_audio` 包内仅 `AudioProxy.createHwAudioSource` 构造 `AudioAttributes$Builder` 时使用，未见 usage→context 位映射表。

**【未证实】** `GetAudioContextsFromSourceMetadata` 的 Java 对应、通知/铃声 usage 映射到 NOTIF/RING/ALERTS/EMERG 位的具体代码，位于蓝牙原生栈 / AudioSystem native（`libbluetooth_jni.so` / bt 栈），本轮 Java 反汇编未覆盖；栈日志 `chooseAvailableContextType: Using MEDIA as default context type` 即出自该 native 选择路径。

**【推断】** 通知/铃声/告警/紧急类 usage 在 native 被映射到 NOTIF/RING/ALERTS/EMERG 上下文位；而耳机上报的 available 掩码 `0x009F` 不含这些位，native 在选择/建立 LEA 流时无法把该 usage 对到可用上下文（默认回落到 MEDIA），对应流不在 LEA 设备上建立，最终落到系统默认输出（扬声器）。这解释了“媒体走耳机、通知/提示音/铃声走扬声器”的现象，但**位级排除判定在 native，Java 侧只能从常量与掩码缺位间接印证**。

### B.3 系统服务侧 OPlus 音频策略扩展排查（services.jar / oplus-services.jar）

#### B.3.1 已定位的 OPlus 音频相关类

**services.jar（标准 AOSP + 少量 OPlus 钩子）**

- `com/android/server/audio/AudioDeviceBroker$oplusBtDeviceInfo`
- `com/android/server/audio/AudioServiceSocExtImpl`、`BtHelperSocExtImpl`、`IAudioServiceExt`
- 未发现名为 `AudioManagerExtImpl`/`MR2SystemProvider`/`OplusAudioPolicy*` 的音频策略类。

**oplus-services.jar（OPlus 服务侧）**

| 类 | 职责（据方法/字符串锚点） |
|---|---|
| `com/android/server/audio/OplusAudioRoutePolicy`（+ `RoutePolicyHandler`、`RouteClientStateForDelete`） | 通信设备（通话/SCO/LE 路由）仲裁与超时回收：`recoverRouteForLe/Sco/Spk`、`checkBuildRouteForLe/Sco/Spk`、`checkSelectRouteClient`，按 uid/deviceType/mode owner 管理 |
| `com/android/server/audio/AudioDeviceBrokerExtImpl` | LE/SCO/SPK 路由建立、AVRCP 绝对音量、BLE VC 绝对音量、LEA 共存模式、假 HFP 广播重试 |
| `com/android/server/audio/AudioServiceExtImpl` | 音量分组（ring/music/alarm/notification 扬声器档位）、静音、空间音频、铃声播放状态、`setBleRingPlaybackActive` 等 |
| `com/android/server/audio/AudioDeviceInventoryExtImpl`、`AlertSliderAudioPolicy`、`OplusAudioServiceEnhance`、`OplusHeadsetFadeIn` | 设备清单扩展、AlertSlider 滑杆策略、增强功能、入耳淡入 |

#### B.3.2 是否“对非媒体 usage 强制走扬声器”

**【直接证据】OPlus 路由仲裁按“通信路由客户端 + mode owner + deviceType”，不按 AudioAttributes usage**

- `OplusAudioRoutePolicy` 的 `recoverRouteForLe/Sco/Spk` 与 `checkBuildRouteForLe/Sco/Spk` 均先查 `hasCommunicationRouteClientForUid(uid, type)`，再经 `AudioManager.getDeviceInfoFromType(deviceType)` 取设备、`setCommunicationDevice(...)`；入参是 uid/deviceType/mode，**没有** usage/streamType 入参。
- `AudioDeviceBrokerExtImpl.checkBuildRouteForSpk` 同样基于通信路由客户端与设备类型，未按 usage 选择扬声器。
- `AudioServiceExtImpl` 内 `getUsage()` 仅出现在 `setBleRingPlaybackActive`（标记 BLE 铃声播放是否活跃）与音量/震动分类逻辑；未见“非媒体 usage 强制切扬声器”的分支。

**【直接证据】存在一套“重定向输出（redirect output）”按 App 配置通道，但非按 usage 硬切扬声器**

`AudioServiceExtImpl` 内有一组重定向相关方法：

- `processRedirectSettingEvent(int)` / `processRedirectSettingEvent(int, String)`：查询内容 Provider（字段 `device`、`selected_apps`、`effective_mode`、`switch_status`），取出被重定向的 App 名单与开关，经 `AudioSystem.setParameters` 下发 `oplus_redirect_output_setting_enable=<bool>` 与 `oplus_redirect_output_setting_a2db_apps=<pkg 列表>`。
- `updateRedirectOutputEnable(boolean)`：同样 `AudioSystem.setParameters` 下发使能位。
- `checkRedirectOutputInfoWhenBTDevConnected(BluetoothDevice, int profile)`：BT 设备连接/断开时通过 `IAudioServiceWrapper.oplusSendMsg(...)` 通知该通道。
- `isNeedRetNotifiStream()`：依据 `getRingerModeInternal()` + `AudioSystem.isStreamActive(...)` / `isStreamActiveRemotely(...)` 判断通知流是否需要保留；**不直接选扬声器设备**。
- `updateRingtonePlaybackActive(int, List<AudioPlaybackConfiguration>)`：遍历播放配置，按 `AudioAttributes.getUsage()` 记录铃声播放是否活跃。

**【推断】** 该重定向通道是“用户按 App 选择是否不走蓝牙”的设置型功能，名单与开关最终都下沉到 AudioSystem native 生效；Java 层**没有**写死“通知/铃声/告警 usage 一律走扬声器”的分支。本次该名单是否包含本场景 App、开关是否打开，**【未证实】**（需查对应 Provider 数据库 / `dumpsys audio` 参数）。

**【直接证据】`MR2SystemProvider` 与音频路由无关**

services.jar classes2.dex 中存在 `MR2SystemProvider`，相邻符号为 `MR2ProviderWatcher`、`MR2ServiceImpl`、`MSG_ACCESSIBILITY_SHORTCUT` 等 MR2 服务消息，未发现其引用音频设备/usage/扬声器路由；**【未证实】** 其与本次音频走扬声器存在关联。

**【未证实】** 在 services.jar / oplus-services.jar / oplus-framework.jar 中，未检索到 `AudioContextType`、`getAudioContexts`、`forceSpeaker`/`force_speaker` 等按上下文或 usage 强制扬声器的 Java 实现；Java 框架层**未发现**“把通知/铃声/告警强制路由到扬声器”的 OPlus 策略代码。设备选择最终由 native AudioPolicyManager/AudioSystem 依据设备能力与上下文掩码决定，Java 服务侧主要做通信设备仲裁与设置参数下发。

#### B.3.3 其它素材排查

- `oplus-virtual-audio-policy.jar#VirtualAudioPolicy`：VDC 虚拟设备音频混响注册，按 uid/usage 建 `AudioMixingRule`，通用设备策略，不含扬声器强制规则。
- `audiosphere.jar`：高通 AudioSphere 参数监听，无路由策略。
- `oplus-subsystem-service*.jar`、`subsystem-framework.jar`：射频/IMS/遥测域，无音频路由策略类。

### B.4 关于 `ringtone supported: true` 的边界说明

**【直接证据】** `LeAudioService.updateInbandRingtoneForTheGroup` 按 LEA 组/TBS 能力置 `mLeAudioIsInbandRingtoneSupported`，日志 `ringtone supported: true`；这是**通话内振铃（in-band ringtone）**能力标记，与“通知音/提示音/系统铃声是否走 LEA 输出”不是同一路由。`HeadsetService`/`TbsService` 的 in-band ringing 走 `persist.bluetooth.disableinbandringing` 开关；不应把“通话内振铃支持”当作“通知/铃声已路由到耳机”的证据。

### B.5 现象 B 小结（Java/框架层）

1. **【直接证据】** Java 侧 ContextType 常量与标准一致；可用掩码 `0x009F` 确实不含通知/铃声/告警/紧急位。
2. **【直接证据】** OPlus 服务侧路由仲裁只按通信路由客户端/设备类型/mode；另有按 App 配置的“重定向输出”通道（`processRedirectSettingEvent` → `AudioSystem.setParameters`），但 Java 层未写死按 usage 把非媒体流强制到扬声器。
3. **【推断】** 通知/提示音/铃声走扬声器的主因更可能在 **native LEA 上下文匹配**：对应 usage 映射到的 NOTIF/RING/ALERTS/EMERG 位不在耳机 available 掩码内，流无法在 LEA 设备建立；Java 框架层未见“强制扬声器”策略。重定向输出名单是否命中本场景，属另一独立变量，未证实。
4. **【未证实】** usage→context 位映射的 native 代码、AudioPolicyManager 对缺上下文位流的设备回落细节；redirect 名单/开关当前值；需反汇编 `libbluetooth_jni.so` / bt 栈或抓取 `dumpsys media.audio_policy` 实时流路由进一步核实。

---

## 三、未证实 / 边界清单

| 项 | 状态 | 说明 |
|---|---|---|
| LEA 下是否有私有协议经原生通道上报电量 | 未证实 | ext 扫描未见 LEA 电量回调；私有通道（AT/双同步/AirPods）是否在 LEA 期活跃需运行期/native 核实 |
| `LeAudioService.readBatteryLevel` 是否被触发 | 未证实 | MTK 私有 UUID 路径，APK 内无外部调用方 |
| usage→ContextType 映射代码位置 | 未证实 | 在蓝牙栈/AudioSystem native，本轮 Java 未覆盖 |
| native 对缺上下文位流的设备回落逻辑 | 未证实 | 需反汇编 native 或实时 audio_policy dump |
| redirect output 名单/开关当前是否命中本场景 | 未证实 | 需查对应 Provider 数据库 / `dumpsys audio` 参数 |
| `MR2SystemProvider` 与音频路由关系 | 未证实 | 相邻符号指向 MR2 服务消息，未见音频引用 |
| 本次 81% HFP 缓存最终去留 | 未证实 | 取决于 HFP/LEA 断开连接时序与 `haveConnectedLeaDevice` 判定 |

## 四、复现用锚点索引（便于回查）

**APK（Bluetooth.apk）**

- `bas/BatteryService#connect`、`bas/BatteryService#handleBatteryChanged`、`bas/BatteryStateMachine#connectGatt`（GattCallback 内部类）
- `btservice/RemoteDevices$DeviceProperties#getBatteryLevel`、`#setBatteryLevelFromBatteryService`、`#setBatteryLevelFromHfp`
- `btservice/RemoteDevices#updateBatteryLevel`、`#resetBatteryLevel`、`#onHfIndicatorValueChanged`
- `btservice/AdapterService#setBatteryLevel`
- `le_audio/PeripheralPolicyManager`（`CONTEXT_TYPE_*`、`STREAM_TYPE_CONTEXT_MAP`、`CONTEXT_PRIORITIES`）
- `le_audio/LeAudioService#isGroupAvailableForStream`、`#readBatteryLevel`、`#updateInbandRingtoneForTheGroup`

**ext jar（oplus_bluetooth_common_ext.jar）**

- `btservice/OplusRemoteDevicesExtImpl#notifyBatteryLevelChanged`、`#doReportBatteryLevelChanged`、`#oplusAclStateChangeCallback`、`#resetOplusDevicePropertiesOnAclDisconnected`、`#getBatteryInfo`
- `btservice/OplusRemoteDevicesExtImpl$OplusDeviceProperties#updateBatteryInfoIfChanged`、`#reset`
- `btservice/OplusAdapterServiceExtImpl#updateBatteryLevel`
- `leaudio/OplusLeAudioRemoteDevice#haveConnectedLeaDevice`

**系统服务 jar**

- `services.jar`：`server/audio/AudioDeviceBroker$oplusBtDeviceInfo`、`AudioServiceSocExtImpl`、`BtHelperSocExtImpl`
- `oplus-services.jar`：`server/audio/OplusAudioRoutePolicy`、`AudioDeviceBrokerExtImpl`、`AudioServiceExtImpl`（`processRedirectSettingEvent`、`updateRedirectOutputEnable`、`checkRedirectOutputInfoWhenBTDevConnected`、`isNeedRetNotifiStream`、`updateRingtonePlaybackActive`）、`AudioDeviceInventoryExtImpl`
