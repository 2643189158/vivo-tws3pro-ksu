# vivo X200 Ultra 蓝牙「native / ELF / 固件」层分析结论（只读）

- 分析对象：vivo X200 Ultra（system / system_ext / product / odm / system_dlkm / vendor_dlkm / bluetooth 分区），对照 iQOO 13（system_ext / odm / product / dlkm / bluetooth 分区）。
- 方法：EROFS 目录树与文件还原（目录树 100% 可靠；ELF 与文本配置已验证可还原）；pyelftools 解析 ELF 动态段/符号表；capstone AArch64 反汇编；7-Zip 解 FAT16 固件分区；固件/二进制 SHA-256 截断比对。
- 边界：未提供 **vendor 分区**；控制器 HAL 实现、QTI 控制器固件加载器等位于 vendor，本报告只标注缺失。全程只读，未写手机、未改镜像、未刷固件。
- 证据目录：`part_vivo_native/evidence/`（下文编号对应文件名前缀）。

---

## 一、结论摘要（先读）

1. **蓝牙栈 native 主库不在普通分区，而在 APEX**：`/system/apex/com.android.bt.apex`（ext4 payload）→ `/lib64/libbluetooth_jni.so`，AArch64，15.39 MB，431 个 dynsym，17 项 DT_NEEDED。证据：`04_elf_inventory_summary.md`、`07_jni_symbols.txt`、`02_apex_payload_listing.txt`。
2. **vivo 定制是挂在 AOSP 栈上的扩展层，不是独立协议栈**：native 侧可见 `system/bt/vivo/src/*.cpp`、`system/bt/vivo_common/src/vivo_earphone.cpp` 源码路径、`vivo::` 命名空间与一组 `Vivo*` 状态机钩子；底层 LEA 分组/CIS/ISO、A2DP/HFP/SCO、GATT 主体仍是 AOSP 原生。证据：`14_xref.md`（vivo 段）。
3. **未发现 OPlus 式 native ACL 拒绝/让位钩子**：全库符号与字符串中不存在 `oplus_acl_manager_should_reject_br_when_le_acl_exists` 同类命名，无 `disableBrEdrProfiles` native 调用，也无「LE ACL 存在即拒绝 BR ACL」的逻辑串。BR/EDR ↔ LE Audio 的 profile 让位决策不在 native 层，而在 Java/Stack 策略层（交 stack_java 片）。证据：`18_negative_scan.md`、`04_elf_inventory.json`、`14_xref.md`。
4. **Dual mode 在 native 层只是属性位 + LEA 内部上下文/QoS 适配**：属性 `ro.vendor.bluetooth.enable_dual_mode_audio`；native 串仅描述 dual mode 下 LEA 的 Conversational 流/通话重配置行为。native 不读取前台应用场景做 BR↔LEA 切换。
5. **控制器为 Qualcomm WCN7880 combo**；X200 Ultra 与 iQOO 13 同平台、同代固件：141 个固件/NVM 文件中 124 个二进制完全相同，差异仅 BRAHMA 2.0 固件及其 NVM 段（版本补丁 `.20` vs `.21`）。证据：`16_firmware_compare.md`、`13_firmware_strings.md`。
6. **控制器并发能力数值（BR/EDR+LE ACL 数、CIS 并发数、LE Audio 特性位）无法从固件文件读出**：TLV/MBN 代码与数据加密，明文仅版本串/构建标识/Qualcomm 版权；需 HCI 转储或 vendor 分区佐证。
7. **缺失件（vendor 分区未提供）**：`android.hardware.bluetooth*` 控制器 HAL .so、QTI 控制器固件加载/btconfigstore 实现库、控制器 offload 音频 HAL 实现；`libbluetooth_jni.so` 仅以 DT_NEEDED 引用其接口库。

---

## 二、native 组件清单（路径 / 大小 / SONAME / 依赖）

### 2.1 APEX（com.android.bt.apex / ext4 payload）

