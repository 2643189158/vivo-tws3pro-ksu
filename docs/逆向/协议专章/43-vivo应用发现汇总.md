# vivo 应用层 + 场景自动切换触发点 取证报告（只读）

## 0. 范围、方法与约束

- **对象 APK**
  - `vivoTwsApp.apk`：vivo 官方耳机配套 App，包名 `com.android.vivo.tws.vivotws`，版本 9.2.41.6，4 个 dex，87 MB。
  - `WirelessSettings.apk`：ColorOS 设置 `com.oplus.wirelesssettings`，20 MB，仅用于对照“设置页谁能控制 LE Audio / 双连接 / 无损”。
- **方法**：纯静态——zip roster、DEX 字符串表手工解析、androguard 4.1.4 类/方法/常量与调用枚举、二进制 manifest 解析。**未执行 APK、未 adb 写手机、未改任何现有文件。**
- **边界**：本任务只看 APK / 应用层。系统分区蓝牙栈、native、配置 prop/XML 由并行镜像层任务负责，本报告不重复解析。
- **对照设备背景**：主机 OnePlus 13 PJZ110（ColorOS 17 / Android 17，KernelSU root），耳机 vivo TWS 3 Pro（`a4:90:ce:1d:cd:af`）。

> 强度标注：**强**＝类/方法/常量直接命中且调用链闭合；**中**＝类名/方法名/字符串推断，未做完整 smali 逐行确认；**弱/未证实**＝静态材料不足或需栈层/实机验证。

---

## 1. 结论摘要（先读）

1. **vivoTwsApp 不持有手机侧 BR/EDR ↔ LE Audio 仲裁权。** 它是“设置/弹窗 UI + 耳机 GAIA/RFCOMM 客户端 + VIPC/AIDL 服务端”，Profile 代理只做连接/断开/状态反射；真正选哪条音频路径、是否互斥断开，决策在 vivo 系统蓝牙栈（镜像层任务）。强度：**强**。
2. **应用层未发现“按游戏 / 录音 / 语音助手 / 低延迟偏好自动把手机音频路径切到 LE Audio/LC3”的代码。** 应用内所有低延迟/录音/语音相关动作都是：用户在开关/列表操作 → 经 VIPC 或 GAIA 下发到耳机；或收到栈内广播后刷新 UI。强度：**强**（“应用层未发现”不等于“系统层不存在”，栈内自动化由镜像层任务验证）。
3. **LE Audio 在应用层仅为只读能力查询 + 状态反射**：`isLeAudioDevice()` 读 `device.getParameters("isAdvAudioDevice")`，`isPhoneSupportLeAudio()` 读 `adapter.getParameters("getLeAudioEnabled")`；未见 App 主动 enable/disable LEA profile 的写路径开关。强度：**强**。
4. **BR/EDR 高音质编码（aptX Lossless/Adaptive、LHDC、LDAC）走 A2DP optional codecs**：`enableOptionalCodecs/disableOptionalCodecs` + `BluetoothCodecStatus`；设备型号白名单硬编码（DPD2205A/B/C、DPD2206A 等）。强度：**强**。
5. **双设备连接**：数据经 VIPC `settings_feature` 命令读写，使能/切换最终经 GAIA 命令到耳机；App 侧是列表 UI + 上报，不做两路连接的栈内仲裁。强度：**强**。
6. **低延迟游戏（`low_latency_gaming`）是用户手动开关**：偏好变更 → `set_low_latency_gaming` → Fetcher → 耳机；App 内未见前台游戏检测自动拉起。游戏相关仅用于：外设能力查询（gamecube provider）、OTA 升级弹窗的“游戏前台”判断。强度：**强**。
7. **ColorOS 设置页（WirelessSettings）同样只反射栈内状态**：存在 LEA 开关偏好（`LeAudioProfilePreference`/`shouldShowLeAudioSwitch`/`onSwitchLeAudio`）、LC3 文案、无损状态监听；但 BR↔LEA 互斥与主动断开由 OPlus 扩展层决策，设置 UI 不做策略判定。强度：**强**（应用层）；栈内决策见既有 ColorOS 取证结论。
8. **移植要点（应用层可改 vs 不可改）**：想把“LE Audio/LC3 必须改成用户单独主动开关、关闭后回 BR/EDR+aptX 且任何场景不得自动拉起 LEA”，**只改配套 App 不够**；应用层能做的是默认值、白名单 feature、拦截 VIPC/广播、hook Profile 代理；**禁止栈内自动拉起 LEA 必须在蓝牙栈/扩展层落地**（镜像层任务）。强度：**中**。

