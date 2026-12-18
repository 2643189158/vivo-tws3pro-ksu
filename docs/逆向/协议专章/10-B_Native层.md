# B. vivo 蓝牙 native 层全量符号 / QoS / Codec 注册 / LTV 与 ACL 对照（静态分析）

> 分析对象：vivo X200 Ultra（对照 iQOO 13）已解包镜像内的 APEX 蓝牙栈与 system_ext / dlkm 原生库。
> 方法：pyelftools 解析 ELF；`.gnu_debugdata` mini-ELF（LZMA2/xz）解压恢复内部符号；capstone AArch64 反汇编；BL 直接调用点 xref；apex LEA 配置 JSON / bfbs 解析。
> 边界约束：**全程电脑侧纯静态，未连手机、未 adb/root/hook/抓包**。所有地址为 ELF 虚拟地址（vaddr），文件偏移以证据 JSON 为准。
> 证据目录：`deep/evidence/`（B01–B09）；脚本：`deep/tools/`。

---

## B0. 库清单与缺失件（先读）

### B0.1 已还原并分析的库

| 库（apex / system_ext） | 大小(B) | 架构 | 符号规模 | 说明 |
|---|---:|---|---:|---|
| `libbluetooth_jni.so`（apex `/lib64/`） | 15,394,816 | AArch64 | dynsym 432（导入为主）；debugdata 内部符号 **24,579** | 蓝牙协议栈 native 主库，本报告全部 native 结论的主体 |
| `liblc3.so` | 162,112 | AArch64 | dynsym 103 | LC3 编解码引擎 |
| `liblhdcv5.so` | 168,328 | AArch64 | dynsym 189 | LHDC v5 编码器 |
| `liblhdcv5BT_enc.so` | 31,024 | AArch64 | dynsym 43（全为 UND 导入） | LHDC v5 BT 薄壳，实现在 `liblhdcv5.so` |
| `libopus_osmo.so` | 526,952 | AArch64 | 内部 .symtab 1,872 | Opus 编码 |
| `libaudioprocess.so` | 808,952 | AArch64 | dynsym 2,207 | APU 音频处理 + Opus 解码封装 |
| `libapu.so` | 51,704 | AArch64 | dynsym 76 | APU 音频处理工具 |
| `libVivoWifiAudioSdk.so` | 93,352 | AArch64 | dynsym 247 | vivo 无线音频 / 相机时钟同步 SDK |
| `com.qualcomm.qti.bluetooth_audio@1.0.so`（system_ext 64/32） | 241,208 / 167,704 | AArch64 / ARM | dynsym 导出被剥离；实现符号以 .rodata 字符串保留 | QTI HIDL `IBluetoothAudio` V1.0 passthrough/server 实现（非空接口桩） |
| `libaudiohalvendorextn.so` | 57,632 / 35,128 | AArch64 / ARM | dynsym 94 | QTI 音频 HAL 扩展 |
| `libfm-hci.so` | 52,984 / 31,396 | AArch64 / ARM | dynsym 113 | FM 收音机 HCI 适配 |
| 内核模块（system/vendor_dlkm） | — | — | — | `bluetooth.ko`、`hci_uart.ko`、`btqca.ko`、`btbcm.ko`、`btsdio.ko`、`btpower.ko`、`btfmcodec.ko`、`btfm_slim_codec.ko` |

证据：`evidence/B01_lib_roster.json`、`evidence/B02_symbols.json`、`evidence/B03_debugdata_symbols.json`、`evidence/B04_jni_symtab.json`。

### B0.2 缺失件（已提供镜像中不存在，无法从本机静态还原）

任务清单点名、但在已提供 system / system_ext / product / odm / dlkm / apex 内**均未检出**的库：

- `libbluetooth_audio_session*.so`、`libbt-hidlclient.so`、`libbtnv.so`；
- `vendor.qti.hardware.bluetooth_audio@2.0.so`、`@2.1.so`；
- `android.hardware.bluetooth.audio*` 控制器 / offload HAL 服务端；
- QTI `btconfigstore` 服务端实现；
- Qualcomm aptX Adaptive / aptX LE / LeX **vendor 编解码库**（A2DP 与 LE Audio vendor codec 的 provider/掩码定义）。

> 这些组件位于未提供的 **vendor 分区**。`libbluetooth_jni.so` 仅以 DT_NEEDED 引用其接口占位（`vendor.qti.hardware.bluetooth.audio-V1-ndk.so`、`vendor.qti.hardware.btconfigstore@1.0/2.0.so`，apex 内为 0 字节占位桩）。凡依赖缺失 vendor 组件的取值/掩码，本报告均标注「不可证实」，不做推断。
> 已知提取缺陷：B01 初版 `/lib/`（32-bit）与 `/lib64/`（64-bit）同名 .so 输出文件名冲突，32-bit 三个 system_ext 库未单独转储；64-bit 已完整分析。

---

## B1. 符号恢复方法与 `vivo::` 全量符号

### B1.1 符号恢复路径（关键卡点已解决）

`libbluetooth_jni.so` 的 `.symtab` 已被剥离，`.dynsym` 432 条中绝大多数是 UND 导入（libc/JNI/NDK），定义性导出仅 `JNI_OnLoad @ 0x3cab2c` 与 `bluetoothInterface @ 0xe37d18` 两个表项。直接扫 dynsym 找不到任何 `vivo::` 内部函数。

