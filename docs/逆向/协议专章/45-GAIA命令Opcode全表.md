# 04 · 私有 SPP / GAIA 协议全集（静态 + 真机双向实测）

> 2026-12-16 更新：本轮在真机上打通了 `app_process` 自建 GAIA_NEO RFCOMM 通道，向 vivo TWS 3 Pro 真实收发 GAIA 帧；帧尾校验算法、命令→处理函数分发表、305/560/561/562 语义均已完成实测/静态互证。本文所有结论均标注来源（静态=dex 字节码，动态=真机日志）。

## 1. 传输层

| 项 | 值 |
|---|---|
| 链路 | BR/EDR RFCOMM（SPP socket），**不是** LE L2CAP CoC |
| 服务 UUID（GAIA_NEO，现场生效） | `00000837-d102-11e1-9b23-00025b00a5a5` |
| 兼容 UUID | `a5a5005b-0200-239b-e111-02d137080000`（NEO 字节序反转） |
| RFCOMM channel | **11 / 12**（连接前 `channel=-1`，SDP 解析后赋值） |
| 其它注册 UUID | GAIA `00001107-d102-11e1-9b23-00025b00a5a5`；SPP `00001101-0000-1000-8000-00805F9B34FB`；VIVO_SPEAKER_ID `8486eb05-d102-11e1-9b23-00025b00a5a5` |
| 耳机 BR/EDR 额外上报（dumpsys 实测） | `0000110b` `0000110e` `0000111e` `0000eb05/eb06/eb07-d102-…` `8486eb04-d102-…` |
| 栈侧管理类 | `com.android.bluetooth.vivo.btvcd.BtVcdSpp`、`BtVcdRfc` |
| 调用方 | `com.android.vivo.tws.vivotws`（含 `:ui`）、`com.oplus.wirelesssettings`、`com.Fusion.Btremix`、`com.android.bluetooth` |

RFCOMM 承载层字节布局（16 个真实帧交叉验算，0 条长度不符）：

```
addr(1) ctrl(1) length(1|2) [credit(1)] info(ln) fcs(1)
len = b>>1；2 字节时 len = (hi<<7)|(lo>>1)（小端）
ctrl：0x3F SABM(tx) / 0x73 UA(双向) / 0x53 DISC(tx) / 0xFF UIH(tx,带 credit) / 0xEF UIH(rx,无 credit)
```

> 注意层级：`0xFF` 在 HCI 抓包里是 RFCOMM 的 UIH 控制字节；GAIA 应用层的 `0xFF` 同步字只出现在 UIH info 载荷中，两层不要混淆。

## 2. 帧布局

### 2.1 内层 GAIA 报文（4 字节定长头，无 length / magic / seq）

| 路径 | 偏移 | 宽度 | 字段 |
|---|---|---|---|
| v1/v2（`Ljc/a;`） | 0 | u16 BE | **vendor ID**（vivo 私有 = 27 = `0x001B`；部分查询用 vendor=10=`0x000A`） |
| | 2 | u16 BE | **command ID**；bit15=1 表示响应/通知类（真机耳机全部响应均置位），命令体 = 值 `& 0x7FFF` |
| | 4 | 变长 | payload |
| v3（`Lnf/a;`/`Lqf/d;`） | 0 | u16 BE | **vendor / feature ID** |
| | 2 | u16 BE | **packed word**：bits15..9 `feature`(7) · bits8..7 `type`(2) · bits6..0 `command`(7)（静态定义；真机响应侧按 `opcode = word & 0x7FFF` 解释始终自洽） |
| | 4 | 变长 | payload |

真机规律：**耳机对 v1 / v3 / v4 请求一律回 version=3 的帧，word 最高位置 1，后 15 位=原 opcode**（例：请求 `ff 01 00 00 00 1b 01 31` → 响应 `ff 03 00 01 00 1b 81 31 00`）。实测把外层 version 改成 4 发同样的请求，耳机同样 52ms 内回 `81 31 00`，说明外层 version 字节只是封装版本号，不是加密/鉴权开关。

### 2.2 legacy 流封装（`Ln7/k;->b(J version, [B content)`，content = 整条内层报文）