---

## 2. vivo 侧“双链路 / 双设备 / 通话优先 / aptX Lossless”应用层落点（对应问题 1）

### 2.1 Profile 代理抽象（应用层可见的连接面）

| 角色 | 类（混淆后） | 实现/代理 | 关键方法与常量 | 强度 |
|---|---|---|---|---|
| A2DP 媒体 | `Lur/a;`（A2dpProfile） | `BluetoothA2dp` | `connect/disconnect`、`getCodecConfig`、`getCodecStatus`、`setHighQualityAudioEnabled`、`setOptionalCodecsEnabled`、`enableOptionalCodecs/disableOptionalCodecs`；UUID `110B/110D` | 强 |
| HFP 通话 | `Lur/g;`（HeadsetProfile） | `BluetoothHeadset` | `connect/disconnect`、`getActiveDevice`、`getConnectionState`；UUID `111E/111F` | 强 |
| HID | `Lur/i;`（HidProfile） | `BluetoothHidHost` | UUID `1124` | 中 |
| **LE Audio** | `Lur/j;`（LeAudioProfile） | `BluetoothProfile`（LEA） | 构造 `getProfileProxy`；`a()=connect`、`b()=disconnect`（均先 `setConnectionPolicy`）、`g()=getActiveDevices`、`e()=getConnectionState`；`toString()="LE_AUDIO"`；`finalize` 清理 LeAudio proxy | 强 |
| Profile 接口 | `Lur/m;` | — | `a/b/c/d/e/f` 六态方法签名 | 强 |
| 事件管理 | `Lur/o;` | 广播注册 | 注册 `HEADSET`/`A2DP`/`HID`/`android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED`；`updateLocalProfiles` 按 UUID 加本地 profile | 强 |
| 设备缓存 | `Lur/f;`（CachedBluetoothDevice） | — | `x()=isLEAActiveDevice`、`r()=isHeadsetActiveDevice`、`w()=isHighQualityAudioEnabled`、`c()=connectInt`、`g()=disconnect` | 强 |

> 注：`com.vivo.service.connection.profile` 下的 `A2dpHelper`/`HeadsetHelper`/`BluetoothProfileHelper`/`BluetoothProfileReceiver` 是另一套老代理，只代理 A2DP + Headset；其 `BluetoothProfileReceiver.onReceive` 只监听 A2DP/HFP/ACL/UUID，**未注册 LE Audio 连接态广播**。

### 2.2 能力 / 状态只读查询

| 查询 | 类·方法 | 取值方式 | 强度 |
|---|---|---|---|
| 手机是否支持 LEA | `Lcom/vivo/ai/skillkit/client/b;`（HomeUtils）`K()Z` | `BluetoothAdapter.getDefaultAdapter().getParameters("getLeAudioEnabled")=="true"` | 强 |
| 设备是否 AdvAudio(LEA) | 同上 `J(BluetoothDevice)Z` | `device.getParameters("isAdvAudioDevice")=="true"` | 强 |
| 当前激活 profile 状态 | `Lcom/vivo/tws/settings/home/utils/ProfileSettingsUtils$ConnectionActiveState` | 枚举 `DISCONNECTED/CONNECTED/A2DPCONNECTED/HFPCONNECTED/A2DPANDHFPCONNECTED/HIDCONNECTED/DONGLE_CONNECTED/LEA_CONNECTED/LEA_AND_HFP_CONNECTED` | 强 |

### 2.3 用户可见设置项与落点

