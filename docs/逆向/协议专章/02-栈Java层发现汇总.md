# vivo X200 Ultra 蓝牙栈 Java / APK 扩展层分析结论

> 子任务：`vivo 栈 Java 层`。只读镜像，未改手机/未改代码/未改镜像。
> 分析对象：BT apex 内蓝牙服务 APK（AOSP 栈 + `com.android.bluetooth.vivo.*` 私有扩展）。
> 强度：**强** = 类/方法/字段名 + 字符串/属性键/UUID/SQL 多重互证；**中** = 名称或字符串单向证据，未反编译方法体；**弱** = 仅字符串邻近线索。
> 限制：dex 经 EROFS 近似还原，**方法体级字符串/个别字节可能有误差**；AndroidManifest 未还原（包名/版本未知）；无 vendor 分区；native/HAL 不在本层。

## 一、蓝牙栈主体（结论 1）

| # | 结论 | 强度 | 证据 |
|---|---|---|---|
| 1.1 | 蓝牙 Java **服务栈**打包在 `/system/apex/com.android.bt.apex` 的内嵌 APK 中；不存在可解析的独立 `priv-app/Bluetooth.apk`。本 APK 内**未包含**蓝牙设置 Fragment 类（设置 UI 在独立 Settings 应用，位于 inode 越界的 priv-app，未还原；dex 中仅以组件名字符串 `com.vivo.settings.bluetooth.BluetoothDeviceDetailsFragment` 被引用）。 | 强 | apex 34.7 MB → ext4 payload → 1 个 APK（700 zip 条目，`classes.dex` 10,067,596 B + `classes2.dex` 2,465,036 B，无捆绑 .so；dex CRC 不符，个别字节可能有误差）；类型表 11,399 / 方法表 74,953；类名表中无任何 `*Settings*Fragment`。清单见 `evidence/00_inventory.md`、`evidence/bt_apex_payload/apk/03_apk_groups.json`。 |
| 1.2 | APK 内部分两层：AOSP 原生 `com.android.bluetooth.*` 2,977 类；vivo 私有 `com.android.bluetooth.vivo.*` 598 类；另有 `com.vivo.wifiaudio.*`、`osmo.audio.txcontroller.*`、`com.vivo.connbase.*`、`com.vivo.vipc.*`、`com.app.trclibrary.*`。 | 强 | `evidence/04_bt_classes.json`；前缀计数脚本 `tools/10_pkg_summary.py` 输出 `evidence/10_pkg_summary.txt`。 |
| 1.3 | framework 层未发现蓝牙扩展 jar：`ext.jar` 为 i18n 号码库，`extphonelib.jar` 为电话扩展，`audiosphere.jar` 提取后基本全 0（4718 B 头段均为零）未能还原。 | 中 | `evidence/00_inventory.md`；`ext.jar` 条目名全部为 `com/android/i18nphonenumbers/**`。 |

## 二、双链路 / LE Audio 优先 / BR 让位的 Java 判定（结论 2）

