# B. TODO 闭环表（native 层静态分析）

> 格式：`原 TODO | 结论 | 证据1 | 证据2 | 证据3`。
> 结论分三类：**已闭环**（已从镜像静态取证）、**部分闭环**（部分子项已取证，残留缺口标注）、**不可证实**（受缺失 vendor 分区 / 加密固件限制，镜像内无证据，不做推断）。
> 证据编号对应 `deep/evidence/` 与 `part_vivo_native/evidence/`。本表不留 `TODO:` 标记；残留缺口在「结论」内显式注明。

---

## 一、任务 B 六类分析清单闭环

| 原 TODO | 结论 | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| 1. `vivo::` 全部符号 + 地址 + 调用点 xref | **已闭环**：经 `.gnu_debugdata` mini-ELF 解压恢复 24,579 内部符号；命中 vivo 符号 272 个，含地址/大小/bind/type 与 BL 直接调用站点，分 7 个模块。任务点名的 `VivoAttachToGroup/VivoQosConfigureGroup` 已定位；`VivoOnLocalAudioSink/SourceMetadataUpdate` 同名符号不存在，vivo 挂载在 AOSP 原生 `OnLocalAudioSink/SourceMetadataUpdate`（0x49adfc / 0x48dc74）之上，经 `vivo::lea::enableAudioMetadataChange @ 0x5ea21c`、`overwriteAseCodecConf @ 0x5e9e14` 介入。 | `evidence/B09_vivo_symbols.json`（272 条 + xref） | `evidence/B04_jni_symtab.json`（24,579 符号） | `evidence/B05_xref.json`（callee→caller 站点）；报告 `B_native.md` §B1 |
| 2. QoS/ISO 配置函数：SDU interval / max_transport_latency / RTN / presentation_delay 定位 | **已闭环**：定位 `QosSetupBuilder::size @ 0x44687c`（负载 0x17=23B）、`Serialize @ 0xb0cb08`、`GetSduInterval @ 0x50edcc`（偏移 0x1c0）、`SetTransportLatency @ 0x50f380`（偏移 0x160/0x164）、`GetPresentationDelay @ 0x50fb74`（偏移 0x1d0/0x1d4）、`vcd_ascs_qos_config @ 0x5e2ba4`、`VivoQosConfigureGroup @ 0x494298`、`PrepareAseCtpConfigQos @ 0x4f0bf0`、`UpdateCisConfiguration @ 0x4fe0d0`。JSON QoS 仅载 RTN + max_transport_latency；SDU interval / presentation_delay 由 native 按 codec/stream 参数计算。 | `evidence/B07_qos_disasm.txt`（反汇编 + 字符串引用） | `evidence/B06_config_ltv.json`（qos_rows[]，RTN/latency + JSON 偏移） | `evidence/B04_jni_symtab.json`（符号地址/大小）；报告 §B2 |
| 3. codec 注册入口：aptX Adaptive / aptX LE V2 / LeX / LHDC v5 / LC3 | **部分闭环**：jni 内 codec 管理/注册链已定位（`CodecManager::GetInstance @ 0x487b44`、`Start @ 0x4f7160`、`GetCodecConfig @ 0x4fb8f8`、`CodecInterface::InitEncoder @ 0x4f5afc`、`InitDecoder @ 0x4f5cc4`、LC3 `initialize @ 0x635ce4`、JSON provider `AudioSetConfigurationFromFlat @ 0x531a38`）；LC3 / LHDC v5 引擎导出符号已列；aptX Adaptive LE / LeX 支持位判定在 `IsAptxAdaptiveLeSupported @ 0x4f9a90` / `IsAptxAdaptiveLeXSupported @ 0x4f9aac`。**残留**：aptX vendor 编解码 provider 与注册实现属缺失 vendor 分区，jni 内无独立 `register_codec`/`*_init` vendor 入口。 | `evidence/B04_jni_symtab.json`（CodecManager/CodecInterface/LC3Codec 符号） | `evidence/B02_symbols.json`（liblc3/liblhdcv5 导出符号） | 报告 §B3；缺失件 §B0.2 |
| 4. 清 TODO：AptX LE / LeX vendor codec LTV 取值（96k/48k 档 sampling_frequency / frame_duration / octets_per_codec_frame / blocks_per_sdu / vendor metadata） | **部分闭环（三源不一致已对照，采用原始字节）**：已从 apex `audio_set_configurations.json` 还原全部 11 条 vendor 条目 + 5 条 VS metadata 原始字节与 JSON 偏移；sampling_frequency 取值 `48k→08`、`96k→0A`、`32_2→06`（vendor 私有码值，标准 BAP 位掩码解码与命名不符，三源对照见报告 §B4.4）。**残留**：frame_duration / octets_per_codec_frame / blocks_per_sdu 未在 JSON 出现，由缺失 vendor provider 补齐，镜像内不可还原；采样率码值→标准频率翻译表不在已提供镜像（jni 无 429/0x1AD 立即数、无 AptxLeX 字符串）。 | `evidence/B06_config_ltv.json`（codec_rows[]/metadata_rows[]，含字节偏移） | jni `.rodata` 扫描：无 `AptxLeX/AptxLe` 串、`.data.rel.ro` dword 429 零命中（判定依据） | 报告 §B4（含三源对照表 + 采用字节） |
| 5. ACL 建立路径对照 `oplus_acl_manager_should_reject_br_when_le_acl_exists @ 0xc82fbc` | **已闭环**：vivo 侧无同位置 ACL 前置闸门；全符号/全字符串扫描无 `should_reject_br*`/`reject_br` 命中。BR/LE 连接回调链已列：`acl_ble_enhanced_connection_complete_from_shim @ 0x955ffc`→`OnLeConnected @ 0x5cfca4`；`on_acl_br_edr_connected @ 0x95e810`→`OnBrConnected @ 0x5cf97c`/`cd::OnBrConnected @ 0x5e8784`；`on_acl_br_edr_failed @ 0x95ea80`→`OnBrConnectFailed`；`l2cu_create_conn_br_edr @ 0xa79244`→`OnBrConnecting @ 0x5cf7cc`。`SetBrRejectConnect @ 0x5cf5d8` 为连接事件后置位标志，非前置拦截；AOSP 原生拒绝路径 `classic_impl::reject_connection @ 0xadd130`。 | `evidence/B08_acl_core.json`（ACL/L2CAP/BTM 函数 + caller） | `evidence/B05_xref.json`（BR/LE 回调 xref） | `part_vivo_native/evidence/18_negative_scan.md`（OPlus 标记词 0 命中）；报告 §B5 |
| 6. aptX Adaptive `mCodecSpecific3 / mCodecSpecific4` native/vendor 位定义 | **不可证实**：jni `.rodata` 仅检出 toString 标签 `CodecSpecific3 @ 0xd8bb3` / `CodecSpecific4 @ 0x6bf13`；BR/EDR aptX Adaptive 构造在 `bta_av_co_aptx_ad_support @ 0x629e7c`。位掩码常量与位划分属缺失的 Qualcomm aptX vendor 编解码库，镜像内无掩码立即数/位域常量，不做推断。对照可证：LeX 支持位为能力对象 `+0x8` 结构体内字节 +7 bit0（`IsAptxAdaptiveLeXSupported @ 0x4f9aac`）。 | `.rodata` 标签串地址 0xd8bb3 / 0x6bf13 | `evidence/B04_jni_symtab.json`（bta_av_co_aptx_ad_support 0x629e7c） | 报告 §B6；缺失件 §B0.2 |