| 设置项（语义） | 偏好 key / 命令 | 承载类 | 默认值 / 备注 | 强度 |
|---|---|---|---|---|
| 双设备连接 | VIPC `get_dual_connection_devices` / `set_dual_connection_enable` / `set_dual_connection_device_change`；GAIA `COMMAND_GET/SET_DUAL_CONNECTION_ENABLE` | `DualConnectionActivity`、`DualConnectionPreference`、`BluetoothDevicePreference`、`com.vivo.tws.dualconnection.*` | 能力列 `dual_connection`；`DualConnectionData.isEnable()` 驱动 UI 显隐 | 强 |
| 高音质编码选择（aptX Lossless/Adaptive、LHDC、LDAC） | `set_hq_codec_index`、`get_hq_current_codec`；A2DP optional codecs | `ProfileSettingsActivity.onHqListClick`、`Lur/a`、`A2dpHelper` | 编码能力来自 `BluetoothCodecStatus`；`isAptXLosslessSelectable/isLHDCLosslessSelectable` 读 vendor 参数；设备白名单 DPD2205A/B/C/DPD2206A | 强 |
| 低延迟游戏 | 特性列 `low_latency_gaming`；命令 `set_low_latency_gaming`；变更 `low_latency_gaming_changed` | `Lhp/z`（HomePresenter.onPreferenceChange）、`EarbudSettingsFetcher.receiveLowGamingACK` | DB：config 默认 0，earphone 默认 -1；开关由用户在主页切换 | 强 |
| 录音模式 | 偏好 `TWS_RECORDING_MODE`；命令经 Fetcher | `Lqp/a`（EarphoneSetPreferenceHelper.a）、`Lqp/a.g` | 列表默认首项；`initRecordingMode: not support le audio,has not record_Mode`（LEA 不支持时不出录音模式项） | 中 |
| 语音唤醒 / 快捷语音切换 | `quick_voice_switch`；服务 `com.vivo.voicewakeup.services.BluetoothWakeupService` | `Lx6/i`、`SettingsServer` | 能力列 `jovi_voice`、`quick_voice_switch` | 中 |
| 通话优先 | HFP active device 查询 `HeadsetHelper.getActiveDevice` / `Lur/g` | `BluetoothProfileHelper`、`Lur/f.r()` | App 只读反射；通话抢占由系统栈裁决 | 强 |
| LE Audio / LC3 开关 | **App 内未发现独立用户开关偏好**；仅见兼容面板弹窗“重启蓝牙并切换到 LC3？” | `Llocal/rom/Panel$Picker`（lambda$show$5） | 弹窗文案：“将备份蓝牙配置，补齐当前耳机报告的音频服务。所有蓝牙设备会短暂断开……手机无需重启。”；按钮“取消 / 重启蓝牙并切换” | 中 |

### 2.4 持久化 / IPC 落点

- SharedPreferences：`earbud_attr_sp`、`tws_config`、`tws_pair_ui_info`；MMKV key `key_a2dp_checked`。
- Room 数据库：`tws_config_features`（按 model）、`tws_earphone_features`（按 mac），特性列见 `evidence/10_vivo_command_keys.md`。
- VIPC 服务端：`Lcom/vivo/vipc/SettingsServer;`（schema `settings_feature`），`handleCommand` 分发；`VipcServerManager` 在 `VivoAdapterService.onCreate` 初始化。
- 外部 AIDL：`com.android.vivo.tws.vivotws.IVivoTws`（`VivoTwsStub`），调用方须 `com.vivo.tws.permission.SETTINGS_EARBUD`，`n()Z` 校验 uid。
- 前台服务：`com.android.vivo.tws.vivotws.service.VivoAdapterService`，聚合 ProfileHelper、SettingsManager、DualConnectionManager、EarbudConnectionManager、Notification、Temperature、Find、ConnHub。

---

## 3. 自动场景切换触发点清单（核心，对应问题 2）

### 3.1 判定口径
- “自动切换”＝**不由用户当次手动操作、由场景事件（前台应用/音频 usage/录音/通话/语音/佩戴/电量温度/耳机状态）触发手机侧音频路径或编码模式变化**。
- 下表逐条标注：触发条件、代码位置、归属（**vivo 私有** / **AOSP 通用** / **ColorOS/OPlus 通用**）、应用层是否真的“切路径”。

### 3.2 触发点整表

