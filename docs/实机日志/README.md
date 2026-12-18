# 实机日志与证据底稿索引

本目录收录原始实机日志、抓包记录、固件摘录与界面截图，是 `docs/音频链路/LEA与LC3实测.md` 的证据底稿：该文档中的码率、SDU、服务 UUID、ASE/CIS 状态与帧计数口径，逐字取自本目录对应素材。日志未实测的项目，相关文档一律标注“未验证”，本目录不补推断结论。

## 来源与口径

- 来源根目录 A：`工作区\outputs`
- 原始文件按字节复制，未重写正文；地址在原始素材中已打码为 `XX:XX:XX:XX:CD:AF`。
- 日志只记录手机侧观测；DSP 输出包速率、无损帧比不等于耳机接收率或空口吞吐，音频内容未录音导出。
- 验收与交接文档在 `docs/版本记录/验收/`，配套脚本在 `docs/工具脚本/`。

## 根目录日志

| 文件 | 证明什么 | 原始来源路径 |
|---|---|---|
| lc3-124-live.txt | dumpsys 播放快照：组 1 双路 sink 处于 STREAMING，LC3 48 kHz，155/120 字节档，SDU 间隔 10 ms | `A:\lc3-124-live.txt` |
| lc3-20261213.txt | logcat 摘录：LE policy 在 100 与 0 之间来回变化、BR coexist 被跳过、LE 断连后 removeBond | `A:\lc3-20261213.txt` |
| lc3-24.txt | 日志片段：group=1、dualModeSupport=false，LC3 48 配置缓存，GATT 断连 reason 0x16 | `A:\lc3-24.txt` |
| lc3-case-27.txt | 开盖回连阶段日志：盒守护保住已有配对，ACL 连后 policy=100，LC3 组 1 激活输出 | `A:\lc3-case-27.txt` |
| lc3-direct-le.txt | 独立扫描与连接记录：广播 UUID 1853/184f/184e/1844，BR/LE BondStatus 对照 | `A:\lc3-direct-le.txt` |
| lc3-music-25.txt | 播放态 dumpsys：组 1 Active，双 CIS，LC3 48 kHz High Reliability | `A:\lc3-music-25.txt` |
| lc3-pac-live.txt | PACS 原文摘录：48 kHz 与 16/24/32 kHz 档的采样率、帧长、声道、octets/帧、MaxFramesPerSDU | `A:\lc3-pac-live.txt` |
| lc3-streaming-25.txt | CIS 流出声证据：STREAMING 态，media block 帧计数由 0 增长到 61440 | `A:\lc3-streaming-25.txt` |
| firmware24.txt | 耳机固件二进制摘录：芯片 QCC517Xx、哈希、分区与 LC3 / Adaptive R3 解码 edkcs 条目 | `A:\firmware24.txt` |
| qcc-firmware-map.json | 固件文件名、SHA256、目标芯片与分区映射结构化表 | `A:\qcc-firmware-map.json` |
| lc3-pac-decoded.json | 各固件内 PAC 匹配偏移与 LC3 PAC 字节偏移清单 | `A:\lc3-pac-decoded.json` |
| switch-28.txt | PACS 句柄与编码能力摘录；空闲 ASE source 端点处于 IDLE | `A:\switch-28.txt` |
| PJZ110-20261218-回连断链.txt | 2026-12-18 本地连接/断开摘录：BR/LE 句柄、状态与断开原因 0x16/0x13/0x8 | `A:\PJZ110-20261218-回连断链.txt` |
| 0.2.56-LE优先配对-时序摘要.txt | LE 优先配对前后 ACL 与媒体计数（group、A2DP、LE 设备数）脱敏时序，是 LE 优先配对验收文档的旁证 | `A:\0.2.56-LE优先配对-时序摘要.txt` |
| vivotws-pairtest-20261216T124025Z-events.log | 2026-12-16 20:40:25 起 A2DP 连接与播放事件摘录 | `A:\vivotws-pairtest-20261216T124025Z-events.log` |
| vivotws-pairtest-20261216T124025Z-native-transitions.log | 原生蓝牙阶段与配置事件摘要（现有 native 状态） | `A:\vivotws-pairtest-20261216T124025Z-native-transitions.log` |
| vivotws-pairtest-20261216T124025Z-prior-bond.log | 已留存 logcat 中的蓝牙转换行（配对前记录） | `A:\vivotws-pairtest-20261216T124025Z-prior-bond.log` |
| vivotws-pairtest-20261216T124025Z-snapshots.log | 配对后快照：蓝牙 ON、BR/EDR=Y LE=N、A2DP Active 等阶段状态 | `A:\vivotws-pairtest-20261216T124025Z-snapshots.log` |