实际恢复路径：`.gnu_debugdata` 段（0x74,6c0 B，LZMA2/xz 压缩的 mini-ELF）解压后内含完整内部符号表，恢复 **24,579** 个符号（含 Itanium mangled 名、地址、大小、bind/type），其 vaddr 与主 ELF 地址空间一致。

- 脚本：`tools/B03_debugdata.py`、`tools/B04_flatten.py`、`tools/B09_vivo.py`
- 机器可读：`evidence/B03_debugdata_symbols.json`、`evidence/B04_jni_symtab.json`、`evidence/B09_vivo_symbols.json`
- 可读全表：`evidence/B04_jni_symtab.txt`、`evidence/B09_vivo_symbols.txt`

### B1.2 `vivo::` 符号总览

命中 `vivo` / `vivo_` / `vcd_` / Itanium `_ZN4vivo…` 的符号共 **272** 个，按模块分组：

| 模块（namespace） | 数量 | 代表符号 |
|---|---:|---|
| `vivo::dual_phone_interconn` | 40 | 双手机互联 / BR↔LE 连接状态机钩子（见 B5） |
| `vivo::camera_gatt` / `vivo::camera_clock_sync` | 57 | 相机 GATT 通道与时钟同步（非蓝牙音频主链路） |
| `vivo::wifi_audio` | 42 | Wi-Fi 音频回退 / 降采样 / dump |
| `vivo::lea` | 16 | LEA 上下文 / ASE codec 覆盖 / 元数据变更 |
| `vivo::cd` | 8 | 双设备互联 RFCOMM 连接回调 |
| `vivo::apple_watch` | 12 | Apple Watch 识别与 LE 参数更新 |
| 其他（C 函数 `vivo_evt_*` / `vivo_is_*` / `interop_vivo_*` / `VLog` 等） | 97 | 设备识别、A2DP 回退、日志 |

### B1.3 LEA 链路相关 vivo 钩子（含地址 + 调用点 xref）

> 任务点名的 `VivoAttachToGroup / VivoQosConfigureGroup / VivoOnLocalAudioSink / VivoOnLocalAudioSourceMetadataUpdate` 逐项核对：`VivoOnLocalAudioSink*` / `VivoOnLocalAudioSource*` 这两个命名的独立符号**不存在**；vivo 侧挂载在 AOSP 原生元数据回调之上（见 B1.3 末两行）。

| # | 符号（demangled） | mangled（节选） | 地址 | 大小(B) | 调用点（xref，callee ← caller） |
|---|---|---|---:|---:|---|
| 1 | `LeAudioGroupStateMachineImpl::VivoAttachToGroup` | `_ZN…28VivoAttachToGroupE…` | `0x556e14` | 1,364 | ← `VivoStartTransition @ 0x555ebc` |
| 2 | `LeAudioGroupStateMachineImpl::VivoStartTransition` | `_ZN…19VivoStartTransitionE…` | `0x555ebc` | 3,928 | 状态机转换入口（组内多处回调） |
| 3 | `LeAudioGroupStateMachineImpl::VivoStateCodecConfiguredDoQosConfigure` | `_ZN…38VivoStateCodecConfiguredDoQosConfigureE…` | `0x55bda0` | 900 | ← `VivoStartTransition @ 0x555ebc` |
| 4 | `LeAudioGroupStateMachineImpl::VivoStateIdleDoCodecConfigure` | `_ZN…29VivoStateIdleDoCodecConfigureE…` | `0x55c360` | 724 | ← `CsisClientImpl::LockGroup @ 0x4e247c`、`VivoStartTransition @ 0x555ebc` |
| 5 | `LeAudioClientImpl::VivoQosConfigureGroup` | `_ZN…21VivoQosConfigureGroupEi` | `0x494298` | 3,228 | ← `ReconfigureOrUpdateMetadata @ 0x491c58`、`SetConfigurationAndStopStreamWhenNeeded @ 0x493b00`、`OnStateMachineStatusReportCb @ 0x49fb74` |
| 6 | `LeAudioClientImpl::VivoRestartAudioSession` | `_ZN…23VivoRestartAudioSessionE…` | `0x494f34` | 404 | ← `ReconfigureOrUpdateMetadata @ 0x491c58`、`SetConfigurationAndStopStreamWhenNeeded @ 0x493b00` |
| 7 | `vivo::lea::setContext` | `_ZN4vivo3lea10setContextE…` | `0x5e9a84` | 492 | ← `vivo_evt_app2stack @ 0x5d1ee4`、`btif_dm_sec_evt @ 0x6b2aac` |
| 8 | `vivo::lea::isUseLeHearingAid` | `_ZN4vivo3lea17isUseLeHearingAidEv` | `0x5e9c70` | 212 | ← `OnAudioSuspendEv @ 0x48cfa4`、`ChooseConfigurationContextType @ 0x492560` |
| 9 | `vivo::lea::isUseLeFullFeature` / `isUseLeAudioFullFeature` | `_ZN4vivo3lea17isUseLeFullFeatureEv` | `0x5e9d44` / `0x5ea380` | 208 / 644 | ← 同上 + 建链/服务发现路径 |
| 10 | `vivo::lea::overwriteAseCodecConf` | `_ZN4vivo3lea20overwriteAseCodecConfE…` | `0x5e9e14` | 1,032 | ← `ProcessGattNotifEvent @ 0x54bc84` |
| 11 | `vivo::lea::enableAudioMetadataChange` | `_ZN4vivo3lea24enableAudioMetadataChangeE…` | `0x5ea21c` | 356 | ← `OnAudioMetadataUpdate @ 0x4b41cc`、`LeAudioTransport::SetLatencyMode @ 0x898d60`、Sink/Source `MetadataChanged` 回调 |
| 12 | AOSP 原生元数据回调（vivo 定制挂载点） | `…OnLocalAudioSinkMetadataUpdate…` / `…OnLocalAudioSourceMetadataUpdate…` | `0x49adfc` / `0x48dc74` | 1,848 / 3,228 | Sink/Source 本地轨道元数据更新；vivo 不改回调签名，经 #11/#10 介入 |

