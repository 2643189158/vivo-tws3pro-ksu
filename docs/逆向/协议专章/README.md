# 协议专章 · 索引

本目录收录 vivo / iQOO TWS 3 Pro 双链路逆向中**协议层与栈层**的分析文档：Java 栈、native、配置策略、固件、SPP/GAIA/VSCP/VIPC 协议、真机帧取证与编解码落地。文件按阅读顺序用两位序号前缀分组，正文为原始取证文档原字节复制，未改写。

原始来源根目录（未随本仓库分发）：

- `PR` = `vivo_port_research/`
- `FR` = `vivo_full_reverse/`
- `PORT` = `vivo_tws3pro_port/`

## 01 Java 栈层

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 01-A_Java栈层.md | APK Java 层类/方法/字符串/调用点，交付修订版 | PR\deliver\06_docs\A_java_stack.md |
| 02-栈Java层发现汇总.md | 蓝牙 Java 服务栈打包位置、类清单与顶点判定 | PR\part_vivo_stack_java\findings_stack_java.md |
| 03-栈Java类清单.md | 栈 Java 层 APK/Jar 枚举与类条目清单 | PR\part_vivo_stack_java\evidence\00_inventory.md |
| 04-vivo类清单深挖.md | vivo 私有类清单与上下文清点 | PR\deep\evidence\A12_vivo_class_inventory.md |
| 05-A11_Schema属性.md | metadata DB / schema 属性与键清单 | PR\deep\evidence\A11_schema_props.md |
| 06-A14_双链路Opcode.md | 双链路相关 opcode 与命中记录 | PR\deep\evidence\A14_dual_link_opcodes.md |
| 07-APEX场景分析.md | APEX 内蓝牙栈场景与组件分析 | PR\deep\evidence\apex_scenarios.md |

## 10 Native 层

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 10-B_Native层.md | native 层 `libbluetooth_jni.so` 符号、锚点与交叉引用，交付修订版 | PR\deliver\06_docs\B_native.md |
| 11-native发现汇总.md | native/ELF/控制器层发现汇总 | PR\part_vivo_native\findings_native_vivo.md |
| 12-ELF清单摘要.md | 蓝牙/音频 ELF 基本信息与摘要 | PR\part_vivo_native\evidence\04_elf_inventory_summary.md |
| 13-固件字符串提取.md | 固件字符串提取与分类记录 | PR\part_vivo_native\evidence\13_firmware_strings.md |
| 14-交叉引用Xref.md | 方法/字符串交叉引用表 | PR\part_vivo_native\evidence\14_xref.md |
| 15-固件Native对比.md | 各版本固件 native 能力对比 | PR\part_vivo_native\evidence\16_firmware_compare.md |
| 16-反汇编片段.md | 关键函数反汇编片段记录 | PR\part_vivo_native\evidence\17_disasm.md |
| 17-阴性扫描记录.md | 未命中项与阴性扫描结论 | PR\part_vivo_native\evidence\18_negative_scan.md |

## 20 配置策略层

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 20-C_配置策略层.md | 配置/属性：metadata DB `connection_policy`、iot gates、prop 清单，交付修订版 | PR\deliver\06_docs\C_config.md |
| 21-配置发现汇总.md | 配置与策略层发现汇总 | PR\part_vivo_config\findings_config_vivo.md |
| 22-配置清单.md | 配置文件与属性键清单 | PR\part_vivo_config\evidence\00_inventory.md |
| 23-属性Dump.md | 属性 dump 摘录 | PR\part_vivo_config\evidence\02_props_dump.md |
| 24-IoT门控键.md | IoT 门控相关属性键 | PR\part_vivo_config\evidence\04_key_iot_gates.md |
| 25-互通配置段.md | 互通/共存配置段摘录 | PR\deep\evidence\C_interop_sections.md |
| 26-阴性文件名记录.md | 阴性文件名与未命中路径记录 | PR\deep\evidence\C_negative_filenames.md |
| 27-属性清单深挖.md | 属性清单深挖记录 | PR\deep\evidence\C_props_dump.md |