```
偏移   宽度          字段
0      1B            同步字 0xFF
1      1B            协议版本（请求 1/3/4 均被接受；响应恒为 3）
2      1B            Flag：bit0 CHECKSUM(0x01)、bit1 LENGTH_EXTENSION(0x02)
3      1B | 2B       长度字段 = len(content) - 4（= 内层 payload 长度）
                     LENGTH_EXTENSION 置位时 u16 BE @3..4（仅 version ≥ 4 合法）
4/5    变长          content（4B 内层头 + payload）
末尾   0|1B          校验字节（CHECKSUM 置位时 1 个）
总长 = 8 + (len(content) - 4) + ext + checksum = 4 + len(content) + ext + checksum
```

**校验字节算法（已实证）**：`Flag.CHECKSUM=0x01` 置位时，帧尾 1 字节 = **校验字节之前整帧所有字节逐字节 XOR**（含 `0xFF` 同步字、version、Flag、长度字段、vendor、command、payload；不含校验字节自身）。

- 测试向量 1：`ff 01 01 00 00 1b 01 31` → `d4`（`ff^01^01^00^00^1b^01^31 = d4`）
- 测试向量 2：`ff 01 01 00 00 1b 01 32` → `d7`
- 反证：flag=0x01 但校验字节写 `0x00` → 耳机立刻断 RFCOMM（`Broken pipe`，ACL 仍在）；34 个候选算法逐连接爆破，仅 xor8-含同步字命中（`live/gaia/cs_try_result.txt`）。
- 工具：`gaia_frame.py build --opcode 305 --version 1 --checksum` 自动生成 `ff010100001b0131d4`；`parse` 会输出 `checksum_expected_xor8` 与 `checksum_ok`。

### 2.3 其它封装

- VSCP（路径 D）走 `0x21` 同步字（`Lbf/h;->n` 写 33，`Lsf/d;` 校验 33）：`0 u8 0x21 | 1..2 u16 BE 分片总数 A | 3..4 u16 BE 字段 B(构造写 0) | 5..6 u16 BE 分片标识 C | 7... payload`，按 C 聚合到 A 片后交付内层 `Lsf/b;`。
- 长度上限：非扩展 ≤ 254；=255 且 version ≥4 触发扩展；>65535 报错。
- 无 seq/ack：请求-应答靠插件队列/回调配对（App 侧超时 30000 ms；真机响应延迟 20–130 ms，偶尔有延迟通知 0.7–1.6 s）。
- 报文对象 `Ljc/a;<init>(vendorId:int, commandId:int, payload:byte[])`。

### 2.4 报文类型 / 错误码（静态）

```
COMMAND=0 NOTIFICATION=1 RESPONSE=2 ERROR=3
V1V2ErrorStatus:  NO_STATUS=-2 UNKNOWN=-1 SUCCESS=0 COMMAND_NOT_SUPPORTED=1
                  NOT_AUTHENTICATED=2 INSUFFICIENT_RESOURCES=3 AUTHENTICATING=4
                  INVALID_PARAMETER=5 INCORRECT_STATE=6 IN_PROGRESS=7
V3ErrorStatus:    FEATURE_NOT_SUPPORTED=0 COMMAND_NOT_SUPPORTED=1 NOT_AUTHENTICATED=2
                  INSUFFICIENT_RESOURCES=3 AUTHENTICATING=4 INVALID_PARAMETER=5
                  INCORRECT_STATE=6 IN_PROGRESS=7 FEATURE_SPECIFIC=255
```

### 2.5 V4 加密通道（静态 + 动态边界）

- 静态：独立 `bj.a`（`TWS_classes2.dex`）：ECDH `secp256r1` → `AES/GCM/NoPadding`（GCM tag 128 bit，随机 16B IV，带 AAD，CRC32 覆盖 10B 前缀）；硬编码 65B 未压缩公钥 `04 1d 0e a0 a6 4d e2 73 bd 69 0e 29 cd ef 5d …`；入口 `bj.a.n([B)` / `aesRandomKeyEncrypt/Decrypt`；日常控制帧（V1V2Packet/V3Packet）payload 走明文。
- 动态（2026-12-16）：把外层 `version` 改 4 发 `ff 04 00 00 00 1b 01 31`，耳机照常回 `ff 03 00 01 00 1b 81 31 00`，连接不断、无需任何握手；说明 **V4 不是链路级加密门**，日常控制面完全不依赖它。`buildProtocolPackageV4` 属于应用层安全包（OTA/鉴权类场景的 payload 封装），本轮未触发其握手，不影响控制面功能复刻。