| # | 场景事件 | 在应用层观测到的行为 | 代码位置（类·方法/常量） | 归属 | 应用层是否自动切路径 | 强度 |
|---|---|---|---|---|---|---|
| T1 | 低延迟游戏（游戏模式） | 偏好开关 → 下发 `set_low_latency_gaming` 到耳机；ACK 回写 `EarbudSettings.lowLatencyGamingSwitch` 并刷新 UI | `Lhp/z.g`（onPreferenceChange, `low_latency_gaming`→`set_low_latency_gaming`）；`EarbudSettingsFetcher.receiveLowGamingACK`；`SettingsServer.handleCommand` | **vivo 私有**（GAIA 特性 + feature 列） | 否：用户手动；App 内未见前台游戏自动开启 | 强 |
| T2 | 游戏外设能力判断 | 查询 gamecube provider 判断耳机是否支持游戏外设，仅作能力展示 | `Lep/c.run`（`GamePeripheralQuery`、`content://com.vivo.gamecube.provider`、`query_device_support_peripherals`） | vivo 私有（对接 vivo 游戏中心） | 否：只读查询 | 中 |
| T3 | 游戏前台判断（OTA 弹窗） | 读 `Settings.System` 的 `is_game_mode`，决定是否弹升级/版本提醒 | `Lzf/c.a`（`is_game_mode`）；`Lxk/d.q`（`showDiffVersionRemindOrNotification isGameInForeground`） | vivo 私有（读系统设置标记） | 否：仅影响通知弹窗，不切音频 | 中 |
| T4 | 录音状态 | 监听录音广播，转发 `VivoAdapterService`；录音模式列表项随 LEA 支持度显隐 | `BbkSoundRecorderReceiver.onReceive`（`vivo.intent.action.SEND_RECORD_STATE`）；`Lqp/a.a`（`TWS_RECORDING_MODE`、`not support le audio,has not record_Mode`） | vivo 私有（vivo 录音机广播 + GAIA 录音模式） | 否：状态反射 + 用户选模式；未发现按录音自动切 LEA/LC3 | 中 |
| T5 | 语音唤醒 / 快捷语音 | 绑定语音唤醒服务；`quick_voice_switch` 经 GAIA 下发 | `Lx6/i`（`com.vivo.voicewakeup.services.BluetoothWakeupService`）；`SettingsServer`（`set_quick_voice_switch`） | vivo 私有 | 否：服务就绪回调，不切媒体路径 | 中 |
| T6 | 通话（HFP）激活 | 反射 HFP active device；无主动写策略 | `HeadsetHelper.getActiveDevice`；`Lur/g`；`BluetoothProfileHelper.getAudioActiveDevice` | **AOSP 通用**（HFP profile 优先级） | 否：App 只读；通话抢占在系统栈 | 强 |
| T7 | 媒体播放 / A2DP 激活 | 反射 A2DP active device、播放状态 | `A2dpHelper.isA2dpPlaying`；`Lur/a`；`receiveAudioPlayState`（`audio_play_state_changed`） | **AOSP 通用**（A2DP active 事件） | 否：UI 反射 | 强 |
| T8 | 佩戴检测 / 人体检测 | 解析耳机人体检测报文（HumanEarBean），驱动佩戴暂停/播放等 | `EarbudSettingsFetcher.bytesIsHumanEarBean/bytes2HumanBean`；`Lx6/i.J0` | 耳机侧 + AOSP 通用佩戴框架 | 否：不切编码/路径 | 中 |
| T9 | 电量 / 温度 | 电量、耳温上报，刷新卡片与提醒 | `VivoAdapterService`（`BATTERY_CHANGED`、`TWS_BATTERY_LEVEL_CHANGED`）；`EarTemperatureManager` | vivo 私有（健康/提醒） | 否：不切音频路径 | 中 |
| T10 | LE Audio 连接态 | 注册 LEA 连接态广播，刷新 profile 偏好与 UI | `Lur/o.<init>`（`android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED`）；`BluetoothEventManager$ActiveDeviceChangedHandler`（WS，`LE_AUDIO_ACTIVE_DEVICE_CHANGED`） | **AOSP 通用**（profile 状态广播） | 否：纯状态反射 | 强 |
| T11 | 编码（aptX Lossless/Adaptive/LHDC/LDAC） | 用户在编码弹窗选择 → optional codecs enable/disable；能力从 `BluetoothCodecStatus` 读 | `Lur/a.u/m/g/s`；`A2dpHelper.setHighQualityAudioEnabled`；`ProfileSettingsActivity.onHqListClick` | AOSP 通用（A2DP optional codecs）+ **vivo 私有**（型号白名单、vendor 参数 `isAptXLosslessSelectable/isLhdcLosslessSelectable`、`setLhdcV5Codec`） | 否：用户选择；非场景自动 | 强 |
| T12 | 双设备 / 第二连接 | 列表点击连接第二设备；VIPC + GAIA 下发 | `DualConnectionPreference/BluetoothDevicePreference`；`SettingsServer` 双连接命令；GAIA dual connection 命令 | **vivo 私有** | 否：用户点击；栈内两路连接仲裁不在 App | 强 |
| T13 | 兼容面板“切 LC3”确认弹窗 | 用户确认后走重启蓝牙 + 切 LC3 流程（面板内为手动确认） | `Llocal/rom/Panel$Picker.lambda$show$5`（“重启蓝牙并切换到 LC3？”） | vivo 私有（兼容桥面板） | 否：需用户点“重启蓝牙并切换” | 中 |
| T14 | 音频焦点 / usage 监听 | 字符串扫描未见 `AudioPlaybackConfiguration`/usage 决策/前台包观察者驱动编码切换；`AudioFocus*` 命中均为 SDK 残留 | 全 dex 字符串扫描（见 `evidence/03_keyword_hits.json`） | — | 未发现应用层 usage→编码自动切换 | 中（阴性证据） |

