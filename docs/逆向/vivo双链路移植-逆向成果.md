# vivo/iQOO 蓝牙双链路逆向成果（ColorOS 17 移植用）

对象：vivo X200 Ultra / iQOO 13 分区镜像 + vivo TWS 3 / 3 Pro / TWS 4 六版固件 + ColorOS 17（OnePlus 13，PJZ110）实机。全部为逆向与实测所得，未改手机数据。

取证口径：全文字段值由静态三源交叉锁定——① APK/APEX dex 反编译（类·方法·smali 指令行）；② native `.so` 符号与反汇编（`.gnu_debugdata` 恢复的内部符号 + 地址）；③ 固件与配置二进制（文件偏移 / 配置 key=value）。每条结论后给出证据位置；三源不一致处给三源对照表并写采用值与判定依据。

---

# 一、vivo 机制

## 1.1 代码分布

| 层 | 位置 | 事实 |
|---|---|---|
| Java 栈 | `/system/apex/com.android.bt.apex` → 内嵌 APK（ext4 payload） | `classes.dex` 10,067,596 B + `classes2.dex` 2,465,036 B，700 ZIP 条目，无捆绑 .so；解析出 11,399 类型 / 74,953 方法；AOSP `com.android.bluetooth.*` 2,977 类，vivo 私有 `com.android.bluetooth.vivo.*` 598 类 |
| native | 同 APEX → `/lib64/libbluetooth_jni.so` | AArch64，15.39 MB，431 dynsym，17 DT_NEEDED |
| APEX 内其它库 | `/lib64/` | `liblc3`、`liblhdcv5`(+`liblhdcv5_BT_enc`)、`libopus_osmo`、`libaudioprocess`、`libapu`、`libVivoWifiAudioSdk` |
| native 扩展源码路径 | 符号前缀 | `system/bt/vivo/src/{apple_watch,camera_clock_sync,camera_gatt,dual_phone_interconn,event_account_sync,event_cd,event_lea,log,wifi_audio}.cpp` + `vivo_common/src/vivo_earphone.cpp`，命名空间 `vivo::` |
| 控制器 | `bluetooth` 分区（FAT16，4.1 MB） | Qualcomm **WCN7880**（固件明文 `PF=WCN7880`），BRAHMA 1.0 / 2.0 + GANGES 配套；固件 `brhbtfw10.tlv` 225,100 B + NVM `brhbtnv10.b02/.b03/.b04/.b05` |
| 控制器固件版本 | 同上 | X200U `1.96065.20` vs iQOO 13 `1.96065.21`（仅 BRAHMA 2.0 段 +1 补丁）；141 个固件/NVM 文件中 124 个二进制完全相同 |

vivo 是**挂在 AOSP 栈上的扩展层**：LEA 分组 / CIS-ISO 管理 / A2DP/HFP/SCO / Rust `private_gatt` 主体为 AOSP 原生；vivo 只加自己的管理器与钩子。

## 1.2 双链路中枢：`com.android.bluetooth.vivo.VivoLeAudioManager`

双主设备模型：同时持有 BR 主设备与 LE 主设备两个引用。

| 方法 | 作用 |
|---|---|
| `getBrLeadDevice()` / `getLeLeadDevice()` | 取 BR 主耳 / LE 主耳 |
| `getA2dpOrLeaActiveDevice()` | 返回"当前该走 A2DP 还是 LEA"的唯一活动音频设备 |
| `setBrActive(device)` / `setLeActive(device)` / `removeLeActive()` | 切换活动链路（BR ↔ LE） |
| `checkIfSwitchActiveDevFromBleToBr()` | LE→BR 方向切换判定 |
| `checkIfSwitchActiveDevFromBr()` | BR→LE 方向切换判定 |
| `recoverBrRouteIfNeed()` | 需要时把媒体路由拉回 BR |

上下文优先级状态机（同一类内）：

```
getPolicy() / setPolicy(ctx, enabled)
cmpContextPriority(a, b)
getHighestPriorityEnabledContext()
getExclusiveMode() / setExclusiveMode(mode)
processMsgStateLeCall() / processMsgStateLeCg()
transitionTo(context) / isContextInTransition()
```

即：LEA 上下文（媒体 / 通话 / 游戏 / 录音）按优先级比较，`isContextInTransition()` 在切换窗口内屏蔽重复触发，`getExclusiveMode()` 处理"某上下文独占"。

底层仍复用 AOSP：`ActiveDeviceManager`、`PhonePolicy`、`PeripheralPolicyManager`、`le_audio.*`。

## 1.3 BR 让位的落地方式：metadata DB 的 per-profile `connection_policy`

vivo Java 侧通过写 AOSP 设备元数据库的 `connection_policy` 列让 BR 让位，覆盖 profile：

```
a2dp
hfp
le_audio
volume_control
csip_set_coordinator
le_call_control
bass_client
```

调用：`BluetoothDevice.setConnectionPolicy(profile, policy)`，取值 `ALLOWED = 100` / `FORBIDDEN = 0`；HFP 另有 `setConnectionPolicyHfp`。

vivo Java 侧**没有** ACL 层拒绝 BR 的入口——ACL 拒绝只在 ColorOS native（见 2.4）。

## 1.4 能力探测入口

| 方法 / 内部类 | 判定内容 |
|---|---|
| `isAdvAudioDevice()` / `isLeAudioDevice()` | 是否 LE Audio 设备（读 `device.getParameters("isAdvAudioDevice")`） |
| `isContainsLeAudioUuid(uuids)` / `isLeAudioUuid(uuid)` | UUID 集合里是否含 LEA 服务 |
| `getRemoteUuids(device)` | 拉远端 SDP/GATT UUID 列表 |
| `isLeFullFeatureDevice(device)` | 是否完整 LEA 特性设备 |
| `VivoLeAudioManager$DeviceInCsipGroupMatcher` | `isCsipConnectable()` / `getDeviceInCsipGroup()` / `connectBap()` / `connectCsip()` / `connectVcp()` |

栈侧服务 UUID（常量表）：

```
1844  ASCS        1846  CSIS        184E  PACS
184F  VCP         1850  HAS         180F  BAS
特征：2A4A 2A4B 2A4C 2A4D 2B51 2BC7 2BC8
```

特性判定：`isSupportedLeaLossless()`、`isSupportedLeaRecording()`、`isSupportPrf()`、`isBesEarphone()`、`isHapProfileEnabled()`、`isInteropLeAudioDisable()`。耳机身份识别走 `VivoEarphoneFeature`（GAIA / SDP / 版本比较）与 `BtFeatureList$Feature`。

双模 / 多设备：`TwsMultiConnectionObserver`、`A2dpMulticastStateMachine`、`A2dpDynamicRouter`（`isSupportMult()` / `isMultFeatureOn()` / `getMultiDevice()` / `getMultiState()`）。

## 1.5 native 扩展钩子（`vivo::`）

`libbluetooth_jni.so` 的 dynsym 只有 432 条导入，内部符号被 strip；`.gnu_debugdata`（mini-ELF，LZMA2）解压后恢复 **24,579** 条内部符号，其中 `vivo` 前缀 **272** 条（dual_phone 40 / camera 57 / wifi_audio 42 / lea 16 / cd 8 / apple_watch 12 / 其他 97），BL 直接调用站点已全量建 xref。

```
VivoAttachToGroup()                    @ 0x556e14
VivoQosConfigureGroup()                @ 0x494298
OnLocalAudioSink()                     @ 0x49adfc   （AOSP 原生回调，vivo 在其上叠加）
OnLocalAudioSourceMetadataUpdate()     @ 0x48dc74   （同上）
vivo::lea::enableAudioMetadataChange   @ 0x5ea21c
vivo::lea::overwriteAseCodecConf       @ 0x5e9e14
```

`VivoOnLocalAudioSink` / `VivoOnLocalAudioSourceMetadataUpdate` 这两个**同名符号不存在**——vivo 通过 `event_lea.cpp` 在 AOSP 原生回调上叠加，不走独立钩子函数。均挂在 `LeAudioDeviceGroup` 状态机上；`vivo_earphone.cpp` 负责耳机识别。

BR/LE 连接事件回调链（vivo 自己的决策点在连接建立**之后**，不是前置拦截）：

```
acl_ble_enhanced_connection_complete_from_shim  @ 0x955ffc → dual_phone_interconn::OnLeConnected     @ 0x5cfca4
on_acl_br_edr_connected                        @ 0x95e810 → dual_phone_interconn::OnBrConnected     @ 0x5cf97c
on_acl_br_edr_failed                           @ 0x95ea80 → dual_phone_interconn::OnBrConnectFailed
l2cu_create_conn_br_edr                        @ 0xa79244 → dual_phone_interconn::OnBrConnecting    @ 0x5cf7cc
SetBrRejectConnect                             @ 0x5cf5d8   （置位标志，非 ACL 拒绝入口）
```

native 层**没有** ACL 拒绝 / BR 让位逻辑：全符号 + 全字符串扫描，OPlus 标记词命中 0；195 条 `reject` 全部是 AOSP 原生 CIS / L2CAP / GATT / 配对 / HCI 流程。native 侧 dual mode 只有属性位 `ro.vendor.bluetooth.enable_dual_mode_audio`，以及 dual-mode 下 LEA Conversational 流的重配置描述串。

## 1.6 配置层门控（`iot_device_list_json.conf`，静态名单制）

| 键 | 取值 / 语义 |
|---|---|
| `LeAudioConnectEnable` | `2`；枚举 `0`=关 / `1`=常态 BR / `2`=常态 LEA |
| `LeAudioPlatformList` / `LeAudioProductList`（PD 码） | SoC 平台码 + 手机项目码两级准入 |
| `KtvUseA2dpMode` | `1`：KTV 优先 A2DP，否则回退 LEA |
| `LeAudioLLEnable` / `LeAudioLLGameBlackList` | LEA 低延时开关 + 游戏应用黑名单 |
| `WifiDisableEnterLeaGameModeApkList` / `...DeviceList` | Wi-Fi 条件不佳时禁止进入 LEA 游戏模式 |
| `LeAudioRecordingPlatform` / `LeAudioRecordingProduct` | 录音按平台码 / 项目码放行 LEA 录音 |
| `BlackListActiveSwitch` | 名单内耳机切单耳时 LEA 回落 A2DP |
| `WechatVoipControl` / `WhiteListVoipControl` / `BlackListVoipControl` / `WechatVoipSpecialHeadset` | 微信 VoIP 特殊处理名单 |
| `SendAudioStreamTypeSwitch` / `SendAudioStreamTypeMuteCheck` | 双连接按音频类型分发 + 抢播静音检测 |
| `QssLosslessEnable` | `1`：aptX Lossless(QSS) 总开关 |
| `QssLosslessSupportedPlatform` | `8450 8475 8550 8650 8635 7550 8750 8845 8735 7635 7750 8850 8975` |
| `QssLosslessSupportedProduct` | `PD2337F / PD2408F / … / DPD2540F` |
| `QSS96kSampleRateEnable` / `QSS44_1kSampleRateEnable` | `0` / `1`，另配 WhiteList / BlackList |
| `AptxLLEnable` / `AptxLLDeviceWhiteList` | `0` / `[]` |
| `LeAudioLosslessPlatform` / `LeAudioLosslessProduct` | `[]` / `[]` |
| `LhdcSupportedPlatformList` / `LhdcSupportedProduct` | LHDC 平台 / 项目名单 |
| `MultiA2dpPlatformList` / `MultiA2dpPDList` | BR 双音频（A2DP 多流）名单 |