## 3. 命令号 ↔ 语义 ↔ 处理函数

### 3.1 `EarbudSettingsFetcher.handleEarbudResponse` 完整分发表（字节码解出）

`switch` 目标按 Dalvik 规则（目标字节地址 = switch 指令地址 + target×2）展开，与 `invoke-direct` 地址逐一对应：

| 命令号（十进制/hex） | 处理函数 | 语义 / payload 期望 |
|---|---|---|
| 258–262 (0x102–0x106) | DoubleClickStart / EarMonitor / Mic / AOV(+fetchAovConfig) / VolumeAdjust | 双击、耳返、麦克风模式、AOV、音量调节 ACK |
| 267 / 523 | receiveAutoPlayACK | 自动播放（新旧代命令号并存：+0x100） |
| 268 / 524 | receiveAncStateACK | ANC 状态/设置，payload[1]=ancModeConfig |
| 280 / 536 | receiveAudioEffectAck | 音效 |
| 288 / 544 | receiveAudioPlayState | 音频播放状态 |
| 304 | receiveNoiseModelState(payload, cmd) | 降噪/通透模型态；payload[1]=noiseMode, [2]=reduceNoiseModel, [3]=transparentConfig；len≥8 时再解析 [3..7]=通透效果(modeValue/enhance/左/右/背景音量) |
| 305 | receiveLongPressACK | **手势设置**（详见 3.3） |
| 306 | receiveFitTestACK | 贴合测试 ACK（len≥5：p[1]=status, p[2]=fitLeft, p[3]=fitRight）|
| 313 / 569 | receiveSpatialAudioACK | 空间音频（p[1]=mode, p[2]=scene；或单字节值） |
| 318 / 574 | receivePreviewEffect | 预览音效 |
| 336 | receiveQuickTouchButtonACK | 触控按键操作（payload [a,b]）|
| 337 | receiveLowGamingACK | 低延迟游戏 |
| 338 | receiveHearingProtectionSwitch | 听力保护开关 |
| 339 | receiveHearingNoticeSound | 提示音 |
| 343 / 599 | receiveHqCodecIndex | 高清编码索引 |
| 350 / 606 | receiveNoiseAntiWindState | 抗风噪 |
| 354 | receiveBoxForeignMatterReminderEnable | 异物提醒开关 |
| 362 | receiveSetCustomizedSoundEffectAck | 自定义音效设置 ACK |
| 364 / 620 | receiveVolumeAutoAdaptState | 音量自适应 |
| 365 / 621 | receiveTalkbackRecognitionState | 返听/朗读识别 |
| 366 / 622 | receiveSelfSpeechRecognitionState | 自声识别 |
| 376 | receiveLeftRightEarBudAutoAdapt | 左右耳自适应 |
| 377 | receiveDropReminder | 掉落提醒 |
| 379 / 635 | receiveAmbientLightEffect | 氛围灯 |
| 381 / 637 | receiveSingleEarANCEnable | 单耳 ANC |
| 383 / 639 | receiveListeningModeState | 聆听模式 |
| 514–518 (0x202–0x206) | 同 258–262 | 双击/耳返/麦克风/AOV/音量调节（新代号） |
| 572 | receiveHumanEffect | 人声增强 |
| 581 | receiveQuickVoiceSwitch | 快捷语音 |
| 582 | receiveScannerIndex | 扫描索引 |
| 583 | receiveHumanEffect | 人声增强 |
| 584 | receiveSpatialAudioAlgorithmACK | 空间音频算法 |
| 592 | receiveQuickTouchButtonACK | 触控按钮 |
| 593 | receiveLowGamingACK | 低延迟游戏（新代） |
| 594 | receiveHearingProtectionSwitch | 听力保护 |
| 595 | receiveHearingNoticeSound | 提示音（新代） |
| 596 | receiveHearingNotification | 听力通知 |
| 598 | receiveHearingQueryResult | 听力查询结果 |
| 600 | receiveHqCodecConfig | 高清编码配置 |
| 604 | receiveHqCurrentCodec | 当前编码 |
| 609 | receiveBoxForeignMatterReminder | 异物提醒 |
| 610 | receiveMonsterSoundAck | 怪兽音效 |
| 617 | receiveCustomizedSoundEffect | 自定义音效 |
| 627 | receiveHearing* (打包分支) | 听力相关 |
| 632 | receiveLeftRightEarBudAutoAdapt | 左右耳自适应（新代）|
| 633 | receiveDropReminder | 掉落提醒（新代）|
| 634 | receiveDropReminderNotification | 掉落提醒通知 |
| **560** | **receiveNoiseModelState** | 降噪/通透状态查询响应（真机：`00 01 03 01`）|
| **561** | **receiveLongPressACK** | **手势状态查询/通知**（payload[1]=5 触控选项 / 6 / 7 头戴手势）|
| **562** | **receiveFitTestACK** | 贴合测试状态（真机：`00 03 00 00 00`）|

