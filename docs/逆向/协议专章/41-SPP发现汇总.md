# vivo / iQOO 耳机私有 SPP(RFCOMM) 控制协议逆向 — 阶段结论

- 研究对象：OnePlus 13（ColorOS 17 / Android 17 / KernelSU root）+ `vivo TWS 3 Pro`（QCC5171，末位 `CD:AF`）；对照样本为 vivo X200U 镜像与六版耳机固件。
- 性质：**只读研究**。未改业务数据、未刷机、未写设备分区；本地解压/反编译/解析已落盘文件。
- 证据根目录：`原始取证\vivo_port_research\part_spp\evidence\`；抓包：`...\part_spp\captures\cached_hci\`；脚本：`...\part_spp\tools\`。
- 结论分级：**已证实** = 有静态二进制/反编译或现场日志直接证据；**推断** = 由类名/枚举/字符串合理外推，未逐字节验证；**未知** = 现有材料无法确认，不填值。
- 通用性提醒：本报告中"通道/UUID/枚举"结论来自 TWS 3 Pro 与 App 9.2.41.6 这一组合；**不同型号、不同固件版本的 SPP 指令集很可能不同，不能假设一套协议通吃**（见 F 节）。

---

## 0. 一页结论（摘要）

1. **私有 SPP/RFCOMM 在 ColorOS 机上确实被建立**：现场 81 条栈侧 SPP 连接记录，全部走同一私有 UUID `00000837-d102-11e1-9b23-00025b00a5a5`（GAIA_NEO），RFCOMM channel 11 与 12 两条逻辑链路；调用方含 vivoTwsApp（含 `:ui` 进程）、`com.oplus.wirelesssettings`、模块桥 `com.Fusion.Btremix`、`com.android.bluetooth`。【已证实，证据 `evidence/spp_event_records.txt`】
2. **传输层是 BR/EDR RFCOMM，不是 BLE L2CAP CO/CB**：BLE 侧只保留 GATT 1844/184E/1850/1853/184F 特征通道；GAIA/VSCP 控制与 OTA 数据走 BR/EDR 上的 RFCOMM。【已证实】
3. **App 内置两套并行报文栈**：QTI GAIA（v1/v2、v3）与 vivo 自定义 VSCP；两者都用同一套报文类型枚举 `COMMAND=0 / NOTIFICATION=1 / RESPONSE=2 / ERROR=3`。【已证实，枚举值见 `evidence/protocol_classes_dump.txt`】
4. **可静态还原的只有"候选协议骨架"**：UUID 注册表、Transport 四态、报文类型、GAIA RFCOMM 标志位（CHECKSUM / LENGTH_EXTENSION）、OTA 传输层 opcode 表；**帧头 magic、长度字段宽度与字节序、seq/ack、校验算法、加密/鉴权、命令 opcode 数值均未解码**。
5. **社区流传的 "SPP 0x8207" 在六版固件与桥接 APK 中均无字符串/常量级证据**：命中的 `8207` 全是哈希/行号噪声；它更可能是协商出来的二进制值或被误读的 channel/PSM，本次不采纳为协议常量。【已证伪为字符串常量】
6. **OTA 传输层 opcode 已部分定位**：`TransferOpCode` 请求 0–5、响应 0x81–0x86（SESSION / SYNC / START_TRANSFER / TRANSFER_DATA / DATA_SAVED / VALIDATION / ABORT）；这是数据搬运层，不等于耳机控制命令表。【已证实，枚举配对为推断】
7. **HCI cfa 抓到了通道建立与 SDP UUID，但本环境 dissector 未能稳定还原 channel 11/12 的应用明文帧**（L2CAP Connect Req 未落在抓取窗口，动态 CID 未映射到 PSM）；明文帧需进程内 hook 或完整 HCI 协议栈解析。
8. **全量包不能在 PC 上跑出 OriginOS 原生蓝牙环境**：只能做静态抽取；PC 真实蓝牙适配器可做 SPP 仿真验证候选帧；Android 模拟器（rootcanal 虚拟 HCI）拿不到真实私有栈行为；完整原生时序仍需 vivo 原机或真实控制器。详见第 6 节。
9. **可回滚、可验证，但不是无缺陷，也不是无条件原生等价**；hook 能拿到明文帧 ≠ 能复刻 vivo 私有栈的全部行为；PC SPP 仿真能验证的只是"候选帧是否被耳机接受"，不能证明这就是 vivo 私有栈的全部行为。

---

## A. 传输层（SPP / RFCOMM / UUID / 分工）

### A.1 已证实

| 项 | 结论 | 证据位置 |
|---|---|---|
| 链路类型 | BR/EDR RFCOMM（SPP 风格 socket），非 LE L2CAP CoC/CB | `evidence/spp_event_records.txt`（type44 `socket_type`、RFCOMM channel）；`evidence/dumpsys_rfcomm_at_snippets.txt`（`ROLE_CONNECTION/LISTEN RFCOMM`） |
| 私有服务 UUID（现场生效） | `00000837-d102-11e1-9b23-00025b00a5a5`（GAIA_NEO） | 同上；16 个 cfa 二进制均检出该 UUID 字节（`evidence/scans/`） |
| RFCOMM channel | 现场观察到 **channel 11 与 channel 12** 两条；连接前阶段 channel=-1（经 SDP 解析） | `evidence/spp_event_records.txt`；dumpsys `STATE_CONNECTED ... 11/12 RFCOMM` |
| 本机监听 | channel 12 存在 `STATE_LISTENING / ROLE_LISTEN`（栈侧 SPP 服务端 accept） | dumpsys RFCOMM 状态片段 |
| App UUID 注册表 | `UUIDServices` 枚举 5 项，见下表 | `evidence/protocol_classes_dump.txt` → `UUIDServices.<clinit>` |
| 栈侧 SPP 管理类 | `com.android.bluetooth.vivo.btvcd.BtVcdSpp`（accept/bindListen/connect/initBluetoothSocket/reportSppData/saveSppData）、`BtVcdRfc` | `part_vivo_stack_java/evidence/11_vivo_bt_classes.txt` |

**App 侧 UUID 注册表（反编译 `<clinit>` 常量，已证实）：**

| 枚举名 | UUID | 性质 |
|---|---|---|
| SPP | `00001101-0000-1000-8000-00805F9B34FB` | 标准 SPP UUID；现场未观察到用它连接 |
| GAIA | `00001107-D102-11E1-9B23-00025B00A5A5` | vivo 自定义 128-bit（非标准基数） |
| GAIA_NEO | `00000837-D102-11E1-9B23-00025B00A5A5` | **现场生效**的私有 UUID |
| GAIA_NEO_COMPATIBLE | `a5a5005b-0200-239b-e111-02d137080000` | GAIA_NEO 的字节序反转变体（兼容旧解析） |
| VIVO_SPEAKER_ID | `8486eb05-d102-11e1-9b23-00025b00a5a5` | 音箱/外设标识类 UUID |

**耳机 BR/EDR 上报的其它 UUID（dumpsys，已证实存在；角色未逐一解码）：**
`0000110b`、`0000110e`、`0000111e`（标准音频/HFP/HSP 类）；`0000eb05/0000eb06/0000eb07-d102-...`、`8486eb04-d102-...`。App 过滤器里还出现短基数变体 `00000837-0000-1000-8000-00805f9b34fb`、`00008486-...` 以及 `00003333/6667/3331/8881-...`，后四者用途未定位。

### A.2 推断

- **channel 11 / 12 分别对应 GAIA 栈与 VSCP 栈**：App 内同时存在 `com.vivo.conn.protocol.gaia.*` 与 `com.vivo.conn.protocol.vscp.*` 两套格式化/解析器；两条 RFCOMM 连接很可能各挂一套。**但哪条 channel 对哪套协议，静态与事件记录都不能判定**，需按 channel 抓明文帧对齐。
- `Transport` 四态（`GAIA_TRANSPORT_LEGACY=0`、`GAIA_TRANSPORT_DEFAULT=1`、`GAIA_MAIN_NEO=2`、`GAIA_MAIN_NEO_COMPATIBLE=3`）按耳机能力列表 `getGaiaTransport(List)` 选择通道与 UUID 变体，属于"协商/适配"层。证据：`protocol_classes_dump.txt → Transport`。

### A.3 未知（本次未确认）

- RFCOMM channel 是耳机 SDP 记录里**固定写死**，还是每次协商；SDP Attribute 0x0004（ProtocolDescriptorList）中的 channel 字段未完整解析。
- 是否存在第二条私有 L2CAP 信道（非 RFCOMM）承载高速 OTA；现场只观察到 RFCOMM。
- GAIA 自定义 UUID 与"标准 QTI GAIA UUID"的精确分界：QTI gaiaclient 核心被 vivo 裁剪/重打包，`00001107/0837/eb05..07/8486eb04` 均为 vivo 自定义基数 `d102-11e1-9b23-00025b00a5a5`。

### A.4 与 GATT 通道的分工（已证实部分 + 推断）

| 链路 | 承载内容 | 依据 |
|---|---|---|
| BLE GATT（1844/184E/1850/1853/184F） | BLE 侧特征读写/notify，能力发现、部分状态上报 | 既有 `findings_csis.md` / gatt 事件记录；TWS 3 Pro 无 1846(CSIS)、无 180F(BAS) |
| BR/EDR RFCOMM（私有 UUID 0837） | GAIA/VSCP 控制命令、双设备/编码/ANC 等指令、OTA 数据搬运 | 本报告 A.1；`TransferOpCode` 传输层 |
| BR/EDR HFP RFCOMM | 通话态 + `AT+BIEV` 电量/状态 + 私有 AT（如 `+VLWEAR` 佩戴） | dumpsys STACK_EVENT；part_firmware AT 清单 |
| A2DP/AVRCP | 媒体播放、码流、音量 | 既有分析 |

---

## B. 帧结构

### B.1 已证实（枚举/标志位级）

- **报文类型枚举（GAIA v3 与 VSCP 同值）**：`COMMAND=0`、`NOTIFICATION=1`、`RESPONSE=2`、`ERROR=3`。证据：`protocol_classes_dump.txt` → `V3PacketType`、`vscp/PacketType`。
- **GAIA RFCOMM 标志位 `Flag`**：`CHECKSUM` 位 0（mask=1）、`LENGTH_EXTENSION` 位 1（mask=2）；`buildValue(boolean, boolean)` 合成标志字节。证据：`gaia/rfcomm/Flag`。
- **报文对象字段线索（字符串）**：`V1V2Packet{, vendor=...}`、`V3Packet{version=V3, vendor=...}`、`vendorId`、`commandID`、`checksum`、`checksumSupplier`、`hasChecksum`；存在 `VscpFormatter`、`VscpStreamAnalyser` 类。证据：part_vivo_app dex 字符串与 `protocol_classes_dump.txt`。

### B.2 推断

- GAIA v3 头大致为：版本 → vendorId → commandID → packetType → 长度 → payload → 可选 checksum；GAIA v1/v2 头更短（vendor/command/状态）。**字段宽度、大小端、长度是否含头均未反编译确认**。
- VSCP 是与 GAIA 平行的私有成帧器，可能有独立帧头；无样本帧无法描述。

### B.3 未知（未解码，禁止填值）

- 帧头 magic 字节/同步字；
- 长度字段：1 字节还是 2 字节、是否含帧头、大小端；
- opcode/cmd id 在头中的位移与宽度；是否有 seq/ack 字段；
- TLV 还是定长结构；payload 是否压缩；
- 分片/重组规则（传输层有 `OPCODE_CONTINUATION` 字样，但重组状态机未还原）。

---

## C. 校验与保护

| 项 | 状态 | 说明 / 证据 |
|---|---|---|
| 帧级 checksum 存在性 | **已证实（有标志位）** | `Flag.CHECKSUM` 位；报文对象有 `checksum/hasChecksum/checksumSupplier` |
| 帧校验算法 | **未知** | 未定位 CRC8/CRC16/求和的具体例程与多项式；固件字符串仅见泛化 `Crc/CRC` 字样 |
| OTA 包校验 | **已证实存在 MD5** | `md5Checksum is null or empty`、`getChecksum/setChecksum`；用于固件包完整性，不等于帧校验 |
| 帧加密（AES/异或） | **未知** | 静态未发现 AES/密钥相关常量；未证实加密，也未排除 |
| 签名 / 随机挑战 | **未知** | GAIA v1/v2 错误状态含 `NOT_AUTHENTICATED=3`、`AUTHENTICATING=5`，提示存在鉴权阶段；握手挑战/签名流程未还原 |
| 绑定后换密钥 | **未知** | 无线索；需抓鉴权阶段明文 |

**GAIA v1/v2 错误状态码（已证实枚举值）：** NO_STATUS=-2、UNKNOWN=-1、SUCCESS=1、COMMAND_NOT_SUPPORTED=2、NOT_AUTHENTICATED=3、INSUFFICIENT_RESOURCES=4、AUTHENTICATING=5、INVALID_PARAMETER=6、INCORRECT_STATE=7、IN_PROGRESS=8、(9)。证据：`protocol_classes_dump.txt` → `V1V2ErrorStatus`。

---

## D. 版本协商

- **推断**：存在协议/能力适配层。`Transport.getGaiaTransport(List)` 依据耳机上报能力选择 LEGACY/DEFAULT/NEO/NEO_COMPATIBLE；字符串含 `connBaseVersion`、`connectCenterVersion`、`kitVersion`、`expectedVersion`。
- **未知**：
  - 握手包格式与首包方向（手机→耳机 还是 耳机→手机）；
  - 协议版本字段的位置/宽度；
  - 能力位图定义（LC3 / aptX Lossless / 双设备 / 电量 / 空间音频 / 录音等各位含义）；
  - 协商失败的降级序列（NEO 回落 legacy？）。
- 现场旁证：App 同时保留 NEO 与 NEO_COMPATIBLE（字节序反转）两种 UUID 变体，说明历史上存在新旧解析兼容问题；但触发条件未知。

---

## E. 指令清单（功能 → 命令定位状态）

> App 层命令名来自 `part_vivo_app/evidence/10_vivo_command_keys.md` 与 dex 字符串；**数值 opcode 本次均未定位**，下表不编造十六进制值。

| 功能 | App / GAIA 侧命令名（已证实存在字符串） | 数值 opcode | 报文通道 | 备注 |
|---|---|---|---|---|
| 电量 | 耳包→UI 广播 `earbud_status_changed`、`vivo.action.TWS_BATTERY_LEVEL_CHANGED`；HFP `+BIEV` | **未定位** | HFP AT + 私有 RFCOMM | TWS 3 Pro 无 BAS(180F)，电量不走 GATT |
| ANC / 通透 | `set_anc_mode`、`set_noise_mode`、`set_listening_mode`；回调 `noise_control_changed`、`listening_mode_changed` | **未定位** | 私有 RFCOMM（GAIA/VSCP 待定） | 模式枚举值未提取 |
| EQ / 音效 | `set_audio_effect`；回调 `audio_effect_changed`；`set_spatial_audio` | **未定位** | 私有 RFCOMM | — |
| 低延迟游戏 | `set_low_latency_gaming`；回调 `low_latency_gaming_changed` | **未定位** | 私有 RFCOMM | App 内为手动开关，未见按场景自动切换（既有应用层结论） |
| 双设备 | `COMMAND_GET_DUAL_CONNECTION_ENABLE`、`COMMAND_SET_DUAL_CONNECTION_ENABLE`、`COMMAND_SET_DUAL_CONNECTION_DEVICES_STATE`、`COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT`、`GAIA_DUAL_LINK_REJECT`；`get/set_dual_connection_enable/devices` | **未定位** | 私有 RFCOMM | HFP 侧另有 `AT+VIVOMULTIPOINT`（固件字符串） |
| 编码 / 音质 | `setCodecIndexToEarbud`、`setPhoneLHDC`、`fetchHqCodecConfig/Index/CurrentCodec`、`get_hq_current_codec` | **未定位** | 私有 RFCOMM + 栈侧 getParameters | aptX Lossless / LC3 实际码率协商不在应用层 |
| OTA 固件升级 | 传输层 `TransferOpCode`（见下）；固件包 MD5 校验 | **传输层 opcode 已定位**；应用层命令 opcode 未定位 | 私有 RFCOMM（数据通道） | 见 E.1 |
| 查找耳机 | 功能类/字段存在：`FindEarphoneService`、`FindEarphoneType`、`getFindEarphone`、`findEarphone`、`FUN_ID_MAP_STATE_LOCATE`、`CELLID_LOCATE_REQ` | **未定位** | 私有 RFCOMM（推断） | "查找耳机"多为响铃/定位辅助；具体命令数值与 payload 未解码 |
| 佩戴检测 | `set_wear_monitor`；回调 `monitor_changed`、`ear_state_changed`；HFP `+VLWEAR = 1`（现场日志观察到） | **未定位** | HFP AT + 私有 RFCOMM | — |
| 音量 | `VOLUME_CHANGED` 事件；`set_volume_auto_adapt_switch` | **未定位** | HFP/AVRCP + 私有 RFCOMM | — |

### E.1 OTA 传输层 opcode（`TransferOpCode`，枚举已证实；请求/响应配对为推断）

| 请求 | code | 响应 | code |
|---|---|---|---|
| SESSION_REQ | 0 | SESSION_RESP | 129 (0x81) |
| SYNC_REQ | 1 | SYNC_RESP | 130 (0x82) |
| START_TRANSFER_REQ | 2 | TRANSFER_DATA_INFO_RESP | 131 (0x83) |
| TRANSFER_DATA | 3 | TRANSFER_DATA_SAVED | 132 (0x84) |
| VALIDATION_REQ | 4 | VALIDATION_RESP | 133 (0x85) |
| TRANSFER_ABORT_REQ | 5 | TRANSFER_ABORT_RESP | 134 (0x86) |

> 响应码 = 请求码 + 0x80 的规律来自 clinit 常量配对；若后续明文帧推翻该配对，以帧为准。

---

## F. 型号差异（为什么不能一套通吃）

### F.1 已证实的样本差异

| 固件文件 | 族 / SoC（既有研究标注） | 二进制 NEO UUID 0837 | `8486` 字符串 |
|---|---|---|---|
| 2.12.2.bin | 旧族（QCC3071 待核） | 命中 `0x2b4d46` | 1 处 |
| 2.12.6.bin | 旧族 | 命中 `0x2b5d12` | 1 处 |
| 2.58.3.bin | 中间族 | 命中 `0x3056e6` | 0 |
| 2.58.5.bin | 中间族 | 命中 `0x32057e` | 0 |
| 3Pro3.8.6.bin | TWS 3 Pro（QCC5171） | 命中 `0x2ed62e` | 1 处 |
| 3Pro3.9.7.bin | TWS 3 Pro（QCC5171） | 命中 `0x2f0cd2` | 1 处 |

证据：`evidence/firmware_binary_scan.txt`。六版都带 NEO UUID（说明 SDP 服务面延续），但字符串/模块集合随版本变化（详见 `part_firmware/findings_firmware.md`）。

### F.2 不能通吃的具体理由

1. **SoC / 固件族不同**：QCC3071 / QCC5171 / QCC3081 固件模块清单、私有 AT、能力列不同；App 侧用 Transport 多态 + 设备能力表做适配，而不是单一协议分支。
2. **UUID 变体并存**：legacy / default / NEO / NEO_COMPATIBLE 四态 + 短基数/128-bit/反转字节序多形态，老耳机可能只认旧 UUID 与旧帧格式。
3. **能力集合差异**：双设备、LHDC/LC3/aptX Lossless、空间音频、录音麦等按型号出现在能力表里；同一 opcode 在不同型号上可能不存在或 payload 含义不同。
4. **本次缺 TWS 4（QCC3081）固件样本**：其指令集、UUID、帧格式**完全未知**，不能由 TWS 3 Pro 外推。
5. **现场可推广范围**：本报告的通道/UUID 结论仅适用于"与 TWS 3 Pro 同代、同 App 9.2.41.6 协商出 NEO 通道"的设备；跨族移植前必须用对应型号重新抓包核对。

---

## 1. 静态可得程度矩阵

| 协议要素 | 静态能还原到什么程度 | 置信度 | 还缺什么 |
|---|---|---|---|
| 服务 UUID（128-bit / 16-bit 变体） | App 注册表 5 项 + 耳机上报 UUID 清单已列全 | 高 | 各 UUID 在不同型号上的启用条件 |
| RFCOMM channel | 现场观测到 11、12；连接经 SDP 解析 | 中 | 固件 SDP 记录中 channel 是否固定；第三/第四条私有 channel |
| 传输协议族 | 已确认 BR/EDR RFCOMM；GAIA + VSCP 双栈并存 | 高 | 两条 channel 与两套栈的对应关系 |
| 报文类型枚举 | COMMAND/NOTIFICATION/RESPONSE/ERROR = 0/1/2/3 | 高 | 不同栈是否有私有扩展类型 |
| GAIA 标志位 | CHECKSUM、LENGTH_EXTENSION 位定义 | 中高 | 标志字节在帧头中的位置 |
| OTA 传输 opcode | 请求 0–5 / 响应 0x81–0x86 表 | 中 | 明文帧核对配对关系；payload 结构 |
| 帧头 magic / 长度字段 | 未还原 | — | 明文 RFCOMM 帧 |
| opcode 数值（ANC/EQ/双设备/游戏等） | 仅命令名字符串，无数值 | — | 明文帧 + 命令表反编译 |
| 校验算法 | 仅知有 checksum 标志 | 低 | 校验例程反编译 + 样本帧验证 |
| 加密 / 鉴权 / 密钥 | 仅见鉴权错误状态枚举 | 低 | 鉴权阶段明文、密钥派生流程 |
| 版本/能力位图 | 知有 Transport 适配与版本字符串 | 低 | 握手帧、位图定义 |
| 型号指令集差异 | 知 UUID 延续、模块/AT 随版本变 | 中 | TWS 3/4 各族固件样本与对照抓包 |

## 2. 抓包需求清单

### 2.1 前置条件与动作序列

| # | 条件 / 动作 | 目的 |
|---|---|---|
| 1 | 开发者选项开启 `HCI snoop log`（本台已 `full`、`bluetooth_hci_log=1`） | 保证 cfa 全量记录 ACL/SDP/RFCOMM |
| 2 | 耳机已配对连接，BR/EDR + LE 双链路在线；记录耳机名与末位 MAC | 基线 |
| 3 | 动作 A：打开/切到 vivoTwsApp 设备页，下拉刷新电量 | 触发状态上报 / 电量读取帧 |
| 4 | 动作 B：系统设置断开再重连耳机 | 抓 SDP 服务搜索 + RFCOMM SABM/UA/PN/MSC 建链 |
| 5 | 动作 C：播放媒体 10s 后暂停；触发一通通话（或 HFP 通话态）后挂断 | 区分 A2DP/HFP/RFCOMM 控制帧 |
| 6 | 动作 D：切换 LE Audio 开关，各保持 15s | 观察栈侧是否在 RFCOMM 上报能力/编码变更 |
| 7 | 动作 E：App 内打开游戏低延迟开关 | 抓低延迟命令帧 |
| 8 | 动作 F：系统录音机录音 10s | 无线麦/录音通道帧 |
| 9 | 动作 G：App 内切换 ANC/通透、EQ、双设备 | 逐条命令与回调配对 |

每个动作前后记录 `date +%s`、当前 btsnoop 文件名与大小，便于把时间段对齐到操作。

### 2.2 抓包格式与过滤

| 项 | 要求 |
|---|---|
| 格式 | btsnoop HCI（`.cfa` / `btsnoop_hci.log`）；若无 Wireshark，用本地 Python 解析（本目录 `tools/02/06`） |
| 必看流程 | ① L2CAP Connect Req/Rsp 的 PSM（3=RFCOMM，1=SDP）；② RFCOMM SABM/UA/PN/MSC 与 DLCI(channel)；③ SDP ServiceSearchAttribute 响应中的 128-bit UUID 与 RFCOMM channel；④ ATT/GATT 1844/184E notify；⑤ HFP AT（`AT+BIEV`、私有 AT）；⑥ HCI VS 命令（0xFC00+） |
| 过滤维度 | 按 BR/EDR handle → 动态 L2CAP CID → RFCOMM DLCI(channel 11/12) 分层；按 packetType（CMD/NOTIF/RESP/ERR）分桶 |
| 对齐验证 | 用系统事件记录（type44/45：app、channel、UUID、收发字节数/帧数）与 HCI 帧双向核对；App 侧 hook 明文帧作为交叉验证 |

### 2.3 不抓包就无法确认的结论（静态不能替代）

- channel 11/12 各自挂 GAIA 还是 VSCP；帧头布局、长度字段、magic；
- 全部控制命令的数值 opcode 与 payload 编码；
- 校验算法与校验位位置；是否加密/异或；鉴权挑战与密钥交换；
- 能力位图逐位定义、协商失败降级序列；
- OTA 帧分片/重组与 payload 布局；
- 不同型号指令集是否兼容。

---

## 3. 动态取证章节（2026-12-14，ColorOS 17 / OnePlus 13）

> 本轮**未安装任何临时载体**（未装 helper APK、未启用 KSU/LSPosed 模块、未投放 `/data/local/tmp` 可执行体）；通道与 UUID 结论来自设备既有的 btsnoop/cfa、栈侧 `event_record_*.txt` 与 dumpsys 状态日志，叠加本地静态分析。临时 hook 方案仅作为下一轮明文帧取证路径（第 4 节）。

### 3.1 抓包清单

| 文件 / 来源 | 阶段 / 时段 | H4 记录数 | 是否含 RFCOMM |
|---|---|---|---|
| `captures/cached_hci/btsnoop_hci_20261213_173935.cfa` | 12-13 傍晚基线 | 15261 | 事件记录见 SDP/连接；明文帧未在本环境 dissector 还原 |
| `..._195517 / 195545 / 195952 / 201813 / 201936 / 202345 / 202436 / 203612 / 203654 / 204539.cfa` | 12-13 晚连接试探段 | 1232–2691 不等 | 同上 |
| `..._204644.cfa` | 12-13 20:46 首次 SPP 连接（App + 桥） | 8191 | 事件记录：ch11/ch12 建立成功；cfa 内含 NEO UUID（SDP 响应） |
| `..._220107.cfa` | 12-13 22:01 | 1600 | 同上 |
| `..._220210.cfa` | 12-13 22:02–次日 09:30 长段 | 41383 | 含 Btremix ch11/ch12 长连接会话（rx 1687B/79、13649B/85；tx 138B/14） |
| `..._20261214_143032.cfa` | 12-14 14:30–15:03 | 7563 | vivoTwsApp / Btremix / oplus.wirelesssettings 反复建链 |
| `..._20261214_151710.cfa` | 12-14 15:17–16:45 | 10990 | 最近一段；含 16:41 重连与 Btremix ch12 会话 |
| `coloros_dual_link_research/btsnoop_204644.cfa` | 旧 230KB 片段 | — | 仅作对照 |
| `event_record_*.txt`（栈侧结构化记录） | 与上述 cfa 同时段 | type44=81、type45=2 等 | **通道/UUID/channel/收发字节数的权威来源** |

合计约 101,733 个 H4 记录（计数脚本 `tools/03_batch_scan.py`）。

### 3.2 动态证实了什么

- **私有 SPP 存在且双向有数据**：type45 记录 Btremix 两条长会话，ch11 收 1687B/79 帧、发 138B/14 帧；ch12 收 13649B/85 帧、发 138B/14 帧。排除"只建链不通信"。
- **UUID/channel 复现稳定**：81 次连接全部使用 NEO UUID；channel 11/12 交替出现；个别连接 `result=-1 err=1`（建链失败，原因未解析）。
- **非 vivo 包也能打开该 SPP**：`com.oplus.wirelesssettings` 高频轮询 ch12（14:44–15:02 每分钟级），模块桥 `com.Fusion.Btremix` 独立建链；说明该 RFCOMM 服务对拿到 UUID 的本地应用开放。
- **HFP 私有 AT 现场可见**：`+VLWEAR=1`（佩戴）、`+BIEV` 电量/状态、音量事件。

### 3.3 动态未拿到什么（如实边界）

- 本环境 dissector **未稳定还原 channel 11/12 的应用明文帧**：抓取窗口内未出现 L2CAP Connect Req，动态 CID 无法映射到 PSM；RFCOMM 启发式匹配多为 AVDTP/AVCTP 误报（见 `evidence/payload_*/rfcomm_payloads.txt`，结论不可用作协议依据）。
- 因此帧头、opcode、校验、加密、鉴权仍属未知（见 B/C/D/E）。
- 未在本次日志中截到 `AT+VIVOMULTIPOINT` 等固件私有 AT 的实时收发。

### 3.4 静态结论 vs 动态结论对照

| 静态推断 | 动态结果 |
|---|---|
| App 会用私有 UUID 走 RFCOMM 控制耳机 | **证实**：81 条 SPP 记录，UUID=0837，ch11/12 |
| 存在 QTI GAIA 与 vivo VSCP 双栈 | **部分证实**：App dex 双栈类存在；两条 channel 对应关系仍未证实 |
| 私有通道只在 vivo 原机生效 | **推翻（仅限本场景）**：ColorOS + vivo App + 模块桥同样建立 SPP |
| 电量可经私有 RFCOMM 上报 | **未证实**：现场电量事件走 HFP BIEV；RFCOMM 电量帧未解出 |
| 老耳机走旧 UUID / 旧帧格式 | **未知**：本次只有 TWS 3 Pro 一代样本 |

---

## 4. 进程内 hook 抓明文帧（建议的下一步取证路径）

> 属"会话级临时载体"，回滚要求见第 5 节。当前阶段**未实施 hook**；本节为可执行方案。

**挂钩点（按优先级）：**
1. `android.bluetooth.BluetoothSocket#getInputStream()/getOutputStream()`：拿 SPP/RFCOMM 原始字节流（帧头/opcode/TLV/校验全可见）；
2. `BluetoothSocket#connect()` / `RfcommSocket`：记录连接时 UUID 与 channel；
3. App 侧协议类：GAIA/VSCP 客户端的 `write`/`send`/`onDataReceived`（类名见 `com.vivo.conn.device.rfcomm.*`、`com.vivo.conn.protocol.gaia.*`、`com.vivo.conn.protocol.vscp.*`）；
4. `BluetoothDevice#createRfcommSocketToServiceRecord` / `createInsecureRfcommSocket`：拿 UUID。