| 文件（apex 内路径） | 大小(B) | SONAME | 关键 DT_NEEDED | 说明 |
|---|---:|---|---|---|
| `/lib64/libbluetooth_jni.so` | 15,394,816 | `libbluetooth_jni.so` | libcutils, libbase, libhidlbase, libutils, `vendor.qti.hardware.btconfigstore@1.0.so`, `@2.0.so`, libaaudio, libbinder_ndk, libcrypto, liblog, libnativehelper, libstatssocket, libvndksupport, `vendor.qti.hardware.bluetooth.audio-V1-ndk.so` | 蓝牙协议栈 native 主库（BTIF/BTA/BTM/LEA/GATT…） |
| `/lib64/liblc3.so` | 162,112 | `liblc3.so` | liblog, libandroid, libm, libdl, libc | LC3 编解码（LE Audio） |
| `/lib64/liblhdcv5.so` | 168,328 | `liblhdcv5.so` | liblog, libc, libm, libstdc++, libdl | LHDC v5 编码器 |
| `/lib64/liblhdcv5BT_enc.so` | 31,024 | `liblhdcv5BT_enc.so` | libcutils, liblog, liblhdcv5.so, libc++… | LHDC v5 BT 封装 |
| `/lib64/libopus_osmo.so` | 526,952 | （SONAME 串疑似解压 CRC 偏差，见未证实项） | — | Opus 编码 |
| `/lib64/libaudioprocess.so` | 808,952 | `libaudioprocess.so` | libapu, libopus_osmo, liblog… | 音频处理 |
| `/lib64/libapu.so` | 51,704 | `libapu.so` | libm, libdl, libc | 音频处理工具 |
| `/lib64/libVivoWifiAudioSdk.so` | 93,352 | `libVivoWifiAudioSdk.so` | libutils, libcutils, libbinder_ndk, libbase, liblog, libfmq, libhidlbase, libspeexresampler, libxplayservice… | vivo 无线音频/相机时钟同步 SDK |
| `/lib64/vendor.qti.hardware.bluetooth.audio-V1-ndk.so` | 59（占位） | — | — | 接口占位，实现在 vendor |
| `/app/Bluetooth@CP2A.260605.016/Bluetooth.apk` | 14,042,879 | — | — | 蓝牙 APK（Java 层，另片分析） |
| `/javalib/framework-bluetooth.jar` | 1,453,886 | — | — | 框架蓝牙 jar |
| `/javalib/service-bluetooth.jar` | 585,066 | — | — | 服务蓝牙 jar |

> 完整动态段/符号/字符串命中见 `04_elf_inventory.json`（1.67 MB）；符号表摘要 `07_jni_symbols.txt`。

### 2.2 system_ext 分区（X200U 与 IQ13 同名同布局）

| 文件 | 大小(B) | 架构/SONAME | 依赖 | 说明 |
|---|---:|---|---|---|
| `/lib64/com.qualcomm.qti.bluetooth_audio@1.0.so` | 241,208 | AArch64（dynsym 解析为 0，见未证实项） | — | QTI HIDL IBluetoothAudio 1.0 接口（64 位） |
| `/lib/com.qualcomm.qti.bluetooth_audio@1.0.so` | 167,704 | ARM / `com.qualcomm.qti.bluetooth_audio@1.0.so` | libhidlbase, liblog, libutils, libcutils, libc++… | QTI HIDL IBluetoothAudio 1.0（32 位） |
| `/lib64/libfm-hci.so` | 52,984 | AArch64 / `libfm-hci.so` | libcutils, libbase, libhidlbase, liblog, libutils, libbinder_ndk, libbinder, `android.hardware.bluetooth.audio-V3-ndk.so`, `vendor.qti.hardware.fm-V1-ndk.so`, `vendor.qti.hardware.fm@1.0.so`… | FM 收音机 HCI 适配 |
| `/lib64/libaudiohalvendorextn.so` | 57,632 | AArch64 / `libaudiohalvendorextn.so` | av-audio-types-aidl-ndk, libbinder_ndk, libbase, qti-audio-types-aidl-V1-ndk… | QTI 音频 HAL 扩展（解析 LEA/A2DP offload reconfigure） |

### 2.3 内核模块（dlkm）

| 分区 | 模块 | X200U 大小(B) | IQ13 大小(B) |
|---|---|---:|---:|
| system_dlkm | `bluetooth.ko` | 1,271,025 | 1,270,273 |
| system_dlkm | `hci_uart.ko` | 181,961 | 181,961 |
| system_dlkm | `btqca.ko` | 46,449 | 46,449 |
| system_dlkm | `btbcm.ko` | 46,305 | 46,305 |
| system_dlkm | `btsdio.ko` | 31,817 | 31,817 |
| vendor_dlkm | `btpower.ko` | 138,696 | 138,696 |
| vendor_dlkm | `btfmcodec.ko` | 97,672 | 97,672 |
| vendor_dlkm | `btfm_swr.ko` | 37,168 | 37,168 |
| vendor_dlkm | `btfm_slim_codec.ko` | 48,904 | 48,904 |
| vendor_dlkm | `lpass_bt_swr_dlkm.ko` | 31,472 | 31,472 |