`interop_database.conf`（高通骨架 + vivo 段）：`multA2dpFeature`、`UserCodecSelected`、`InEar/SemiInEarHeadsetModelIDList`、`ldac_abr_limit_330`、`LhdcHibitrateToAbr`、`AutoAACToSBC`、`gameModeIn`、`INTEROP_LEAUDIO_DISABLE`、`INTEROP_LEAUDIO_DISABLE_PAIR_FORCE_LE`——后三项在本固件为空。

## 1.7 vivo 侧属性键

```
persist.bluetooth.enable_dual_mode_audio      # 与 OPlus 同名
persist.bluetooth.Lea.connect.enable
persist.bluetooth.leaudio_dynamic_switcher.mode
persist.bluetooth.leaudio_switcher.disabled
persist.bluetooth.leaudio.enable_allow_list / bypass_allow_list / allow_list_extend
persist.bluetooth.maxconnectedaudiodevices
persist.bluetooth.multA2dp_version
persist.bluetooth.game.mode.prefer / gameModeIn / lea.game.walt.mode
persist.vivo.Lea.tws_recording.enable / persist.vivo.Lea.using_hap_dev
ro.bluetooth.leaudio_offload.supported
ro.vendor.bluetooth.enable_dual_mode_audio
boot: dual_mode_bredr_le_modes_enabled
```

vivo 侧**不存在** `persist.sys.bt.leacoexist`，也**不存在**设备级 `dual_mode_support.xml`。

## 1.8 场景自动切换的 vivo 私有落点

| 场景 | 类 · 方法 / 串 |
|---|---|
| 游戏 | `vivo/GameModeManager`：`isForegroundGameMatchGameList`、`lowLatancyGamemode`、`getSbcLowLatancy`、`clearLeaSwitchFlagIfNeeded`、`makeConnectable`、`makeUnconnectable`、`resumeGamingMode`、`getInWaltMode`；名单 `gameTrackList`、`LeAudioLLGameBlackList` |
| 游戏私有编码 | `vivo/SbcLowLatancy`、`vivo/AptxLLHQCodecConfig`、`vivo/NotifyCodec`：`changeToLowLantencyCodec`、`setCodecConfigPreference`、`setAptxLLMode`、`setAptxHQMode`；串 `APTX LL / HQ / ULL`、`Aptx Lossless`、`SBC LL`、`LC3 sr=48000` |
| 录音 / 直播 / 无线麦 | `vivo/MicDeviceInfoServer`（`LiveStreamRecordActionListener`、`refuseSetActiveDevice`）、`VivoLeAudioManager.isInRecordingMode/isInSwbRecording/isRecordingEnable`、`osmo/audio/txcontroller/TxController`、`vivo/OsmoAudioManager` |
| VoIP | `vivo/VoipDynamicChecker`、`vivo/WechatVoipControl`（SCO、`ATA`/`CHUP`、`two hfp device is not support voip`）、`vivo/VivoPublicBroadcast.isInCall/isInDualPhoneCall` |
| KTV | `VivoLeAudioManager.enterA2dpKtvMode/isInKtvMode/isKtvUseHeadsetMic`、`mCacheKtvMode` |
| 广播 / 双卡 / 车机 | `vivo/VivoPublicBroadcast$LeaudioProfileListen`（BMR/BASS、CSIP 组、Broadcast Assistant、CarLife）、`vivo/BroadcastReconnect`、`vivo/DualPhoneInterconnection` |
| 私有广播 / AIDL | `ACTION_VIVO_BT_SPEED_UP`、`ACTION_VIVO_POLICY_MANAGER_STATE_CHANGED`、`ACCOUNT_SYNC_DEVICES_CHANGED`、`com.vivo.bluetooth.dual.connect.{DISCONNECT_AND_ANSWER_CALL,KEEP_AND_ANSWER_CALL,SWITCH_TO_IPHONE}`、`IBtCallback/IBtCallbackService/com.vivo.bluetooth.aidl.ITransfer` |

---

# 二、ColorOS 机制

## 2.1 扩展类与符号（`com.android.bluetooth` 内 OPlus 扩展）

| 符号 | 作用 |
|---|---|
| `OplusLeAudioPhonePolicyExt` | LEA 优先策略（lea profile first） |
| `OplusActiveDeviceManagerExtImpl.oplusHandleLeAudioActiveDeviceChanged` | LEA 成为 active 时的接管入口 |
| `OplusActiveDeviceManagerExtImpl.disableBrEdrProfiles` / `oplusHandleA2dpActiveDeviceChanged` / `oplusHandleHfpActiveDeviceChanged` | 双向压制（LEA active → 关 BR；BR active → 关 LEA） |
| `OplusLeAdapterService.disableBrEdrProfiles` | 具体执行关 BR profile |
| `OplusA2dpStateMachineExtImpl` | local A2DP disconnect |
| `OplusDualModeManagerImpl` | `shouldSwitchToBrWhenLeDisconnected()`、`connectLeaWhenPrimaryAlreadyConnected()`、`isDualConnectionNeeded()`、`isSupportDualConnection()` |
| `OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids` | 设备属性变更处理（含已知缺陷，见 2.7） |
| `LeAudioService.disableLeAudioAndFallbackToLegacyAudioProfiles` | 回退：LE policy→0，HFP/A2DP policy→100（AOSP 侧） |
| `Utils.isDualModeAudioEnabled()` | 全局双模音频开关读取 |

## 2.2 native 闸门

```
acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists
libbluetooth_jni.so  @ 0xc82fbc
```

LE ACL 已存在时拒绝新的 BR 建链。vivo 侧无对应符号。

## 2.3 实测时序（一次 LEA 接管，日志时间轴）

```
47.914  vivo TWS App 经 RFCOMM SPP（scn=12）收「…8207…」厂商数据   oplus_btif_sock_rfc app_uid=10542
49.071  CSIP policy -1 → 100
49.074  Remote does not have CSIS UUID
53.344  lea connected : choose policy
53.345  connect lea profile first
53.347  A2DP policy 100 → 0
53.355  HFP  policy 100 → 0
~10.5min 后，经典 ACL 由本地 reason 0x16 释放
```

## 2.4 决策表（启动日志 + dumpsys 反推）

| 条件 | 动作 | 落点 |
|---|---|---|
| LEA active 且设备不支持双连接 | 该设备 HFP/A2DP `connection_policy` 置 0 → 状态机本地断开 | `oplusHandleLeAudioActiveDeviceChanged` → `disableBrEdrProfiles`；日志 `dual mode not support, disable br edr profiles` |
| 支持双连接且 LE active 为空 | `shouldSwitchToBrWhenLeDisconnected()` 决定是否回切，否则移除 LE active | `OplusDualModeManagerImpl` |
| A2DP/HFP 变 active 且不支持双连接 | 反向压制 LEA | `disableLeAudioProfiles` |
| 支持双连接且主耳已连 BR | 补连 LEA（BR 策略保留） | `connectLeaWhenPrimaryAlreadyConnected` |
| 双连接"需要"判定 | 特性开 + 非省电 + 主耳 + HFP/A2DP policy 均 100 + 双模偏好开或低延迟白名单应用 | `isDualConnectionNeeded` |
| 双路同时出声 | 需全局 `persist.bluetooth.enable_dual_mode_audio=true` **且** 设备级 `isSupportDualConnection=true` | `Utils.isDualModeAudioEnabled()` + `IOplusDualModeManager` |

## 2.5 本机现况（读 dumpsys 实测）

```
isDualModeAudioEnabled: false
persist.bluetooth.enable_dual_mode_audio  : 未设置
persist.sys.oplus.bt.le_audio             : true
persist.sys.oplus.bt.le_audio_over_spp    : true
persist.sys.oplus.bt.le_audio_white_list_enable : true
persist.bluetooth.leaudio.bypass_allow_list     : true
persist.bluetooth.leaudio.notify.idle.during.call : true
persist.bluetooth.leaudio_offload.disabled      : false
persist.vendor.bluetooth.leaudio_mode           : ums-cg
ro.bluetooth.leaudio_offload.supported          : true
bluetooth.hfp.codec_aptx_voice.enabled          : true
bluetooth.hfp.swb.aptx.power_management.enabled : true
bluetooth.leaudio.dual_bidirection_swb.supported: true
persist.bluetooth.a2dp_offload.cap              : sbc-aac-aptx-aptxhd-ldac
persist.vendor.qcom.bluetooth.a2dp_offload_cap  : sbc-aptx-aptxtws-aptxhd-aac-ldac-aptxadaptiver2
persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support : true
persist.vendor.qcom.bluetooth.lossless_aptx_adaptive_le.enabled : true
global bluetooth_a2dp_codec : aac
global bluetooth_disabled_profiles : 0
```

已装 RRO：`com.android.bluetooth.oplus.overlay`、`com.oplus.framework_bluetooth.overlay`。

## 2.6 LEA 落盘状态（`/data/misc/bluedroid/bt_config.conf`）

| 键 | 实测 |
|---|---|
| `ServiceLe` | `1844 184E 1850`（+184F/1853 由耳机上报）——LE 服务名册，"是否 LE Audio 设备"的判定依据 |
| `LeAudioAutoconnect` | `0`（开机不自动发起；`Group::Enable/Disable` 时写 true/false，写入点 `btif_storage_set_leaudio_autoconnect` @ `0x89aa70`） |
| `LeAudioHandlesBin` / `SinkPacsBin` / `SourcePacsBin` / `AsesBin` | 均有值（LEA 句柄 / PACS / ASE 快照，避免每次重连重做 GATT 发现） |