| # | 结论 | 强度 | 证据：类 / 方法 / 字段 / 字符串 |
|---|---|---|---|
| 2.1 | **vivo 私有的 LEA 管理与 BR↔LEA 切换中枢是 `Lcom/android/bluetooth/vivo/VivoLeAudioManager;`**（单例，Handler + GATT 回调 + CSIP 组匹配器 + BondingInfo/Info 内部类）。它同时持有 BR 主设备与 LE 主设备引用，并在两者之间切换活跃设备。 | 强 | 成员：`getBrLeadDevice / getLeLeadDevice / getA2dpOrLeaActiveDevice`；`setBrActive / setLeActive / removeLeActive`；`checkIfSwitchActiveDevFromBleToBr`；`checkIfSwitchActiveDevFromBr`（Br→Ble）；`recoverBrRouteIfNeed`；字段 `mLeActiveDevice / mLeHearingAidActiveDevice / mIsLeAudioStreaming / mDisallowBesConnect / mNeedReSetActiveDeviceSet`。证据 `evidence/12_key_class_members.txt` 第 2–247 行。 |
| 2.2 | 底层通用策略仍走 AOSP：`btservice.ActiveDeviceManager`、`btservice.PhonePolicy`、`btservice.PeripheralPolicyManager`、`le_audio.*`；vivo 类是挂在其上的私有补丁层，而非替换 AOSP 服务。 | 强 | `evidence/04_bt_classes.json` 中 `com/android/bluetooth/btservice/{ActiveDeviceManager,PhonePolicy,PeripheralPolicyManager}`；`evidence/06_bt_class_keywords.json`。 |
| 2.3 | BR 让位/降级在 Java 层通过 **per-profile 连接策略**落地：把 A2DP/HFP/LEA/CSIP/BASS/VCP 的 connection policy 写入 metadata DB，并调用 `BluetoothDevice.setConnectionPolicy`（ALLOWED/FORBIDDEN）与 `setConnectionPolicyHfp`。**Java 侧未见直接在 ACL 层拒绝 BR 的入口**（native ACL 拒绝需 native 子任务确认）。 | 强 | SQL：metadata 表列 `a2dp_connection_policy / hfp_connection_policy / le_audio_connection_policy / volume_control_connection_policy / csip_set_coordinator_connection_policy / le_call_control_connection_policy / bass_client_connection_policy`（`evidence/13_strings_lea_dual.txt` 第 232/341 行）；字符串 `setConnectionPolicy`、`setConnectionPolicyHfp`、`FORBIDDEN/ALLOWED`（`evidence/13_strings_props.txt`）。 |
| 2.4 | AOSP 原生的双模判定类为 `Utils$DualModeAudioSetting`，方法 `isDualModeDevice / isDualModeAudioEnabled / isDualModeAudioSinkDevice / isDualModeHearingDevice`；决策语句："Dual mode device detected: clear A2dp/hfp profile priority"、"LE_AUDIO is not allowed: Clear LE_AUDIO/VCP priority"、"LE_AUDIO is preferred over ASHA"、"Found a LE audio fallback device"、`isOutputPreferenceLeAudio / isDuplexPreferenceLeAudio`、`updateLeAudioActiveDeviceIfDualMode`、`setPreferredAudioProfiles`。 | 中（方法体未反编译，字符串+类名互证） | `evidence/13_strings_lea_dual.txt`；`evidence/06_bt_class_keywords.json` priority/dual 段。 |
| 2.5 | LEA 上下文（context）优先级由 `VivoLeAudioManager` 内部状态机管理：`getPolicy/setPolicy`、`cmpContextPriority`、`getHighestPriorityEnabledContext`、`transferContext2Priority`、`getExclusiveMode/setExclusiveMode`、`preferProfileLeaLossless`；消息 `processMsgStateLeCall / processMsgStateLeCg`、`transitionTo`、`handleActiveDevChangeEventForContextTransition`、`isContextInTransition`。 | 中 | `evidence/12_key_class_members.txt` VivoLeAudioManager 段。 |

### 2.6 Java 层开关 / 属性键 / 常量（逐条标注归属）

| 键 / 常量 | 归属 | 用途（按方法/字符串邻近线索） | 强度 |
|---|---|---|---|
| `persist.bluetooth.enable_dual_mode_audio` | 归属待定（vivo 与 OPlus 同名；疑为 AOSP/共用键，需 native/settings 侧核） | 双模音频总开关，`Utils$DualModeAudioSetting.isDualModeAudioEnabled` 读取 | 中 |
| `bluetooth.dual_mode_bredr_le_modes_enabled` | AOSP | BR/LE 双模能力位 | 中 |
| `ro.bluetooth.leaudio_switcher.supported` / `ro.vendor.bluetooth.enable_dual_mode_audio` | AOSP 只读属性 | 平台是否支持 LEA 切换器 / 双模 | 中 |
| `persist.bluetooth.Lea.connect.enable` | vivo 私有（`persist.bluetooth.*` 下的 LEA 连接门控） | LEA 连接使能 | 中 |
| `persist.bluetooth.leaudio_dynamic_switcher.mode` | vivo 私有 | LEA 动态切换器模式 | 中 |
| `persist.bluetooth.leaudio_switcher.disabled` | vivo 私有 | 禁用 LEA 切换器 | 中 |
| `persist.bluetooth.leaudio.enable_allow_list` / `bypass_allow_list` / `allow_list_extend` | vivo 私有 | LEA 白名单门控；字符串 "Le Audio allowlist from sysprop" | 中 |
| `persist.bluetooth.leaudio.notify.idle.during.call` | vivo 私有 | 通话期间 LEA 空闲通知策略 | 弱 |
| `persist.bluetooth.bap.broadcast.enabled` / `bap.no.pacs.pts` | AOSP/vivo 混合 | BAP 广播音频开关 | 中 |
| `persist.vivo.Lea.tws_recording.enable` / `persist.vivo.Lea.using_hap_dev` | vivo 私有 | TWS 录音 LEA、HAP 设备 | 中 |
| `persist.bluetooth.maxconnectedaudiodevices` / `persist.bluetooth.multA2dp_version` | vivo 私有 | 多音频设备数 / 多 A2DP 版本 | 中 |
| `persist.bluetooth.game.mode.prefer` / `persist.bluetooth.gameModeIn` / `persist.bluetooth.lea.game.walt.mode` | vivo 私有 | 游戏场景偏好 / Walt 低延迟模式 | 中 |
| `persist.enable.bluetooth.voipleawar` | vivo 私有 | VoIP 走 LEA 的开关 | 弱 |
| `persist.vivo.wifiaudio.enabled` 及 `persist.vivo.wifiaudio.go.*` / `xplay.*` | vivo 私有 | WiFi Audio 通路状态 | 中 |
| DB 列 `le_audio_connection_policy` 等（见 2.3） | AOSP | 设备级 per-profile 策略持久化 | 强 |

