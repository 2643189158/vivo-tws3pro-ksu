# E 任务 TODO 闭环表（原 TODO | 结论 | 证据1 | 证据2 | 证据3）

> 规则：不保留待办标记。三源给得出的字段给采用值；三源都给不出的，按"未决 + 解锁条件"记录，不臆造 opcode/CRC/加密值。
> 证据：① APK 反编译字节码（`deep\evidence\packet_class_dump.txt` / `helper_class_dump.txt` / `analyser_dump.txt` / `crypto_dump.txt` / `command_sites.json`）；② 六版固件二进制（`deep\evidence\fw_native_scan.json`、`sdp_neighborhood.txt`）；③ 磁盘 16 份 `.cfa` 解析（`deep\evidence\final_cid_table.json` / `sample_hex.txt` / `media_probe.json`）。

---

## A. 帧头与字段

### A1. 帧头 magic 字节 / 同步字

| 项 | 内容 |
|---|---|
| 原 TODO | 定出帧头 magic 的字节值与偏移。 |
| 结论 | **部分闭环**。存在两种封装同步字：legacy 流封装 `0xFF` @偏移 0；VSCP 私有帧 `0x21`(33) @偏移 0。GAIA v1/v2、v3 报文本体**无 magic**。 |
| 证据1（APK） | `Ln7/k;->b(J [B)[B`：偏移 0 写 `-1`(0xFF)；`Lbf/h;->n([B)[B`：偏移 0 写 `0x21`；`Lsf/d;->m0`：首字节 ≠33 报 `frame is start, but value isn't 0x21`；`Lof/b;->m0`：首字节 ≠`-1` 丢弃。 |
| 证据2（固件） | 未定位到独立 magic 常量区；固件 SDP 邻域仅见 UUID 与 channel 字段。 |
| 证据3（抓包） | 窗口内未出现可对齐的明文私有帧，两 magic 均无抓包样本复核。 |
| 判定依据 | 构造类写字节 + 解析类首字节校验双侧对齐 → 同步字确凿；报文本体无 magic 由 4 字节头构造数组长度反推。 |
| 采用值 | 采用"封装 `0xFF` @0、VSCP `0x21` @0、GAIA 报文无 magic"；**不采用** magic 在 channel 11/12 上的归属映射。 |
| 字节片段 | 构造侧：`FF …`（legacy）；`21 …`（VSCP）；解析侧常量 `const/4 v8, -1` / `const/16 v12, 33`。 |

### A2. 长度字段：宽度、是否含头、大小端

| 项 | 内容 |
|---|---|
| 原 TODO | 定长度字段宽度（1/2 字节）、是否含帧头、大小端。 |
| 结论 | **部分闭环**。GAIA v1/v2、v3 报文**无长度字段**（RFCOMM 消息边界给长）；legacy 封装长度：u8（无扩展）或 u16 BE（置 LENGTH_EXT），数值为**内部 payload 长度，不含封装头/尾校验**；VSCP 长度 u16 BE @1..2，为 payload 长度、不含 7 字节头。多字节整数全部**大端**。 |
| 证据1（APK） | `Ln7/k;->b`：`fs/b.F`(u8) / `fs/b.D`(u16 BE) 分支；`Lbf/h;->n`：`fs/b.f(len,1,…)` u16 BE @1；`Lfs/b;->D/f/O/n` 实现为高字节在前；`Lnf/a;->a()[B` 头 4B 后直接 arraycopy payload。 |
| 证据2（固件） | —（长度语义在手机侧成帧器）。 |
| 证据3（抓包） | 无明文帧核对长度是否含头；legacy 封装非扩展头固定字节数（4 / 8）仅由数组长度推算，标未决。 |
| 判定依据 | 写字节序例程实现 + 头/载荷偏移对齐；"不含头"由构造侧 payload 拷贝偏移（@4 / @7）反推。 |
| 采用值 | 采用"长度=payload 长度、大端、v1/v2/v3 无长度字段"；**不采用** legacy 头固定字节数的最终值。 |
| 字节片段 | VSCP：`21 LL LL 00 ?? 00 ?? …`（`LL LL` 为 u16 BE 长度）。 |

### A3. opcode 位移与宽度；seq/ack 是否存在