### B1.4 其他关键 C 接口（`vivo_*` / `vcd_*` / `interop_*`）

| 符号 | 地址 | 作用 | 调用点 |
|---|---:|---|---|
| `vivo_get_config_version` | `0x58248c` | 读取 vivo 配置版本 | ← `vivo_load_append_file @ 0x587778` |
| `get_vivo_config_feature` | `0x583650` | interop 特性位查询 | ← `vivo_is_aac_vbr_enable`、`vivo_avdt_start_check`、`vivo_evt_app2stack`、`parse_tws_type_adv_data` |
| `vivo_is_dev_airpod` | `0x583c44` | AirPods 识别 | ← `bta_dm_pm_sniff`、`bta_dm_pm_btm_status` |
| `vivo_set_carkit` / `interop_vivo_is_carkit` | `0x583e5c` / `0x583fe0` | 车载 Kit 识别 | ← AG/HFP/SCO 与 SDP 路径 |
| `vivo_is_aac_vbr_enable` | `0x58476c` | AAC VBR 能力开关 | ← `DisableVBRCapability @ 0x629aa8`、AAC 发送队列 / AVDT 能力 |
| `vivo_is_auto_aac_to_sbc` | `0x584a90` | AAC 失败自动回 SBC | ← `vivo_process_aac_failed`、`bta_av_co_audio_getconfig` |
| `vivo_set_qss_96k_dev` / `vivo_set_qss_44_1k_dev` | `0x584bac` / `0x584c70` | 96k / 44.1k 音质设备登记 | ← `qss_96k_dev_add_act` / `qss_44_1k_dev_add_act` |
| `vivo_evt_stack2app` / `vivo_evt_app2stack` | `0x5d1e2c` / `0x5d1ee4` | vivo 事件栈↔应用桥 | A2DP/SCO/GATT/SDP 多路径 |
| `btif_register_vivo_event` | `0x5d2c3c` | 注册 vivo 事件回调表 | ← `bluetooth_init @ 0x630c78` |
| `vivo::cd::OnBrConnected` / `OnBrConnectFailed` | `0x5e8784` / `0x5e8520` | cd 模块 BR 连接回调 | ← `on_acl_br_edr_connected @ 0x95e810` / `on_acl_br_edr_failed @ 0x95ea80` |
| `vivo::dual_phone_interconn::*` | 见 B5 | 双手机互联 BR/LE 状态机 | 见 B5 |

> 全量 272 条（含 mangled、地址、大小、全部 caller 站点）见 `evidence/B09_vivo_symbols.txt` / `.json`。

---

## B2. QoS / ISO（CIS/CIG）配置函数

### B2.1 函数定位表（符号 + 地址 + 关键指令 / 结构体偏移）

| 角色 | 符号 | 地址 | 大小(B) | 关键指令 / 观测到的结构体偏移 |
|---|---|---:|---:|---|
| LE Set CIS QoS 负载长度 | `hci::QosSetupBuilder::size` | `0x44687c` | 12 | `mov w0, #0x17` → HCI CIS QoS 命令负载 **23 字节**（CIS_Interval / SDU_Interval×2 / Max_Transport_Latency / RTN / Presentation_Delay） |
| QoS 命令序列化 | `hci::QosSetupBuilder::Serialize` | `0xb0cb08` | 732 | 组包：字段偏移 `0x18`(16b)、`0x20`(ptr)、`0x38`(16b)；错误串 `0x46821`（hci_packets.h） |
| SDU interval 读取 | `LeAudioDeviceGroup::GetSduInterval` | `0x50edcc` | 104 | `ldr w0, [x0, #0x1c0]`（方向结构体偏移 **0x1c0**） |
| Max transport latency 写入 | `LeAudioDeviceGroup::SetTransportLatency` | `0x50f380` | 420 | direction 1 → 偏移 **0x164**；direction 2 → 偏移 **0x160**；日志串 `…/device_groups.cc`、`SetTransportLatency` |
| Presentation delay 读取 | `LeAudioDeviceGroup::GetPresentationDelay` | `0x50fb74` | 632 | 方向结构体偏移 **0x1d0 / 0x1d4**（`ldr w9,[x1,#0x1d0]` / `ldr w8,[x1,#0x1d4]`） |
| vivo ASCS QoS 配置解析 | `vivo::vcd_ascs_qos_config` | `0x5e2ba4` | 1,116 | 解析 `ase_id/CIG_ID/CIS_ID/sdu_interval/max_sdu/retrans_number/max_trans_latency`；日志格式串 `0x6dff3`：`ase_id:0x%x,CIG_ID:0x%x,CIS_ID:0x%x,sdu_interval:0x%x,max_sdu:0x%x,retrans_number:0x%x,max_trans_laten…` |
| vivo 组级 QoS 配置 | `LeAudioClientImpl::VivoQosConfigureGroup` | `0x494298` | 3,228 | 组状态机 QoS 重配置入口（见 B1.3 #5） |
| ASCS CTP QoS 准备 | `client_parser::ascs::PrepareAseCtpConfigQos` | `0x4f0bf0` | 824 | 从 `ctp_qos_conf` 向量准备 ASE CTP QoS |
| CIS 配置更新 | `CodecManager::UpdateCisConfiguration` | `0x4fe0d0` | 3,152 | 按 `types::cis[]` + `stream_parameters` 更新 CIS 流参数 |
| 活动音频配置更新 | `CodecManager::UpdateActiveAudioConfig` | `0x4faea8` | 1,580 | 双向流对 + codec id + stream_config 回调 |
| 活动 CIS 客户端 | `CodecManager::UpdateActiveUnicastAudioHalClient` | `0x4fb4d4` | 628 | 绑定 Source/Sink Audio HAL 客户端 |