> 未在 Java 字符串中检出 OPlus 侧的 `persist.sys.bt.leacoexist` 同名键；也未检出设备级 `dual_mode_support.xml` 配置读取（全量字符串仅命中一个扫描计时常量 `COEXIST_UPGRADE_SCAN_MODE_TIME_MS`，与共存策略无关）。

### 2.7 Java 层广播 action（vivo 私有 / AOSP）

| Action | 归属 | 用途邻近线索 |
|---|---|---|
| `ACTION_VIVO_BT_SPEED_UP` / `android.bluetooth.vivo.service.action.speeding` | vivo 私有 | 提速/连接加速 |
| `ACTION_VIVO_POLICY_MANAGER_STATE_CHANGED` | vivo 私有 | 策略管理器状态变化 |
| `android.bluetooth.vivo.action.ACCOUNT_SYNC_DEVICES_CHANGED` | vivo 私有 | 账号同步设备变化 |
| `android.bluetooth.vivo.hid.action.CONNECTION_STATE_CHANGED` | vivo 私有 | HID 连接状态 |
| `com.android.bluetooth.vivo.dual.phone.interconnection.action.SCO_REJECT`(+ extra `SCO_REJECT_REASON`/`disconn.reason`) | vivo 私有 | 双卡互联 SCO 拒绝 |
| `com.vivo.bluetooth.dual.connect.DISCONNECT_AND_ANSWER_CALL` / `KEEP_AND_ANSWER_CALL` / `SWITCH_TO_IPHONE` | vivo 私有 | 双设备通话接续 |
| `com.android.bluetooth.VivoPublicBroadcast.bms` | vivo 私有 | 公共广播服务 action |
| `com.android.bluetooth.vivo.IBtCallback` / `IBtCallbackService` / `com.vivo.bluetooth.aidl.ITransfer` | vivo 私有 AIDL | 回调/传输接口 |

证据：`evidence/13_strings_actions.txt`。

## 三、设备能力探测入口（结论 3）