## 二、任务 A 遗留未证实 / 存疑项复核

| 原 TODO | 结论 | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| 7. 控制器并发 ACL/CIS 数量、LE Audio 特性位、LE PHY 能力数值 | **不可证实（维持）**：固件 TLV/MBN 代码与数据加密，明文仅版本串/构建标识/Qualcomm 版权；无 HCI 转储、无 vendor 分区。native 栈与 JSON 声明支持 LEA/LC3/AptX LE 不代表控制器已开放。 | `part_vivo_native/evidence/13_firmware_strings.md` | `part_vivo_native/evidence/16_firmware_compare.md` | 报告 §B7.1 |
| 8. vivo native 内部函数名与精确调用点（任务 A 称内部符号已剥离，xref 仅到代码地址） | **已闭环（部分推翻原存疑）**：`.gnu_debugdata` 段内含完整内部符号表，解压后恢复 24,579 符号；vivo 272 符号名称/地址/大小/调用站点已还原。残留：间接调用（函数指针/vtable 分派）目标不在 BL xref 内；Rust `private_gatt` 符号为 Rust mangled 名，未做符号级解歧。 | `evidence/B03_debugdata_symbols.json` | `evidence/B09_vivo_symbols.json` | `tools/B03_debugdata.py`（mini-ELF 解压流程） |
| 9. iQOO 13 蓝牙栈 `.so` 内容（任务 A：未提供 system.img/apex，仅比对固件/system_ext/dlkm 同名库） | **不可证实（维持）**：已提供 IQ13 镜像仅 system_ext/odm/product/dlkm/bluetooth；system_ext 三库与 X200U 同名同大小（B01 清单），IQ13 native 栈内部差异无镜像可比对。 | `evidence/B01_lib_roster.json`（IQ13_system_ext 条目） | `part_vivo_native/evidence/12_dlkm_modules.json` | 报告 §B7.4 |
| 10. `gnguwbfw*` 前缀用途（疑似 UWB/副射频） | **不可证实（维持）**：配置/字符串无佐证；固件加密，无法从二进制还原用途。 | `part_vivo_native/evidence/13_firmware_strings.md` | 固件文件名清单 `13_firmware_analysis.json` | 报告 §B7 |
| 11. 64 位 `com.qualcomm.qti.bluetooth_audio@1.0.so`：dynsym 解析为 0、DT_NEEDED 为空，提取/结构异常 | **部分闭环**：dynsym 导出被剥离（0 条），但 `.rodata` 保留 HIDL 分派方法 mangled 名（`BnHwBluetoothAudio` / `BpHwBluetoothAudioCallbacks`、`_hidl_a2dp_check_ready`、`a2dp_get_sink_latency` 等），判定为 system_ext 内 **HIDL `IBluetoothAudio` V1.0 passthrough/server 实现**，非空接口桩；32-bit 同名库导出正常。残留：导出符号缺失导致 HIDL 接口符号需经 vtable 分派，未做方法级全量反汇编。 | `evidence/B02_symbols.json`（该库 dynsym=0） | `.rodata` 字符串：`BnHwBluetoothAudio`、`_hidl_a2dp_check_ready`、`a2dp_get_sink_latency` | `evidence/B01_lib_roster.json`（167,704 B / 241,208 B 双架构） |
| 12. `libopus_osmo.so` SONAME 字符串乱码（apex ZIP 解压 CRC 告警） | **部分闭环**：DT_SONAME 字段为空（未声明 SONAME）；内部 `.symtab` 保留 1,872 符号，ELF 可正常解析；乱码来自串表解压/CRC 告警，不影响符号与导出分析。残留：SONAME 乱码根因受 apex 解压告警限制，未深查。 | `evidence/B02_symbols.json`（1,872 内部符号） | `evidence/B03_debugdata_symbols.json` | `part_vivo_native/evidence/02_apex_payload_listing.txt`（CRC 告警） |
| 13. erofs 目录树个别目录名乱码，可能少量文件漏列 | **部分闭环**：蓝牙相关路径（apex / system_ext / dlkm）已逐一人工核对并入库；非蓝牙的 selinux 等目录乱码不影响本报告结论。残留：非蓝牙路径未全量复核。 | `evidence/B01_lib_roster.json` | `part_vivo_native/evidence/03_native_files_by_partition.md` | 报告 §B7.7 |
| 14. WCN7880 蓝牙规范版本（BT 5.4/6.0 等）未从镜像取证 | **不可证实（维持）**：固件无明文规范版本位；镜像内无 HCI 版本查询结果，不做断言。 | `part_vivo_native/evidence/13_firmware_strings.md` | `part_vivo_native/evidence/16_firmware_compare.md` | 报告 §B7.8 |