证据：`12_dlkm_modules.json`、`03_native_files_by_partition.md`。

### 2.4 缺失（vendor 分区未提供）

- `android.hardware.bluetooth` AIDL/HIDL 控制器 HAL 实现 `.so`；
- QTI 控制器固件加载器、`btconfigstore` 服务实现库；
- 控制器侧音频 offload provider 实现（`vendor.qti.hardware.bluetooth.audio-V1-ndk` 的服务端）。
- 说明：`libbluetooth_jni.so` 的 DT_NEEDED 中出现 `vendor.qti.hardware.btconfigstore@1.0/2.0.so`、`vendor.qti.hardware.bluetooth.audio-V1-ndk.so`，但这些接口服务端不在已提供镜像内。

---

## 三、vivo 栈「共存 / 让位 / 双链路」实现判定

### 3.1 结论表（结论 / 强度 / 证据）

| # | 结论 | 强度 | 证据（文件 + 符号/偏移/字符串） |
|---|---|---|---|
| C1 | vivo native 定制源码树位于 `system/bt/vivo/src/`、`system/bt/vivo_common/src/`，模块含 apple_watch / camera_clock_sync / camera_gatt / dual_phone_interconn / event_account_sync / event_cd / event_lea / log / wifi_audio / vivo_earphone / vivo_interop_adapter_mtk | 强 | `14_xref.md` vivo 段：`vendor/vivo/bluetoothInteropConf/system/bt/vivo/src/dual_phone_interconn.cpp`、`…/event_lea.cpp`、`…/wifi_audio.cpp`、`…/vivo_common/src/vivo_earphone.cpp`；字符串 `vivo::dual_phone_interconn::HandleLeAclDisconnect`、`vivo::apple_watch::HandleLeAclDisconnect` |
| C2 | vivo 扩展挂在 AOSP `LeAudioDeviceGroup` 状态机上，钩子为 `VivoAttachToGroup`、`VivoQosConfigureGroup`、`VivoOnLocalAudioSink/SourceMetadataUpdate`、`VivoProcessStateCodecConfigured/Idle/QosConfigured`、`VivoRestartAudioSession`、`VivoStartTransition`、`VivoStateCodecConfiguredDoQosConfigure`、`VivoStateIdleDoCodecConfigure` | 强 | `14_xref.md` vivo 段字符串；`groupStateMachine_->VivoAttachToGroup fail`；`bt_vivo_lea`、`add LeAudio cod by vivo cod` |
| C3 | 设备识别走 AOSP interop 机制扩展：`INTEROP_VIVO_DEVICE/EARPHONE/HEADPHONE_HEADSET_LIST/INEAR/OWS/SEMI_INEAR/SPORT/WATCH/CONFIG_FEATURE/CONFIG_PAGESCAN_FASTER`，辅助 `is_vivo_earphone`、`btif_ble_is_vivo_inear_headset`、`vivo_is_carkit`、`interop_vivo_extend` | 强 | `14_xref.md`；`interop_database.conf`（apex `etc/bluetooth/`）VIVO 标志位 |
| C4 | 私有 GAIA 通道：`btif_is_gaia_feature_support`、`bta_dm_storage_gaia_feature`、`is_gaia_feature_support_act`、Gaia UUID 发现串；GAIA 特性按设备持久化到 DM storage | 强 | `14_xref.md` vivo 段；`04_elf_inventory.json` 字符串命中 |
| C5 | **不存在** OPlus 式 native ACL 拒绝钩子：无 `should_reject_br_when_le_acl_exists`/`reject_br`/`disableBrEdrProfiles` 类符号或字符串；native 层未见「LE ACL 存在即拒 BR ACL / 踢断 BR profile」逻辑 | 强（否定性结论，基于全符号+全字符串扫描） | `18_negative_scan.md`（OPlus 标记词命中 0，195 条通用 reject 均为 AOSP 原生流程）；`04_elf_inventory.json`、`07_jni_symbols.txt`、`14_xref.md` |
| C6 | Dual mode native 侧仅属性位与 LEA 内部行为：`ro.vendor.bluetooth.enable_dual_mode_audio`；串「Dual mode enabled and duplex preference is not LE audio, skip PrepareStreamForAConversational for group {}」「Reconfig completed for metadata-triggered reconfig in dual mode call use case」 | 强 | `15_properties.txt`；`14_xref.md`；`04_elf_inventory.json` |
| C7 | native 内 game/record/voice 相关串均为 **LEA ASE context / 低延迟选择**（GMAP Gaming、voice/media/unspecified context、自定义 `V_Game`/`V_record_1ch/2ch` 场景）；native 不做「前台游戏/录音 → 自动切 BR/LEA」判断 | 强 | `14_xref.md`；apex `etc/bluetooth/le_audio/audio_set_scenarios.json`（V_Ktv/V_Game/V_Game_Ex/V_record 场景）、`audio_set_configurations.json` |
| C8 | 双手机/多设备互联由 `dual_phone_interconn.cpp` 处理，挂在 LE ACL 断开/连接事件上；属 vivo 定制互联逻辑，非标准 BAP 分组轮换 | 中 | `14_xref.md`：`vivo::dual_phone_interconn::HandleLeAclDisconnect`；`dual_phone_interconn.cpp` |
| C9 | AOSP 原生主体：`LeAudioDeviceGroup`/`LeAudioDeviceGroups`、CIS/CIG/ISO、PACS/ASCS/VCS/TBS/BASS、broadcast assistant/source、A2DP/HFP/SCO、Rust `private_gatt`、SMP/L2CAP/ACL manager | 强 | `14_xref.md` direct/indirect 引用点；`04_elf_inventory.json`；apex `etc/bluetooth/le_audio/` 配置 |
| C10 | vivo 私有属性集：`persist.bluetooth.vivo.aac_whitelist/btsnooplogmode/disableabsvol/inband_whitelist`、`persist.vivo.Lea.using_hap_dev`、`persist.vivo.autoplay.type`、`sys.vivo.abs_strategy_is_disable`、`sys.vivo.bt.no_vol_control_on_dev`、`sys.vivo.bt_for_private/format` | 强 | `15_properties.txt`、`14_xref.md` |