## 30 固件层

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 30-D_固件层.md | 六版固件容器解析与能力矩阵，交付修订版 | PR\deliver\06_docs\D_firmware.md |
| 31-固件发现汇总.md | 固件族与容器解析发现汇总 | PR\part_firmware\findings_firmware.md |
| 32-固件2.12.2记录.md | 2.12.2 固件记录证据 | PR\part_firmware\evidence\2.12.2.bin.evidence.md |
| 33-固件2.12.6记录.md | 2.12.6 固件记录证据 | PR\part_firmware\evidence\2.12.6.bin.evidence.md |
| 34-固件2.58.3记录.md | 2.58.3 固件记录证据 | PR\part_firmware\evidence\2.58.3.bin.evidence.md |
| 35-固件2.58.5记录.md | 2.58.5 固件记录证据 | PR\part_firmware\evidence\2.58.5.bin.evidence.md |
| 36-固件3Pro3.8.6记录.md | 3Pro 3.8.6 固件记录证据 | PR\part_firmware\evidence\3Pro3.8.6.bin.evidence.md |
| 37-固件3Pro3.9.7记录.md | 3Pro 3.9.7 固件记录证据 | PR\part_firmware\evidence\3Pro3.9.7.bin.evidence.md |

## 40 SPP 与协议层

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 40-E_SPP协议专章.md | SPP/GAIA/VSCP 四层帧协议定档，含 2026-12-16 真机实测修订 | PR\deliver\06_docs\E_spp_协议专章.md |
| 41-SPP发现汇总.md | 私有 SPP 通道与协议发现汇总 | PR\part_spp\findings_spp.md |
| 42-SPP基线记录.md | SPP 解析基线与口径记录 | PR\part_spp\evidence\00_baseline.md |
| 43-vivo应用发现汇总.md | vivo TWS App 静态分析汇总 | PR\part_vivo_app\findings_vivo_app.md |
| 44-vivo命令键表.md | 命令字符串到命令号键表 | PR\part_vivo_app\evidence\10_vivo_command_keys.md |
| 45-GAIA命令Opcode全表.md | GAIA 命令 opcode 全表、XOR 校验与真机只读扫描结果 | PR\deliver\04_gaia_spp\GAIA_OPCODES.md |
| 46-全通道协议索引.md | SPP/GAIA/VSCP/VIPC/HFP/A2DP/LE Audio/GATT/SDP/OTA 全通道索引 | FR\05_protocol\PROTOCOL_FULL_MAP.md |
| 47-VIPC_Binder事务全表.md | IVivoTws Binder TX1–82 全表与 VIPC DataBus/Server 命令 | FR\05_protocol\VIPC_BINDER_FULL.md |
| 48-查找耳机端到端字段.md | 查找耳机 Dispatch JSON→TX71/TX82→VSCP 帧→回包字段链路 | FR\05_protocol\FIND_EARPHONE_FULL.md |
| 49-实测命令观察.md | 真机抓包实测命令观察记录 | PR\live\frames\cmd_observed.md |
| 50-SPP会话记录.md | SPP 会话归类与帧记录 | PR\live\frames\spp_sessions.md |
| 51-其他协议观察.md | AT/AVDTP/AVRCP/ATT/SDP 等其他协议观察 | PR\live\frames\other_protocols.md |

## 60 真机帧取证

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 60-P1真机帧解码.md | 21,268 条 HCI 记录与 16 帧 RFCOMM 交叉验算 | PR\deliver\06_docs\P1_frames.md |
| 61-P2场景抓包.md | S01–S15 场景抓包时间轴与观测 | PR\deliver\06_docs\P2_scenarios.md |