| 项 | 内容 |
|---|---|
| 原 TODO | opcode/cmd id 在头中的位移与宽度；是否有 seq/ack 字段。 |
| 结论 | **部分闭环**。v1/v2：command u16 BE @2，命令体 15bit、bit15=错误/状态；v3：packed u16 BE @2，命令 7bit @0..6、type 2bit @7..8、feature 7bit @9..15。**报文头无 seq/ack 字段**；请求-应答配对在插件队列层（超时 30000ms）。VSCP 字段 B/C 为分片计数/标识，非请求序号。 |
| 证据1（APK） | `Ljc/a;-><init>([B)`：u16 @2、`0x8000` 状态掩码；`Lqf/c;`：`(w&0xFE00)>>9` feature、`(w&0x0180)>>7` type、`w&0x007F` cmd；`Lic/a;->i` 发送队列 `timeout=30000`；`Lsf/d;` 分片计数/聚合。 |
| 证据2（固件） | 分发串 `afw_comm_rx_handler cmd:%d cmd_param:%d, reserved:%d`（3Pro3.9.7 @0x2FCD34），cmd/cmd_param 即命令号与子参数；数值表未反汇编。 |
| 证据3（抓包） | 无明文帧；事件记录仅见 channel/UUID，未见命令字节。 |
| 判定依据 | 位掩码在构造与解析两侧对称 → 位域确凿；头内无序号字段由构造头布局（vendor+cmd+payload）确认。 |
| 采用值 | 采用上述位移/宽度/位域；**不采用** v3 feature 子域与 v1/v2 vendor 同编号空间的等同假设。 |
| 字节片段 | v3 命令字位域：`feature(7) | type(2) | cmd(7)`。 |

### A4. TLV 还是定长结构；payload 是否压缩

| 项 | 内容 |
|---|---|
| 原 TODO | 判定 payload 是 TLV 还是定长；是否压缩。 |
| 结论 | **部分闭环**。已构造报文为**定长头 + 裸 payload**，builder 未见通用 TLV tag 封装；未见压缩调用。各命令 payload 内部是否含 TLV 子结构、是否压缩，逐命令未解码。 |
| 证据1（APK） | `Ljc/a;->a()[B`、`Lnf/a;->a()[B` 直接 arraycopy payload；成帧类无 inflate/deflate 调用。 |
| 证据2（固件） | 固件业务段未压缩（D 任务 A2：无 LZMA/deflate/gzip 签名）。 |
| 证据3（抓包） | 无明文 payload 样本。 |
| 判定依据 | 构造路径无 TLV 头组装代码；压缩缺调用与容器签名双侧排除。 |
| 采用值 | 采用"外层定长、无通用 TLV、外层未压缩"；**不采用** payload 内部编码结论。 |
| 字节片段 | 无（未定位到可引用的 TLV tag 字节）。 |

### A5. 分片 / 重组规则

| 项 | 内容 |
|---|---|
| 原 TODO | 还原分片/重组状态机（既有 `OPCODE_CONTINUATION` 字样线索）。 |
| 结论 | **部分闭环（仅 VSCP）**。VSCP 帧头三个 u16：载荷长度 A、分片字段 B、分片字段 C；解析侧按 C 聚合分片，累计分片数 = A 后拼接内层 `Lsf/b;` 交付，未达计数则缓存。legacy 封装侧仅长度扩展，未见分片重组。 |
| 证据1（APK） | `Lsf/d;->m0`：状态 1..6 拼三组 u16；HashMap 按 C 缓存分片；计数等于 A 后 `arraycopy` 拼接；`Lbf/h;->n` 字段 B/C 写 0（单帧不分片）。 |
| 证据2（固件） | — |
| 证据3（抓包） | 无分片帧样本。 |
| 判定依据 | 解析状态机字段读写顺序与聚合计数逻辑对齐。 |
| 采用值 | 采用"VSCP 按 C 聚片、A=帧片数"；**不采用** B/C 在非分片场景下承载会话序号的说法。 |
| 字节片段 | VSCP 单帧：`21 LL LL 00 00 00 00 …`。 |

---

## B. 校验、加密与鉴权

### B1. 帧校验算法（CRC8/CRC16/求和、多项式、覆盖范围、存放位置）