### 3.3 归属汇总

- **vivo 私有**：T1 低延迟游戏 GAIA、T2 游戏外设查询、T3 游戏前台标记、T4 录音模式/录音机广播、T5 语音唤醒绑定、T9 耳温/电量提醒、T12 双设备 GAIA、T13 LC3 兼容弹窗；编码选择中的 vivo 型号白名单与 vendor 参数部分。
- **AOSP 通用**：T6 HFP 通话优先级、T7 A2DP 媒体激活、T10 LEA 连接态广播、T8 佩戴检测框架。
- **ColorOS/OPlus 通用（设置 UI 反射层）**：WirelessSettings 的 `LeAudioProfile`/`LeAudioProfilePreference`、无损状态监听、LE Audio active device 刷新；策略决策本体不在设置 UI。

---

## 4. 手动化可行性 + 推荐状态机（对应问题 3）

### 4.1 每类触发点的屏蔽手段（应用层 vs 必须栈层）

| 触发点 | 应用层可做的屏蔽 | 是否需改 native/栈层 | 备注 |
|---|---|---|---|
| T1 低延迟游戏 | 默认特性 `low_latency_gaming=0`；拦截 VIPC `set_low_latency_gaming`；偏好 `onPreferenceChange` 不向下发 | 否（仅耳机侧低延迟，不影响手机 LEA 路径） | 应用层即可 |
| T4 录音模式 | 不展示录音模式项；拦截录音模式写入 | 否 | 但录音若由栈层切 LC3，需栈层处理 |
| T5 语音唤醒 | 不绑定唤醒服务 / 不下发 `set_quick_voice_switch` | 否 | — |
| T11 编码选择 | 编码弹窗只列 BR/EDR 可选；`disableOptionalCodecs` 作为关闭默认 | 否（BR/EDR 编码侧） | — |
| T12 双设备 | 关闭双连接偏好；拦截双连接 VIPC/GAIA | 否（App 侧）；栈内两路连接仲裁另算 | — |
| **禁止栈内自动拉起 LEA/LC3** | App 层最多：默认关 LEA 相关 feature、不主动 `setConnectionPolicy` 连 LEA、拦截对外查询展示 | **是**：必须在蓝牙栈 / OPlus 或 vivo 扩展层拦截“LEA connected → 选择 lea first / 断开 BR/EDR”的决策点（镜像层任务） | 应用层 hook `Lur/j` connect/disconnect 只能影响本 App 代理，挡不住系统蓝牙服务 |

### 4.2 推荐状态机（单一用户开关：LE Audio 开 / 关）