**载体优先级：**
1. `adb shell app_process` + `/data/local/tmp` 下临时 dex/jar（进程退出即结束，不落系统分区）——首选；
2. 临时 helper APK，测完立即 `adb uninstall`；
3. 仅在前两者不够时临时启用 KSU/LSPosed 模块，测完删模块 + 重启 + 核对无残留。

**输出落地：** `/data/local/tmp/spp_capture_*.log`（方向 + 时间 + channel + 明文 hex/ascii），测完删除；再与 btsnoop 的 RFCOMM 帧交叉验证（HCI 侧只用于确认通道建立与 channel 号）。

**失败回退：** hook 不可用时回到纯 btsnoop 解析，补抓 SDP 与建链段（动作 B），用完整 L2CAP/RFCOMM 协议栈解析动态 CID。

---

## 5. 临时运行与回滚清单

> 原则：**可回滚、可验证**，不承诺"绝对无痕"。所有临时动作仅限会话级，不写 system/vendor/boot，不固化模块。

| 动作 | 载体 | 残留物 | 清理命令 | 验证命令 | 残留风险 |
|---|---|---|---|---|---|
| 临时 dex/jar 抓包 | `app_process` + `/data/local/tmp` | `/data/local/tmp/` 下临时文件/目录 | `rm -rf /data/local/tmp/spp_capture_* <临时jar/dex>` | `ls -l /data/local/tmp/` 无相关条目；`ps -A | grep app_process` 无残留进程 | 低 |
| 临时 helper APK | 临时安装 | APK 包数据目录、运行时权限、`/data/misc/bluedroid` 可能新增配对记录 | `pm uninstall <pkg>`；必要时清其数据目录 | `pm list packages | grep <pkg>` 为空；`ls /data/data/<pkg>` 不存在 | 中 |
| hook / 临时 KSU 模块 | 临时启用 | `/data/adb/modules/<临时模块>`、可能的 `vivotws_ksu` 目录 | 删模块目录 + 重启；不写入任何 boot 分区 | `ls /data/adb/modules` 无残留；`ls /data/adb/vivotws_ksu` 按基线核对；`magisk -v`/KSU 模块列表为空 | 中 |
| `bt_config.conf` 被动过 | 栈侧合并 ServiceLe/SPP 记录 | 配对/服务记录条目 | 还原事前备份并比对 | `diff` 备份与现网 conf；配对列表回到原状态 | 中 |
| 为验证协议重新配对 | 耳机侧绑定记录 | 耳机内新增/替换手机绑定 | 解除配对、恢复原配对关系 | 两端配对列表一致；**是否动耳机绑定属需用户明确授权的前置动作，不默认执行** | 高 |
| 蓝牙日志导出 | `/data/misc/bluetooth/logs` 新增日志、`/sdcard/Download` 导出 log | 日志文件 | 删除本次新增日志与导出副本 | 目录时间戳/清单回到基线 | 低 |
| `settings` 改动（如 `bluetooth_hci_log`） | 系统设置项 | 设置值 | 写回原值 | `settings get secure bluetooth_hci_log` 等于基线值 | 低 |
| 模块既有目录 | `/data/adb/vivotws_ksu` 等 | 历史 KSU 产物 | 不主动删既有用户产物；仅核对本次未新增 | 与接入前清单比对 | 低 |