| 项 | 内容 |
|---|---|
| 原 TODO | 定位帧校验例程：算法、多项式、覆盖范围、存放位置。 |
| 结论 | **未决（不给算法值）**。仅证实 legacy 封装有 `CHECKSUM` 标志位，置位时帧尾追加 1 字节；校验计算例程、多项式、初值/反射、覆盖范围、尾字节位置在静态产物中均未定位。固件检出 CRC16-CCITT(0x1021) 查表与 CRC8 早段签名，但无法归因到 SPP 帧（更可能为镜像/音频块校验）。 |
| 证据1（APK） | `Flag.CHECKSUM` mask=1；`Lof/b;` 总长度按标志预留尾字节；`Ln7/k;->b` 构造侧未见校验计算；未检出 CRC8/16 查表调用。 |
| 证据2（固件） | 六版均有 0x1021 CRC16 表（3Pro3.9.7 @0x87f8c/0xc23d8/0xc5fde/0xd1db2/0xd52ea/0x320a12）；CRC8 0x07 @0x1147、0x31 @0x211（早段，疑似向量/噪声）。 |
| 证据3（抓包） | 无明文帧可核对校验字节。 |
| 判定依据 | 标志位可证存在；多项式必须有例程或样本帧支撑，二者皆缺 → 不填值。 |
| 采用值 | 采用"存在可选 1 字节帧校验"；**不采用**任何 CRC 多项式/覆盖范围/位置结论。 |
| 字节片段 | 无（未定位到可引用的校验字节）。 |

### B2. 帧加密：是否存在、算法、握手阶段字节

| 项 | 内容 |
|---|---|
| 原 TODO | 判定报文是否加密；算法、密钥来源、握手阶段字节。 |
| 结论 | **部分闭环（存在独立安全通道）**。APK 内置 secsdk 安全通道：ECDH `secp256r1` 协商派生 → `AES/GCM/NoPadding`，GCM tag 128bit，随机 16B IV，含 AAD，封装为 V4 协议包；包内另用 CRC32 覆盖 10B 前缀。**日常 GAIA 控制帧是否逐条加密、加密位在帧头何处、握手首包方向与字节序列，未决。** |
| 证据1（APK） | `Lbj/a;->n`：EC secp256r1 KeyPairGenerator、ECDH KeyAgreement、SHA-256 派生；硬编码 65B 未压缩公钥 `041d0ea0a64de273bd690e29cdef5db5a7661cf9d411edb2e6e6b9bb7e77ba24a1a53aebeb522e8519a9e20096922014ee221c43fb18a6eed21dac342528d66469`；`aesRandomKeyEncrypt/Decrypt`：`AES/GCM/NoPadding`、`GCMParameterSpec(128, IV)`、`updateAAD`；`java.util.zip.CRC32` 写 4 字节；`buildProtocolPackageV4` 校验 EccPubKey/GMAC/AAD/IV/body。 |
| 证据2（固件） | 高熵尾段（D 任务 0xB，熵 7.88）算法未决；未见可关联的密钥表。 |
| 证据3（抓包） | 窗口未见鉴权阶段明文；无加密帧样本。 |
| 判定依据 | 加密算法由 JCE 调用链确凿；安全通道与日常控制帧的承载关系无证据，不合并断言。 |
| 采用值 | 采用"存在 ECDH+AES-GCM 安全包"；**不采用**"所有 RFCOMM 帧均加密"或具体握手字节序列。 |
| 字节片段 | 公钥前缀 `04 1d 0e a0 a6 4d e2 73 bd 69 0e 29 cd ef 5d …`；GCM tag 长度 128bit。 |

### B3. 鉴权 / 签名 / 挑战

| 项 | 内容 |
|---|---|
| 原 TODO | 是否存在签名/随机挑战；握手流程。 |
| 结论 | **部分闭环**。GAIA v1/v2 错误状态枚举含 `NOT_AUTHENTICATED=3`、`AUTHENTICATING=5`，证实存在鉴权阶段；ECDH 公钥协商与 GCM AAD 构成握手要素。挑战-响应/签名流程、首包方向、密钥派生轮次未还原。 |
| 证据1（APK） | `V1V2ErrorStatus`：NO_STATUS=-2、UNKNOWN=-1、SUCCESS=1、COMMAND_NOT_SUPPORTED=2、NOT_AUTHENTICATED=3、INSUFFICIENT_RESOURCES=4、AUTHENTICATING=5、INVALID_PARAMETER=6、INCORRECT_STATE=7、IN_PROGRESS=8；`Lbj/a;->n` ECDH 握手。 |
| 证据2（固件） | — |
| 证据3（抓包） | 无握手阶段样本。 |
| 判定依据 | 错误码枚举 + 密钥协商代码双侧证实"有鉴权"；流程细节需握手明文。 |
| 采用值 | 采用"存在鉴权阶段"；**不采用**挑战/签名的具体字节与顺序。 |
| 字节片段 | 错误状态码表（见上）。 |

---

## C. 命令 opcode

### C1. 九类用户功能命令数值 opcode