```
用户开关 = ON（允许 LE Audio）
  ├─ 配对/连接：按栈内能力协商，可连接 LEA profile（Lur/j 代理、LE_AUDIO_CONNECTION_STATE_CHANGED 反射）
  ├─ 媒体：可走 LEA/LC3；BR/EDR + aptX 作为回退
  ├─ 通话：HFP 优先于媒体（AOSP 通用优先级）
  └─ 双设备：按双连接策略维持

用户开关 = OFF（回到原生默认路径）
  ├─ 强制 BR/EDR：A2DP + HFP 保持连接；编码走 aptX Adaptive/Lossless（可选高质编码）或 SBC/AAC
  ├─ 不得由任何场景自动拉起 LEA/LC3：
  │     · 游戏/低延迟：不自动切 LEA，耳机低延迟由 T1 手动开关独立控制
  │     · 录音：不自动切 LEA/LC3，保持 BR/EDR 录音模式
  │     · 语音助手/唤醒：不触发媒体路径切 LEA
  │     · 通话：HFP 优先，挂断后回 BR/EDR 媒体
  │     · 佩戴/电量/温度：仅提醒，不改路径
  └─ 栈层兜底：在蓝牙服务/扩展层拒绝 LEA profile 的自动 connect / active，
        不依据场景（usage/包名白名单/游戏列表/录音/语音）改写连接策略。
```

> 关键：开关 OFF 时“任何场景都不得自动拉起 LEA”这条，**应用层无法单独保证**；必须在栈内策略点（vivo 对应 `OplusLeAudioPhonePolicyExt` 等价物、连接策略写入处）加门控。

---

## 5. 对照 ColorOS（对应问题 4）

### 5.1 ColorOS 设置 UI（WirelessSettings.apk，应用层反射）

| 能力 | ColorOS 设置侧类/字符串 | 归属 |
|---|---|---|
| LEA 开关显隐 | `Lcom/oplus/wirelesssettings/bluetooth/B;`：`shouldShowLeAudioSwitch`、`onSwitchLeAudio`、`addPreferencesForProfiles, LeAudio switch added/hidden` | ColorOS 设置 UI |
| LEA 偏好刷新 | `Lcom/oplus/wirelesssettings/bluetooth/z;`（LeAudioProfilePreference）、`z()`（`LC3`、`stopLoading and setChecked`） | ColorOS 设置 UI |
| LEA profile 代理 | `com.android.settingslib.bluetooth.LeAudioProfile`（`WS_BT_LeAudioProfile`）、`registerCallback`、`getConnectedGroupLeadDevice` | AOSP settingslib 通用 |
| 无损状态 | `BluetoothEventManager$LosslessStatusChangedHandler`（`oplus.bluetooth.extra.LOSSLESS_STATUS`、`oplus.intent.action.BLUETOOTH_LOSSLESS_STATUS_CHANGED`）；`BluetoothNative.getLosslessMode` | ColorOS/OPlus 私有事件 |
| 活动设备判定 | `com.oplus.settingslib.bluetooth.b`（`isActiveDeviceLeAudio/isActiveMemberLeAudio`） | ColorOS/OPlus 私有 |
| 编码项 | `A2dpProfilePreference`（`LHDC Lossless`）、`BluetoothDevicePreference.setCodec`（`LC3`） | 设置 UI |

### 5.2 ColorOS 自动切换的决策与触发方（据既有 ColorOS 取证，供对照，不在本 APK 重复解析）

| ColorOS 决策点 / 配置 | 触发方 | 性质 |
|---|---|---|
| `OplusLeAudioPhonePolicyExt`「lea profile first」 | LEA 连接态事件 → `choose policy`，判 LEA device all profile ALLOWED 后优先连 LEA | OPlus 扩展层私有决策 |
| `OplusActiveDeviceManagerExtImpl.disableBrEdrProfiles` | LEA 激活后本地断开 A2DP/HFP（音频层互斥） | OPlus 扩展层私有 |
| `OplusDualModeManagerImpl.isSupportDualConnection` | 双连接能力判定 | OPlus 扩展层私有 |
| `persist.sys.bt.leacoexist`、`persist.bluetooth.enable_dual_mode_audio`、`dual_mode_support.xml` | 栈层/配置门控 | OPlus + 厂商配置 |
| 主动断开 A2DP | `OplusA2dpStateMachineExtImpl: local A2DP disconnect requested (Connected)` | OPlus 扩展层私有 |