### 5.1 临时运行 ≠ 无缺陷

临时载体只消除"永久残留"这一类风险，**不等于功能无缺陷，也不等于协议已完整还原**：

1. **私有 SPP 指令集可能因型号/固件不同**：静态逆向 + PC 仿真不能保证覆盖加密/签名类命令；拿不到真实密钥/握手的命令只能标"未知"，不能声称已还原。
2. **临时载体本身受限**：`app_process` / helper APK 受 UID、SELinux 域、Bluetooth 权限与 vendor 签名限制；部分能力（往 `com.oplus.wirelesssettings` 或 `com.android.bluetooth` 进程内取数据）必须 root/hook；hook 一旦禁用，对应能力必须能优雅降级而不是崩溃。

> 结论：**可回滚、可验证，但不是无缺陷，也不是无条件原生等价。**
> 可复述风险句：**"PC SPP 仿真能验证的只是'候选帧是否被耳机接受'，不能证明这就是 vivo 私有栈的全部行为。"**
> 另：**hook 能拿到明文帧 ≠ 能复刻 vivo 私有栈的全部行为。**

---

## 6. OriginOS 全量包能否替代 vivo 原机？

### 6.1 五条评估

1. **全量包的性质**：OTA/全量包只能解出 system / system_ext / product / odm / system_dlkm / vendor_dlkm / bluetooth 等**静态文件系统镜像**；不能在 PC 上启动成一台 OriginOS 手机——无 bootloader/内核启动环境、无 TrustZone、无 vendor HAL 运行所需真实硬件。本次本地样本即四个/七个 EROFS 文件系统分区（`images/vivox200u_*.raw`），**未发现 boot.img、kernel、dtb 等整机启动产物**（`tools/manifest.json` 树内无 boot/kernel/dtb 条目）。
2. **静态抽取仍可用**：可从镜像抽 Bluetooth APK/JAR/native 库，静态还原 SPP UUID、RFCOMM channel 线索、帧结构候选、opcode 候选表。这一路只能到"候选协议"程度；字段宽度、校验、加密、握手时序必须靠行为验证。
3. **PC 侧 SPP 仿真可行（有条件）**：用 PC 蓝牙适配器 + Bumble(Python) 或 BlueZ(Linux) 搭 SPP/RFCOMM 服务端或客户端，按候选帧向耳机发、抓回应，验证 opcode/CRC/握手序列。
   - 适配器探测（只读）：Windows `Get-PnpDevice -Class Bluetooth`；Linux 用 `hcitool dev`/`bluetoothctl`；无适配器时需 USB dongle + Bumble/BlueZ。
   - Bumble 的 `RFCOMM`/`L2CAP` API 可发起/承接 RFCOMM 与 L2CAP 信道；能否完整模拟 SPP server 语义、能否处理耳机侧编码/ offload，取决于控制器与协议栈实现，需实测。
   - **耳机侧风险**：耳机通常只与已配对/绑定手机通信；PC 伪装手机需要重新配对，**可能改写耳机内已绑定手机记录**。这属于"改耳机状态"，列为**需用户明确授权的前置动作**，不是默认步骤。