## 70 编解码落地

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 70-LC3与LEAudio落地脚本.md | LC3 155/75 档注入、PACS 校验与播放态解析脚本说明 | PR\deliver\02_lc3_leaudio\README.md |
| 71-aptX_Lossless握手改造点.md | aptX Lossless/Adaptive 握手位语义与改造点 | PR\deliver\03_lossless\APTX_LOSSLESS.md |

## 80 探针取证数据

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 80-固件编解码关键词摘要.json | 六版固件编解码关键词计数摘要 | PORT\01_aptx_lossless\evidence_raw\fw_summary.json |
| 81-APK编码方法摘要.json | APK 编码相关方法与字符串摘要 | PORT\01_aptx_lossless\evidence_raw\apk_codec_summary.json |
| 82-固件2.12.2关键词.tsv | 2.12.2 固件关键词命中表（偏移/编码/关键词/匹配串） | PORT\01_aptx_lossless\evidence_raw\2.12.2.bin.kw.tsv |
| 83-固件2.12.6关键词.tsv | 2.12.6 固件关键词命中表 | PORT\01_aptx_lossless\evidence_raw\2.12.6.bin.kw.tsv |
| 84-固件2.58.3关键词.tsv | 2.58.3 固件关键词命中表 | PORT\01_aptx_lossless\evidence_raw\2.58.3.bin.kw.tsv |
| 85-固件2.58.5关键词.tsv | 2.58.5 固件关键词命中表 | PORT\01_aptx_lossless\evidence_raw\2.58.5.bin.kw.tsv |
| 86-固件3Pro3.8.6关键词.tsv | 3Pro 3.8.6 固件关键词命中表 | PORT\01_aptx_lossless\evidence_raw\3Pro3.8.6.bin.kw.tsv |
| 87-固件3Pro3.9.7关键词.tsv | 3Pro 3.9.7 固件关键词命中表 | PORT\01_aptx_lossless\evidence_raw\3Pro3.9.7.bin.kw.tsv |

## 未收录的重复与变体

按 SHA256 去重，完全相同的文件只留一份；同名但字节差异很小的视为变体，保留交付版 / 最新版，其余记录在下方。

- 主报告 `vivo双链路移植-逆向成果.md` 已在仓库 `docs\逆向\` 发布，本目录不重复导入。
- A~E 五路文档在 `PR\deep\`、`FR\04_firmware\analysis_deep\`、`FR\05_protocol\findings\` 各有旧副本，与交付版为变体（A 25,285 B / 25,287 B，B 31,303 B，C 28,597 B / 28,599 B，D 32,972 B，E 26,158 B 旧静态版）；本目录只收录交付版。旧副本来源：`PR\deep\A_java_stack.md`、`PR\deep\B_native.md`、`PR\deep\C_config.md`、`PR\deep\D_firmware.md`、`PR\deep\E_spp.md`，以及 `FR\04_firmware\analysis_deep\`、`FR\05_protocol\findings\` 下同名文件。
- 六版固件 `*.bin.records.md`：`PR\deep\evidence\` 副本与 `PR\deep\` 根同哈希，去重后收入 `全量反编译\`。
- `PR\live\P1_frames.md`、`PR\live\P2\P2_scenarios.md`、`PR\live\tools\README_run.md` 与 `PR\deliver\` 对应文件同哈希，去重。
- 超大原始清单未收录（反编译产物，走 Release 分发，路径保留）：`PR\part_vivo_native\evidence\01_roster_native.md`（86,511 B）、`PR\part_vivo_native\evidence\03_native_files_by_partition.md`（331,957 B）、`PR\deep\evidence\C_iot_lists.md`（110,008 B）。
- `PORT\` 内探针脚本与运行日志未收录：`apk_res_dump.py`、`apk_scan.py`、`scan_fw.py`、`run_capture.py`、`capture_spp.js`、`cap_a.err`、`cap_spawn.err`、`cap_a.log`、`cap_spawn.log`；超大方法清单 `apk_codec_methods.txt`（342,126 B）与资源表 `apk_resources.json`（34,526 B）未收录。