| # | 结论 | 强度 | 证据 |
|---|---|---|---|
| 3.1 | LEA 设备识别走 GATT/UUID 现场探测，入口在 `VivoLeAudioManager`：`isAdvAudioDevice`、`isContainsLeAudioUuid`、`isLeAudioUuid`、`getRemoteUuids`、`isLeFullFeatureDevice`；CSIP 组成员匹配由内部类 `$DeviceInCsipGroupMatcher` 完成，`isCsipConnectable`、`getDeviceInCsipGroup`；连接动作 `connectBap / connectCsip / connectVcp`。 | 强 | `evidence/12_key_class_members.txt`；UUID 表 `evidence/13_strings_uuids.txt`。 |
| 3.2 | 栈内出现的 LE Audio 服务 UUID：`1844`(ASCS)、`1846`(CSIS)、`184E`(PACS)、`184F`(VCP)、`1850`(HAS)、`180F`(BAS)；特征含 `2A4A/2A4B/2A4C/2A4D`、`2B51`、`2BC7/2BC8` 等（完整 2Bxx 清单见证据文件）；BASS/CSIP 拒绝原因串 `BASS_REASON_REJECT_UUID/WL/FEATURE_OFF/GROUP_LIMIT`、"Remote does not have BASS UUID / CSIS UUID"。 | 强 | `evidence/13_strings_uuids.txt`；注：这是手机栈侧的 UUID 表，不等于 TWS 3 Pro 实际暴露的 UUID（耳机侧事实另见 part_vivo_app）。 |
| 3.3 | 设备特性/互操作判定：`isSupportedLeaLossless`、`isSupportedLeaRecording`、`isSupportPrf`、`isBesEarphone`、`isHapProfileEnabled`、`isInteropLeAudioDisable`；耳机身份/版本由 `VivoEarphoneFeature`（GAIA/SDP、`startSdpVivoUuid`、`compareEarphoneVersion`、`isVivoEarphone`）与 `BtFeatureList$Feature`（`isAptxLosslessSupported` 等）判定。 | 中 | `evidence/12_key_class_members.txt` VivoEarphoneFeature / BtFeatureList 段。 |
| 3.4 | 双模/双设备能力：`TwsMultiConnectionObserver`（`getCurrentConnectionState`、内容观察者）、`A2dpMulticastStateMachine`（状态 `MultiOff/MultiOn/MultiTurningOn/MultiTurningOff`）、`A2dpDynamicRouter`（`isSupportMult`、`isMultFeatureOn/isMultOn`、`getMultiDevice/getMultiState`、`getMultFeatureVersion`、`CanSetA2dpActiveDevice`、多设备/路由/编解码/绝对音量）。 | 中 | `evidence/12_key_class_members.txt`；`evidence/07_bt_method_keywords.json`。 |

## 四、场景自动切换在 Java 层的落点（结论 4）

| 场景 | Java 落点（类 / 方法 / 字段） | 归属 | 强度 |
|---|---|---|---|
| **游戏 / 低延迟** | `vivo/GameModeManager`：`isForegroundGameMatchGameList`、`mForegroundGame`、`lowLatancyGamemode`、`getSbcLowLatancy`、`clearLeaSwitchFlagIfNeeded`、`makeConnectable/makeUnconnectable`、`resumeGamingMode`、`getInWaltMode`；私有编解码控制器 `vivo/SbcLowLatancy`、`vivo/AptxLLHQCodecConfig`、`vivo/NotifyCodec`（证据串 `APTX LL/APTX_HQ/APTX_LL/APTX_ULL`、"Aptx Lossless"、`SBC LL`、LC3 `sr=48000`；`changeToLowLantencyCodec`、`setCodecConfigPreference`、`setAptxLLMode/setAptxHQMode`）。名单 `AptxLLDeviceBlackList/WhiteList`、`AptxLLGameModeIn`、`LeAudioLLGameBlackList`。 | vivo 私有（编解码低延迟为私有；游戏前台匹配走 `VivoAppMonitor`/SPP 包名） | 中 |
| **录音 / 直播 / 无线麦** | `vivo/MicDeviceInfoServer`：`LiveStreamRecordActionListener`、监听包名、`refuseSetActiveDevice`；外部麦 SPP（DJI/Insta360/Osmo）；`VivoLeAudioManager.isInRecordingMode/isInSwbRecording/isRecordingEnable`、`persist.vivo.Lea.tws_recording.enable`；`osmo/audio/txcontroller/TxController`、`vivo/OsmoAudioManager`。 | vivo 私有 | 中 |
| **语音助手 / 唤醒** | 字符串 "Voice Assistant changed"、`vivo.assistant.jovi.switch`、"voice recognition"；`VivoLeAudioManager.isContextUl`（上行 context）。 | vivo 私有 | 弱 |
| **通话 / VoIP** | `vivo/VoipDynamicChecker`、`vivo/WechatVoipControl`（SCO、HFP AT ATA/CHUP、"Wechat ongoing"、"two hfp device is not support voip"）；`VivoPublicBroadcast.isInCall/isInDualPhoneCall`；`VivoLeAudioManager` 通话上下文状态机（2.5）。 | vivo 私有 + AOSP HFP | 中 |
| **KTV / 耳机麦** | `VivoLeAudioManager.enterA2dpKtvMode/isInKtvMode/isKtvUseHeadsetMic`、`mCacheKtvMode`；`VivoEarphoneFeature` A2DP KTV 能力。 | vivo 私有 | 中 |
| **公共广播 / 对讲机 / 车机 / 双卡通话** | `vivo/VivoPublicBroadcast$LeaudioProfileListen`（BMR/BASS、CSIP 组、Broadcast Assistant、AudioProxy、CarLife、walkie-talkie、DualPhone 呼叫）；`vivo/BroadcastReconnect`；`vivo/DualPhoneInterconnection`。 | vivo 私有 | 中 |