4. **Android 模拟器不可替代**：模拟器用虚拟 HCI（rootcanal），只提供标准 HCI 通道；没有真实 HCI 控制器，也加载不了 vivo 私有 vendor 栈，拿不到 Qualcomm offload、LE Audio 组管理等真实行为时序。
5. **完整原生行为仍需真机或真实控制器**：vivo 私有栈对 SPP 的调度、LE Audio 组建立时序、aptX Lossless 两端授权与实际码率协商、双设备仲裁优先级，只有 vivo 原机/真实控制器才能拿到。

### 6.2 可行性矩阵

| 路径 | 能拿到什么 | 缺什么 | 前置条件 | 风险 | 结论 |
|---|---|---|---|---|---|
| 静态逆向（全量包/APK/固件） | UUID 注册表、类结构、枚举/候选 opcode、AT 字符串、能力列 | 帧头/校验/加密/握手/时序/数值 opcode | 镜像与固件可读取 | 低（只读） | **可行（到候选协议为止）** |
| PC SPP 仿真（真实适配器 + Bumble/BlueZ） | 候选帧是否被耳机接受、握手/CRC 试探、回应帧 | 私有栈全部行为、编码授权、LE Audio 组管理 | 可用蓝牙适配器；耳机重新配对需授权 | 中（可能影响耳机绑定记录） | **有条件可行** |
| Android 模拟器（rootcanal） | 标准 HCI/L2CAP 练习、协议栈调试 | 真实控制器、私有 vendor 栈、offload/LE Audio 行为 | 无 | 低，但价值有限 | **不可替代真机** |
| 真机 / 真实控制器（vivo 原机或同平台控制器） | 完整原生时序、私有栈调度、真实协商与仲裁 | — | 设备可接入、授权取证 | 中（按回滚清单约束） | **完整结论的唯一可靠路径** |

