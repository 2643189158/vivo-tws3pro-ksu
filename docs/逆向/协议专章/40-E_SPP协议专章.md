# E 任务：SPP / GAIA / VSCP 私有协议帧格式定档（三源交叉验证 + 2026-12-16 真机实测修订）

> **2026-12-16 真机实测覆盖以下静态未决项**（详见 §9 与 `04_gaia_spp/GAIA_OPCODES.md`）：
> ① checksum 算法已实证 = 校验字节前整帧逐字节 XOR（含 `0xFF` 同步字），触发条件 `Flag.CHECKSUM=1`，错校验会断 RFCOMM；
> ② 305 为**手势设置**（非 noise/spatial），304=`set_noise_mode`、313=`set_spatial_audio`；
> ③ 560/561/562 为降噪/手势/贴合状态通道；④ 耳机对 v1/v3/v4 请求一律回 v3、word|0x8000；外层 version=4 不触发加密门。
> 下文静态原文保留作对照，冲突处以 §9 与 `GAIA_OPCODES.md` 为准。

> 约束：本轮**全程只读磁盘文件**，未连手机、未执行 adb/root/hook/抓包，未写 system/vendor/boot，未改任何业务数据。
> 样本范围：TWS 3 Pro（QCC5171，固件 v0.2.6.16）；APK `vivoTwsApp.apk` 9.2.41.6（包名 `com.android.vivo.tws.vivotws`）；固件六版（2.12.2 / 2.12.6 / 2.58.3 / 2.58.5 / 3Pro3.8.6 / 3Pro3.9.7）；磁盘 16 份 btsnoop `.cfa` + `event_record_*.txt`。
> **单型号结论不外推全系列**；跨 SoC vendor 栈（QCC3071 / QCC3081 / 缺 TWS4 样本）差异不在本文担保范围。
> 证据副本：`deep\evidence\`（`packet_class_dump.txt`、`helper_class_dump.txt`、`analyser_dump.txt`、`crypto_dump.txt`、`command_sites.json`、`final_cid_table.json`、`sample_hex.txt`、`fw_native_scan.json`、`media_probe.json`、`legacy_rfcomm_payloads_*.txt`）。

---

## 1. 三源与可信度

| 源 | 产物 | 在本轮的作用 | 局限 |
|---|---|---|---|
| ① APK 反编译 | androguard 字节码穷举（`com.vivo.conn.protocol.*`、`com.qualcomm.qti.gaiaclient.core.*` 及混淆成帧类） | 成帧器/解帧器字段顺序、宽度、大小端、标志位、命令站点常量 | 命令路由走 `@DataSubscribe(vendor, cmds)` 注解，部分 opcode 注解值未枚举；无 java/jadx，未做控制流反编译 |
| ② 固件二进制 | 六版 `.bin` 常量/串/CRC 表扫描 | UUID 落地、CRC16 表存在性、功能资产名 | 剥离符号镜像，handler 表未反汇编；不能把通用 CRC 表归因到 SPP 帧 |
| ③ 磁盘抓包 | 16 份 `.cfa` + event_record | 通道/UUID/channel 基线复核；通道归类；媒体流有无判定 | 抓取窗口内**未含** L2CAP Connect Req（PSM 映射不完整），无 RFCOMM 明文应用帧，无 A2DP/RTP 媒体流 |

---

## 2. 通道与连接基线（继承上一片段，本轮复核）

| 项 | 采用值 | 证据 |
|---|---|---|
| 现场生效私有 UUID | `00000837-d102-11e1-9b23-00025b00a5a5`（GAIA_NEO） | APK `UUIDServices.<clinit>`；固件六版 NEO 记录；event_record type44 共 81 条全部 NEO |
| 现场 RFCOMM channel | 11、12 | event_record type44/45 字段 `channel=11/12`；调用方 `com.android.vivo.tws.vivotws`(+`:ui`)、`com.oplus.wirelesssettings`、`com.Fusion.Btremix`、`com.android.bluetooth` |
| 备用/历史 UUID | GAIA `00001107-D102-11E1-9B23-00025B00A5A5`；NEO_COMPATIBLE `a5a5005b-0200-239b-e111-02d137080000`（字节序反转）；SPEAKER_ID `8486eb05-d102-11e1-9b23-00025b00a5a5`；标准 SPP `00001101-…` | APK `UUIDServices` 注册表 |
| 固件 SDP 静态 channel 字段 | NEO 记录静态值=1；运行时 DLCI 与现场 ch11/12 的对应**未决** | `evidence\sdp_neighborhood.txt`：`19 00 03 08 01` |

---

## 3. 成帧路径总览（APK 侧字节码实证）

APK 内并存**四层**对象：两个 GAIA 报文头（v1/v2、v3）、一个 legacy 流封装头、一个 VSCP 私有帧头。GAIA 报文本体不含长度/magic，长度由 RFCOMM 消息边界给出；封装头/VSCP 头自带长度。

| 路径 | 构造类（混淆名） | 解析类 | 用途 |
|---|---|---|---|
| A. GAIA v1/v2 报文 | `Ljc/a;`、`Lpf/a;` | `Lpf/a;-><init>([B)`、工厂 `Lof/b;` | 旧版命令/通知/响应/错误 |
| B. GAIA v3 报文 | `Lqf/d;`（基类 `Lnf/a;`），命令描述 `Lqf/c;` | `Lqf/c;-><init>(I)` + `Lqf/d;` | 新版命令，打包命令字 |
| C. Legacy 流封装 | `Ln7/k;->b(J [B)[B` | `Lof/b;->m0([B)`（GaiaStreamAnalyser） | 带 marker/version/flag/长度的流式封装，内部承载 A/B 报文 |
| D. VSCP 私有帧 | `Lbf/h;->n([B)[B`（VscpFormatter） | `Lsf/d;->m0([B)`（VscpStreamAnalyser） | 平行于 GAIA 的私有成帧器，支持分片重组 |

### 3.1 路径 A：GAIA v1/v2 报文头（4 字节定长头）

| 偏移 | 宽度 | 字段 | 端序 | 证据（APK 类·方法） |
|---|---|---|---|---|
| 0 | u16 | vendor ID | **大端** | `Ljc/a;-><init>([B)`：`qi/a.A(0,[B])` 读 u16；`Ljc/a;->a()[B`：`qi/a.O(0,vendor,v1)` 写 u16 BE |
| 2 | u16 | command ID；**bit15 = error/状态位**，命令体 = 值 `& 0x7FFF` | 大端 | `Ljc/a;-><init>([B)`：`qi/a.A(2,[B])`，`0x8000` 掩码取状态；`Ljc/a;->a()[B`：命令写 u16 BE，error 时 OR `0x8000` |
| 4 | 变长 | payload（命令参数） | — | `[B` 切片 `[4:]` |
| — | — | **无独立长度字段、无 magic、无 seq/ack**；报文边界由 RFCOMM 消息给出 | — | 构造数组长度 = 4 + payload 长度（`Ljc/a;->a()[B`） |

### 3.2 路径 B：GAIA v3 报文头（4 字节定长头）

| 偏移 | 宽度 | 字段 | 端序 | 证据 |
|---|---|---|---|---|
| 0 | u16 | vendor/feature ID | **大端** | `Lnf/a;->a()[B`：`fs/b.D(0, this.a(), v1)`（D = u16 BE 写） |
| 2 | u16 | packed command word | **大端** | `Lnf/a;->a()[B`：`fs/b.D(2, this.j(), v1)` |
| 4 | 变长 | payload | — | `d()[B` 拷贝到偏移 4 |

命令字 `w` 位域（`Lqf/c;` 构造/解析对称）：

| 位段 | 掩码 | 字段 | 取值宽度 |
|---|---|---|---|
| 15..9 | `0xFE00` | feature/vendor 子域 `a = (w & 0xFE00) >> 9` | 7 bit |
| 8..7 | `0x0180` | packet type `b = (w & 0x0180) >> 7`（枚举 `V3PacketType`） | 2 bit |
| 6..0 | `0x007F` | command `c = w & 0x007F` | 7 bit |

组装：`w = a<<9 | type<<7 | c`（`Lqf/c;-><init>(I V3PacketType I)`）。

### 3.3 路径 C：Legacy 流封装头（`Ln7/k;` 构造 / `Lof/b;` 解析）

| 偏移 | 宽度 | 字段 | 端序 / 取值 | 证据 |
|---|---|---|---|---|
| 0 | u8 | 同步字 **magic = `0xFF`** | 固定 | `Ln7/k;->b`：`aput-byte v3(-1), v1, v2`；解析 `Lof/b;->m0`：首字节不等于 `-1` 即丢弃 |
| 1 | u8 | 协议版本 | 构造 `long-to-int v8` 写入；解析状态机第二态 | `Ln7/k;->b`；`Lof/b;` 状态 1 |
| 2 | u8 | Flag 位掩码 | bit0 `CHECKSUM=1`；bit1 `LENGTH_EXTENSION=2` | `Flag.buildValue(hasChecksum, lengthExtension)`；`Flag.CHECKSUM` mask=1、`Flag.LENGTH_EXTENSION` mask=2 |
| 3 | u8 或 u16 BE | payload 长度 | 无扩展：偏移 3 单字节；置 LENGTH_EXT：偏移 3..4 **u16 大端** | `fs/b.F`（u8）/`fs/b.D`（u16 BE）；解析按 Flag 分支 `fs/b.n(I,[B])` |
| 长度之后 | 变长 | 内部 GAIA 报文（路径 A/B） | — | 解析工厂从内层偏移 0/2 再读 vendor/packed |
| 帧尾 | u8（可选） | checksum 字节 | 仅 CHECKSUM 位置位时追加 1 字节；**已实证 = 校验字节之前整帧逐字节 XOR（含 0xFF 同步字）** | `Lof/b;` 总长度 = payload + 4 + checksum + ext；真机 `305 → d4`、`306 → d7`（`04_gaia_spp/GAIA_OPCODES.md` §2.2） |

> 长度字段含义：封装头给出的是**内部报文 payload 长度**（`getPayloadLength`），不含封装头与尾部 checksum；长度上限 254（非扩展）/ 255 触发扩展；version ≤3 不支持长度扩展（`Ln7/k;->b` 分支）。

### 3.4 路径 D：VSCP 私有帧（`Lbf/h;` 构造 / `Lsf/d;` 解析）

| 偏移 | 宽度 | 字段 | 端序 | 证据 |
|---|---|---|---|---|
| 0 | u8 | 同步字 **magic = `0x21`（33）** | 固定 | `Lbf/h;->n`：`aput-byte 0x21`；`Lsf/d;->m0`：首字节 ≠ 33 报 `frame is start, but value isn't 0x21` |
| 1..2 | u16 BE | 帧载荷长度 `a` | 大端 | 构造 `fs/b.f(len,1,v4)`（f = u16 BE 写）；解析状态 1/2 拼 `(hi<<8)\|lo` |
| 3..4 | u16 BE | 分片/重组字段 B（构造侧写 0） | 大端 | 解析状态 3/4 拼 u16；`Lbf/h;->n` 偏移 3 写 0 |
| 5..6 | u16 BE | 分片/重组字段 C（构造侧写 0） | 大端 | 解析状态 5/6 拼 u16；`Lbf/h;->n` 偏移 5 写 0 |
| 7 | 变长 | payload | — | `System.arraycopy(src,2, dst,7,len)` |

分片重组：解析侧按字段 C 聚合同一帧的多个分片，累计分片数等于字段 A（frameCount）后拼接内层 `Lsf/b;` 交付；未达计数则缓存等待（`Lsf/d;->m0` 的 HashMap + 计数判断）。

---

## 4. 字段逐项定档（对照主文档 L549–L555、L575–L583）

| # | 字段 | 结论（采用值） | 证据 ① APK | 证据 ② 固件 | 证据 ③ 抓包 | 未决部分 |
|---|---|---|---|---|---|---|
| 1 | 帧头 magic | **封装头 `0xFF`**（legacy stream）；**VSCP `0x21`**；GAIA v1/v2、v3 报文**无 magic** | `Ln7/k;` 字节 `-1`；`Lbf/h;->n` 字节 33；`Lsf/d` 校验 33 | 固件未定位到独立 magic 常量区 | 抓包窗口未出现可对齐的明文私有帧 | 两 magic 在 channel 11/12 上各自归属哪条通道，无样本确认 |
| 2 | 长度字段 | v1/v2、v3 报文**无长度字段**（RFCOMM 边界给长）；legacy 封装：u8 或 u16 BE（Flag 控制）；VSCP：u16 BE @1..2 | `Ln7/k;->b`；`Lbf/h;->n`；`fs/b.F/D/f` 端序辅助类 | — | — | legacy 封装非扩展头固定字节数（4 还是 8）仅由数组长度推算，无明文帧核对 |
| 3 | 大小端 | 所有多字节整数字段均为**大端**（u16 BE `D`/`f`/`O`/`n`；u64 BE `E`） | `Lfs/b;->D/f/O/n/E` 字节序实现（helper_class_dump） | — | — | — |
| 4 | opcode 位移与宽度 | v1/v2：command u16 @2，7bit 命令 + bit15 状态；v3：packed u16 @2，命令 7bit @0..6、type 2bit @7..8、feature 7bit @9..15 | `Ljc/a;`；`Lqf/c;` 位掩码 | 固件分发串 `cmd:%d cmd_param:%d`（3Pro3.9.7 @0x2FCD34），数值表未反汇编 | 无明文帧 | v3 feature 子域与 v1/v2 vendor ID 是否同一编号空间，未证实 |
| 5 | seq / ack | **报文头无请求序号/应答序号字段**；请求-应答配对在插件队列层（超时 30000ms），不在帧头 | `Lic/a;->i` 发送队列 + `timeout=30000`；VSCP 字段 B/C 为分片计数/标识，非 seq/ack | — | — | VSCP 字段 B/C 在多分片之外是否承载会话序号，未证实 |
| 6 | TLV 还是定长 | 已构造报文均为**定长头 + 定长/裸 payload**；builder 未见通用 TLV tag 封装；payload 内部结构按命令定长 | `Ljc/a;->a()[B`、`Lnf/a;->a()[B` 直接 arraycopy | — | — | 各命令 payload 是否含 TLV 子结构，逐命令未解码 |
| 7 | CRC / 校验 | **已实证**：legacy 封装 `Flag.CHECKSUM=1` 时帧尾 1 字节 = 此前整帧逐字节 XOR（含 `0xFF`）；flag=0 则无校验字节 | `Flag.CHECKSUM=1`；`Lof/b;` 按标志预留尾字节 | 真机 34 候选爆破：仅 xor8-all 命中；错校验 → 耳机立刻断 RFCOMM；`305 → d4`、`306 → d7` | 已闭环 |
| 8 | 加密 / 鉴权 | 独立安全通道 `bj.a`（ECDH secp256r1 → AES/GCM，tag 128bit，16B IV，AAD，CRC32 10B 前缀）；**外层 version=4 实测不被拒绝也不触发握手，回普通 v3 响应；日常控制面为明文** | `Lbj/a;->n`、`aesRandomKeyEncrypt/Decrypt`；硬编码 65B 公钥 `041d0ea0…`；`buildProtocolPackageV4` | — | 真机 `ff040000001b0131` → 52ms 回 `ff030001001b813100` | V4 应用层安全握手真实触发条件未完全展开（不影响控制面） |
| 9 | 压缩 | 报文 builder 未见压缩调用；payload 是否压缩未决 | — | 固件业务段未压缩（见 D 任务） | — | — |

---

## 5. 命令 opcode 表（APK 构造站点实证）

> 下列数值来自构造报文时紧邻的 `const/16` 常量与相邻日志/类名。**仅列站点可对齐到功能的条目**；站点语义弱的标注"未定性"。vendor 字段除注明外均为 **27（0x1B）**，走 v1/v2 路径。

### 5.1 已定位站点

| cmd dec | cmd hex | vendor | 功能 / 相邻字符串 | APK 类·方法 | 证据等级 |
|---|---|---|---|---|---|
| 305 | `0x131` | 27 | **手势设置**：长按 `[5,left,right]`、三击 `[6,left,right]`、头戴 `[7,4B]`（降噪是 304、空间音频是 313） | `EarbudSettingsFetcher->fetchEarbudsSettingsFromCommand` + `handleEarbudResponse→receiveLongPressACK` | 确凿(字节码+真机) |
| 308 | `0x134` | 27 | setAsyncCallNoiseReductionState（通话降噪） | `…VivoTwsStub->y0` | 确凿(站点) |
| 306 | `0x132` | 27 | startFitTest（佩戴贴合测试，**非**佩戴监测；响应/查询 562） | `EarbudSettingsFetcher->startFitTest` + `receiveFitTestACK` | 确凿(字节码+真机) |
| 304 | `0x130` | 27 | set_noise_mode（降噪/通透，payload `[noiseMode, reduceNoiseModel, transparentEffect(,4B)]`；状态 560） | `HomePresenter.g` + `receiveNoiseModelState` | 确凿(字节码+真机) |
| 313 | `0x139` | 27 | set_spatial_audio（新代 569） | `fetchEarbudsSettingsFromCommand` + `receiveSpatialAudioACK` | 确凿(字节码) |
| 379 | `0x17B` | 27 | setAmbientLightEffect（氛围灯） | `EarbudSettingsFetcher->setAmbientLightEffect` | 确凿(站点) |
| 324 | `0x144` | 27 | 耳温 handleResponse | `EarTemperatureManager->handleResponse` | 确凿(响应) |
| 578 | `0x242` | 27 | getReminderTemperature（耳温提醒）；真机回复 `00 00 00 00 0e ba` | `EarTemperatureManager->getReminderTemperature` | 确凿(站点+真机) |
| 370 | `0x172` | 27 | ISoundRecord sendRecordState；EarbudEventHandler function 结果（空载荷无即时响应） | `ISoundRecord->w`、`EarbudEventHandler->f` | 确凿(站点) |
| 280 | `0x118` | 27 | 音效 AudioEffectAck（旧文档"个性化主题"弱站点；新代 536） | `fetchEarbudsSettingsFromCommand` + `receiveAudioEffectAck` | 确凿(字节码) |
| 272 | `0x110` | 27 | switchAOV | `…c->g(Z)` | 弱(站点) |
| 336 | `0x150` | 27 | set_touch_operation_button（触控按键，payload `[a,b]`） | `fetchEarbudsSettingsFromCommand` + `receiveQuickTouchButtonACK` | 确凿(字节码+真机) |
| 307 | `0x133` | 27 | UiBlockerController.run（功能名未对齐） | `…l->run` | 未定性 |
| 561 | `0x231` | 27 | **手势状态查询/通知**（payload[1]=type 5/6/7；真机回显 + `eb 05`） | `handleEarbudResponse→receiveLongPressACK` + 真机 | 确凿(真机) |
| 560 | `0x230` | 27 | **降噪/通透状态**（真机回 `00 01 03 01`） | `handleEarbudResponse→receiveNoiseModelState` + 真机 | 确凿(真机) |
| 562 | `0x232` | 27 | **贴合测试状态**（真机回 `00 03 00 00 00`） | `handleEarbudResponse→receiveFitTestACK` + 真机 | 确凿(真机) |
| 311 | `0x137` | 27 | FastLearningServer | `FastLearningServer->handleCommand` | 弱(站点) |
| 312 | `0x138` | 27 | FastLearningServer | `FastLearningServer->handleCommand` | 弱(站点) |
| 4100 | `0x1004` | 27 | IVOR cancel | `…a->h(I)V` | 弱(站点) |
| V3 | vendor 6 / cmd 1 | 6 | 升级结束（UpgradeHelper onUpgradeEnd） | `…b->D(…)` | 确凿(站点) |
| V3 | vendor 6 / cmd 0 | 6 | enableUpgradeMode | `…b->w()V` | 确凿(站点) |
| V3 | vendor 29（`0x1D`） | 29 | quickstart 通道 | `…b->g(II[B)Lqf/a;` | 弱(站点) |

### 5.2 九类用户功能定位状态

| 功能 | 路由（已证实） | 私有 opcode（2026-12-16 字节码+真机修订） | 判定 |
|---|---|---|---|
| 电量 | HFP `+BIEV` 耳包→UI 广播；TWS 3 Pro 无 BAS(180F)，不走 GATT | **无 GAIA 命令号** | 实测确认仅 HFP `AT+BIEV` |
| ANC / 通透 | 私有 RFCOMM | **304**（noise/通透，状态 560）；ANC 268/524；通话降噪 308 | `set_noise_mode` payload `[noiseMode, reduceNoiseModel, transparentEffect(,4B)]`；真机 560→`00 01 03 01` |
| EQ / 音效 | 私有 RFCOMM | **280/536** AudioEffect；318/574 PreviewEffect；350/606 抗风噪；569/313 空间音频；572 人声 | 已解出 |
| 低延迟游戏 | 私有 RFCOMM | **337 / 593** | 已解出 |
| 双设备 | 私有 RFCOMM + VIPC `set_dual_connection_enable`；响应号 330/332/333/585/607/608；TWS4 有 `AT+VIVOMULTIPOINT` | 请求走 VIPC，结果走 GAIA 响应 | 保留 |
| 编码 / 音质 | 私有 RFCOMM + VIPC `setCodecIndexToEarbud` | **343/599**（HqCodecIndex）、600/604 | 已解出 |
| 查找耳机 | 栈侧 `IConnApiService$ServiceId.FIND_EARPHONE` | **无 GAIA 号** | 走 ServiceId |
| 佩戴检测 | HFP `+VLWEAR=1` + VIPC `set_wear_monitor` | 306/562 为贴合测试，非佩戴监测 | 保留 |
| 音量 | HFP/AVRCP + 私有 RFCOMM | **262 / 518**（VolumeAdjust）、258-261/514-517 一组（双击/耳返/麦克风/AOV） | 已解出 |

> OTA 传输层 opcode（`TransferOpCode`）属固件升级通道，非上表控制命令：SESSION_REQ=0/RESP=0x81、SYNC_REQ=1/RESP=0x82、START_TRANSFER_REQ=2/RESP=0x83、TRANSFER_DATA=3/SAVED=0x84、VALIDATION_REQ=4/RESP=0x85、ABORT_REQ=5/RESP=0x86（响应=请求+0x80 为推断配对）。

---

## 6. 磁盘抓包解析结果（L2CAP → RFCOMM → 应用层）

### 6.1 解析方法（重写后）

1. btsnoop 头 16B；记录 `orig_len/incl_len/flags/drops(u32) + ts(u64)`；`flags&1`=RX。
2. ACL：`handle(u16 LE)/dlen(u16 LE)`，L2CAP `clen(u16 LE)/cid(u16 LE)`，按 CID 归类重组。
3. Signaling（CID 0x0001）：Connect Req `0x02`（dest/src/PSM，LE）、Rsp `0x03`、Config `0x04/05`、Disconnect `0x06/07`，建立 CID↔PSM 映射。
4. RFCOMM：按 `DLCI=(channel<<1)|dir` 试解；AVDTP/AVCTP 按首字节与第二字节 `0x11` 启发归类；RTP 探测：版本 2、PT 96–103、12B 头。

### 6.2 通道归类表（16 份文件；top 5 CID）

> 说明：CID 0x0001 为 L2CAP signaling；表内启发式把部分信令载荷误标为 AVCTP/AVDTP，归类以协议族为准，**不计作媒体流证据**。

| 文件（时间戳） | CID 分布（包数/字节 · 归类） |
|---|---|
| 20261213_173935 | 0x1 1194p/19210B 信令控制；0x52 233p/1936B AVCTP；0x1212 172p/1805B AVCTP；0x6a 29p/1234B SDP；0x40 28p/1155B 控制 |
| 20261213_195517 | 0x1 111p/1184B；0x2141 44p/652B AVCTP；0x41 64p/536B AVCTP；0x2349 6p/254B SDP；0x4a 5p/213B |
| 20261213_195545 | 0x1 102p/1088B；0x2441 48p/719B AVCTP；0x41 69p/575B AVCTP；0x43 7p/279B；0x2649 6p/254B SDP |
| 20261213_195952 | 0x1 107p/1152B；0x2741 56p/859B AVCTP；0x41 76p/624B AVCTP；0x2983 6p/254B SDP；0x4c 5p/213B |
| 20261213_201813 | 0x1 153p/1624B；0x44 22p/955B SDP；0x6c6 55p/760B AVCTP；0x46 79p/662B AVCTP；0x640 22p/478B |
| 20261213_201936 | 0x1 111p/1184B；0xa01 46p/674B AVCTP；0x41 68p/580B AVCTP；0xc4a 6p/254B SDP；0x47 5p/213B |
| 20261213_202345 | 0x40 22p/955B SDP；0x1 84p/896B；0xd40 44p/668B AVCTP；0x42 67p/588B AVCTP；0xcc0 22p/478B |
| 20261213_202436 | 0x1 251p/2670B；0xfc1 39p/635B AVCTP；0x41 57p/475B AVCTP；0x11c9 6p/254B SDP；0x1599 6p/254B SDP |
| 20261213_203612 | 0x1 152p/1612B；0x45 22p/955B SDP；0x1547 51p/725B AVCTP；0x47 75p/642B AVCTP；0x14c5 22p/478B |
| 20261213_203654 | 0x1 169p/1784B；0x1841 39p/635B AVCTP；0x41 57p/475B AVCTP；0x1a8b 6p/254B SDP；0x4c 5p/213B |
| 20261213_204539 | 0x1 122p/1296B；0x43 22p/955B SDP；0x1ecd 50p/716B AVDTP-signaling；0x4d 49p/695B AVDTP-signaling；0x1d00 46p/680B AVCTP |
| 20261213_204644 | 0x1 348p/4349B；0x1fc1 47p/703B AVCTP；0x2821 43p/683B AVCTP；0x41 67p/551B AVCTP；0x61 62p/531B AVCTP |
| 20261213_220107 | 0x1 146p/1534B；0x2e8e 6p/254B SDP；0x46 5p/213B SDP；0x48 5p/213B SDP；0x4e 6p/200B |
| 20261213_220210（优先） | 0x1 1052p/11034B；0x3a02 42p/652B AVCTP；0x43 69p/612B AVCTP；0x56 13p/551B SDP；0x6c 22p/335B AVCTP |
| 20261214_143032 | 0x1 718p/7622B；0x6b 195p/1596B AVCTP；0x1443 145p/1567B AVCTP；0x58 25p/1067B SDP；0x359 58p/882B AVCTP |
| 20261214_151710（优先） | 0x1 760p/8082B；0x12c8 311p/4652B AVDTP-signaling；0x7a 163p/2867B AVDTP-signaling；0x75 102p/935B AVCTP；0x1180 67p/921B AVCTP |

### 6.3 关键判定

- **PSM 映射缺口**：窗口内 L2CAP Connect Req（code 0x02）未携带可解析的 PSM 字段（length=4，仅 dest/src），动态 CID 无法回溯到 PSM=3（RFCOMM）；既有结论一致——RFCOMM 会话在抓取开始前已建立。
- **RFCOMM 明文应用帧缺失**：全部 CID 载荷中未检出 DLCI=11/12 的 EIA-592 UIH 帧（`0xEF`）；SDP 记录可看到 NEO UUID，但私有命令的 RFCOMM 信息字节未出现在窗口内。
- **无媒体流**：16 份文件 RTP 探测命中数 = 0；H4 `0x03` SCO/eSCO 记录 = 0。AVDTP signaling 在 5 份文件中出现过 START/SUSPEND 配对（协商会话被拉起又挂起），但**所有 START→SUSPEND 窗口内均未出现媒体通道包**；窗口内 PDU 最大 ≤48B（SDP/AVCTP/AT 命令），全程最大非信令 PDU 为 138B 的 HFP AT `+CIND:` 行，无任何周期性音频帧。AVDTP media CID（0x0041/0x0042）无载荷。

### 6.4 真实 hex 样例（磁盘抓包，节选）

| 类别 | 文件 | CID | 载荷 hex |
|---|---|---|---|
| SDP（NEO UUID 服务搜索） | 20261213_173935 | 0x6cc2 | `06 00 00 00 1d 35 11 1c 00 00 08 37 d1 02 11 e1 9b 23 00 02 5b 00 a5 a5 03 f0 35 05 0a 00 00 ff ff 00` |
| SDP（属性响应，含 NEO） | 20261213_173935 | 0x42 | `07 00 00 00 2b 00 26 36 00 a2 36 00 4e 09 00 00 0a 00 01 00 34 09 00 01 35 11 1c 00 00 08 37 d1 02 11 e1 9b 23 00 02 5b 00 a5 a5 09 00 02 00 7f` |
| AVCTP 控制 | 20261213_173935 | 0x6d03 | `03 ef 15 83 11 16 f0 00 00 de 03 00 07 70` |
| AVCTP  browsing | 20261213_173935 | 0x6d03 | `03 ef 09 e3 05 5b 8d 70` |
| AVDTP signaling | 20261213_173935 | 0x49 | `10 11 0e 01 48 00 00 19 58 10 00 00 01 03` |
| AVDTP signaling（20261214_151710） | 20261214_151710 | 0x12c8 | `00 11 0e 03 48 00 00 19 58 31 00 00 05 0d 00 00` |

> 私有 GAIA/VSCP 明文帧：**本批抓包无样例**。上表均为标准蓝牙控制面协议帧。

---

## 7. aptX Adaptive 实测码率（清主文档 L337 缺口）

### 7.1 方法

重写解析器在 16 份 `.cfa` 内按下列步骤探测 AVDTP media 流：

1. 逐记录解 H4 类型：`0x02`=ACL、`0x03`=SCO/eSCO、`0x04`=HCI event、`0x01`=HCI command；ACL 内取 L2CAP `clen/cid`，按 CID 归集 PDU。
2. AVDTP signaling 解码：byte1 低 6 bit = opcode（0x07 START、0x09 SUSPEND、0x03 SET_CONFIG、0x06 OPEN 等），byte2 低 4 bit = stream label；统计每份文件 START/SUSPEND 次数与时间戳。
3. RTP 探测：在 L2CAP PDU 偏移 0/1/2/3 处找 RTP v2（`version=2`）、PT=96–103、12B（+CSRC×4）头；命中后按 CID 归集媒体包，取连续窗口统计包数、每包 RTP payload 字节、首末包 `ts_usec` 差，`bitrate = Σ(payload_bytes)×8 / Δt`，并记录 `seq` 步进与 RTP timestamp 步进。
4. 对每个 START→下一条 SUSPEND 的时间窗口单独复查：列出窗口内全部 ACL PDU 的大小分布，确认是否存在周期到达的音频包。

### 7.2 全量探测结果（16 份文件）

| 文件 | ACL 包 | SCO | RTP 命中 | START / SUSPEND | 全程最大 PDU |
|---|---|---|---|---|---|
| 20261213_173935 | 3096 | 0 | 0 | 18 / 16 | 138B（>20B 均为 SDP/AVCTP/AT，窗口内 ≤48B） |
| 20261213_195517 | 288 | 0 | 0 | 0 / 0 | 138B（HFP AT `+CIND`） |
| 20261213_195545 | 288 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_195952 | 307 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_201813 | 430 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_201936 | 291 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_202345 | 286 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_202436 | 500 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_203612 | 415 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_203654 | 358 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261213_204539 | 450 | 0 | 0 | 2 / 1 | 138B（窗口内 ≤18B） |
| 20261213_204644 | 826 | 0 | 0 | 2 / 2 | 138B（HFP AT，窗口内 ≤18B） |
| 20261213_220107 | 264 | 0 | 0 | 0 / 0 | ≤48B |
| 20261213_220210（优先） | 1922 | 0 | 0 | 0 / 0 | 138B（HFP AT） |
| 20261214_143032 | 1938 | 0 | 0 | 16 / 11 | 138B（>20B 均为 SDP/AVCTP/AT，窗口内 ≤48B） |
| 20261214_151710（优先） | 2521 | 0 | 0 | 40 / 40 | 138B（>20B 均为 SDP/AVCTP/AT，窗口内 ≤48B） |

> 优先文件逐一复查：`..._220210.cfa`（41383 记录）AVDTP 仅见 signaling，无 START；`..._151710.cfa` START/SUSPEND 信令各 40 条（命令与响应各计一次，配对会话约 20 段），逐窗口统计 ACL PDU 大小直方图，全部为 2–48B 的信令/AT 帧，**无周期音频包，RTP v2/PT96–103 命中 0，SCO/eSCO 0**。

### 7.3 码率采样表（按要求格式）

| 文件 | 时间区间 | 包数 | 总字节 | Δt(s) | 码率(kb/s) | RTP ts 步进 |
|---|---|---|---|---|---|---|
| 20261213_220210.cfa | 无媒体流 | 0 | 0 | — | 不可得 | — |
| 20261214_151710.cfa | 20 段 START→SUSPEND 窗口内 | 0 | 0 | — | 不可得 | — |
| 其余 14 份 `.cfa` | 无媒体流 | 0 | 0 | — | 不可得 | — |

- 无 RTP 包，故 **`seq` 步进、RTP timestamp 步进、每包帧数/采样率对应结构均无法从抓包反推**；表中不填推测值。
- 栈侧 dumpsys 记录 `codec=aptX-adaptive`，仅为**协商编码名**，不提供码率档位；固件状态键 `r_aptxa` 存在（D 任务），亦非码率实测值。

### 7.4 采用值

> **实测 aptX Adaptive 码率：未测得（N/A）。** 16 份磁盘抓包不含 A2DP/RTP 媒体流（START 信令虽有，但窗口内无媒体包，无 SCO/eSCO），无法从既有静态证据给出 kb/s 数值；不引用社区传闻档位（如 279/352/420/506/900 kb/s）作为本设备结论。要解出实测码率，需在播放音乐且媒体通道真正建立后重抓 btsnoop（属手机端操作，本轮约束下不执行）。

---

## 8. 风险与边界

### 8.1 Hook 属"按设备/按版本适配"（若后续按会话级临时方案接入）

- 类名/方法签名经混淆（`Ljc/a;`、`Lqf/d;`、`Ln7/k;` 等），App 版本升级后偏移与签名即失效；挂钩点必须能**整段禁用**，禁用后不影响其它功能。
- 建议挂钩优先级：`BluetoothSocket.getInputStream/getOutputStream`（最稳，拿原始字节流）→ `BluetoothSocket.connect` / `createRfcommSocketToServiceRecord`（取 UUID/channel）→ App 侧 `write/send/onDataReceived` → 报文构造类常量。
- 会话级载体（`app_process` 加载 dex / 临时 LSPosed 模块）测完即卸载删除；输出落地 `/data/local/tmp/spp_capture_*.log`，回滚判据：`pm list packages` 无残留、`/data/adb/modules` 无残留、`/data/local/tmp` 清理完毕。**本轮未实施以上任何一项。**

### 8.2 Root / Hook 也解决不了的部分

- 控制器与固件内部行为、耳机侧能力表；
- aptX Lossless 两端授权与 codec 协商、跨 SoC vendor 栈差异；
- 私有栈的加密鉴权握手、命令参数语义、分片重传策略。

> **hook 能拿到明文帧 ≠ 能复刻 vivo 私有栈的全部行为。** 拿到明文只能对齐线路格式；命令语义、状态机、授权与编码协商仍需逐命令验证，且单型号结论不能外推。

### 8.3 原六项未决的落实结果（2026-12-16）

1. legacy 封装头固定字节数与 checksum：**已定** —— 头 4 字节（0xFF/ver/flag/len）+ 内层 4B 起点，checksum = 校验字节前整帧 XOR（含 0xFF），§9.1。
2. VSCP 字段 B/C 非分片语义、payload TLV：VSCP 仍为静态推断，**本轮控制面全部走 legacy 封装，不依赖 VSCP**；payload 按命令定长（§9.2 全表）。
3. 九类功能私有 opcode：**已解出**（280/536 音效、337/593 低延迟、262/518 音量、343/599 编码、258–261/514–517 一组；电量/查找/佩戴走 HFP/ServiceId/VIPC 无 GAIA 号）。
4. 加密通道与日常控制帧关系：**已定** —— 外层 version=4 照常被接受并回 v3 响应，日常控制面明文，`bj.a` ECDH/AES-GCM 属应用层安全包，不阻塞控制面。
5. RFCOMM channel 映射：**已定** —— SDP 现场解析出 ch11/12，`BluetoothSocket(port=-1, uuid=NEO)` 直接连接成功；固件静态 SDP 的 1 是旧记录，不参与运行时。
6. aptX Adaptive 实测码率：见 `03_lossless/` 与主文档 §4（抓包给出 mCodecType=16, 44.1k/24bit/STEREO, specific3=8192, specific4=0x0A000000）。

---

## 9. 2026-12-16 真机实测修订（优先级高于上文静态推断）

### 9.1 帧与校验

- legacy 帧：`FF | ver | flag | len | vendor(2B BE) | word(2B BE) | payload | [xor8]`。
- `flag=0x01` 时校验字节 = `校验字节前整帧逐字节 XOR`（含 `0xFF`）；真机向量：305→`d4`、306→`d7`；flag=0 无校验字节。
- 反证：34 候选逐连接爆破仅 xor8-all 命中；错误校验字节 → 耳机立刻 `Broken pipe` 断 RFCOMM。
- 耳机对 v1/v3/v4 请求统一回 `version=3, flag=0, word|0x8000`；`ff040000001b0131` 52ms 回 `ff030001001b813100`，不断链、无加密握手。

### 9.2 命令语义全表

见本文件 §5.1/§5.2（已修订）与 `04_gaia_spp/GAIA_OPCODES.md` §3：细分发 `handleEarbudResponse` 的约 60 个命令号 → 处理函数；`fetchEarbudsSettingsFromCommand` 命令字符串→号；304/305/313 正确 payload 结构；旧代与新代 +0x100 并行规律（267↔523、268↔524、280↔536、288↔544、313↔569、336↔592 系、337↔593、338↔594、339↔595、343↔599、350↔606、364↔620…）。

### 9.3 真机只读扫描结果（34 命令有回包）

- 539 → `00 08 "DPD2206A" 07 "QCC5171"`；533 → `00 "301DA702HK00000"+00×5`；527 → `00 a4:90:ce:1d:fd:2a`；521 → `00 791987791987 41 9e 05 02`；529/530 → `000102030405...`。
- 560 → `00 01 03 01`（noise=1, reduceModel=3, transparent=1）；561：`05→00 05 eb 05`、`06→00 06 eb 05`、`07→00 01`、`00→00 00 03 05`、空→`00 00 fc fc`；562 → `00 03 00 00 00`；572 → `00`+27×00；578 → `00 00 00 00 0e ba`；592 → `00 07 06`；569 → `00 00 00`；544/564/536/544 → `00 00` 等。
- 无响应（250ms）：639/637/633/632/627/617/622/621/620/610/606/604/600/599/598/595/594/593 与 370/379/4100（空载荷）。
- 主动通知：建链即推 `1289* 00`(0x0509)，0.7–1.6s 后推 `4101`(`01 00`)；561 序列期间见两帧 `562* 00 02 01 01 00`。
- vendor=10：647→`01`；768/769/770→`00 03 03 01`。

### 9.4 探针运行方式（root app_process，实测可用）

```bash
adb shell 'su -c "rm -f /data/local/tmp/gaia_probe.log; am force-stop com.android.vivo.tws.vivotws"'
adb shell 'su -c "CLASSPATH=/data/local/tmp/gaia_probe.dex timeout -k 2 60 app_process /data/local/tmp com.vivo.port.gaia.GaiaProbe a4:90:ce:1d:cd:af file /data/local/tmp/gaia_frames.txt"'
```

机制：`Looper.prepareMainLooper()` → `ServiceManager.getService("bluetooth_manager")` → 反射 `BluetoothAdapter(IBluetoothManager,null)` → 反射 `getBluetoothService()` → `getRemoteDevice("A4:90:CE:1D:CD:AF")`(大写) → 反射 `BluetoothSocket(adapter, device, 1, true, true, -1, ParcelUuid(00000837-d102-11e1-9b23-00025b00a5a5))` → `connect()`。本轮只发只读查询与空载荷探针，未改动耳机设置。