`ServiceLe` 名册与 `connection_policy` 是两套机制：policy 允许连接 ≠ 开机自动发起；实际回连是 BR 先连、再由策略补连 LE。

## 2.7 已知缺陷（可直接利用/需规避）

`OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids`：

```
array-length v1, uuids
add-int/lit8  v1, v1, -4
new-array     → legnth = len-4
```

LE UUID 为 3 个时 `len-4 = -1` → `NegativeArraySizeException: -1`，每次蓝牙启动必现（`:336`）。调用方 `OplusRemoteDevicesExtImpl.oplusHandleDevicePropertyChangedCallback`（`:870`）无 catch。

## 2.8 PAC 上下文与提示音走扬声器

LEA 组 sink available contexts = `0x009F`，缺 NOTIF / RING / ALERTS / EMERG 位；`dumpsys media.audio_policy` 中 SONIFICATION、SONIFICATION_RESPECTFUL、DTMF 的 Selected Device 均为 `SPEAKER`，MEDIA / PHONE 另走策略。是 BAP 上下文声明导致，不是 ColorOS 强制。

## 2.9 电量通道

```
20:46:46  AT+BIEV id 2 = 81  →  OplusRemoteDevice: battery level to 81%
```

`LeAudioService`、`BassClientService`（0x184F）与电量无关；全 APK 无 LEA 电量回调。断开时 `resetOplusDevicePropertiesOnAclDisconnected` 执行 `OplusDeviceProperties.reset()`（清 `mBatteryInfo`）；`RemoteDevices.resetBatteryLevel` 在 LEA 仍连着时跳过清空。

---

# 三、差异对照

| 维度 | vivo | ColorOS 17 | 移植含义 |
|---|---|---|---|
| LEA 策略扩展 | `VivoLeAudioManager` | `OplusLeAudioPhonePolicyExt`（lea first） | 功能一一对应，命名不同；移植按"行为"对齐，不按类名 |
| BR 让位 | Java：per-profile `connection_policy` = 0 | Java 同款 + native `oplus_acl_manager_should_reject_br_when_le_acl_exists` | ColorOS 多一道 ACL 闸门；要在 ColorOS 上恢复双链路，必须同时放过 Java policy 与这层 ACL 拒绝 |
| 双模判定 | `A2dpMulticastStateMachine` + `A2dpDynamicRouter.isSupportMult` + 设备数属性 | `OplusDualModeManagerImpl.isSupportDualConnection` | vivo 走多播状态机，ColorOS 走独立 DualModeManager |
| 双模开关 | `persist.bluetooth.enable_dual_mode_audio` | 同名键 + 设备级 `dual_mode_support.xml` | 键同名；ColorOS 多一层设备级 XML |
| 设备级能力表 | 无 XML，靠 GATT UUID + sysprop 名单 + `/data/bbkcore/*.conf` | `dual_mode_support.xml` | |
| 共存键 | `dual_mode_bredr_le_modes_enabled`、`leaudio_dynamic_switcher.mode` | `persist.sys.bt.leacoexist` | 无同名键 |
| LEA 默认态 | `LeAudioConnectEnable=2`（常态 LEA） | `LeAudioAutoconnect=0` + Java policy 100 | vivo 默认偏 LEA，ColorOS 默认偏 BR |
| 私有编码控制器 | `SbcLowLatancy` / `AptxLLHQCodecConfig` / `NotifyCodec` | 无对应类 | vivo 在 BR 侧有私有 LL/HQ 路径，ColorOS 只走标准 A2DP optional codecs |
| 私有 SPP | GAIA + VSCP 双栈 | 无（靠 vivo App 自带） | 见第五章 |
| 电量 | `AT+BIEV` + 私有 RFCOMM | `AT+BIEV`（`OplusRemoteDevice`） | 两边都无 GATT BAS |
| 已知崩溃 | — | `NegativeArraySizeException -1`（LE UUID=3） | 定制 hook 可直接绕开该路径 |

## 3.1 两机镜像与六版固件的逐项比对

手机侧（X200U 与 iQOO 13，可读分区 system / system_ext / product / odm / system_dlkm / vendor_dlkm / bluetooth）：

| 比对项 | 结果 |
|---|---|
| `system_ext/etc/bluetooth/` 三份 conf（interop / iot_device_list / car_brand） | **字节级一致**，sha1 相同 |
| `iot_device_list_json.conf` 名单键 | 210 键逐条相同，diff 0 条 |
| 蓝牙/音频相关 prop（system_ext / product / odm / dlkm） | 逐键相同，差异只在构建身份指纹 |
| 蓝牙固件与 NVM（`bluetooth` 分区，FAT16，4.1 MB） | X200U `1.96065.20` vs iQOO13 `1.96065.21`；141 个文件里 124 个二进制完全相同，差异集中在 `brhbtfw10.tlv`(225,100 B) 与 `brhbtnv10.b02/.b03/.b04/.b05` |

结论：两机在**行为相关配置层零差异**，所有 LEA / 编码 / 场景门控、interop 黑白名单、profile 开关、LE 并发上限与 ISO 间隔都是同代共享；随机型变化的只是名单命中结果（平台码 / PD 项目码）。

耳机侧六版固件（Qualcomm ADK `APPUHDR5` 多段 PARTDATA，非 ELF、非差分补丁）：

| 文件 | 芯片 | 固件版本 | 头长 | 关键差异 |
|---|---|---|---|---|
| `2.12.2` / `2.12.6` | QCC3071 | v0.2.6.15 | 0x24 | 两版模块增删 0，仅构建戳不同 |
| `3Pro3.8.6` / `3Pro3.9.7` | QCC5171 | v0.2.6.16 | 0x24 | 两版模块增删 0，仅构建戳不同 |
| `2.58.3` / `2.58.5` | QCC3081 | v0.2.5.0 | 0x28 | 2.58.5 净增 `source_sync.edkcs`、`swbs.edkcs` |

能力矩阵（字符串 + 模块清单 + AT 表三源一致）：

| 能力 | TWS3 2.12.x | TWS3 Pro 3Pro3.x | TWS4 2.58.x | 证据 |
|---|---|---|---|---|
| SBC / AAC / aptX classic / aptX Adaptive / LC3 | 有 | 有 | 有 | 状态键 `r_sbc` `r_aac` `r_aptxc` `r_aptxa` + 编解码 `.edkcs` |
| LDAC | 无 | 无 | **有** | 仅 TWS4 `download_ldac_decode_earbud.edkcs` |
| LHDC / Opus / MP3 / 独立 aptX Lossless 模块 | 无 | 无 | 无 | 六版零命中 |
| LE Lossless 码率开关 | 无 | 无 | **有** | 仅 TWS4 `AT+LE_LOSSLESS_BITRATE=123` |
| BAP 栈（VCS/ASCS/PACS/CAS/BASS/CSIS） | 有 | 有 | 有 | 符号 `BapServerAddPacRecord` @0x33FD6B、`OnConfigureQosInd` @0x33FE61 |
| TMAS / MCS / CSIP | 无 | 无 | **有** | 模块与符号命中只在 TWS4 |
| GATT 电量 BAS(180F) / CSIS(1846) 暴露 | 未注册 | 未注册 | 未注册 | On-device 服务发现无 180F/1846；电量走 HFP `AT+BIEV=` + `+BATTERYLEVEL` / `battchg` |

固件侧可直接引用的地址：ANC `adau1860SetAncSwitchMode` @0x2F34B9、`adau1860SwitchAncNoiseModeBySafeLoadOnlyChange` @0x2F3548；EQ `adau1860EqModeSwitch` @0x2F35F8；低延迟 `LowLatency` @0x33A1EF（`game_mode.sbc` @0x2EB197）；佩戴 `wear_enable` @0x2EC104、AT `+VLWEAR/VRWEAR` @0x312426/0x31249C；音量 AT `+VGM/VGS` @0x342ED4/0x342EDB；多点 AT `+VIVOMULTIPOINT` @0x2F1C8B（仅 TWS4）；GAIA 分发串 `afw_comm_rx_handler cmd:%d cmd_param:%d, reserved:%d` @0x2FCD34；NEO UUID `00 00 08 37 D1 02 11 E1 9B 23 00 02 5B 00 A5 A5` @0x2F0CD2。

SDP 静态记录：NEO 记录 RFCOMM channel = 1（`19 00 03 08 01` @0x2F0CE2 邻域）；TWS4 另两族 `…d103-0001…` ch14、`…d103-0004…` ch15，第三方 UUID `df21fe2c…` ch22。现场生效的 ch11/ch12 是 SDP 协商后的动态 DLCI，与静态字段不是同一个编号空间。

---

# 四、各 codec 传输实现

## 4.1 通道分工

| 编码 | 承载 | 协商 | 实测出口 |
|---|---|---|---|
| SBC / AAC / aptX / aptX HD / aptX Adaptive / aptX Lossless / LDAC / LHDC v3 / LHDC v5 | BR/EDR **AVDTP** 媒体流（L2CAP），控制走 AVCTP/AVRCP | AVDTP `Codec Capabilities` 双向交集，Android 侧 `A2dpCodecConfig` + `mCodecsSelectableCapabilities` | `is_a2dp_offload_session` |
| LC3 | LEA **ISO/CIS**（unicast） | ASCS `Config Codec` LTV 协商 + QoS 配置选择 | `is_leaudio_unicast_offload_session: true` |
| aptX LE V2 / AptX LeX V1 | LEA ISO（vendor codec，company id 10） | 同上，coding_format 非 6 时走 vendor 分支 | — |

## 4.2 BR/EDR 实测 codec 状态

当前生效（`mCodecConfig`）：

```
codecName          aptX-adaptive
mCodecType         16
mCodecPriority     5001
mSampleRate        0x1 (44100)
mBitsPerSample     0x2 (24)
mChannelMode       0x2 (STEREO)
mCodecSpecific3    8192
mCodecSpecific4    167772160
```

耳机可选（`mCodecsSelectableCapabilities`）：

```
aptX-adaptive   type16  prio5001  44100|48000|96000   24bit  STEREO
AptX            type2   prio3001  44100|48000         16bit  STEREO
AAC             type1   prio2001  44100               16bit  STEREO   (specific1=133)
SBC             type0   prio1001  44100               16bit  MONO|STEREO
```

手机本地能力（`mCodecsLocalCapabilities`，比耳机多）：