| 功能 | 结论 | 证据1（APK 站点） | 证据2（固件） | 证据3（抓包） | 采用值 |
|---|---|---|---|---|---|
| 电量 | **未定位私有 opcode**；走 HFP `+BIEV` 广播 | 耳包→UI 广播 `earbud_status_changed` / `vivo.action.TWS_BATTERY_LEVEL_CHANGED`；无构造站点常量 | 无 BAS(180F) 遥测服务 | event_record 无电量命令字节 | 路由=HFP；私有 opcode 不填值 |
| ANC / 通透 | **`0x131`**（noise mode / spatial 同组）；通话降噪 **`0x134`** | `EarbudSettingsFetcher->fetchEarbudsSettingsFromCommand` vendor27 cmd305；`VivoTwsStub->y0` cmd308 `setAsyncCallNoiseReductionState` | `adau1860SetAncSwitchMode`@0x2F34B9、`adau1860SwitchAncNoiseMode…`@0x2F3548（3Pro3.9.7） | 无明文帧 | 采用 `0x131`/`0x134` 站点值；模式枚举值未决 |
| EQ / 音效 | **未定位** | `set_audio_effect` 字符串存在，无站点常量 | `adau1860EqModeSwitch`@0x2F35F8 | 无 | opcode 不填值 |
| 低延迟游戏 | **未定位** | `set_low_latency_gaming` 字符串存在，无站点常量 | `LowLatency`@0x33A1EF、`game_mode.sbc`@0x2EB197 | 无 | opcode 不填值 |
| 双设备 | **未定位** | `COMMAND_GET/SET_DUAL_CONNECTION_ENABLE` 等字符串存在，无站点常量 | TWS4 `AT+VIVOMULTIPOINT`@0x2F1C8B；Pro/TWS3 无多点 AT | 无 | opcode 不填值 |
| 编码 / 音质 | **未定位** | `setCodecIndexToEarbud`/`setPhoneLHDC`；`SET_LDAC_CODEC_INDEX` 仅见于回调 | 编码状态键 `r_aptxa` 等（D 任务 §5.2） | 无 | opcode 不填值 |
| 查找耳机 | **未定位** | 仅 `Send find TWS command success` 回调日志；`FindEarphoneService`/`findEarphone` 类存在 | 查找提示音资产（TWS4 `find_me.aac`） | 无 | opcode 不填值 |
| 佩戴检测 | **未定位** | `set_wear_monitor` 字符串存在；`0x132` 为 startFitTest（贴合测试，非佩戴开关） | `wear_enable`@0x2EC104；AT `+VLWEAR`@0x312426 | 现场日志见 `+VLWEAR=1` | 佩戴监测 opcode 不填值；`0x132` 仅标贴合测试 |
| 音量 | **未定位** | `VOLUME_CHANGED` / `set_volume_auto_adapt_switch` 字符串 | AT `+VGM/VGS`@0x342ED4/0x342EDB | 无 | 路由=HFP/AVRCP；私有 opcode 不填值 |

### C2. 已定位站点 opcode 全表（vendor 27 / 0x1B，v1/v2 路径）

| cmd dec | hex | 功能 | 站点 | 定性 |
|---|---|---|---|---|
| 305 | `0x131` | SET_NOISE_MODE / SET_SPATIAL_AUDIO | EarbudSettingsFetcher | 确凿 |
| 308 | `0x134` | setAsyncCallNoiseReductionState | VivoTwsStub.y0 | 确凿 |
| 306 | `0x132` | startFitTest | EarbudSettingsFetcher | 确凿 |
| 379 | `0x17B` | setAmbientLightEffect | EarbudSettingsFetcher | 确凿 |
| 324 | `0x144` | 耳温 handleResponse | EarTemperatureManager | 响应 |
| 578 | `0x242` | getReminderTemperature | EarTemperatureManager | 确凿 |
| 370 | `0x172` | ISoundRecord 录音状态 / 事件结果 | ISoundRecord.w、EarbudEventHandler.f | 确凿 |
| 280 | `0x118` | 个性化主题 | PersonalizedThemeListViewModel | 弱 |
| 272 | `0x110` | switchAOV | c.g(Z) | 弱 |
| 336 | `0x150` | 未命名设置命令 | EarbudSettingsFetcher | 未定性 |
| 307 | `0x133` | 未对齐功能 | l.run | 未定性 |
| 561 | `0x231` | 未定性 | a.b(I) | 未定性 |
| 311 | `0x137` | FastLearning | FastLearningServer.handleCommand | 弱 |
| 312 | `0x138` | FastLearning | FastLearningServer.handleCommand | 弱 |
| 4100 | `0x1004` | IVOR cancel | a.h(I) | 弱 |