> 观察到的代际规律：许多命令存在两组号，相差 `0x100`（267↔523、268↔524、280↔536、288↔544、313↔569、336↔592 系、337↔593、338↔594、339↔595、343↔599、350↔606、364↔620、365↔621、366↔622、379↔635、381↔637、383↔639、514–518↔258–262）——同一功能的新旧固件命令号，App 的响应分发器同时兼容两套。

### 3.2 App 命令字符串 → 命令号（`fetchEarbudsSettingsFromCommand` 实测）

| 命令字符串 | 命令号 | 命令字符串 | 命令号 |
|---|---|---|---|
| set_noise_mode | 304 | set_anc_mode | 268 |
| set_triple_press / set_long_press / set_headwear_list_press | **305** | set_touch_operation_button | 336 |
| set_spatial_audio | 313 | set_low_latency_gaming | 337 |
| set_hearing_notice_sound | 339 | set_audio_effect | 280（带自定义音效 280）|
| set_hq_codec_index | 343 | set_volume_auto_adapt_switch | 364 |
| set_aov_mode | 261 | set_talkback_recognition_switch | 365 |
| set_temperature_reminder | 322 | set_continuous_temperature_measure_switch | 321 |
| set_double_click | 258 | set_volume_adjust | 262 |
| set_mic_mode | 260 | set_wear_monitor | 259 |
| set_noise_anti_wind | 350 | set_hearing_protection_switch | 338 |
| set_listening_mode | 383 | set_self_speech_recognition_switch | 366 |
| set_left_right_auto_adapt | 376 | set_single_ear_anc_enable | 381 |
| set_drop_reminder | 377 | set_auto_play | 267 |
| set_quick_voice_switch | 325 | set_audio_play | 535 |
| set_audio_play_state | 288 | set_preview/自定义音效 | 280/318 |
| get_audio_play_state | 544 | get_hearing_protection_switch | 594 |
| get_single_ear_anc_enable | 637 | get_hearing_notice_sound | 595 |

**set_noise_mode 的 payload**（`HomePresenter.g` 实测）：`[noiseModeConfig, reduceNoiseModelConfig, transparentEffectConfig]`（3 字节；支持通透微调时追加 `[enhancementSwitch, leftVolume, rightVolume, backgroundVolume]` 共 7 字节）。当前耳机状态（560 实测回包 `00 01 03 01`）为 `noiseMode=1, reduceNoiseModel=3, transparent=1`。

### 3.3 305 / 561 手势语义（实测修正）

> 早期静态文档把 305 写成 "SET_NOISE_MODE / SET_SPATIAL_AUDIO" 是把日志字符串相邻误读；字节码逐行核对后确认 **305 是手势设置、304 才是 set_noise_mode、313 是 set_spatial_audio**。

`fetchEarbudsSettingsFromCommand` 构造 305 的 payload 原文逻辑：