反汇编证据：`evidence/B07_qos_disasm.txt`（`tools/B07_disasm.py` 生成）。

### B2.2 配置文件侧 QoS 取值（apex `audio_set_configurations.json`）

JSON 的 `qos_configurations[]` 只承载 **RTN（retransmission_number）** 与 **max_transport_latency**；`sdu_interval` / `presentation_delay` **不在 JSON 内**，由 native 按 codec/stream 参数计算（对应 B2.1 的 0x1c0 / 0x1d0 偏移）。

代表性 QoS 配置（文件内字节偏移见 `evidence/B06_config_ltv.json`）：

| 配置名 | RTN | max_transport_latency(ms) |
|---|---:|---:|
| `QoS_Config_16_1_1` / `16_2_1` / `24_1_1` / `32_1_1` | 2 | 8 / 10 / 8 / 8 |
| `QoS_Config_48_1_1` | 5 | 15 |
| `QoS_Config_48_4_1` | 5 | 20 |
| `QoS_Config_Low_Latency` / `Balanced_Reliability` / `High_Reliability` | 0 | 0（未配置，native 缺省） |
| `VND_QoS_Config_R5_L12` / `R3_L12` / `R24_L100` / `R31_L100` | 5 / 3 / 24 / 31 | 12 / 12 / 100 / 100 |
| `V_QoS_Config_R1_L12_Low_Latency` / `R2_L10` / `R5_L12` / `R11_L10` | 1 / 2 / 5 / 11 | 12 / 10 / 12 / 10 |

### B2.3 ISO / 数据面

- `RegisterIsoDataConsumer`（`0x4891cc` 附近）注册 ISO 数据消费者；CIS 数据面由 `types::cis` / `stream_parameters` 驱动。
- 广播（BASS/Broadcast Source）QoS 走 `CodecManager::GetBroadcastConfig @ 0x4fcc24`（4,600 B），不在本报告单列。

---

## B3. Codec 注册入口与能力结构体

### B3.1 栈内 codec 管理 / 注册符号（libbluetooth_jni.so）

| 角色 | 符号 | 地址 | 大小(B) | 说明 |
|---|---|---:|---:|---|
| 单例获取 | `CodecManager::GetInstance` | `0x487b44` | 116 | 静态单例（`0xe57658` 实例指针） |
| 构造 | `CodecManager::CodecManager` | `0x4f711c` | 68 | 由 `GetInstance` 调用 |
| 启动 / 构建 codec 配置 | `CodecManager::Start` | `0x4f7160` | 10,152 | 遍历 codec 需求、构建能力对象（0x178=376 B 实例），绑定 rodata 配置串 `0x12be58` |
| 取 codec 配置 | `CodecManager::GetCodecConfig` | `0x4fb8f8` | 3,804 | 按单播需求 + 已选 AudioSetConfiguration 选配置 |
| 本机输出能力 | `CodecManager::GetLocalAudioOutputCodecCapa` | `0x4f9ac8` | 456 | 本机 Source 侧能力上报 |
| 本机输入能力 | `CodecManager::GetLocalAudioInputCodecCapa` | `0x4f9c90` | 456 | 本机 Sink 侧能力上报 |
| 远端能力 | `CodecManager::GetRemoteAudioCodecCapa` | `0x4f9e58` | 4,176 | 解析远端 PACS/ASCS 记录 |
| 编码器/解码器接口 | `CodecInterface::CodecInterface` | `0x4f58d4` | 300 | 按 `LeAudioCodecId` 绑定编码器/解码器 |
| 编码器初始化 | `CodecInterface::InitEncoder` | `0x4f5afc` | 456 | 传 `LeAudioCodecConfiguration` |
| 解码器初始化 | `CodecInterface::InitDecoder` | `0x4f5cc4` | 756 | 同上 |
| codec 位置 / provider 信息 | `GetCodecLocation` / `GetCodecConfigProviderInfo` | `0x4f9958` / `0x4f9978` | 32 / 160 | 判断 offload / 软件 provider |
| JSON/bfbs 配置解析 | `AudioSetConfigurationProviderJson::AudioSetConfigurationFromFlat` | `0x531a38` | 9,052 | 从 flatbuffers 配置（`.bfbs`）构造 `CodecConfiguration[] / QosConfiguration[] / CodecSpecifcMetadata[]` |
| 场景解析 | `AudioSetConfigurationProviderJson::AudioSetConfigurationsFromFlatScenario` | `0x5358e0` | 2,584 | 场景→上下文类型映射 |
| LHDC 允许判定 | `bta_lhdc_codec_is_allowed` | `0x629c04` | 272 | BR/EDR LHDC 能力门控 |
| coding format 支持判定 | `is_coding_format_supported`（内部 `ZL`） | `0x633ef0` | 12 | 按 coding format 字节查表 |
| AptX Adaptive LE 支持 | `CodecManager::IsAptxAdaptiveLeSupported` | `0x4f9a90` | 28 | 能力对象字节位判定（见 B3.3） |
| AptX Adaptive LeX 支持 | `CodecManager::IsAptxAdaptiveLeXSupported` | `0x4f9aac` | 28 | 能力对象 `+0x8`→`+7` 字节，`and w0, w8, #1` → **bit0** 为 LeX 支持位 |