> 关键提示：游戏/录音/VoIP 等场景在 Java 层**确有**自动切换 LEA/BR/低延迟编解码的落点（GameModeManager、MicDeviceInfoServer、VoipDynamicChecker 等），并非纯静态配置。若移植到 ColorOS 并要求「LE Audio/LC3 仅用户手动开关、禁止按场景自动切换」，这些场景监听入口与私有编解码控制器是必须拆除/改挂手动开关的位置。

## 五、与 ColorOS(OPlus) 扩展层逐项对照（结论 5）

OPlus 基线（已查实，供对照）：`OplusLeAudioPhonePolicyExt`（lea profile first）、`OplusActiveDeviceManagerExtImpl.disableBrEdrProfiles`、`OplusDualModeManagerImpl.isSupportDualConnection`、`persist.bluetooth.enable_dual_mode_audio`、设备级 `dual_mode_support.xml`、`persist.sys.bt.leacoexist`、native `acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists`。

| 维度 | vivo（本层证据） | OPlus（基线） | 对照结论 |
|---|---|---|---|
| LEA 策略扩展类 | `vivo/VivoLeAudioManager`（私有 LEA/BR 中枢，BR↔LEA 活跃设备切换） | `OplusLeAudioPhonePolicyExt`（lea profile first） | **两侧都有私有 PhonePolicy/LEA 扩展层，但命名与结构不同**；未发现同名类。 |
| BR/EDR 让位动作 | Java 侧 per-profile `setConnectionPolicy(FORBIDDEN)` + metadata DB 列；`checkIfSwitchActiveDevFromBleToBr` 等 | `disableBrEdrProfiles`；native `oplus_acl_manager_should_reject_br_when_le_acl_exists` | **Java 层两侧都写连接策略；OPlus 额外在 native ACL 层拒绝 BR**。vivo Java 层未见 ACL 拒绝入口（native 层待另查）。 |
| 双连接/双模能力判定 | `TwsMultiConnectionObserver`、`A2dpMulticastStateMachine`、`A2dpDynamicRouter.isSupportMult/isMultFeatureOn/getMultiDevice`、`persist.bluetooth.maxconnectedaudiodevices` | `OplusDualModeManagerImpl.isSupportDualConnection` | **功能对应、命名不同**；vivo 以多播状态机 + 多设备数属性实现，OPlus 有独立 DualModeManager。 |
| 双模总开关属性 | `persist.bluetooth.enable_dual_mode_audio`（同名） | `persist.bluetooth.enable_dual_mode_audio` | **同名键**；归属（AOSP 共用 / 厂商私有）待 native/settings 侧核，两侧各读各的扩展层。 |
| 设备级能力表 | 未检出设备级 XML；能力靠 GATT UUID 现场探测 + sysprop 白名单 + `/data/bbkcore/*.conf` 运行期配置 | 设备级 `pref dual_mode_support.xml` | **OPlus 有设备级 XML 能力表，vivo Java 层未见对应物**（差异点）。 |
| 共存属性 | `bluetooth.dual_mode_bredr_le_modes_enabled`、`persist.bluetooth.leaudio_dynamic_switcher.mode` | `persist.sys.bt.leacoexist` | **未检出同名共存键**；语义由双模位 + 动态切换器模式承担。 |
| 编解码低延迟私有控制器 | `SbcLowLatancy`、`AptxLLHQCodecConfig`、`NotifyCodec`（aptX LL/HQ/ULL、SBC LL、aptX Lossless；`AptxLLGameModeIn`） | 基线未列对应私有 Java 控制器 | **vivo 有、OPlus 基线未体现**（移植时注意：这是 BR/EDR 侧私有 codec 路径）。 |
| WiFi Audio / 无线麦 / 双卡 / 手表 / 相机 | `WifiAudio`、`OsmoAudioManager/TxController`、`DualPhoneInterconnection`、`AppleWatch*`、`CameraGatt`、`IotDeviceListServer`、`AccountSynchronizer` | 基线未列 | **vivo 独有扩展面**，与双链路决策弱相关，移植时可不带。 |
| 私有广播 / AIDL | `ACTION_VIVO_BT_SPEED_UP`、`ACTION_VIVO_POLICY_MANAGER_STATE_CHANGED`、账号同步/HID/双卡互联 SCO_REJECT、`com.vivo.bluetooth.dual.connect.*` 通话接续 action；AIDL `IBtCallback/IBtCallbackService/ITransfer` | 基线未列 | vivo 私有广播与 AIDL 接口。 |
| 公共广播 BMR/BASS | `VivoPublicBroadcast`（BASS client/CSIP/BMR/广播助手） | 基线未单列 | vivo 私有广播音频侧；属 LE Audio Broadcast，非经典双链路主线。 |