### 3.2 与 ColorOS/OPlus 基线对照

| 维度 | OPlus（ColorOS 已查实） | vivo X200U（本次） |
|---|---|---|
| BR↔LEA 让位决策点 | OPlus 扩展层：`OplusLeAudioPhonePolicyExt`、`OplusActiveDeviceManagerExtImpl.disableBrEdrProfiles`、`OplusDualModeManagerImpl.isSupportDualConnection` | native 侧**未见**对应扩展钩子；决策应在 Java/Stack 层（待 stack_java 片证实） |
| native ACL 钩子 | `acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists`（libbluetooth_jni.so） | 无同类符号/字符串（C5） |
| dual mode 属性 | `persist.bluetooth.enable_dual_mode_audio`、设备级 `dual_mode_support.xml`、`persist.sys.bt.leacoexist` | `ro.vendor.bluetooth.enable_dual_mode_audio`（只读 vendor 属性）；native 侧未见到设备级 pref xml 引用 |
| 私有耳机协议 | OPlus 私有通道 | vivo GAIA 通道 + 私有 RFCOMM/SPP（耳机侧，见背景事实） |

### 3.3 编解码栈（native 可见）

- **BR/EDR**：SBC、AAC、aptX HD、aptX Adaptive（R1/R3）、LDAC、LHDC v5（含 lossless raw mode 接口 `lhdc_v5_enc_set_lossless_enable`/`check_frame_is_lossless_raw`/`set_lossless_raw_mode_enable`）、Opus；A2DP 失败回退 `vivo_is_auto_aac_to_sbc`、`vivo_process_aac_failed`。
- **LE Audio**：LC3（配置文件 270 项）、Opus、AptX LE V2（Qualcomm company id 10，vendor codec 1）、AptX LeX V1（vendor codec 429）；属性 `persist.bluetooth.leaudio_lex_l_r.enabled`、`persist.bluetooth.leaudio_lex_voice.enabled`、`ro.vendor.qcom.bluetooth.lossless_aptx_adaptive_le.enabled`、`bluetooth.core.le_audio.codec_extension_aidl.enabled`。
- 证据：`04_elf_inventory.json`（codec 组字符串）、apex `audio_set_configurations.json`、`15_properties.txt`。
- 注：native 串中**未见**「aptX Lossless」独立模块名；Lossless 能力经由 aptX Adaptive / AptX LE 路径与 LHDC v5 lossless raw 接口呈现，具体是否由控制器 offload 输出需实测。

---

## 四、控制器 / 固件能力对照（X200 Ultra vs iQOO 13）

### 4.1 控制器身份