### 6.3 "包含文件 ≠ 可启动运行"

- 全量包**确实包含**：各分区文件系统镜像；Bluetooth APK/JAR（含 vivo 扩展）；Qualcomm 侧 `com.qualcomm.qti.bluetooth_audio@1.0.so`、`android.hardware.bluetooth.audio*`、`libbluetooth_audio_session*`、`libbt-hidlclient.so`、`libbtnv.so`、`vendor.qti.hardware.bluetooth_audio@2.0/2.1.so` 等；HAL 服务声明、init/SELinux 策略；`bluetooth` 分区内控制器固件与 NVM（`brhbtfw10.tlv`、`brhbtnv10.b0x` 一类）。
- **但不能直接跑起来**，缺运行前提：
  1. 匹配的 boot / kernel / dtb（本包只有分区文件系统，没有可启动整机产物）；
  2. 真实 Qualcomm 蓝牙控制器及其 UART/USB 传输通道（HCI 是物理链路，不是软件接口）；
  3. 控制器 NVM/校准数据（`brhbtnv10.*` 必须匹配芯片与板级，缺失则起不来或起得不对）；
  4. DSP/固件加载流程（`.tlv` 需控制器加载器按协议下发，模拟器没有该加载器）；
  5. vendor HAL 完整依赖链、SELinux 标签与签名权限（私有栈依赖 platform 签名与 sepolicy 域，模拟器环境不满足）；
  6. Android 模拟器虚拟 HCI（rootcanal）只给标准通道，无法加载 vivo 私有 vendor 栈，也拿不到 Qualcomm offload / LE Audio 组管理真实行为。

