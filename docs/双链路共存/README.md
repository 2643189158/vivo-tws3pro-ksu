# ColorOS 侧 BR/EDR 与 LE Audio 双链路共存研究

本目录收录在一加 13（PJZ110，ColorOS 17 / Android 17）上对 vivo TWS 3 Pro 做只读取证后形成的研究文档。原始取证目录体积大且含反编译产物，未随仓库分发；本目录只入库文本（.md），正文保持原文未改写。

## 导读

这批研究的结论是：ColorOS 的“双链路共存”只在连接层成立——BR/EDR ACL 与 LE ACL 可同时在线，但 LE Audio 成为活动音频出口后，A2DP/HFP 的 connection policy 被置 0 并被本地断开，同一时刻只有一条音频通路出声。让位决策由 OPlus 扩展层驱动，决定性开关是设备级 `isSupportDualConnection`（本机对该耳机为 false），全局 `persist.bluetooth.enable_dual_mode_audio` 也未设置；native 侧还有一道 LE ACL 已存在时拒绝新建 BR 链路的闸门。对 LC3 打通的含义：手机侧已能建立两条 CIS（LC3 48k/10ms/SDU155），但双模判定、策略压制与 ACL 闸门会影响 BR/LE 的切换与共存；耳机无 BAS、无 CSIS，LE 路径不暴露电量，通知/铃声因 PAC 上下文声明缺失而走扬声器。本目录文档是模块 hook、策略注入与关盒保护的取证依据；总览第 9 节列出了仍未定位的事项。

本目录与 `docs/逆向/vivo双链路移植-逆向成果.md` 互补：那份是 vivo / iQOO 侧 BR 与 LE 双链路机制的逆向，本目录是 ColorOS 侧研究与两栈共存结论。

## 文件索引

| 文件 | 一句话内容 | 原始来源路径 |
|---|---|---|
| [00-研究结论总览.md](00-研究结论总览.md) | 核心结论速览、三层拆解、一次回连的完整时序、仲裁规则、配置字段语义、CSIS 兜底机制、两个已确认缺陷与两个现象的证据链。 | `原始取证\ColorOS-BR-EDR与LE-Audio双链路共存-研究结论.md` |
| [01-蓝牙框架层-音频路由与双链路仲裁.md](01-蓝牙框架层-音频路由与双链路仲裁.md) | Bluetooth.apk 框架层关键类/字段、音频路由与 BR/EDR-LE 双链路仲裁的 smali 级分析。 | `原始取证\coloros_dual_link_research\findings_framework.md` |
| [02-BR-EDR与LE并存机制-研究过程状态梳理.md](02-BR-EDR与LE并存机制-研究过程状态梳理.md) | Codex 会话过程梳理：已验证事实、既有结论与未解项的分级记录。 | `原始取证\coloros_dual_link_research\codex_state.md` |
| [03-CSIS-CSIP只读取证.md](03-CSIS-CSIP只读取证.md) | 该耳机无 CSIS（0x1846）的只读取证，栈自建 CAS 分组与单设备双 CIS 兜底。 | `原始取证\coloros_dual_link_research\findings_csis.md` |
| [04-电量与提示音路由-Java框架补证.md](04-电量与提示音路由-Java框架补证.md) | 电量不显示、提示音走扬声器两个现象在 Java/框架层可核对的类、方法与 smali 锚点。 | `原始取证\coloros_dual_link_research\findings_battery_route_java.md` |
| [05-电量与提示音路由-栈日志证据.md](05-电量与提示音路由-栈日志证据.md) | 同两个现象在配置、协议栈日志与 native 侧的证据链。 | `原始取证\coloros_dual_link_research\findings_battery_route.md` |
| [06-OPlus扩展层Java静态分析.md](06-OPlus扩展层Java静态分析.md) | `oplus_bluetooth_common_ext.jar` 内 OPlus 扩展层双链路策略类、判断条件与证据分级。 | `原始取证\coloros_dual_link_research\findings_java_ext.md` |
| [07-Native栈静态逆向.md](07-Native栈静态逆向.md) | `libbluetooth_jni.so` 双链路共存相关符号、地址与反汇编级静态逆向。 | `原始取证\coloros_dual_link_research\findings_native.md` |
| [08-规范与公开资料对照.md](08-规范与公开资料对照.md) | BAP/CAP/CSIP 等规范条文、AOSP/Android 与厂商公开资料的对照与分级。 | `原始取证\coloros_dual_link_research\findings_spec.md` |
| [09-厂商通路分析.md](09-厂商通路分析.md) | `/vendor/lib64/` 下 Qualcomm 蓝牙音频/HCI 库的通路分析与证据分级。 | `原始取证\coloros_dual_link_research\findings_vendor.md` |
| [10-运行时只读取证记录.md](10-运行时只读取证记录.md) | 2026-12-13 实机只读取证原始记录：配置、dumpsys 与日志摘录。 | `原始取证\coloros_dual_link_research\evidence_runtime.md` |

## 去重与入库说明

- 11 个入库文件按 SHA256 逐一比对，两两哈希不同；源目录中未发现内容重复的 md 变体。
- 复制方式为按原字节复制，未改写正文、换行与编码；仅文件名按上表改为中文。
- 未入库任何 `.dex` `.apk` `.so` `.jar` `.zip` `.bin` `.img` 等反编译/抓包二进制；源目录其余 `.txt` `.json` `.py` `.xml` `.log` 等证据素材保留在原始取证目录，需要时按上表路径回查。