### B3.2 LC3 引擎导出符号（`liblc3.so`）

| 符号 | 地址 | 大小(B) | 用途 |
|---|---:|---:|---|
| `lc3_encode` | `0x1ac30` | 820 | LC3 编码 |
| `lc3_decode` | `0x1b738` | 1,040 | LC3 解码 |
| `lc3_frame_bytes` | `0x1a2c0` | 184 | 按采样率/帧时长/带宽算每帧字节数 |
| `lc3_hr_frame_block_bytes` | `0x1a014` | 484 | 高分辨率帧块字节 |
| `lc3_setup_bits` | `0x1bd88` | 300 | 比特分配 |
| `lc3_spec_analyze` | `0x23d28` | 2,500 | 规格分析 |
| `Java_com_app_trclibrary_util_lc3_Lc3Decoder_testLoad` | `0x19ca0` | 24 | JNI 自测加载 |

LC3 编码入口在 jni 内为 `LC3Codec::initialize @ 0x635ce4`（tail-call `0x9ec784`，cleanup/encode 分派）、`cleanup @ 0x635d00`、`encodePacket @ 0x635d1c`、`decodePacket @ 0x635d2c`。

### B3.3 LHDC v5 引擎导出符号（`liblhdcv5.so`；`liblhdcv5BT_enc.so` 为 UND 薄壳）

| 符号 | 地址 | 用途 |
|---|---:|---|
| `lhdcv5_util_get_lib_auth_string` | `0xb030` | 库授权串 |
| `lhdcv5_util_get_lossless_enabled` | `0xfa98` | Lossless 使能状态 |
| `lhdc_v5_enc_get_jas_flag` | `0x1cca4` | JAS 标志 |
| `lhdcv5_enc_cirbuf_init` | `0xad94` | 循环缓冲初始化 |
| `lhdcv5_encoder_get_mem_req` | `0x11d00` | 编码器内存需求 |
| `lhdcv5_encoder_set_target_bitrate_inx` | `0x14f60` | 目标码率索引 |
| `g_bitrate_table_192k` | `0x3093c` | 192k 码率表（60 项） |
| `g_bitrate_table_lless24_192k` | `0x30a2c` | Lossless-24bit 192k 码率表 |

### B3.4 AIDL 能力 / 配置结构（variant 分派符号内检出）

- A2DP 能力族：`SbcCapabilities`、`AacCapabilities`、`LdacCapabilities`、`AptxCapabilities`、`AptxAdaptiveCapabilities`、`Lc3Capabilities`、`CodecCapabilities`、`VendorCapabilities`、`OpusCapabilities`。
- 单播 LE 能力族：`Lc3Capabilities`、`UnicastCapability`、`VendorCapabilities`、`AptxAdaptiveLeCapabilities`、`OpusCapabilities`。
- LE 配置族：`Lc3Configuration`、`VendorConfiguration`、`AptxAdaptiveLeConfiguration`、`OpusConfiguration`；A2DP 配置族含 `AptxAdaptiveConfiguration`、`CodecSpecific`（`toString @ 0x7e6d40`）。
- 能力位判定实例（反汇编实测）：
  - `IsAptxAdaptiveLeSupported @ 0x4f9a90`：`ldr x8,[x0,#8]` → `ldr x8,[x8,#8]` → `ldrb w8,[x8,#6]` → `and w0,w8,#1`，即 AptX Adaptive LE 标志位于能力对象二层指针 `+0x8` 结构体内 **字节 +6 的 bit0**；
  - `IsAptxAdaptiveLeXSupported @ 0x4f9aac`：同结构，`ldrb w8,[x8,#7]` → `and w0,w8,#1`，LeX 标志位于 **字节 +7 的 bit0**。

> 未检出独立的 `register_codec` / `*_init` vendor 入口：vendor 编解码不在 jni 内静态注册，而是经 Audio HAL provider（缺失 vendor 分区）下发；jni 侧只保留能力结构与支持位判定。

---

## B4. 重点：AptX LE / LeX vendor codec LTV 取值表

### B4.1 数据源与编码约定

- 主数据源：apex `etc/bluetooth/le_audio/audio_set_configurations.json`（431,610 B）；`audio_set_configurations.bfbs`（5,008 B，flatbuffers 同源）。
- codec 三元组 `(coding_format, vendor_company_id, vendor_codec_id)` 实测：

| codec | coding_format | company_id | vendor_codec_id | 配置条目数 |
|---|---:|---:|---:|---:|
| LC3 | 6 | 0 | 0 | 270 |
| AptX LE V2 | 255 (0xFF) | 10 (Qualcomm) | 1 | 4 |
| AptX LeX V1 | 255 (0xFF) | 10 | 429 (0x1AD) | 7 |