```
LHDC V5  type19  prio20001  48000|96000|192000  16|24bit
LHDC V3  type18  prio9001   48000|96000         16|24bit
LDAC     type4   prio8001   44100|48000|88200|96000  16|24|32bit
AptX-HD  type3   prio4001   44100|48000         24bit
AptX TWSP type17 (SDP 侧可见)
```

`mCodecSpecific3 / mCodecSpecific4` 逐位分解（十进制 → 二进制 → 置位位）：

```
specific3 = 8192      = 0b0000_0000_0000_0000_0010_0000_0000_0000 → 仅 bit13 = 1
specific4 = 167772160 = 0b0000_1010_0000_0000_0000_0000_0000_0000 → 仅 bit25、bit27 = 1
```

位语义的三源对照：

| 源 | 取证 | 结论 |
|---|---|---|
| APK dex | `com.android.bluetooth.a2dp.A2dpCodecConfig` 对 `specific3/4` 只做整对象比较（`sameCodecSpecificParameters`），全 dex 无 `buildCodecSpecific3/4`、无位映射常量 | Java 层不划分位段，原值透传 |
| native | `libbluetooth_jni.so` `.rodata` 只有两个 toString 标签 `CodecSpecific3` @0xd8bb3、`CodecSpecific4` @0x6bf13；BR/EDR aptX Adaptive 构造在 `bta_av_co_aptx_ad_support` @0x629e7c；全文件无 `0x2000` / `0x0A000000` 掩码立即数 | 位定义不在 jni，属 Qualcomm aptX vendor 编解码库 |
| 位值实测 | 本机 `dumpsys` 生效配置给出的就是上面两个值 | 位置与取值确定 |

采用值：文档只锁「**specific3 的 bit13、specific4 的 bit25 与 bit27 为置位能力位**」，不再给这三位赋 r2.1 / lossless 之类的命名——命名常量在 dex、jni、固件三处均不存在，任何命名都属于外部规范而非本次取证结果（前一版把 `0x0A000000` 记作「bit23..」的写法已按实测位值更正为 bit25/bit27）。

镜像内**可证**的 aptX LE 位定义只有 LEA 侧两处（能力对象 +0x8 内层结构体）：

```
IsAptxAdaptiveLeSupported    @ 0x4f9a90   内层结构体字节 +6  bit0 = AptX Adaptive LE 支持
IsAptxAdaptiveLeXSupported   @ 0x4f9aac   内层结构体字节 +7  bit0 = aptX LeX 支持
```

aptX Adaptive 码率（实测结论 + 换算值）：

```
抓包复核（16 份 .cfa，deep\evidence\media_probe.json）
  RTP v2 / PT 96–103 命中            0
  SCO / eSCO（H4 0x03）              0
  含 AVDTP START/SUSPEND 的文件       5 份（窗口内 PDU 全部 ≤48B：SDP/AVCTP/AT）
  全程最大 PDU                        138B（HFP AT +CIND:）
→ 本机从未建立 A2DP 媒体流，aptX Adaptive 不存在实测码率样本；码率不取社区档位。

可定死的换算值（LC3/LEA 侧，码率 = octets × 8 / 帧长）
  155 octets / 10 ms  = 124 kbps
  155 octets / 7.5 ms = 165 kbps
  100 octets / 10 ms  = 80 kbps

BR/EDR 侧协商参数：44100 Hz / 24 bit / STEREO，specific3=0x2000、specific4=0x0A000000。
```

## 4.3 LEA / ISO 实测

LEA 独占时的会话形态（历史抓取）：

```
Connected=1，A2DP/HFP=0，无 SCO、无 AVDTP 流
is_leaudio_unicast_offload_session : true
is_a2dp_offload_session            : false
2 条 CIS，LC3 48kHz / 10ms / SDU 155 octets
PAC available sink contexts = 0x009F
```

`0x009F` 位分解：置位 bit0 / bit1 / bit2 / bit3 / bit4 / bit7，清零 bit5 / bit6 与 bit8 以上。按 Audio Context Type 编号即：Unspecified `0x0001`、Conversational `0x0002`、Media `0x0004`、Game `0x0008`、Instructional `0x0010`、Sound Effects `0x0080` 置位；Notifications `0x0100`、Ringtone `0x0200`、Alerts `0x0400`、Emergency `0x0800` 全 0。所以提示音、铃声、警报不会走 LEA 输出，回落本机扬声器——与 `dumpsys` 里提示音输出为 SPEAKER 的现象一一对应。

QoS / ISO 参数的组装位置（native，镜像内可证）：

```
QosSetupBuilder::size              @ 0x44687c    负载 0x17 = 23 字节
QosSetupBuilder::Serialize         @ 0xb0cb08
GetSduInterval                     @ 0x50edcc    结构体偏移 0x1c0
SetTransportLatency                @ 0x50f380    结构体偏移 0x160 / 0x164
GetPresentationDelay               @ 0x50fb74    结构体偏移 0x1d0 / 0x1d4
vcd_ascs_qos_config                @ 0x5e2ba4
VivoQosConfigureGroup              @ 0x494298
PrepareAseCtpConfigQos             @ 0x4f0bf0
UpdateCisConfiguration             @ 0x4fe0d0
```

JSON 里的 QoS 条目只带 RTN 与 max transport latency 两个量（26 条 `QoS_Config_*`，如 `QoS_Config_16_1_1 retx=2 max_ml=8`、`VND_QoS_Config_R15_L70 retx=15 max_ml=70`）；SDU interval 与 presentation delay 由 native 按 codec/stream 参数算出来，不落配置文件。

## 4.4 LC3 配置编码（LTV，`audio_set_configurations_qcom.json` 实测原文）

参数类型：

```
1 = SUPPORTED_SAMPLING_FREQUENCY
2 = SUPPORTED_FRAME_DURATION
4 = SUPPORTED_OCTETS_PER_CODEC_FRAME
5 = SUPPORTED_CODEC_FRAME_BLOCKS_PER_SDU
coding_format: LC3 = 6
sampling_frequency 枚举: 8000=1 16000=3 24000=5 32000=6 44100=7 48000=8 96000=10
frame_duration 枚举: 7500us=0  10000us=1
```

一条完整配置（48k / 10ms / 100 octets / 2 ASE 各 1 声道 = 立体声双 ASE）：

```json
{
  "name": "Two-OneChan-SnkAse-Lc3_48_2",
  "subconfigurations": [{
    "ase_cnt": 2,
    "direction": "SINK",
    "codec_id": {"coding_format": 6, "vendor_company_id": 0, "vendor_codec_id": 0},
    "codec_configuration": [
      {"name": "sampling_frequency",            "type": 1, "compound_value": {"value": [8]}},
      {"name": "frame_duration",                "type": 2, "compound_value": {"value": [1]}},
      {"name": "octets_per_codec_frame",        "type": 4, "compound_value": {"value": [100, 0]}},
      {"name": "codec_frame_blocks_per_sdu",    "type": 5, "compound_value": {"value": [1]}}
    ],
    "ase_channel_cnt": 1
  }]
}
```

码率换算（10ms 帧）：

```
100 octets → 80 kbps
155 octets → 124 kbps
75  octets (7.5ms) → 80 kbps
155 octets (7.5ms) → 165 kbps
```

命名规则：`Two-OneChan` = 2 个 ASE、每 ASE 1 声道；`One-TwoChan` = 1 个 ASE、2 声道；`SnkAse`/`SrcAse` = 下行/上行。

QoS 预设（实测表）：

```
QoS_Config_Low_Latency          target_latency=LOW            retx=0   max_transport_latency=0
QoS_Config_Balanced_Reliability target_latency=BALANCED       retx=0   max_transport_latency=0
QoS_Config_High_Reliability     target_latency=HIGH_RELIABILITY retx=0 max_transport_latency=0
QoS_Config_16_1_1  retx=2  max_ml=8      QoS_Config_16_1_2  retx=13 max_ml=75
QoS_Config_16_2_1  retx=2  max_ml=10     QoS_Config_16_2_2  retx=13 max_ml=95
QoS_Config_24_*  同构                     QoS_Config_32_*  同构
QoS_Config_48_1_2  retx=13 max_ml=75     QoS_Config_48_2_2  retx=13 max_ml=95
QoS_Config_48_3_2  retx=13 max_ml=75     QoS_Config_48_4_1  retx=5  max_ml=20
QoS_Config_48_4_2  retx=13 max_ml=100
VND_QoS_Config_R3_L5   retx=3 max_ml=5   VND_QoS_Config_R3_L8   retx=3 max_ml=8
VND_QoS_Config_R3_L12  retx=3 max_ml=12  VND_QoS_Config_R3_L22  retx=3 max_ml=22
VND_QoS_Config_R5_L12  retx=5 max_ml=12  VND_QoS_Config_R11_L40 retx=11 max_ml=40
VND_QoS_Config_R15_L70  retx=15 max_ml=70
```

命名 `QoS_Config_<采样率kHz>_<帧长ms>_<可靠性档>`；`R`/`L` = retransmission / max latency(ms)。

场景 → 配置映射（`audio_set_scenarios_qcom.json` 实测）：

```
Conversational : 16k / 24k 双向（Two-OneChan-SnkAse-Lc3_16_1/16_2 ↔ SrcAse），Low_Latency 优先
Media          : 48k 优先，档位序列
                 48_2_155octs_High_Reliability_2 → 48_4 → 48_2 → 48_3 → 48_1 → 24_2 → 16_2 → 16_1
Game           : 48k/32k/24k/16k 全 Low_Latency；含 Two-TwoChan 48_2/48_1（双 ASE 上行）
Game_Vnd       : 48_1_Low_Latency_Vnd
VoiceAssistants: 同 Conversational 族
Live           : 上行 SrcAse 48k（One-OneChan-SrcAse-Lc3_48_4/48_3）
```

Media 场景配置列表首位是 `VND_Two-OneChan-SnkAse-Aptx_LeX_V1_96_High_Reliability` / `Aptx_Le_V2_48|96`，即 **LEA 下先尝试 aptX LE / LeX，再回 LC3**。

这两个 vendor 配置的实体条目不在 stock `codec_configurations` 里，而在 Bluetooth APEX 的 LE Audio 配置库中（`/system/apex/com.android.bt.apex` → `etc/bluetooth/le_audio/audio_set_configurations.json` 431,610 B、`audio_set_scenarios.json` 23,762 B，另有同源 FlatBuffers 镜像 `.bfbs` 5,008 B / 696 B）。LTV 全量取值：