> **一句话结论：可以静态逆向，可以用 PC 真实蓝牙适配器做 SPP 仿真，但不能用全量包直接跑出 OriginOS 的原生蓝牙环境。**
> 本次本地镜像内**未发现**可启动的 boot.img / GKI / kernel / dtb（如实记录；若后续在完整 OTA 包中核到启动镜像，应据此调整本条结论）。

---

## 7. 通用性边界声明

- 本报告所有通道、UUID、枚举、会话字节数结论，来自 **OnePlus 13 / ColorOS 17 / App 9.2.41.6 / TWS 3 Pro(QCC5171)** 这一组合的现场取证与静态材料。
- 跨到 TWS 3（QCC3071）、TWS 4（QCC3081）、iQOO 外设、音箱/手表等品类前，**必须用对应型号重新抓 SDP 与 RFCOMM 明文帧核对**；不得把本报告的 opcode/channel/帧结构外推为全系列通用。
- 凡标注"未知/未解码"的字段，在拿到明文帧或对应固件反编译前，不得在移植代码中假定取值。
- 本研究不包含对耳机固件的写入、配对改写或任何设备侧修改动作。

## 8. 证据与产物索引

- 报告：`findings_spp.md`（本文件）
- 基线：`evidence/00_baseline.md`
- SPP 会话记录：`evidence/spp_event_records.txt`（type44 连接 / type45 长会话）
- dumpsys RFCOMM/AT 摘录：`evidence/dumpsys_rfcomm_at_snippets.txt`
- 协议类反编译：`evidence/protocol_classes_dump.txt`（UUIDServices / Transport / Flag / PacketType / V1V2ErrorStatus / TransferOpCode）
- 模块二进制扫描：`evidence/module_binary_scan.txt`、`evidence/bridge_apk_scan.txt`
- 固件二进制扫描：`evidence/firmware_binary_scan.txt`
- HCI 扫描汇总：`evidence/scans/aggregate_summary.txt` 及各 cfa 子目录 `summary.txt / signaling.txt / rfcomm_candidates.txt / sdp.txt`
- 启发式 RFCOMM 候选（不可作协议结论）：`evidence/payload_220210/`、`evidence/payload_151710/`
- 抓包原件：`captures/cached_hci/*.cfa`、`event_record_*.txt`、`event_record_gatt_*.txt`
- 脚本：`tools/01_hci_cid_scan.py`、`02_psm_rfcomm_scan.py`、`03_batch_scan.py`、`04_parse_event_records.py`、`05_raw_acl_dump.py`、`06_rfcomm_payload_scan.py`、`07_dump_protocol.py`、`08_binary_scan.py`、`09_bridge_apk_scan.py`、`10_manifest_boot_check.py`
- 既有上游结论（避免重复）：`../part_vivo_app/findings_vivo_app.md`、`../part_firmware/findings_firmware.md`、`../part_vivo_stack_java/`、`../part_vivo_native/`