- LTV tag：标准 BAP 标签在 vendor 编码下置 `0x80` 位（如 sampling_frequency tag 标准=1，JSON 记 **129=0x81**）。
- 多字节值为小端（例：`octets_per_codec_frame [40,0]` = 0x0028 = 40）。

### B4.2 vendor codec 配置条目（JSON 原始值，含文件字节偏移）

| 配置名（JSON） | direction | vendor_id | sampling_frequency 原始字节 | JSON 偏移 |
|---|---|---:|---|---:|
| `VND_…-Aptx_LeX_V1_32_2 …_L_R` | SINK/SOURCE | 429 | `[0x06]` | `0x5ff0` |
| `VND_…-Aptx_LeX_V1_32_2`（非 L_R） | SINK/SOURCE | 429 | `[0x06]` | `0x615b` |
| `VND_…-Aptx_LeX_V1_96_L_R` | SINK | 429 | `[0x0A]` | `0x51488` |
| `VND_…-Aptx_LeX_V1_96` | SINK | 429 | `[0x0A]` | `0x51730` |
| `VND_…-Aptx_Le_V2_48` | SINK | 1 | `[0x08]` | `0x519d4` |
| `VND_…-Aptx_LeX_V1_48` | SINK | 429 | `[0x08]` | `0x51c75` |
| `VND_…-Aptx_Le_V2_96` | SINK | 1 | `[0x0A]` | `0x51f18` |
| `VND_…-Aptx_Le_V1_48` | SINK | 1 | `[0x08]` | `0x521ba` |
| `VND_…-Aptx_Le_V1_96` | SINK | 1 | `[0x0A]` | `0x5245b` |

> 偏移为 JSON 文本内该 codec 配置对象的起始字节；机器可读全表见 `evidence/B06_config_ltv.json`（`codec_rows[]`）。

### B4.3 vendor metadata（VS Metadata，type tag 17=0x11，company 10）

| 配置名 | tag | 原始字节（hex，小端） | JSON 偏移 |
|---|---:|---|---:|
| `VND_AptxLe_V1_VS_Metadata` | 17 | `00 01 00 00 00 00 00 00 00 00` | `0x6927d` |
| `VND_AptxLe_V2_VS_Metadata` | 17 | `00 02 00 00 00 00 00 00 00 00` | `0x693a6` |
| `VND_AptxLeX_V1_VS_Metadata` | 17 | `00 41 00 01 05 00 00 00 00 00`（`0x41=65`, `0x01`, `0x05`） | `0x694cf` |
| `VND_LC3Q_V1_VS_Metadata` | 16 | `00 01 00 00 00 00 00 00 00 00` | `0x69025` |
| `VND_LC3Q_V2_VS_Metadata` | 16 | `02 01 00 00 00 00 00 00 00 00` | `0x69156` |

### B4.4 三源对照 + 判定 + 采用字节（不一致项）

> 标准 BAP sampling frequency 位掩码：bit0=8k, bit1=16k, bit2=24k, bit3=32k, bit4=44.1k, bit5=48k, bit6=88.2k, bit7=96k。JSON 配置名标注的档位（48/96/32）与标准位掩码解码**不能直接对齐**，属三源不一致，按下表对照并判定。

| 配置名（源1：JSON 名） | 原始字节（源2：JSON 值） | 标准 BAP 掩码解码（源3：规范位定义） | 判定 | 采用字节 |
|---|---|---|---|---|
| Aptx_Le_V1/V2_48、AptxLeX_V1_48 | `0x08` | bit3=32k（与「48k」不符） | 标准掩码解码与命名冲突；`0x08` 更可能是 **vendor 私有采样率编码码值**，由缺失的 vendor provider 翻译；不可按 BAP 位掩码解释 | **`08`**（原样采用，不做标准掩码换算） |
| Aptx_Le_V1/V2_96、AptxLeX_V1_96 | `0x0A` | bits1+3=16k+32k（与「96k」不符） | 同上；`0x0A` 为 vendor 私有码值，非标准位掩码 | **`0A`** |
| AptxLeX_V1_32_2 | `0x06` | bits1+2=16k+24k（与「32k」不符） | 同上；`0x06` 为 vendor 私有码值 | **`06`** |

**判定依据**：
1. jni native 内未检出 `AptxLeX`/`AptxLe` 字符串，也未检出 vendor_codec_id 429（0x1AD）的立即数常量（`.data.rel.ro` dword 扫描 0 命中），证明采样率码值→标准频率的翻译表不在已提供镜像内；
2. LC3（标准 codec）的 sampling_frequency 走标准 tag=1、标准位掩码（见 B4.5），与 vendor 编码形成对照；
3. 因此 vendor 采样率字段**只采信 JSON 原始字节**，标准 BAP 解码结果仅作对照列，不写入最终 LTV。

### B4.5 LC3 参考 LTV（标准 codec，校验编码约定）

| direction | sampling_frequency(tag1) | frame_duration(tag2) | octets_per_codec_frame(tag4, LE16) | blocks_per_sdu(tag5) |
|---|---|---|---|---|
| SINK 例 | `[3]`（bit1=16k） | `[1]`（10ms） | `[40,0]`=40 | `[1]` |
| SINK 例 | `[3]` | `[0]`（7.5ms） | `[30,0]`=30 | `[1]` |
| SOURCE 例 | `[5]`（bits0+2=8k+24k） | `[1]` | `[60,0]`=60 | `[1]` |
| SINK 例 | `[6]`（bits1+2=16k+24k） | `[1]` | `[80,0]`=80 | `[1]` |
| SOURCE 例 | `[8]`（bit3=32k） | `[0]` | `[90,0]`=90 | `[1]` |