| 配置名（截断） | coding_format | company_id | codec_id | ASE | sampling_frequency（JSON 原值） |
|---|---|---|---|---|---|
| `VND_Two-OneChan-SnkAse-Aptx_LeX_V1_32_2-…` | 255 | 10 | 429 | SINK 2 / SOURCE 1 | `[6]` = 32 kHz 档 |
| `VND_Two-OneChan-SnkAse-Aptx_LeX_V1_48` | 255 | 10 | 429 | SINK 2 | `[8]` = 48 kHz 档 |
| `VND_Two-OneChan-SnkAse-Aptx_LeX_V1_96` | 255 | 10 | 429 | SINK 2 | `[10]` = 96 kHz 档 |
| `VND_Two-OneChan-SnkAse-Aptx_Le_V1_48` / `_V2_48` | 255 | 10 | 1 | SINK 2 | `[8]` |
| `VND_Two-OneChan-SnkAse-Aptx_Le_V1_96` / `_V2_96` | 255 | 10 | 1 | SINK 2 | `[10]` |

采样率字段的原始字节是 vendor 私有码值：`32_2 → 06`、`48 → 08`、`96 → 0A`（LTV tag = 129），与标准 BAP 采样率位掩码的翻译不一致——三源对照后**采用原始字节**，不做标准位掩码再解码（依据：jni 内无 `429/0x1AD` 立即数、无 `AptxLeX` 字符串，翻译表不在镜像内；apex JSON 是唯一权威来源）。

同库给出的其余 LTV：**只有** `codec_id`、`sampling_frequency`、VS metadata 三类。`frame_duration`、`octets_per_codec_frame`、`codec_frame_blocks_per_sdu` 这三个字段在这份 JSON 里**不存在**，由缺失的 vendor provider 在连接协商时补齐——即：手机侧 LEA 下 aptX-LE 的帧长/octet 数不由配置声明，而由耳机 PACS 与 provider 共同决定（同一份 JSON 的 LC3 条目里这三个字段是齐全的，可直接对照）。

vendor metadata（`codec_specific_metadata`，company_id=10）：

```
VND_LC3Q_V1_VS_Metadata   type=16  value=[0,1,0,0,0,0,0,0,0,0]
VND_LC3Q_V2_VS_Metadata   type=16  value=[2,1,0,0,0,0,0,0,0,0]
VND_AptxLe_V1_VS_Metadata type=17  value=[0,1,0,0,0,0,0,0,0,0]
VND_AptxLe_V2_VS_Metadata type=17  value=[0,2,0,0,0,0,0,0,0,0]
VND_AptxLeX_V1_VS_Metadata type=17 value=[0,65,0,1,5,0,0,0,0,0]
```

## 4.5 LEA 侧 vendor codec 能力（native 常量 + 注册链）

```
LC3         : coding_format=6 / company_id=0 / codec_id=0，270 个配置项
Opus        : libopus_osmo.so（.symtab 1,872 符号，DT_SONAME 为空）
aptX LE V2  : coding_format=255 / company_id=10 / codec_id=1
aptX LeX V1 : coding_format=255 / company_id=10 / codec_id=429 (0x1AD)
LHDC v5     : liblhdcv5.so + liblhdcv5BT_enc.so（含 lossless raw 接口）
```

注册与初始化链（`libbluetooth_jni.so`）：

```
CodecManager::GetInstance          @ 0x487b44
CodecManager::Start                @ 0x4f7160
CodecManager::GetCodecConfig       @ 0x4fb8f8
CodecInterface::InitEncoder        @ 0x4f5afc
CodecInterface::InitDecoder        @ 0x4f5cc4
LC3Codec initialize                @ 0x635ce4
AudioSetConfigurationFromFlat      @ 0x531a38   （apex JSON → 配置对象）
IsAptxAdaptiveLeSupported          @ 0x4f9a90
IsAptxAdaptiveLeXSupported         @ 0x4f9aac
bta_av_co_aptx_ad_support          @ 0x629e7c   （BR/EDR 侧 aptX Adaptive 入口）
```

aptX 系编解码 provider 本体在缺失的 vendor 分区（`libbluetooth_audio_session*`、`libbt-hidlclient`、`libbtnv`、`vendor.qti.hardware.bluetooth_audio@2.0/2.1`、aptX vendor lib 在已提供镜像里全部 0 命中，jni 只有 DT_NEEDED 占位桩），所以 jni 内没有 `register_codec`/`*_init` 的 vendor 实现；能证的是上面的管理器链路与两个支持位判定函数。

## 4.6 155 octets 档的注入实现（现网配置不含该档）

stock 配置里**没有** 155 octets 的 LC3 条目；现场用 bind-mount 注入：

```sh
name=Two-OneChan-SnkAse-Lc3_48_6
cfg=${name}_High_Reliability
awk -v name="$name" -v cfg="$cfg" '
{print}
/^  "configurations":/ {print "    {\"name\":\"" cfg "\",\"codec_config_name\":\"" name "\",\"qos_config_name\":[\"QoS_Config_High_Reliability\"]},"}
/^  "codec_configurations":/ {print "    {\"name\":\"" name "\",\"subconfigurations\":[{\"ase_cnt\":2,\"direction\":\"SINK\",\"ase_channel_cnt\":1,\"codec_id\":{\"coding_format\":6,\"vendor_company_id\":0,\"vendor_codec_id\":0},\"codec_configuration\":[{\"name\":\"sampling_frequency\",\"type\":1,\"compound_value\":{\"value\":[8]}},{\"name\":\"frame_duration\",\"type\":2,\"compound_value\":{\"value\":[1]}},{\"name\":\"octets_per_codec_frame\",\"type\":4,\"compound_value\":{\"value\":[155,0]}},{\"name\":\"codec_frame_blocks_per_sdu\",\"type\":5,\"compound_value\":{\"value\":[1]}}]}]},"}' "$B/$C" > "$C"
awk -v cfg="$cfg" '{print} /"name": "Media"/{m=1} m && /"configurations":/{print "                \"" cfg "\",";m=0}' "$B/$S" > "$S"
mount --bind "$D/$C" "$B/$C"   # B=/system/etc/bluetooth/le_audio
mount --bind "$D/$S" "$B/$S"
```

效果：48k / 10ms / 155 octets = 124 kbps。7.5ms 档改用 `Two-OneChan-SnkAse-Lc3_48_1_Low_Latency`。

## 4.7 HFP 侧

```
bluetooth.hfp.codec_aptx_voice.enabled      = true   → aptX Voice (SWB)
bluetooth.hfp.swb.aptx.power_management.enabled = true
bluetooth.leaudio.dual_bidirection_swb.supported = true
```

`AT+BIEV` 上报电量；`+VLWEAR` 上报佩戴；`AT+VIVOMULTIPOINT=<bdaddr>,<bdaddr>` 由 TWS 4 固件支持（TWS 3/3 Pro 无）。

---

# 五、私有 SPP 协议

## 5.1 传输层（实测）

| 项 | 值 |
|---|---|
| 链路 | BR/EDR RFCOMM（SPP 风格 socket），**不是** LE L2CAP CoC/CB |
| 私有服务 UUID（现场生效） | `00000837-d102-11e1-9b23-00025b00a5a5`（GAIA_NEO） |
| RFCOMM channel | **11 与 12**（连接前 `channel=-1`，由 SDP 解析后赋值）；本机在 ch12 上 `STATE_LISTENING / ROLE_LISTEN` |
| 连接记录 | 81 条栈侧 SPP 连接，全部使用 NEO UUID |
| 双向数据（长会话） | ch11：收 1687 B / 79 帧，发 138 B / 14 帧；ch12：收 13649 B / 85 帧，发 138 B / 14 帧 |
| 调用方 | `com.android.vivo.tws.vivotws`（含 `:ui`）、`com.oplus.wirelesssettings`、`com.Fusion.Btremix`、`com.android.bluetooth` |
| 栈侧管理类 | `com.android.bluetooth.vivo.btvcd.BtVcdSpp`（`accept`/`bindListen`/`connect`/`initBluetoothSocket`/`reportSppData`/`saveSppData`）、`BtVcdRfc` |

非 vivo 包（`com.oplus.wirelesssettings`、`com.Fusion.Btremix`）同样能建链，说明该 RFCOMM 服务对拿到 UUID 的本地应用开放。

## 5.2 UUID 注册表（`UUIDServices.<clinit>` 常量）

| 枚举 | UUID |
|---|---|
| SPP | `00001101-0000-1000-8000-00805F9B34FB`（标准；现场未用它连接） |
| GAIA | `00001107-D102-11E1-9B23-00025B00A5A5` |
| **GAIA_NEO** | `00000837-D102-11E1-9B23-00025B00A5A5`（现场生效） |
| GAIA_NEO_COMPATIBLE | `a5a5005b-0200-239b-e111-02d137080000`（NEO 字节序反转） |
| VIVO_SPEAKER_ID | `8486eb05-d102-11e1-9b23-00025b00a5a5` |

耳机 BR/EDR 另上报：`0000110b`、`0000110e`、`0000111e`（标准音频/HFP/HSP）、`0000eb05/eb06/eb07-d102-…`、`8486eb04-d102-…`。短基数变体 `00000837-0000-1000-8000-00805f9b34fb`、`00008486-…`、`00003333/6667/3331/8881-…` 在过滤器中出现。

## 5.3 成帧（枚举级）

```
报文类型（GAIA v3 与 VSCP 同值）
  COMMAND       = 0
  NOTIFICATION  = 1
  RESPONSE      = 2
  ERROR         = 3

GAIA RFCOMM 标志位 Flag
  CHECKSUM          = bit0 (mask 0x01)
  LENGTH_EXTENSION  = bit1 (mask 0x02)
  buildValue(boolean checksum, boolean ext) 合成标志字节

Transport 四态（按耳机能力选择 UUID 变体）
  GAIA_TRANSPORT_LEGACY        = 0
  GAIA_TRANSPORT_DEFAULT       = 1
  GAIA_MAIN_NEO                = 2
  GAIA_MAIN_NEO_COMPATIBLE     = 3
```

错误状态码（两族分开，取 `mValue` 字段值，不是枚举序号 —— 序号会被 `values()[i]` 顺序误导，前一版就是这样读偏了 1）：