**对照结论**：ColorOS 与 vivo 在应用层结构同构——设置/配套 App 都只反射状态、下发命令；BR↔LEA 互斥与“优先走哪条”的自动决策都在各自系统蓝牙栈/扩展层。移植到 OnePlus 13 时，应用层可对齐 UI 与命令映射，但“不自动切 LEA”的门控必须落在栈层策略点，不能依赖配套 App 或设置页。

---

## 6. 未证实 / 局限

1. **App 内“无场景自动切 LEA/LC3”为应用层阴性结论**：未反编译 vivo 系统蓝牙服务/协议栈（镜像层任务）；栈内是否按游戏/录音/语音自动改路径，本报告不能排除或确认。
2. **用户可见中文标题文案未提取**：androguard ARSC 字符串池接口在 4.1.4 不可用（`ARSCParser.get_string_pool` 不存在），`09_arsc_*_titles.txt` 为空；设置项中文标题以语义描述为准，未逐条核对资源文案。
3. **录音/语音/佩戴/温度类判定强度为中**：依据类名、方法名、字符串与调用片段推断，未逐行 smali 确认完整分支；T4/T5/T8/T9 的实际报文到行为的闭环需实机或栈层日志验证。
4. **GAIA 命令 ID 未逐条解码**：仅确认命令名与方向（下发/ACK），未解析 payload 字节语义；双连接/编码命令的具体编码格式不在本任务范围。
5. **WirelessSettings 仅做对照**：未完整反编译其 settingslib 蓝牙 profile 链路；其 LEA 开关是否最终写连接策略，需结合栈层 `BluetoothActiveDeviceManager` 验证。
6. 未在手机上执行任何写操作；所有状态类结论基于静态材料，未与实机 `dumpsys bluetooth_manager` 二次比对。

---

## 7. 证据路径清单

本目录：`原始取证\vivo_port_research\part_vivo_app\`

- `evidence/01_roster_summary.json`、`evidence/vivoTwsApp_zip_listing.txt`、`evidence/WirelessSettings_zip_listing.txt` — APK 条目/dex/so/assets 清点。
- `evidence/vivoTwsApp_components.json`、`evidence/WirelessSettings_components.json` — 包名/版本/权限/四大组件。
- `evidence/vivoTwsApp_manifest.xml`、`evidence/WirelessSettings_manifest.xml` — 二进制 manifest 反解。
- `evidence/03_keyword_hits.json` — 双 APK dex 字符串关键词分桶命中（lea/lc3/dual/latency/game/record/voice/aptx/gaia 等）。
- `evidence/vivoTwsApp_classes*_strings.txt`、`evidence/WirelessSettings_classes*_strings.txt` — 全量 dex 字符串转储。
- `evidence/08_xref_vivoTwsApp.json`、`evidence/08_xref_WirelessSettings.json` — 关键词字符串 → 类·方法交叉引用。
- `evidence/decomp/vivoTwsApp_target_dump.txt` — profile 代理（A2DP/HFP/HID/LEA）、事件管理、设备缓存、双连接 UI 反编译片段。
- `evidence/decomp/vivoTwsApp_target_dump_game.txt` — 低延迟游戏/录音/语音/设置 Fetcher/VIPC Server/游戏外设查询反编译片段。
- `evidence/decomp/vivoTwsApp_target_dump_svc.txt` — `VivoAdapterService` 与 conn/device/protocol 结构。
- `evidence/decomp/vivoTwsApp_target_dump_panel.txt` — LC3 兼容确认弹窗、ProfileSettingsRepository 片段。
- `evidence/10_vivo_command_keys.md` — VIPC 命令、DB 特性列、GAIA/广播/IPC 键值摘录。

既有 ColorOS 取证（对照引用，非本目录产物）：`coloros_dual_link_research/findings_java_ext.md`、`findings_framework.md`、`findings_native.md`、`findings_csis.md`、`evidence_runtime.md` 等。
