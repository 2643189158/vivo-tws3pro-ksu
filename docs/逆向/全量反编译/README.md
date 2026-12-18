# 全量反编译 · 索引

本目录收录反编译工程说明、验收闭环与移植交付包文档：全量反编译总览、最终核对清单、系统适配提取、APK 二进制 XML 解码、jadx 复核、native 库核对、固件记录与差分、A~E 缺口闭环，以及移植研究包的交付版文档。文件按阅读顺序用两位序号前缀分组，正文为原始取证文档原字节复制，未改写。

原始来源根目录（未随本仓库分发）：

- `PR` = `vivo_port_research/`
- `FR` = `vivo_full_reverse/`

## 01 目录说明

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 01-全量反编译说明.md | 全量逆向目录总览：源码/XML/系统适配规模、工具链与边界 | FR\README_全量反编译说明.md |
| 02-最终核对清单.md | Java 反编译零失败核对、协议/XML/适配闭环与未闭环项 | FR\FINAL_VERIFICATION.md |
| 03-反编译成果包说明.md | 三个全量包与移植成果包的关系、二进制分发边界（本次整理新增） | 本目录新增，无外部来源 |

## 10 系统适配

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 10-系统适配提取目录说明.md | iQOO13 system/system_ext 蓝牙相关配置提取口径与目录结构 | FR\09_system_adaptation\README.md |
| 11-系统适配报告.md | 83 个系统适配文件提取与平台侧 SELinux 补齐结论 | FR\09_system_adaptation\REPORT_系统适配.md |

## 20 APK 二进制 XML 解码

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 20-二进制XML解码总览.md | 5 个 APK 共 8,111 个 XML 解码总览与引用解析口径 | FR\08_apk_xml_decoded\README.md |
| 21-vivoTwsApp解码说明.md | vivoTwsApp APK 二进制 XML 解码记录 | FR\08_apk_xml_decoded\01_vivoTwsApp\README.md |
| 22-vivo蓝牙栈解码说明.md | vivo 蓝牙栈 Bluetooth.apk 解码记录 | FR\08_apk_xml_decoded\02_vivo_bluetooth_stack\README.md |
| 23-ColorOS蓝牙解码说明.md | ColorOS Bluetooth.apk 解码记录 | FR\08_apk_xml_decoded\03_coloros_bluetooth\README.md |
| 24-ColorOS无线设置解码说明.md | WirelessSettings.apk 解码记录 | FR\08_apk_xml_decoded\04_coloros_wirelesssettings\README.md |
| 25-iQOO13ROM蓝牙解码说明.md | iQOO13 ROM Bluetooth.apk 解码记录 | FR\08_apk_xml_decoded\05_vivo_iqoo13_rom_bluetooth\README.md |

## 30 Jadx 复核与 native 核对

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 30-Jadx复核报告.md | 旧版 jadx 输出复核统计，与新版 0 失败源码对照 | FR\10_jadx_verify\README.md |
| 31-蓝牙音频so库核对.md | 新 ROM lib64 蓝牙/音频 .so 与既有静态分析逐项核对 | FR\02_bluetooth_stack\native\README_库核对.md |
| 32-蓝牙栈Java清单.md | X200U 蓝牙栈 Java/APK 层 APK/Jar 枚举清单 | FR\02_bluetooth_stack\vivo_bt_static_tables\00_inventory.md |

## 40 固件记录与差分

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 40-固件2.12.2记录.md | 2.12.2 固件容器/镜像/记录摘要 | PR\deep\2.12.2.bin.records.md |
| 41-固件2.12.6记录.md | 2.12.6 固件记录摘要 | PR\deep\2.12.6.bin.records.md |
| 42-固件2.58.3记录.md | 2.58.3 固件记录摘要 | PR\deep\2.58.3.bin.records.md |
| 43-固件2.58.5记录.md | 2.58.5 固件记录摘要 | PR\deep\2.58.5.bin.records.md |
| 44-固件3Pro3.8.6记录.md | 3Pro 3.8.6 固件记录摘要 | PR\deep\3Pro3.8.6.bin.records.md |
| 45-固件3Pro3.9.7记录.md | 3Pro 3.9.7 固件记录摘要 | PR\deep\3Pro3.9.7.bin.records.md |
| 46-差分2.12.2_2.12.6.md | 2.12.2 与 2.12.6 固件差分对比 | PR\deep\diff_2.12.2_2.12.6.md |
| 47-差分2.58.3_2.58.5.md | 2.58.3 与 2.58.5 固件差分对比 | PR\deep\diff_2.58.3_2.58.5.md |
| 48-差分3Pro3.8.6_3Pro3.9.7.md | 3Pro 3.8.6 与 3Pro 3.9.7 固件差分对比 | PR\deep\diff_3Pro3.8.6_3Pro3.9.7.md |

## 50 A~E 缺口闭环

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 50-A_Java栈缺口闭环.md | A 路 Java 栈结论闭环表与未证实项 | PR\deep\A_TODO_CLOSURE.md |
| 51-B_Native缺口闭环.md | B 路 native 结论闭环表与残留缺口 | PR\deep\B_TODO_CLOSURE.md |
| 52-C_配置缺口闭环.md | C 路配置策略结论闭环表 | PR\deep\C_TODO_CLOSURE.md |
| 53-D_固件缺口闭环.md | D 路固件结论闭环表 | PR\deep\D_TODO_CLOSURE.md |
| 54-E_SPP缺口闭环.md | E 路 SPP/GAIA/VSCP 结论闭环表 | PR\deep\E_TODO_CLOSURE.md |

## 60 移植交付包文档

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| 60-成果总览一页结论.md | 一页结论：真机现状、底层能力落点与成品模块映射 | PR\deliver\00_成果总览.md |
| 61-移植成果包README.md | 移植成果包目录结构、能力落点与已确证/待真机项 | PR\deliver\README.md |
| 62-抓包解析工具说明.md | 抓包解析 Python 脚本与字段字典说明 | PR\deliver\05_tools\README.md |
| 63-解码工具复算说明.md | 解码工具复算环境、脚本与输出口径 | PR\deliver\05_tools\README_run.md |
| 64-实现模块说明.md | 可运行 KSU 模块源码结构与逐项音频/链路落地说明 | PR\deliver\07_实现模块\README_实现说明.md |
| 65-逆向文档索引源说明.md | 交付版逆向文档索引与真机取证一句话结论 | PR\deliver\06_docs\README.md |
| 66-方案写作规范.md | 通用移植方案文档的验收口径、必备章节与硬约束 | PR\PLAN_SPEC.md |
| 67-移植方案工作稿.md | 移植方案工作稿：需求、素材、目标机现况与待回填章节 | PR\draft_final.md |
| 68-SPP发送命令表.md | VIPC/Binder TX 命令表：Parcel 入参、返回与 x6.i 分发目标 | PR\romfix\tx_table_generated.md |

## 未收录的重复与变体

- 六版固件 `*.bin.records.md` 在 `PR\deep\evidence\` 与 `FR\04_firmware\analysis_deep\` 各有同哈希副本，去重后收入本目录 40–45 篇。
- A~E 主文档与 `*_TODO_CLOSURE.md` 在 `FR\04_firmware\analysis_deep\`、`FR\05_protocol\findings\` 有副本；主文档变体见 `协议专章\README.md` 说明，闭环清单按 `PR\deep\` 版本收录。
- 反编译源码树、原始 APK / apex / so / dex / jar、ROM 与固件镜像、超大反汇编与符号清单均不进 git，走 GitHub Release 附件分发；文本报告只保留路径与结论。