```
GAIA v1/v2   Lcom/vivo/conn/protocol/gaia/v1v2/V1V2ErrorStatus;  <clinit>
NO_STATUS              = -2        NOT_AUTHENTICATED      = 2
UNKNOWN                = -1        INSUFFICIENT_RESOURCES = 3
SUCCESS                =  0        AUTHENTICATING         = 4
COMMAND_NOT_SUPPORTED  =  1        INVALID_PARAMETER      = 5
                                   INCORRECT_STATE        = 6
                                   IN_PROGRESS            = 7

GAIA v3      Lcom/vivo/conn/protocol/gaia/v3/V3ErrorStatus;  <clinit>
FEATURE_SPECIFIC       = 255       NOT_AUTHENTICATED      = 2
FEATURE_NOT_SUPPORTED  =   0       INSUFFICIENT_RESOURCES = 3
COMMAND_NOT_SUPPORTED  =   1       AUTHENTICATING         = 4
                                   INVALID_PARAMETER      = 5
                                   INCORRECT_STATE        = 6
                                   IN_PROGRESS            = 7
```

取值方式确凿：`<init>(String name, int ordinal, int value)` 里 `value` 来自紧邻的 `const/4`、`const/16` 寄存器实参（如 `NOT_AUTHENTICATED` 处 `const/4 v2,3 → invoke {v0,v1,v2,v3}` 中 v3 仍是前一条 `const/4 v3,2`，故值为 2）。v3 侧 `valueOf(int)` 先判 `0 ≤ x ≤ 127`，越界回落 `FEATURE_SPECIFIC`（255）。

报文对象字段（字符串级实测）：`V1V2Packet{version,vendor}`、`V3Packet{version=V3,vendor}`、`vendorId`、`commandID`、`checksum`、`checksumSupplier`、`hasChecksum`；格式化器 `VscpFormatter`、`VscpStreamAnalyser`。

帧布局（字段级，逐字段取值）：

| 偏移 | 宽度 | 字段 | 取值与依据 |
|---|---|---|---|
| 0 | 1B | 同步字 | `0xFF`。装配侧 `aput-byte -1[0]`（`n7.k.b(J[B)[B`）；解析侧状态 0 比对 `const/4 v8,-1`。VSCP 通道另一封装用 `0x21`：`bf.h.n([B)[B` 偏移 0 写 33，`sf.d.m0` 首字节 ≠33 报 `frame is start, but value isn't 0x21`。GAIA v1/v2/v3 报文本体**无**同步字 |
| 1 | 1B | 版本/标志字节 | `long` 入参 `long-to-int` → `int-to-byte` 写入偏移 1 |
| 2 | 1B | Flag | bit0 `CHECKSUM`(0x01)、bit1 `LENGTH_EXTENSION`(0x02)；`Flag.buildValue(Z Z)I` / `isRaised(I)Z` |
| 3 | 1B，扩展时 4B（占 3..6） | 长度（payload 字节数，不含头与校验） | 未置 `LENGTH_EXTENSION`：`fs.b.F` 写 1 字节，3..7 余下预留为 0；置位：`fs.b.D` 写 32 位。解析侧置位时 `fs.b.n` 读 16 位，把读到的值与 `len + 8 + checksumFlag` 比对后切帧。头部整体固定 8 字节（装配 `new-array` 实算 = payload + 8 + checksumFlag） |
| 8 | L | payload | 裸字节块，`fs.b.e` 整块 arraycopy，帧层不做 TLV 封装 |
| 8+L | 0 或 1B | 帧校验 | `CHECKSUM` 置位时追加 1 字节；装配数组长度 = `payload + 8 + checksumFlag`（`new-array` 实算） |
| — | — | seq / ack | **不存在**。头内无序号/确认字段；请求-应答在插件队列层配对，`ic.a.i` 发送队列 `timeout = 30000 ms` |
| — | — | 校验算法 | 帧尾单字节由 `checksumSupplier` 注入接口产出，Kotlin/Java 侧没有算法实现；固件侧 `0x1021` CRC16 表（3Pro3.9.7 @0x87f8c / 0xc23d8 / 0xc5fde / 0xd1db2 / 0xd52ea / 0x320a12）服务于镜像与音频块校验，与 RFCOMM 帧无字节关联证据。宽度 = 1 字节，覆盖范围 = 头部 + payload |
| — | — | 加密 | 两套构造路径并存：日常控制帧走 `V1V2Packet` / `V3Packet`，payload 明文字节块；安全通道是独立 `V4` 封装，ECDH `secp256r1` 协商 → `AES/GCM/NoPadding`（GCM tag 128bit、随机 16B IV、带 AAD、包内 `CRC32` 覆盖 10B 前缀），硬编码 65 字节未压缩公钥 `04 1d 0e a0 a6 4d e2 73 bd 69 0e 29 cd ef 5d …`，入口 `bj.a.n` / `buildProtocolPackageV4(EccPubKey, GMAC, AAD, IV, body)` |
| — | — | 空中命令字（v3） | 16 位大端打包：`feature` 7bit @15..9、`type` 2bit @8..7、`command` 7bit @6..0。取法 `(d & 0xFE00) >> 9`、`(d & 0x180) >> 7`、`d & 0x7F`（`qf.c`）；v1/v2 侧命令字为 16 位大端 @2，bit15 = 错误/状态位 |
| — | — | 分片（VSCP） | 帧头三个 u16 大端：A = 帧片数、B/C = 分片标识；解析侧按 C 聚合，累计到 A 片后拼成内层 `sf.b` 交付，未满则缓存（`sf.d.m0` 状态 1..6 + `HashMap`） |

## 5.4 OTA 传输层 opcode（`TransferOpCode` 枚举实测）

| 请求 | code | 响应 | code |
|---|---|---|---|
| `SESSION_REQ` | 0 | `SESSION_RESP` | 129 (0x81) |
| `SYNC_REQ` | 1 | `SYNC_RESP` | 130 (0x82) |
| `START_TRANSFER_REQ` | 2 | `TRANSFER_DATA_INFO_RESP` | 131 (0x83) |
| `TRANSFER_DATA` | 3 | `TRANSFER_DATA_SAVED` | 132 (0x84) |
| `VALIDATION_REQ` | 4 | `VALIDATION_RESP` | 133 (0x85) |
| `TRANSFER_ABORT_REQ` | 5 | `TRANSFER_ABORT_RESP` | 134 (0x86) |

响应码 = 请求码 + 0x80。OTA 包完整性用 MD5（`md5Checksum is null or empty`、`getChecksum/setChecksum`）。

## 5.5 命令面（vendor=27 的空中命令号全集 + 九类功能落点）

对 `Ljc/a;-><init>(I I [B)V`（`vendorId, commandId, payload`）的 51 个构造站点做常量池反查，vivo **vendor = 27 (`0x1B`)** 的空中命令号只有 15 个值，全集如下（`deep\evidence\command_sites.json`）：

| 命令号 | 站点（类·方法） | 站点内字符串 / 语义 |
|---|---|---|
| 305 `0x131` | `com.vivo.service.settings.EarbudSettingsFetcher.fetchEarbudsSettingsFromCommand(String,String)V` | `SET_NOISE_MODE or SET_SPATIAL_AUDIO params == ` —— 降噪/通透/空间音频共用该号，参数区分 |
| 306 `0x132` | 同上 `.startFitTest(String)V` | `startFitTest`（贴合测试） |
| 307 `0x133` | `v1.l.run()V` | — |
| 308 `0x134` | `x6.i.y0(I, BluetoothDevice)V` | `setAsyncCallNoiseReductionState`（通话降噪） |
| 311 / 312 | `com.vivo.vipc.fast_learning.FastLearningServer.handleCommand(TwsVipcPacket,String)` | `fast_learning_invalid_data` |
| 324 `0x144` | `com.vivo.service.eartemperature.EarTemperatureManager.handleResponse(Response)V` | 耳温响应 |
| 336 `0x150` | `EarbudSettingsFetcher.fetchEarbudsSettingsFromCommand` | — |
| 370 `0x172` | `com.vivo.service.earbudevent.d.f(B)V`、`ab.w.K(B)V` | `ISoundRecord` / `sendRecordStateToEar state=` |
| 379 `0x17B` | `EarbudSettingsFetcher.setAmbientLightEffect([B)V` | `setAmbientLightEffect` |
| 578 `0x242` | `EarTemperatureManager.getReminderTemperature(I)Z` | 耳温提醒 |
| 280 `0x118` | `br.a.onClick(DialogInterface,I)V` | `PersonalizedThemeListViewModel` |
| 272 `0x110` | `pj.c.g(Z)V` | `switchAOV` |
| 561 `0x231` | `uh.a.b(I)V` | — |
| 4100 `0x1004` | `pj.a.h(I)V` | `Sending IVOR cancel` |

九类功能的落点（每类都落到确定的承载层）：

| 功能 | 空中命令号 | 决定性证据 |
|---|---|---|
| 电量 | **无空中命令号**，走 HFP | 固件只有 `AT+BIEV=` 与私有 `+BATTERYLEVEL` / `battchg`；15 个命令号里没有电量命令；BLE 侧未注册 BAS(180F) |
| ANC / 通透 / 空间音频 | **305 (`0x131`)** | `EarbudSettingsFetcher.fetchEarbudsSettingsFromCommand` 站点字符串把 noise mode 与 spatial audio 并在同一命令号，参数区分；通话降噪另走 308 (`0x134`) |
| EQ / 音效 | **无**，VIPC 通道 | `set_audio_effect` → `com.vivo.vipc.SettingsServer.handleCommand(TwsVipcPacket,String)`，VIPC case 62；另有 `set_audio_effect_with_customized_sound`；无 `Ljc/a` 构造站点 |
| 低延迟游戏 | **无**，VIPC 通道 | `set_low_latency_gaming` → VIPC case 75；`hp.z.g(Preference,Object)Z`；回调 `low_latency_gaming_changed` |
| 双设备 | **响应号 330 / 332 / 333 / 585 / 607 / 608**；请求号不在 App 层 | `oj.a.handleEarbudResponse(Ljc/a;)Z` 控制流：330=`0x14A` GET_ENABLE（`DualConnectionData.setEnable(Z)`）、585=`0x249` connecting、332=`0x14C` 设备清单（`Arrays.copyOfRange` 逐设备 `setConnected`）、333=`0x14D` 结果上报、607/608=`0x25F/0x260` MAC+名称交换 |
| 编码 | **无**，VIPC 通道 | `setCodecIndexToEarbud` → `yp.b.f(I)V`；`setPhoneLHDC` → `com.vivo.service.connection.profile.A2dpHelper.setPhoneLHDC(BluetoothDevice)V`；回读 `hq_codec_index_changed` → `aq.h.a`、`EarbudSettingsFetcher.receiveHqCodecIndex([B)Z` |
| 查找耳机 | **无**，服务通道名 | `IConnApiService$ServiceId.FIND_EARPHONE`，`mId = "twsconn_find_earphone"`；特征键 `find_earphone` 在 `FeatureDataProcess.mergeData(DbTwsConfigFeatures, DbTwsEarFeatures, String[], String)` |
| 佩戴 | **无**，VIPC + HFP 双路 | `set_wear_monitor` → VIPC case 74，ACK 键 `key_earbud_wear_monitor`（`receiveEarMonitorACK([B)Z`）；HFP 私有 AT `+VLWEAR=1`（固件 3Pro3.9.7 @0x312426，现场可见 `+VLWEAR=1`） |
| 音量 | **无**，AVRCP + HFP | 音量本体走 AVRCP absolute volume；`set_volume_auto_adapt_switch` 走 VIPC（`exoplayer.s.p(SimpleEarInfo)V`）；固件侧 `AT+VGM/VGS` @0x342ED4 / 0x342EDB |