```
set_long_press,<left>,<right>        → 305 payload = [5, left, right]            (3B)
set_triple_press,<left>,<right>      → 305 payload = [6, left, right]            (3B)
set_headwear_list_press,<idx>,<val>  → 305 payload = [7, pwrDbl, pwrTri, anc, ancDbl]  (5B，当前值取自 EarbudSettings，再把 payload[idx]=val，idx∈1..4)
```

`Luh/a.b(24/33/47)` 另外会直接发 561 请求，payload 单字节 `5 / 6 / 7`（类型选择），与 `handleEarbudResponse` 里 561→`receiveLongPressACK`（按 payload[1] 的 5/6/7 分三支）一致。

真机行为：

- 发 305 payload `p`（1B）→ 耳机 ACK `305* 00 p`（回显），同时主动推 `561* 00 p eb 05`；payload 2B `a b` → ACK `305* 00 a b`，推 `561* 00 a b 05`；空 305 → ACK `305* 00`。所有载荷都回状态 00，未见错误码区分。
- 发 561 查询：payload `05` → `561* 00 05 eb 05`；`06` → `00 06 eb 05`；`07` → `00 01`；`00` → `00 00 03 05`；空 → `00 00 fc fc`。
- 发 562 查询（空或 `00`）→ `562* 00 03 00 00 00`（fitTest 结构：status=3, left=0, right=0）。
- 发 560 查询（空或 `00 00 00`）→ `560* 00 01 03 01`（当前降噪/通透态）。
- 收到连带通知：建链后即推 `1289* 00`（0x0509，payload `00`）；约 0.7–1.6s 后推 `4101`（0x1005，payload `01 00`）；发 561/4100 序列后曾收到两帧 `562* 00 02 01 01 00`。

### 3.4 只读查询命令实测汇总（2026-12-16，`live/gaia/gaia_probe_query2_run2.log`）

| 命令 | 响应 payload（hex） | 解读 |
|---|---|---|
| 514 | `00 06 16` | — |
| 515 | `00 01` | — |
| 516 | `00 00` | — |
| 517 | `00 01` | — |
| 518 | `00 03` | — |
| 519 | `00 10 46 ff 00` | — |
| 521 | `00 79 19 87 79 19 87 41 9e 05 02` | 耳机侧地址/ID 类字段（79 19 87 ×2） |
| 522 | `00 00` | — |
| 523 | `00 00` | — |
| 524 | `00 01` | — |
| 525 | `00 00` | — |
| 527 | `00 a4 90 ce 1d fd 2a` | MAC 类字段（a4:90:ce:1d:fd:2a） |
| 528 | `00 00` | — |
| 529 | `00 00 01 02 03 04 05 01 00` | 版本/编号序列 |
| 530 | `00 00 01 02 03 04 05` | 版本/编号序列 |
| 533 | `00` + ASCII `301DA702HK00000` + `00`×5 | 设备序列号/型号串（20B） |
| 534 | `00 ff` | — |
| 535 | `00 00` | — |
| 536 | `00 00` | — |
| 539 | `00 08` `DPD2206A` `07` `QCC5171` | 型号 `DPD2206A`（8B）+ 平台 `QCC5171`（7B） |
| 544 | `00 00` | — |
| 560 | `00 01 03 01` | 降噪/通透状态（noise=1, reduceModel=3, transparent=1） |
| 561 | `05→00 05 eb 05 / 06→00 06 eb 05 / 07→00 01 / 00→00 00 03 05` | 手势状态（type 5/6/7） |
| 562 | `00 03 00 00 00` | 贴合测试状态 |
| 564 | `00 00` | — |
| 569 | `00 00 00` | 空间音频 |
| 572 | `00` + 27 字节全 0 | 人声增强/自定义音效（空配置） |
| 578 | `00 00 00 00 0e ba` | 耳温提醒（静态 6B） |
| 581 | `00 00` | 快捷语音 |
| 592 | `00 07 06` | 触控按钮 |
| 593 | `00 00` | 低延迟游戏 |
| 614/615… | 无响应 | 见下“无响应清单” |

无响应（250ms 内无回包，未崩溃未断链）：639, 637, 633, 632, 627, 617, 622, 621, 620, 610, 606, 604, 600, 599, 598, 595, 594, 593；以及之前 quick 扫描的 370 / 379 / 4100（空载荷）。说明这些号在当前固件上要么需带 payload、要么不支持/走别的通道。