V3 站点：vendor 6 / cmd 1（升级结束）、vendor 6 / cmd 0（enableUpgradeMode）、vendor 29(`0x1D`) quickstart。

### C3. OTA 传输层 opcode（非控制命令，已定位）

| 方向 | opcode | 含义 |
|---|---|---|
| 请求 | 0 / 1 / 2 / 3 / 4 / 5 | SESSION_REQ / SYNC_REQ / START_TRANSFER_REQ / TRANSFER_DATA / VALIDATION_REQ / TRANSFER_ABORT_REQ |
| 响应 | 0x81 / 0x82 / 0x83 / 0x84 / 0x85 / 0x86 | 对应 RESP（响应=请求+0x80 为推断配对，待明文帧核对） |

---

## D. 媒体流与码率

### D1. aptX Adaptive 实测码率

| 项 | 内容 |
|---|---|
| 原 TODO | 在磁盘抓包内找 AVDTP media / RTP(PT=96)，统计包数、payload 字节、首末时间戳差，算 `Σpayload*8/Δt` 码率，给采样表与采用值；记录 seq / RTP ts 步进。 |
| 结论 | **未测得（无媒体包）**。16 份 `.cfa` RTP 命中 = 0；无 AVDTP media CID、无 SCO/eSCO（H4 `0x03` 计数 0）。5 份文件出现过 AVDTP START/SUSPEND 信令配对（173935 18/16、204539 2/1、204644 2/2、143032 16/11、151710 40/40），但逐 START→SUSPEND 窗口复查，窗口内 PDU 全部 ≤48B（SDP/AVCTP/AT 信令），无周期音频包；优先文件 220210（41383 记录）无 START，151710（10990 记录）20 段窗口同样零媒体包。 |
| 证据1（APK） | 编码选择在应用层；`fetchHqCodecConfig/Index/CurrentCodec` 命令 opcode 未定位。 |
| 证据2（固件） | `r_aptxa` 状态键与 `aptx_adaptive_r3_decode.edkcs` 模块存在；非码率实测值。 |
| 证据3（抓包） | `media_probe.json`：逐文件 ACL/SCO/RTP/START/SUSPEND 计数与 CID 大小统计；`final_cid_table.json`：全部 CID 归类为 signaling/SDP/AVCTP/AVDTP-signaling；>60B PDU 仅 HFP AT `+CIND:`(138B) 与 L2CAP signaling。栈侧 dumpsys `codec=aptX-adaptive` 仅协商名。 |
| 判定依据 | 媒体流必有 RTP 头（V=2、PT 96–103、12B）；零命中 + 窗口内无周期大包 + 无 SCO，即窗口内无 A2DP streaming，码率不可算；`seq`/RTP ts 步进、每包帧数与采样率对应结构同样无法反推。 |
| 采用值 | **实测码率：未测得（N/A）**；不引用任何社区档位（279/352/420/506/900 kb/s）作为本设备结论。解锁条件：播放音乐且媒体通道建立后重抓 btsnoop（手机端操作，本轮约束下不执行）。 |
| 字节片段 | AVDTP signaling 样例：`00 11 0e 03 48 00 00 19 58 31 00 00 05 0d 00 00`（151710 / CID 0x12c8）；START 信令 `00 07 20`、SUSPEND `10 09 20`（151710 / CID 0x1141）；无 RTP 样例。 |

---

## E. 未决项总览（本轮不给值）

| # | 未决项 | 解锁条件 |
|---|---|---|
| 1 | legacy 封装头固定字节数、checksum 算法/多项式/覆盖范围/位置 | 明文 RFCOMM 帧 + 校验例程定位 |
| 2 | VSCP 字段 B/C 非分片语义；payload 内部 TLV/定长子结构 | 明文 VSCP 帧对齐 |
| 3 | EQ / 低延迟 / 双设备 / 编码 / 查找 / 佩戴 / 音量私有 opcode | `@DataSubscribe` 注解 vendor/cmd 枚举 + 明文帧核对 |
| 4 | 加密通道与日常控制帧关系、握手首包方向与字节序列 | 鉴权阶段明文帧 |
| 5 | 固件 SDP 静态 channel=1 与现场 ch11/12 映射 | SDP 协商记录 / 明文帧 |
| 6 | aptX Adaptive 实测码率、帧/周期结构（每包帧数、采样率对应） | A2DP 媒体流抓包 |

> 合规：全程只读 APK / 固件 / 既有抓包与日志；未刷机、未改现有文件、未操作手机（无 adb/root/hook/抓包/连设备）。