- 固件明文标识：`Patch Release PF=WCN7880 ROM= 0100/0200 BUILD=BTFW.BRAHMA.*`、`Patch Release PF=WCN7880 … BTFW.GANGES.*` → **Qualcomm WCN7880 combo 芯片**；BRAHMA 为 BT 固件名，GANGES 为配套第二固件集（`gnguwbfw*` 前缀疑似副射频/UWB，用途未证实）。
- 证据：`13_firmware_strings.md` IDENT 段、`13_firmware_analysis.json`。

### 4.2 版本与 NVM 对照表

| 固件 | X200U 版本串 | IQ13 版本串 | 二进制 |
|---|---|---|---|
| BRAHMA 1.0 BT | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | 同左 | 完全相同 |
| BRAHMA 2.0 BT | `BTFW.BRAHMA.2.0.0-00295-PATCHZ-1.96065.20_DEF` | `…1.96065.21_DEF` | 不同（补丁 +1） |
| BRAHMA 1.0 peri | `BTFW.BRAHMA.1.0.0-00244-PATCH-1_DEF` | 同左 | 完全相同 |
| BRAHMA 2.0 peri | `…1.96065.20_DEF` | `…1.96065.21_DEF` | 不同 |
| GANGES 1.0 BT | `BTFW.GANGES.1.0.0-00348-PATCH-1_DEF` | 同左 | 完全相同 |
| GANGES 2.0 BT | `BTFW.GANGES.2.0.0-00355-PATCHZ-2_DEF` | 同左 | 完全相同 |
| GANGES uwb 1.0/2.0 | 同 GANGES 版本 | 同左 | 完全相同 |
| NVM | BRAHMA/GANGES 1.0 NVM 全同；BRAHMA 2.0 NVM（`brhbtnv20.*`）哈希不同、大小相同 | 同左 | 仅 BRAHMA 2.0 段不同 |

- 统计：141 个固件/NVM 文件，**124 个完全相同**，17 个不同（全部为 BRAHMA 2.0 固件及其 NVM 段）。证据：`16_firmware_compare.md`。
- 结论：两机同一控制器平台、同代固件基线；差异仅 BRAHMA 2.0 补丁构建号，不构成平台代差。

### 4.3 控制器能力（可读 / 不可读）

| 能力项 | 本次可证实程度 | 说明 |
|---|---|---|
| 控制器型号/平台 | 强 | 固件明文 `PF=WCN7880` |
| 固件/NVM 版本、双机一致性 | 强 | 版本串 + SHA-256 哈希比对 |
| 同时 BR/EDR ACL + LE ACL 并发数 | **未能证实** | 固件代码/数据加密，无明文特性位；无 HCI 转储、无 vendor 分区 |
| CIS 并发数量 / 单向·双向 CIS 配额 | **未能证实** | 同上；内核 `bluetooth.ko` 仅暴露标准 CIS/ISO 事件接口，不代表控制器配额 |
| LE Audio / BAP / 广播特性位 | **未能证实** | 固件无明文；native 栈与配置文件声明支持 LEA/LC3/AptX LE，不等于控制器已开放 |
| LE 2M / Coded PHY 支持 | 中 | 内核 `bluetooth.ko` 含 LE Coded PHY 特性位与 ISO 接口；控制器侧 PHY 能力未直读 |
| aptX Adaptive / AptX LE / LHDC Lossless offload | 中 | 栈内有编解码库与属性开关；offload 是否由控制器/QTI HAL 输出，依赖 vendor 组件（未提供） |

---

## 五、移植边界：可通用 vs 必须按设备适配

### 5.1 可通用（栈/策略层，不绑定特定控制器）

- AOSP LEA ↔ BR/EDR profile 仲裁框架、双设备/分组状态机、ISO/CIS 管理框架；
- LC3/Opus/AAC/SBC 通用编解码路径；
- 「LE Audio/LC3 由用户手动开关、关闭后回 BR/EDR + aptX 默认路径」的改造落点在**策略/Java 层**；native 侧提供属性位（`ro.vendor.bluetooth.enable_dual_mode_audio` 一类）与状态机钩子，不绑定机型；
- vivo 风格设备识别/interop 框架（按设备名/SDP/GAIA 特征匹配，不硬编码 MAC 地址、固件版本）；
- GAIA 通道发现与特性持久化框架（私有命令集另按耳机适配）。

### 5.2 受 SoC / 控制器 / 厂商栈 / 耳机固件限制，必须按设备适配