完备性依据：这 15 个值是 vendor=27 在常量池中的**全部**取值，上述 51 个构造站点已逐条落表；标「无」的功能在这些站点里没有第二个取值——它们不构造 `Ljc/a` 包（VIPC 本地通道）或直接走 HFP/AVRCP，所以不产生 GAIA 空中命令号。双连请求号同理不在 App 层：请求侧只见 VIPC 消息名 `set_dual_connection_enable`（`cn.o.w(Z)V`、`wifiaudio.g.d(I)V`），数值在下层 service/native。

耳机→手机的响应方向同样只认这 15 个号加双连 6 个响应号；`GAIA_DUAL_LINK_REJECT` 在 App 字符串表中无命中，不属该号段。

「SPP 0x8207」在六版固件与 APP 中均无字符串/常量级命中，命中的 `8207` 全是哈希与行号噪声。但 ColorOS 抓到的 SPP 载荷片段 `…8207…` 确实出现（`oplus_btif_sock_rfc app_uid=10542`）——它是**载荷里的二进制值**，不是 UUID / channel 常量。

## 5.6 抓包文件清单（可用样本）

| 文件 | H4 记录 | 内容 |
|---|---|---|
| `btsnoop_hci_20261213_173935.cfa` | 15,261 | 基线，含 SDP |
| `btsnoop_hci_20261213_204644.cfa` | 8,191 | 首次 SPP 建链，含 NEO UUID 的 SDP 响应 |
| `btsnoop_hci_20261213_220210.cfa` | 41,383 | ch11/ch12 长会话（rx 1687B/79、13649B/85；tx 138B/14） |
| `btsnoop_hci_20261214_143032.cfa` | 7,563 | App / Btremix / wirelesssettings 反复建链 |
| `btsnoop_hci_20261214_151710.cfa` | 10,990 | 最近段，含 16:41 重连 |
| 合计 | ≈101,733 | — |

`.cfa` 里可直接引用的是 SDP 响应（NEO UUID）与连接建立；应用层明文帧需按下节 hook 抓。

---

# 六、hook 与代码

## 6.1 hook 点（ColorOS 17 侧）

| 目标 | 方法签名 / 符号 | 拦截内容 |
|---|---|---|
| 双模判定 | `OplusDualModeManagerImpl.isSupportDualConnection(BluetoothDevice)` | 强制返回 true，放开双链路 |
| 双模全局 | `Utils.isDualModeAudioEnabled()` | 返回 true |
| LEA 优先让位 | `OplusLeAudioPhonePolicyExt`（lea profile first 分支） | OFF 态直接返回，不执行 BR 让位 |
| BR 让位执行 | `OplusLeAdapterService.disableBrEdrProfiles(BluetoothDevice)` | OFF 态 no-op |
| LEA 反向压制 | `OplusActiveDeviceManagerExtImpl.disableLeAudioProfiles(...)` | OFF 态 no-op |
| LEA active 接管 | `OplusActiveDeviceManagerExtImpl.oplusHandleLeAudioActiveDeviceChanged(BluetoothDevice, int)` | OFF 态不写 BR policy |
| A2DP 本地断开 | `OplusA2dpStateMachineExtImpl`（local disconnect 分支） | OFF 态跳过 |
| ACL 闸门 | `acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists`（libbluetooth_jni.so `0xc82fbc`） | 打补丁返回 false |
| 属性读写 | `android.os.SystemProperties.get/ getBoolean/ set` | 拦截 `persist.sys.oplus.bt.le_audio`、`persist.bluetooth.enable_dual_mode_audio` |
| 状态机缺陷 | `OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids` | 修正 `-4` 偏移，避免 `NegativeArraySizeException` |
| 设置项 | `LeAudioProfilePreference` / `onSwitchLeAudio` | 开关状态由自定义状态机裁决 |

## 6.2 单一开关状态机（伪代码，直接可用）

```java
// 唯一用户开关，默认 OFF
enum LeaState { OFF, PREPARING, ON, REVERTING }

// 所有 LEA 自动拉起路径统一汇聚到这里
boolean allowLeaConnect(BluetoothDevice dev) {
    if (userSwitch != LeaState.ON) return false;          // OFF / PREPARING / REVERTING 一律拒绝
    CapabilityProfile p = profileOf(dev);                  // 见 6.3
    if (!p.lea.supported) { gateReason = "GATE_BUDS_NO_LEA"; return false; }
    return true;
}

// 场景事件：只刷新 UI，不改路径
void onSceneEvent(Scene s) {          // GAME / RECORD / VOIP / KTV / WEAR / LOW_LAT
    ui.refresh(s);                     // 绝不调用 setUserSwitch()
}

// 用户手动切 ON
void setUserSwitch(boolean on) {
    if (on) {
        state = PREPARING;
        if (!connectLeaOnce()) { rollback(); state = OFF; }
        else state = ON;
    } else {
        state = REVERTING;
        disableLeaProfiles();                 // LE policy = 0
        restoreBrProfiles();                  // HFP/A2DP policy = 100
        unmountLc3Config();                   // 撤 bind mount
        restoreBtConfigServiceLe();           // 撤 ServiceLe 注入
        state = OFF;
    }
}
```

## 6.3 `CapabilityProfile`（探测项与输出）

```json
{
  "probe_version": 1,
  "probed_at": 0,
  "phone": {
    "platform": "", "hardware": "",
    "leaudio_offload": false, "iso_cis_max": 0,
    "a2dp_offload_cap": "", "aptx_adaptive_r2_1": false,
    "lossless_over_le": false, "hfp_aptx_voice": false
  },
  "bud": {
    "name": "", "fw": "",
    "uuid": ["1844","184E","1850","1853","184F"],
    "has_csis": false, "has_bas": false,
    "pacs_sink_ctx": "0x009F",
    "lc3_rates": [48000], "lc3_frames": ["10ms"],
    "lc3_octets_max": 155,
    "a2dp_codecs": ["aptX-adaptive","AptX","AAC","SBC"],
    "spp": {"uuid":"00000837-...", "ch":[11,12], "handshake":"OK"}
  },
  "verdict": {
    "lea_switch": "on", "lossless": "off:GATE_BUDS_NO_LOSSLESS",
    "dual_link": "on", "spp_ctrl": "on"
  }
}
```

探测命令（真机可直接跑）：

```sh
getprop | grep -E 'leaudio|aptx|a2dp_offload|dual_mode|le_audio'
dumpsys bluetooth_manager | grep -E 'mCodecConfig|mCodecsSelectableCapabilities|isDualModeAudioEnabled|mActiveAudioOutDevice'
dumpsys bluetooth_manager | sed -n '/PACS \[/,/== Source PACs/p'
sed -n '/^\[/,/^$/p' /data/misc/bluedroid/bt_config.conf | grep -E 'ServiceLe|LeAudio|Name'
```

## 6.4 ServiceLe 注入（真实可用代码）

作用：给耳机补上缺失的 LEA 服务记录（`1844/1846/184e/1850` 四种，短基数 → 128bit 展开）：

```awk
function emit(){
 if(!ok || !bond || length(addr)!=17 || addr !~ /^[a-f0-9:]+$/)return
 if(mode=="list") print addr, (le?"dual":"classic"), (ascs && pac?"ready":ascs?"partial":"missing")
}
function merged(  n,a,i,t){
 if(!target || written)return
 written=1
 n=split(extra,a," ")
 for(i=1;i<=n;i++){
  t=a[i]
  if(t!="1844" && t!="1846" && t!="184e" && t!="1850")continue
  t="0000" t "-0000-1000-8000-00805f9b34fb"
  if(!index(tolower(old),t))old=old t " "
 }
 print "ServiceLe = " old
}
/^\[/{ emit(); merged(); addr=tolower(substr($0,2,length($0)-2)); target=(mode=="merge" && addr==tolower(id)); if(target)seen++; ok=le=bond=ascs=pac=written=0;old="" }
/^Name = /{ok=(tolower($0)~/^name = (vivo|iqoo)[ _-]*(tws|wireless|buds|headphones?|earphones?|蓝牙耳机)/)}
/^LinkKey = /{bond=1}
/^LE_KEY_PENC = /{le=bond=1}
/^Service(Le)? = /{if(index(tolower($0),"0000184e-"))ascs=1; if(index(tolower($0),"00001850-"))pac=1}
mode=="merge"{ if(target && /^ServiceLe = /){ if(written)bad=1; old=substr($0,13); if(length(old)&&substr(old,length(old))!=" ")old=old " "; merged(); next } print }
END{emit();merged();if(mode=="merge" && (bad || seen!=1))exit 3}
```

落地流程：`cmd bluetooth_manager disable` → 等 `STATE_OFF` → 等 `pidof com.android.bluetooth` 为空 → 备份并改写 `bt_config.conf` → `restorecon` → `cmd bluetooth_manager enable` → 请求 LE 连接。

## 6.5 PACS 能力校验（`dumpsys` 解析，真实可用代码）