> vendor codec（AptX LE/LeX）在 JSON 中**只声明 sampling_frequency**，未出现 `frame_duration` / `octets_per_codec_frame` / `codec_frame_blocks_per_sdu` 字段；这些字段由缺失的 vendor codec provider 在能力/配置协商时补齐，已提供镜像内**不可还原**（见 B0.2 与 `B_缺口闭环.md` 闭环表）。

### B4.6 其他 coding format 检索记录

- 全量 JSON 仅检出 coding_format ∈ {6, 255}；未检出 `coding_format = 17` 的条目。
- 字符串扫描 `VND_AptxLe` / `Aptx_LeX` / `429` 仅命中 apex 配置 JSON；jni `.rodata` 无对应字符串（见 B4.4 判定依据 1）。

---

## B5. ACL 建立路径对照（对照 OPlus 锚点 `oplus_acl_manager_should_reject_br_when_le_acl_exists @ 0xc82fbc`）

### B5.1 OPlus 锚点性质

OPlus 侧在 `acl_manager` 内存在 ACL 建立前置闸门：`should_reject_br_when_le_acl_exists`——当 LE ACL 已存在时，在 BR ACL 建链决策点直接拒绝 BR 连接。

### B5.2 vivo 侧 ACL / L2CAP 路径符号与调用链

| 阶段 | 符号 | 地址 | 大小(B) | 调用点 / 说明 |
|---|---|---:|---:|---|
| LE 建链完成（shim） | `acl_ble_enhanced_connection_complete_from_shim` | `0x955ffc` | 652 | → `vivo::dual_phone_interconn::OnLeConnected @ 0x5cfca4`；`vcd_le_enhanced_connection_complete @ 0x5ded0c/0x5dee20` |
| LE 建链失败 | `acl_ble_connection_fail` | `0x956288` | 400 | → `vcd_le_enhanced_connection_complete(fail) @ 0x5ded0c` |
| BR/EDR 建链完成 | `on_acl_br_edr_connected` | `0x95e810` | 624 | → `vivo::cd::OnBrConnected @ 0x5e8784`、`dual_phone_interconn::OnBrConnected @ 0x5cf97c` |
| BR/EDR 建链失败 | `on_acl_br_edr_failed` | `0x95ea80` | 320 | → `vivo::cd::OnBrConnectFailed @ 0x5e8520`、`dual_phone_interconn::OnBrConnectFailed @ 0x5cfa50` |
| BR ACL 建立（L2CAP 发起） | `l2cu_create_conn_br_edr` | `0xa79244` | 524 | → `dual_phone_interconn::OnBrConnecting @ 0x5cf7cc`；调用方 `L2CA_ConnectReq` / `L2CA_ConnectFixedChnl` / `L2CA_Ping` / `l2c_link_hci_conn_comp` |
| LE ACL 建立（L2CAP） | `l2cu_create_conn_le` | `0xa791ec` | 88 | ← `L2CA_ConnectLECocReq` / `ConnectFixedChnl` / `l2c_link_hci_conn_comp` |
| ACL 建链登记 | `btm_acl_created` | `0x956fe8` | 1,568 | ← `acl_ble_enhanced_connection_complete_from_shim`、`btm_sec_connected` |
| ACL 移除 | `btm_acl_removed` | `0x957958` | 784 | ← `l2c_link_hci_disc_compl`、`l2cu_release_lcb` |
| ACL 断开 | `btm_acl_disconnected` | `0x95ebc0` | 1,048 | → `vivo::cd::GetAddressByAclHandle @ 0x5e849c` |
| ACL 数据接收 | `acl_rcv_acl_data` / `vivo_acl_rcv_acl_data` | `0x95f6c4` / `0x95f7d0` | 268 / 268 | ACL 数据面回调；`vivo_acl_rcv_acl_data` 为 vivo 包装 |
| AOSP BR 拒绝路径（对照） | `hci::acl_manager::classic_impl::reject_connection` | `0xadd130` | 216 | ← `classic_impl::on_incoming_connection @ 0xacd604`（AOSP 原生入向 BR 拒绝，非 vivo 扩展） |
| BR 连接后置位标志 | `dual_phone_interconn::SetBrRejectConnect` | `0x5cf5d8` | 500 | ← `OnBonded @ 0x5cf3e8`、`OnBrConnected @ 0x5cf97c`、`OnLeConnected @ 0x5cfca4` |
| BR 连接中 | `dual_phone_interconn::OnBrConnecting` | `0x5cf7cc` | 432 | ← `l2cu_create_conn_br_edr @ 0xa79244` |
| 互联状态机辅助 | `OnBonded` / `OnBrDisconnected` / `HandleLeAclDisconnect` / `OnScoConnected/Disconnected` | `0x5cf3e8` / `0x5cfb9c` / `0x5d0a1c` / `0x5d0804` / `0x5d0750` | — | 双手机互联 BR/LE/SCO 事件回调 |

### B5.3 对照判定