## PJZ110-TWS3Pro-20261217-抓包记录

2026-12-17 模块 0.2.62-test、aptX Adaptive 44.1 kHz 会话内的手机侧诊断记录；原厂组件临时加入蓝牙流记录，完成后恢复，安装文件 SHA-256 校验一致。

| 文件 | 证明什么 | 原始来源路径 |
|---|---|---|
| 说明.md | 四段诊断口径：编码查询、单耳复发、摘戴触发、20:55 复发；明确各记录不能拆分到左右耳 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\说明.md` |
| adconfig.txt | 25 条历史 HAL AptxAdaptiveConfiguration 与能力配置（44.1/48/96 kHz） | `A:\PJZ110-TWS3Pro-20261217-抓包记录\adconfig.txt` |
| mode6.txt | DSP mode6 抽样：L4 帧与 434.3 kbps、L5 帧与 1024.0 kbps 帧参数换算；同批帧可能重复出现在多个快照 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\mode6.txt` |
| quality.txt | 经典蓝牙链路质量：RSSI、重传、noRx、NAK、流关闭计数时间序列；不能按左右耳拆分 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\quality.txt` |
| relapse.txt | 20:55:03 复发快照：播放中、Adaptive 44.1/24/STEREO，LE profile 空，输出设备 null | `A:\PJZ110-TWS3Pro-20261217-抓包记录\relapse.txt` |
| relapse2.txt | 20:55:18 再采样：L5 25/25、95/95，960 B×2/15.0 ms，1024.0 kbps，附摘戴事件 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\relapse2.txt` |
| vivo-channel.txt | 原厂流层记录：604/599/600 v4 写出无应答，576 回包一次 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\vivo-channel.txt` |
| wear.txt | 摘戴事件：VLWEAR=0/1 与暂停/播放 passthrough 指令记录；摘戴与播放重启同时触发，无法分别归因 | `A:\PJZ110-TWS3Pro-20261217-抓包记录\wear.txt` |

## 截图

| 文件 | 内容 | 原始来源路径 |
|---|---|---|
| connection-animation-test.png | 连接动画测试画面截图 | `A:\connection-animation-test.png` |
| origin-home.png | OriginOS 原版耳机面板主页截图（对照用） | `A:\origin-home.png` |
| origin-more.png | OriginOS 原版面板更多页截图（对照用） | `A:\origin-more.png` |
| origin-settings-entry.png | OriginOS 原版设置入口截图（对照用） | `A:\origin-settings-entry.png` |
| popup-019.png | 模块弹窗 019 截图 | `A:\popup-019.png` |
| TWS-changelog-0.2.22.png | 0.2.22 版本更新日志截图 | `A:\TWS-changelog-0.2.22.png` |
| TWS-changelog-0.2.29.png | 0.2.29 版本更新日志截图 | `A:\TWS-changelog-0.2.29.png` |
| TWS-changelog-0.2.30.png | 0.2.30 版本更新日志截图 | `A:\TWS-changelog-0.2.30.png` |

> 路径缩写：A = `工作区\outputs`。