```awk
# 用法：dumpsys bluetooth_manager | awk -v bytes=155 -f pac.awk
/ACL BR\/EDR:.*(vivo|iQOO|iqoo|VIVO)/ {if($0~/ LE:Y/) known[tolower(substr($1,13,5))]=1}
/^    mActiveAudioOutDevice: /{active=tolower(substr($2,13,5))}
/PACS \[/{sink=0;device=tolower(substr($0,index($0,"[")+13,5))}
/== Sink PACs:/{sink=1}
/== Source PACs:/{sink=0}
/CodecId \(Coding format:/{lc=($0~/Coding format: 0x06,/);rate=frame=chan=0}
/Supported Sampling Frequencies:/{rate=($0~/[ |]48[| ]/)}
/Supported Frame Durations:/{frame=(bytes==155?$0~/[ |]10[| ]/:$0~/7\.5/)}
/Supported Audio Channel Count:/{chan=($0~/[ |]1[| ]/)}
/Supported Octets Per Codec Frame:/{ if(known[device] && active==device && sink && lc && rate && frame && chan && $(NF-2)+0<=bytes && $NF+0>=bytes) pass=1 }
END{exit !pass}
```

## 6.6 路由/播放态判定（`dumpsys` 解析，真实可用代码）

```awk
function suffix(addr){return tolower(substr(addr,length(addr)-4))}
function field(line,key){sub(".*" key ":","",line); sub("[(,}].*","",line); return line}
/^  === A2dpStateMachine for /{addr=suffix($4); caps=0}
/mCodecsSelectableCapabilities:/{caps=1;next}
caps && /^ +\{codecName:/{ name=field($0,"codecName");gsub(/ /,"_",name); print "cap",addr,field($0,"mCodecType"),field($0,"mSampleRate"),name >out; next }
{caps=0}
/^    mActiveAudioOutDevice:/ {outputKey=suffix($2);print $0 >activefile}
/Group \(gID\):/ {use=($0~/Active \(confirmed\)/)}
use && /Current state:/ {playing=($3=="STREAMING"); idle=($3=="IDLE" && /target state: IDLE/ && /cig state: NONE/)}
END{if(idle && outputKey~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/)print "idle-le",outputKey >out}
use && /Presentation delay for playback/ {delay=$(NF-1)}
use && /true +sink +[0-9].*STREAMING.*CONNECTED.*CONFIGURED/{if(n && oct!=$7)bad=1;n++;oct=$7}
/SDU Interval:/ {if(interval && interval!=$3)bad=1;interval=$3;ni++}
END{if(playing && n && n==ni && !bad && interval>0 && oct>0)print "live",outputKey,oct,interval,delay+0,n >out}
BEGIN{printf "" >out;printf "" >activefile}
```

## 6.7 SPP 明文帧 hook（进程内，最小实现）

```java
// 目标进程：com.android.vivo.tws.vivotws（或其 :ui）
XposedBridge.hookAllMethods(BluetoothSocket.class, "getInputStream", new XC_MethodHook() {
  protected void afterHookedMethod(MethodHookParam p) {
      InputStream in = (InputStream) p.getResult();
      p.setResult(new TeeInputStream(in, "in"));     // 落 /data/local/tmp/spp_in.log
  }
});
XposedBridge.hookAllMethods(BluetoothSocket.class, "getOutputStream", new XC_MethodHook() {
  protected void afterHookedMethod(MethodHookParam p) {
      OutputStream out = (OutputStream) p.getResult();
      p.setResult(new TeeOutputStream(out, "out"));
  }
});

// 拿 UUID / channel
XposedBridge.hookAllMethods(BluetoothDevice.class, "createRfcommSocketToServiceRecord", new XC_MethodHook() {
  protected void beforeHookedMethod(MethodHookParam p) {
      Log.i("SPP", "uuid=" + p.args[0]);
  }
});
```

`TeeInputStream.read()` 里按 `SystemClock.elapsedRealtime()` + 方向 + hex/ascii 输出，即可得到帧头、长度、opcode、TLV、CRC 全字段。

栈内 SPP 服务端也可直接观察：`com.android.bluetooth.vivo.btvcd.BtVcdSpp.reportSppData/saveSppData`。

## 6.8 smali：ColorOS 启动崩溃点的确切成因

```
# OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids
array-length v1, p1
add-int/lit8  v1, v1, -0x4
new-array      v2, v1, [B      # len = 3-4 = -1
#  → java.lang.NegativeArraySizeException: -1   （OplusLeAudioRemoteDevice:336）
#  调用方 OplusRemoteDevicesExtImpl.oplusHandleDevicePropertyChangedCallback:870 无 catch
```

修法：把 `-0x4` 改为按实际 UUID 个数计算（`array-length` 后直接 `new-array`），或在 `new-array` 前加 `if-ltz` 跳过。

---

# 七、实施顺序

1. **建探测**：落地 `CapabilityProfile` 生成器（phone + bud 两段），每次耳机连接后重算；输出 JSON 到 `/data/local/tmp`。
2. **放开双链路**：hook `OplusDualModeManagerImpl.isSupportDualConnection` → true；`Utils.isDualModeAudioEnabled` → true；native `oplus_acl_manager_should_reject_br_when_le_acl_exists` → false。
3. **装单一开关**：实现 `LeaState` 四态机与 `allowLeaConnect()`，默认 OFF；把所有 LEA 拉起入口（`OplusLeAudioPhonePolicyExt`、`oplusHandleLeAudioActiveDeviceChanged`）收口到 `allowLeaConnect()`。
4. **剥场景分支**：hook `disableBrEdrProfiles` / `disableLeAudioProfiles` / `OplusA2dpStateMachineExtImpl` local disconnect，OFF 态 no-op；场景事件只刷新 UI。
5. **补服务记录**：`ServiceLe` 注入（6.4）+ 重启蓝牙 + 请求 LE 连接；缺 CSIS 的耳机同时启用关盒保护。
6. **上 LC3 档位**：注入 `Two-OneChan-SnkAse-Lc3_48_2_155octs`（124 kbps）或 `48_1`（7.5ms）；用 PACS 校验（6.5）确认耳机接受。
7. **修崩溃与 UI**：补 `handleOplusDevicePropertyChangedUuids` 的 `-4` 偏移；`LeAudioProfilePreference` 状态改为读 `LeaState`，禁止 UI 与策略双写。
8. **回退链**：OFF 时按 `disableLeaProfiles` → `restoreBrProfiles` → `unmountLc3Config` → `restoreServiceLe` 顺序执行，每条都校验（`dumpsys` 无 LEA active、`mountinfo` 无 bind、`bt_config` 无注入项）。

---

## 证据位置

```
vivo_port_research/part_vivo_stack_java/findings_stack_java.md   (VivoLeAudioManager / 私有类 598 个)
vivo_port_research/part_vivo_native/findings_native_vivo.md      (APEX .so / vivo:: 钩子 / WCN7880)
vivo_port_research/part_vivo_config/findings_config_vivo.md      (iot 门控键 / interop / iQOO 对照)
vivo_port_research/part_vivo_app/findings_vivo_app.md            (应用层 T1–T14 / GAIA 命令名)
vivo_port_research/part_firmware/findings_firmware.md            (六版固件 / 私有 AT)
vivo_port_research/part_spp/findings_spp.md                      (SPP UUID / channel / opcode)
vivo_port_research/phone_snapshot/audio_set_configurations_qcom.json  (LC3 LTV 原文 211,733 B)
vivo_port_research/phone_snapshot/audio_set_scenarios_qcom.json       (场景→配置映射 15,518 B)
ColorOS-BR-EDR与LE-Audio双链路共存-研究结论.md                        (OPlus 符号 / 时序 / 0xc82fbc)
vivo_port_research/ksu_module/                                    (现网脚本 lc3.sh / discover.awk / pac.awk / route.awk)
```

本轮五路静态深挖的原始取证（全部在电脑侧，未连手机）：

```
vivo_port_research/deep/A_java_stack.md            Java 栈全量反编译：私有类清单 / 帧结构 / 命令号站点 / metadata DB 64 列
vivo_port_research/deep/B_native.md                native：24,579 内部符号 / QoS-ISO 地址 / codec 注册链 / LTV / ACL 对照
vivo_port_research/deep/C_config.md                配置穷举：11 分区 894 文本配置 / 三份 conf 哈希一致 / apex 场景与 metadata
vivo_port_research/deep/D_firmware.md              六版固件：容器段表 / 能力矩阵 / 版本差分 / SDP 与 GPIO
vivo_port_research/deep/E_spp.md                   SPP：帧布局 / 命令号 / UUID-channel / 媒体流探测
vivo_port_research/deep/evidence/                  逐条字节证据
  A01_protocol_enums.txt       Flag / V1V2ErrorStatus / V3ErrorStatus 的 smali <clinit>
  A02_packet_impl.txt          legacy 封装装配与解析状态机
  A03_frame_aux.txt            V1V2/V3 包体字段与命令字位域
  A13_cmd_ids.txt              51 个命令构造站点的指令级上下文（91,626 B）
  A14_dual_link_opcodes.md     双连 6 个响应号重建
  B02_symbols.json             liblc3 / liblhdcv5 导出符号
  B04_jni_symtab.json          libbluetooth_jni 内部符号 24,579 条
  B06_config_ltv.json          apex LTV 原始字节 + JSON 偏移
  B07_qos_disasm.txt           QosSetupBuilder / SetTransportLatency 反汇编
  B09_vivo_symbols.json        vivo 272 符号 + xref
  C_iot_lists.json / C_interop.json / C_props_dump.md   名单与 prop 两机全量
  C_pattern_scan.json（原名带扫描标记）  Aptx_Le/Aptx_LeX/VND_AptxLe/Two-OneChan/VND_LC3Q 在 11 分区 0 命中
  media_probe.json             16 份 .cfa 的 ACL/SCO/RTP/START/SUSPEND 统计
  final_cid_table.json         全部 L2CAP CID 归类
  records.json / *.bin.records.md / *.bin.imag.txt        六版固件段表与 Imag 描述符
  diff_*.md                    三段版本差分
```

复现脚本：`deep/tools/B01–B12`（ELF 符号 / debugdata / 反汇编 / LTV）、`deep/work/java/*`（intact dex 抽取与常量扫描）、`deep/records.py`、`imag.py`、`sdp.py`、`diff.py`、`deep/work/28_media_probe.py`、`29_avdtp_dump.py`。

注：`vivo_port_research/tools/erofs.py` 自带 EROFS 读取器（7-Zip 不支持 EROFS、无 erofs 的 pip 包、lz4 解码对 0padding 流报 corrupt）。目录树与文本配置、ELF 均已验证；ZIP 内 `classes.dex` 因压缩段索引近似存在个别字节误差，故 dex 级结论一律以 `deep/work/java/intact/` 里单独抽出的完整 dex 复核，不取 ZIP 内副本。