| 维度 | OPlus（锚点） | vivo X200U（本次静态结论） |
|---|---|---|
| 闸门位置 | `acl_manager` 建链前置决策点，LE ACL 存在即拒 BR | **无同位置闸门**：未检出 `should_reject_br*` / `reject_br` / `should_reject` 类符号或字符串（全符号 + 全字符串扫描 0 命中） |
| 触发时机 | BR ACL 建链**之前**拒绝 | vivo 的 `SetBrRejectConnect` 是连接事件**后置位标志**（Bonded/BrConnected/LeConnected 之后），不在 HCI ACL 建链路径上做前置拦截 |
| 互斥实现 | 控制器/ACL manager 级 | 由 `dual_phone_interconn` 状态机在 BR/LE/SCO 连接回调上更新标志与 SDP/UUID 合并；BR↔LE 互斥决策不在 native ACL 层 |
| 原生拒绝路径 | — | 仅 AOSP `classic_impl::reject_connection @ 0xadd130`（入向 BR，按 AOSP 策略），无 vivo 定制 |

> 否定性扫描补充：任务 A `18_negative_scan.md` 已确认 195 条 `reject` 串均为 AOSP 原生 CIS/L2CAP/GATT/配对/HCI 流程；本次符号级复核未发现反例。BR↔LEA 让位的最终决策点在 Java/Stack 策略层（交 stack_java 片证实）。

---

## B6. aptX Adaptive `mCodecSpecific3 / mCodecSpecific4` 位定义

### B6.1 已证实

- jni `.rodata` 仅检出 toString 标签字符串：`CodecSpecific3 @ 0xd8bb3`、`CodecSpecific4 @ 0x6bf13`（`AptxAdaptiveConfiguration::toString @ 0x7e8cbc`、`CodecConfiguration::CodecSpecific::toString @ 0x7e6d40` 使用）。
- BR/EDR aptX Adaptive 能力/配置构造位于 `bta_av_co_aptx_ad_support @ 0x629e7c`（344 B）；日志串 `Aptx Adaptive R1 config @ 0x1d4ad`、`Aptx Adaptive ota codec config copy failed @ 0xd165`、`Aptx Adaptive codec with A2DP Extensiblity disabled @ 0xbbdc`。
- LE 侧 `AptxAdaptiveLeConfiguration` / `AptxAdaptiveLeCapabilities` 为 AIDL parcel 结构，字段由 vendor provider 填充。

### B6.2 不可证实（缺失 vendor 分区）

- `mCodecSpecific3` / `mCodecSpecific4` 的**位掩码常量与位划分**属于 Qualcomm/Qualcomm aptX vendor 编解码库；该库不在已提供镜像（见 B0.2）。jni 内未检出相关掩码立即数或位域常量，**native/vendor 位定义不可从本机静态还原**，不做推断。
- 对照：LeX 支持位在 jni 内有明确判定（B3.4：能力对象 `+0x8` 结构体内字节 +7 bit0）；`mCodecSpecific3/4` 无等价可观测判定点。

---

## B7. 未证实 / 残留缺口（与 `B_缺口闭环.md` 闭环表对应）

1. **控制器并发配额**：BR/EDR+LE ACL 并发数、CIS 并发数、LE Audio 特性位、LE PHY 能力——固件 TLV/MBN 加密，无明文，无 HCI 转储；native 栈与 JSON 声明支持 LEA/LC3/AptX LE 不等于控制器已开放。
2. **vendor codec 补齐字段**：AptX LE/LeX 的 frame_duration / octets_per_codec_frame / blocks_per_sdu、采样率码值→标准频率翻译，依赖缺失的 vendor provider 库。
3. **vendor 分区组件**：控制器 HAL、btconfigstore 服务端、固件加载器、BT audio offload provider 服务端、aptX vendor 库均未提供。
4. **iQOO 13 native 栈**：未提供 system.img / apex，仅能比对固件、system_ext、dlkm 同名库；IQ13 native 内部差异未证实。
5. 32-bit system_ext 三库（`com.qualcomm.qti.bluetooth_audio@1.0` / `libaudiohalvendorextn` / `libfm-hci`）初版转储文件名冲突，未单独导出符号；64-bit 已完整分析。

---

## B8. 产物索引

| 证据 / 脚本 | 路径 | 内容 |
|---|---|---|
| 库清单 | `deep/evidence/B01_lib_roster.json` | 各分区 BT/audio .so/.ko 路径、大小、datalayout |
| 符号表 | `deep/evidence/B02_symbols.json` / `.txt` | 全部 ELF dynsym/symtab 机器表 + 可读表 |
| debugdata 恢复符号 | `deep/evidence/B03_debugdata_symbols.json` | mini-ELF 解压后内部符号 |
| jni 全量符号 | `deep/evidence/B04_jni_symtab.json` / `.txt` | 24,579 符号（地址/大小/bind/type） |
| 调用点 xref | `deep/evidence/B05_xref.json` | BL 直接调用：callee → caller 站点 |
| LTV / QoS 配置 | `deep/evidence/B06_config_ltv.json` | codec LTV、QoS、vendor metadata 原始值 + JSON 字节偏移 |
| 反汇编片段 | `deep/evidence/B07_qos_disasm.txt` | QoS / codec 入口函数反汇编 + 字符串引用解析 |
| ACL 路径 | `deep/evidence/B08_acl_core.json` | ACL/L2CAP/BTM 核心函数 + caller |
| vivo 符号全表 | `deep/evidence/B09_vivo_symbols.json` / `.txt` | 272 条 vivo 符号 + 分组 + xref |
| 脚本 | `deep/tools/B01_scan_libs.py` … `B09_vivo.py` | 可复现扫描 / 转储 / xref / 反汇编 / 汇总 |