## 六、未能证实 / 受限项

1. **APK 包名与 versionName 未取得**：AndroidManifest.xml 为 deflate + data-descriptor，本地头未存压缩大小，未能还原；代码包根为 `com.android.bluetooth.*`，但 manifest 声明未直接读到。
2. **方法体级逻辑未反编译**：dex 受 EROFS 近似还原影响，androguard 在 class_data 解析阶段即报损坏；本报告的「方法做什么」基于方法名/字段名/字符串邻近推断，**未逐条核对指令流**。属性键与方法的精确绑定关系（哪个方法读哪个 prop）需在可完整反编译的环境二次确认。
3. **native / HAL 层未覆盖**：无 vendor 分区；`acl_manager` 式 ACL 拒绝、LC3 编码、codec 选择在 native/so 与 HAL，不在本 Java 层结论内。
4. **`audiosphere.jar` 提取后基本全 0**（头段零填充，仅 4718 B），内容不可判读；`ext.jar/extphonelib.jar` 未发现蓝牙条目，但不排除内部类名不含 bt 关键字的可能。
5. **priv-app 目录 inode 越界**：未能 stat 该目录下任何 APK；设置 UI 所在的独立 Settings 应用位于该目录，未还原；若 priv-app 另放蓝牙 APK，本清单可能遗漏（但 bt apex 内已含完整服务栈，遗漏概率低）。
6. **设备级运行期配置**（`/data/bbkcore/Bluetooth_car_list.conf`、游戏名单、白名单实际内容）在运行期分区，镜像内未取到；仅从字符串确认了路径与键名。
7. TWS 3 Pro 实际暴露 UUID/电量通道以耳机侧分析（part_vivo_app）为准，本层 UUID 表仅为手机栈能力清单。

## 七、evidence 产物索引（均在本目录 `evidence\` 下）

| 文件 | 内容 |
|---|---|
| `00_inventory.md` | APK/JAR 清单与归类、可靠性备注 |
| `01_roster_all.json` / `01_roster_bluetooth.json` | 四分区 app/priv-app/framework/apex 全量与蓝牙相关条目 |
| `bt_apex_payload/apex_payload.img` | 从 apex 解出的 ext4 payload |
| `bt_apex_payload/apk/group0/classes.dex` / `classes2.dex` | 主栈两个 dex（CRC 不符，字节可能有误差） |
| `bt_apex_payload/apk/03_apk_groups.json` | APK 分组/dex/so 清单 |
| `04_bt_classes.json` | 全部类型（类）名 |
| `04_bt_methods.json` / `04_bt_fields.json` | 全部方法 `类->名` / 字段 `类->名` |
| `05_bt_string_keywords.json` / `06_bt_class_keywords.json` / `07_bt_method_keywords.json` | 关键字（lea/dual/priority/bredr/scene/vivo/prop/broadcast）命中 |
| `12_key_class_members.txt` | 21 个关键 vivo/AOSP 类的方法与字段清单 |
| `13_strings_props.txt` | 属性键 / DB / connection policy 字符串 |
| `13_strings_actions.txt` | 广播 action / 常量 |
| `13_strings_uuids.txt` | LE/经典 UUID 与 BASS/CSIS 原因串 |
| `13_strings_lea_dual.txt` | LEA/双模/多播/SQL 决策串 |
| `13_strings_scene.txt` / `13_strings_codec.txt` | 场景与编解码字符串 |
| `10_pkg_summary.txt` / `11_vivo_bt_classes.txt` | 包前缀分布与 vivo BT 全量类/方法 |
| `tools/01_roster.py … 12_target_dump.py` | 复现脚本（枚举/提取/手工 zip/最小 dex 解析/关键字命中） |