1. **控制器并发配额**：同时 BR/EDR ACL + LE ACL 数、CIS/ISO 流数、广播数由 WCN7880 硬件+固件决定；换其他 SoC/控制器需实测，不能照搬 X200U 数值。
2. **控制器 offload 编解码**：aptX Adaptive、AptX LE/LeX、LHDC Lossless、LE Audio offload 依赖控制器固件、QTI 音频 HAL 与厂商编解码库及授权；目标机 vendor 侧缺组件即不可用。
3. **vendor 栈组件**：控制器 HAL、btconfigstore、固件加载器、BT audio provider 服务端在未提供的 vendor 分区；ColorOS 侧对应组件需按目标机 vendor 对齐，不能从 vivo 镜像直接移植。
4. **耳机私有协议**：GAIA 私有命令、RFCOMM SPP 0x8207、AT+BIEV 电量上报、`V_KTV/V_Game/V_record` 场景由耳机固件决定；TWS 3 Pro 无 CSIS(1846)/BAS(180F)，分组轮换与电量上报不能依赖标准 BAP/CSIS。
5. **固件/NVM 与控制器绑定**：不可跨平台刷写；本方案为只读分析，不提供固件移植。
6. **场景自动切换**：若要实现「禁止按游戏/录音场景自动切 LEA」，需在策略层关掉场景→context/流路由的联动；native 场景 JSON（`V_Game/V_record`）只在已处于 LEA 时影响 ASE 上下文，不能替代策略层改造。

---

## 六、未能证实 / 存疑项

1. 控制器并发 ACL/CIS 数量、LE Audio 特性位、LE PHY 能力数值：固件加密，无明文，无 HCI 转储与 vendor 分区佐证。
2. vivo native 内部函数名与精确调用点：内部符号已剥离；xref 仅还原到代码地址（ADRP+ADD / 指针表），vivo 私有字符串经间接引用未全部还原（见 `14_xref.md`、`17_disasm.md`）。
3. iQOO 13 蓝牙栈 `.so` 内容：未提供 system.img / apex，只能比对固件、system_ext、dlkm 同名库；IQ13 native 栈内部差异未证实。
4. `gnguwbfw*` 前缀用途（疑似 UWB/副射频）：无配置或字符串佐证。
5. 64 位 `com.qualcomm.qti.bluetooth_audio@1.0.so`：dynsym 解析为 0、DT_NEEDED 为空；提取或结构异常，未深查。
6. `libopus_osmo.so` SONAME 字符串乱码：apex ZIP 解压 CRC 告警（`02_apex_payload_listing.txt` 末尾），疑似个别字节偏差，未深查。
7. erofs 目录树解析对个别目录名存在乱码（selinux 等目录），可能导致少量文件未列入清单；蓝牙相关路径（apex/system_ext/dlkm）已逐一人工核对。
8. WCN7880 的蓝牙规范版本（BT 5.4/6.0 等）未从镜像取证，不做断言。

---

## 七、产物清单（本目录）

- `findings_native_vivo.md`：本报告。
- `evidence/01_roster_native.json/.md`：各分区 BT/audio 原生文件初筛清单。
- `evidence/02_apex_payload_listing.txt`：apex payload ext4 完整目录列表。
- `evidence/03_full_trees.json` / `03_native_files_by_partition.md`：全分区目录树与原生/配置文件清单。
- `evidence/04_elf_inventory.json` / `04_elf_inventory_summary.md`：ELF 元数据、SONAME、依赖、符号、字符串命中全量与摘要表。
- `evidence/07_jni_symbols.txt`：libbluetooth_jni.so dynsym 全量符号表。
- `evidence/12_dlkm_modules.json`：双机内核模块清单与大小。
- `evidence/13_firmware_analysis.json` / `13_firmware_strings.md`：固件分区文件清单、版本串、标识字符串、关键词命中。
- `evidence/14_xref.json/.md`：字符串引用点审计 + vivo/JNI 相关字符串 + 决策相关条目。
- `evidence/15_properties.txt`：栈内全部 `persist/ro/sys/bluetooth.*` 属性字符串。
- `evidence/16_firmware_compare.md`：双机固件/NVM 版本与哈希对照表。
- `evidence/17_disasm.md`：libbluetooth_jni.so 引用点反汇编片段。
- `evidence/18_negative_scan.md`：OPlus 式让位钩子否定性扫描结果（符号+字符串全量）。
- `tools/`：可复现脚本（解压、目录树、ELF 清单、xref、固件分析、证据打包）。