vendor=10（`0x000A`）命令：647 → `01`；768 → `00 03 03 01`；769 → `00 03 03 01`；770 → `00 03 03 01`。

### 3.5 其它命令号（静态，保留）

- 双连相关响应号：330 `GET_ENABLE`；332 设备清单；333 结果上报；585 connecting；607 / 608 MAC+名称交换。
- OTA 传输层（`TransferOpCode`，请求=响应−0x80）：

| 请求 | code | 响应 | code |
|---|---|---|---|
| SESSION_REQ | 0 | SESSION_RESP | 129 `0x81` |
| SYNC_REQ | 1 | SYNC_RESP | 130 `0x82` |
| START_TRANSFER_REQ | 2 | TRANSFER_DATA_INFO_RESP | 131 `0x83` |
| TRANSFER_DATA | 3 | TRANSFER_DATA_SAVED | 132 `0x84` |
| VALIDATION_REQ | 4 | VALIDATION_RESP | 133 `0x85` |
| TRANSFER_ABORT_REQ | 5 | TRANSFER_ABORT_RESP | 134 `0x86` |

- 其余命令号引用：272 switchAOV（`pj.c.g`）、308 `setAsyncCallNoiseReductionState`、311/312 `FastLearningServer`、324 `EarTemperatureManager.handleResponse`、328?、370 `ISoundRecord` 录声、4100 IVOR cancel（`pj.a.h`）。**写类命令（304/305/336/268 等）本轮未实际下发修改**，payload 格式来自 App 字节码，可用 `gaia_frame.py` 按上表组帧。
- 电量/EQ(部分)/低延迟/查找/佩戴/音量的通道分工仍见 §5 表（HFP AT / VIPC / ServiceId / AVRCP），其中 280/337/350 已有明文 GAIA 命令号，可不再依赖 VIPC。

## 4. HFP 私有 AT（真机空口实测，保留）

```
AT+BRSF=955          → +BRSF: 3951
AT+CIND=?            → +CIND: ("call",(0,1)),...
AT+CNUM              → +CNUM: ,"+86...",145,,4
AT+VGM / AT+VGS      → 音量
AT+BIEV              → 电量上报（App 显示的 L/R 百分比来源）
AT+VRWEAR=1          → ERROR（3 Pro 固件不支持该写法）
+VLWEAR=1            → 固件 3Pro3.9.7 @0x312426 可发出（佩戴）
AT+VIVOMULTIPOINT=…  → 仅 TWS 4 固件支持（TWS 3 / 3 Pro 无）
```

## 5. 通道分工（哪些功能不走 GAIA）

| 功能 | 空中命令号 | 承载 |
|---|---|---|
| 电量 | 无 | HFP `AT+BIEV`（无 BAS 180F；LE 侧 GATT 未出现） |
| ANC / 通透 | 304（状态通知 560） | GAIA |
| 空间音频 | 313 / 569 | GAIA |
| 手势（长按/三击/头戴） | 305 / 响应+查询 561 | GAIA |
| 贴合测试 | 306 / 562 | GAIA |
| 通话降噪 | 308 | GAIA |
| 拒噪/抗风噪 | 350 / 606 | GAIA |
| EQ / 音效 / 低延迟游戏 | 280/536、318、337/593 | GAIA（部分旧版走 VIPC） |
| 双设备 | 请求走 VIPC `set_dual_connection_enable`，响应 330/332/333/585/607/608 | VIPC + GAIA 响应号 |
| 编码 | 343/599/600/604 | GAIA + VIPC `setCodecIndexToEarbud` |
| 查找耳机 | 无 | `IConnApiService$ServiceId.FIND_EARPHONE` |
| 佩戴 | 无 | VIPC `set_wear_monitor` + HFP `+VLWEAR=1` |
| 音量 | 262 | GAIA + AVRCP absolute volume + HFP AT+VGM/VGS |

## 6. 真机主动探针：`GaiaProbe`（app_process，实测跑通）

### 6.1 ColorOS 17 上的三个坑与绕法（已写进 `GaiaProbe.java`）