## 三、缺失 vendor 分区组件（任务 B 点名库逐项核对）

| 原 TODO | 结论 | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| 15. `libbluetooth_audio_session*.so` | **镜像内不存在**：system/system_ext/product/odm/dlkm/apex 全扫未检出；属缺失 vendor 分区组件。 | `evidence/B01_lib_roster.json`（0 命中） | `evidence/B02_symbols.json`（无该库） | 报告 §B0.2 |
| 16. `libbt-hidlclient.so` | **镜像内不存在**：同上。 | `evidence/B01_lib_roster.json` | jni DT_NEEDED 无直接引用 | 报告 §B0.2 |
| 17. `libbtnv.so` | **镜像内不存在**：NVM 读写库在缺失 vendor 分区；固件/NVM 文件本身在 bluetooth 分区，但读取客户端不在已提供镜像。 | `evidence/B01_lib_roster.json` | `part_vivo_native/evidence/13_firmware_analysis.json`（NVM 文件清单） | 报告 §B0.2 |
| 18. `vendor.qti.hardware.bluetooth_audio@2.0.so` / `@2.1.so` | **镜像内不存在**；system_ext 仅存 V1.0 HIDL 实现（见 #11）。 | `evidence/B01_lib_roster.json` | `evidence/B02_symbols.json` | 报告 §B0.2 |
| 19. `android.hardware.bluetooth.audio*` HAL / aptX vendor 库 / btconfigstore 服务端 / 固件加载器 | **镜像内不存在**：jni 仅 DT_NEEDED 引用接口占位（0 字节桩）；服务端实现与 aptX vendor 编解码、位掩码定义均在未提供的 vendor 分区。 | apex 内 0 字节占位桩清单（`part_vivo_native/evidence/02_apex_payload_listing.txt`） | jni DT_NEEDED：`vendor.qti.hardware.btconfigstore@1.0/2.0.so`、`vendor.qti.hardware.bluetooth.audio-V1-ndk.so` | 报告 §B0.2、§B6.2 |

## 四、闭环统计

- **已闭环**：#1（vivo 符号 + xref）、#2（QoS/ISO 函数）、#5（ACL 路径对照）、#8（内部符号名/调用点恢复）、#11（QTI V1.0 .so 性质，部分）、#12（opus_osmo 符号完整性，部分）、#13（蓝牙路径覆盖，部分）。
- **部分闭环**：#3（codec 注册链，vendor provider 残留）、#4（vendor LTV 原始字节 + 三源对照，补齐字段残留）。
- **不可证实（镜像内无证据，维持缺口）**：#6（mCodecSpecific3/4 掩码）、#7（控制器并发/特性位）、#9（IQ13 native 内部差异）、#10（gnguwbfw 用途）、#14（BT 规范版本）、#15–#19（vendor 分区组件整体缺失）。