1. `BluetoothAdapter.getDefaultAdapter()` 在 `app_process` 里返回 null（`BluetoothServiceManager is null`）；`getState()/isEnabled()` 也会 NPE。
   绕法：`Looper.prepareMainLooper()` → `ServiceManager.getService("bluetooth_manager")` → `IBluetoothManager$Stub.asInterface` → 反射 `BluetoothAdapter(IBluetoothManager, Context)` 私有构造（context 传 null）→ 反射调 `getBluetoothService()` 初始化静态 `sService`。
2. `createRfcommSocketToServiceRecord` 内部 `isBluetoothEnabled()` 会撞同一个 NPE。
   绕法：直接反射 `BluetoothSocket(BluetoothAdapter, BluetoothDevice, int type, boolean auth, boolean encrypt, int port, ParcelUuid uuid)` 构造，参数 `type=TYPE_RFCOMM(1), auth=true, encrypt=true, port=-1, uuid=NEO_UUID`，再 `connect()` → 成功（`connected channel=-1`，SDP 走 UUID 即可，不用指定 11/12）。
3. `getRemoteDevice()` 的 MAC 必须**大写**（Android 17 对小写抛 `IllegalArgumentException: ... is not a valid Bluetooth address`）；MAC 从 `/data/misc/bluedroid/bt_config.conf` 取：`A4:90:CE:1D:CD:AF`。

### 6.2 运行方式

```bash
# 本地编译（JDK17 + r8）产物 push 到手机
adb push gaia_probe.dex /data/local/tmp/gaia_probe.dex
adb push frames.txt /data/local/tmp/gaia_frames.txt   # 每行 "<hex> [wait_ms]"，# 注释

# 每次实验前 force-stop  vivo App，避免它的连接/流量混入
adb shell 'su -c "rm -f /data/local/tmp/gaia_probe.log; am force-stop com.android.vivo.tws.vivotws"'
adb shell 'su -c "CLASSPATH=/data/local/tmp/gaia_probe.dex timeout -k 2 60 app_process /data/local/tmp com.vivo.port.gaia.GaiaProbe a4:90:ce:1d:cd:af file /data/local/tmp/gaia_frames.txt"'
adb pull /data/local/tmp/gaia_probe.log
```

模式：`one`（单帧）/ `quick`（15 个确证号 ×v1/v3）/ `file <path>`（任意帧序列）/ `full`（扫描计划）。日志 JSONL：`{"ts","dir":"TX","seq","hex","len"}`、`{"ts","dir":"RX","hex","len"}`、`{"event":...}`。

### 6.3 已跑实验与结论

| 实验 | 结果 |
|---|---|
| 首帧 305 空载荷（v1） | RX `ff030001001b813100`；随即通知 `ff030001001b850900`、`ff030002001b10050100` |
| 15 个确证号 quick 扫描 | 12 个有响应（305/306/307/308/311/312/324/336/280/272/578/561），370/379/4100 空载荷无即时响应 |
| 校验爆破（34 候选） | 仅 `xor8(整帧含 0xFF)` 命中：305→`d4`、306→`d7`；错误校验字节→耳机主动断 RFCOMM |
| 305 参数扫描（40 帧） | 1B~2B 任意 payload 都 ACK 回显且推 561；无错误码；语义由上表静态解出为手势设置（type 5/6/7） |
| 只读查询扫描（53 帧，250ms） | 见 §3.4，共 34 个命令有回包，含型号 `DPD2206A`、平台 `QCC5171`、序列号串 `301DA702HK00000`、降噪态 `01/03/01`、贴合态等 |
| v4 外层帧 | `ff040000001b0131` → 52ms 回 `ff030001001b813100`，无加密握手、不断链 |

### 6.4 遗留边界

- 写类命令（改降噪/手势/功能开关）未实际下发，避免改动用户耳机状态；payload 结构已从 App 字节码逐字段解出（§3.2/3.3）。
- V4 应用层安全包（ECDH/AES-GCM）未触发真实握手（日常控制面不需要）。
- 全 0x0000–0xFFFF 的 opcode 暴力扫描未做（本轮改为按 App 真实 fetch 清单做只读扫描，命中率更高、也更安全）。