# A. TODO 关闭清单（一行一条；无占位待填项）

> 证据编号对应 `deep/evidence/A01…A14`。三源：**S1**=intact vivoTwsApp.apk（强）；**S2**=intact OPlus ColorOS 参考栈（强，基线对照）；**S3**=损坏 vivo APEX 名字/字符串表（弱，方法体不可复核）。
> 判定原则：协议/命令类结论以 S1 为准；DB/codec 结构以 S2 为准；S3 仅作 vivo 本体存在性旁证。凡未取证到数值/算法，均在结论列写明「未在 Java 取到」，不补造。

---

## TODO#1　SPP/GAIA 帧结构（主文档 L549–L555）

| 原 TODO | 结论 | 证据1（文件 + 行/偏移） | 证据2 | 证据3 |
|---|---|---|---|---|
| magic / 同步字 | 已定：首字节 `0xFF`（装配写入 `-1`）；解析状态 0 同步比对 `-1` | A02 L28–113（`Ln7/k;.b(J[B)[B`，`aput-byte -1, [0]`） | A02 L197–202（`Lof/b;.m0` 状态0，`const/4 v8,-1`） | S3 协议包名 `com.vivo.conn.protocol.gaia.*` 存在（A12 名字表） |
| 长度字段宽度与字节序 | 部分定论：未扩展 1 字节；`LENGTH_EXTENSION` 置位走宽长度。**装配侧** `fs/b.D`=putInt 4 字节；**解析侧** `fs/b.n`=读 16 位拼接，两侧宽度观察不一致，需对包复核 | A02 L122–126（`D`=putInt / `F`=putByte 选择） | A02 L232–236、L243–246（解析 `fs/b.n` 16 位） | A01 Flag.LENGTH_EXTENSION mask=2（L25–27） |
| opcode 在头中的位移/宽度 | 已定（V3 打包字）：command=低 7 位 `d&0x7F`；type=bits8..7；feature=bits23..9；命令号字段宽 7 bit | A03 `Lqf/c;` L1074–1101（`(d&0x7F)`、`(d&0x180)>>7`、`(d&0xFE00)>>9`） | A03 L1132–1151（toString `command=`） | S1 报文类型枚举 V3PacketType 0..3（A01） |
| seq / ack | 未定：头中未观察到序列号/确认位字段；Java 帧装配/解析指令无 seq/ack 写入或比对 | A02 装配 `b(J[B)[B` 全指令（L28–133）无 seq 字段 | A02 解析 `m0([B)V` 状态机（L189–335）无 ack 比对 | S3 无 seq/ack 相关方法名命中 |
| TLV 还是定长 | 部分定论：通用帧层 payload 为裸字节块，帧层不做 TLV 封装；TLV/定长由各命令 payload 内部约定，未在帧层定位 | A02 L131–132（`fs/b.e` 整块裸拷贝 payload） | A03 `Lqf/d;` 字段 `d:[B` 裸 payload（L975、L1001–1003） | S1 各 command parser 经 `Lof/c;.a` SparseArray 按 id 分派（A02 L299–309） |
| CRC 算法与位位置 | 未定：`CHECKSUM`=bit0 仅为标志；校验和计算走抽象 supplier，算法类未在 Java 命中（疑似 native）；尾部追加宽度未在装配指令定死 | A01 Flag.CHECKSUM mask=1（L20–22） | A02 L238–244、L283–286（解析按 CHECKSUM 调长度） | S3 无 checksum 算法类名命中 |
| 加密 / 鉴权 / 密钥交换 | 未定：仅见鉴权错误状态枚举 `NOT_AUTHENTICATED`、`AUTHENTICATING`；握手包结构与密钥协商算法未在 Java 定位 | A01 V1V2ErrorStatus NOT_AUTHENTICATED=4 / AUTHENTICATING=6 | A01 V3ErrorStatus NOT_AUTHENTICATED=3 / AUTHENTICATING=5 | S3 无鉴权/密钥交换方法名命中 |

### TODO#1 补充：枚举类 / Flag / 包体字段（任务点名项）

| 子项 | 结论 | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| 报文类型枚举所在类 | V3：`com.vivo.conn.protocol.gaia.v3.V3PacketType`；VSCP：`com.vivo.conn.protocol.vscp.PacketType`；COMMAND=0/NOTIFICATION=1/RESPONSE=2/ERROR=3 | A01 枚举 `<clinit>` 与 getValue | A03 `Lqf/c;` 字段 `b:V3PacketType`（L1071） | S3 协议类名旁证 |
| `Flag` 位定义 | 类 `com.vivo.conn.protocol.gaia.rfcomm.Flag`；bit0 CHECKSUM(1)、bit1 LENGTH_EXTENSION(2)；方法 `buildValue(Z Z)I`、`isRaised(I)Z` | A01 L4–100 全量字段/方法 | A02 L118 调用 `Flag.buildValue` | — |
| `V3Packet` 字段顺序与类型 | `Lqf/d;`：基类 `Lnf/a.a:I`（vendor）→ `c:Lqf/c;`（命令头）→ `d:[B`（payload）；`Lqf/b;` 追加 `e:V3ErrorStatus` | A03 L972–1021（`Lqf/d;` 字段与构造 `(I Lqf/c; [B)V`） | A03 L1053–1065（`Lqf/b;.e`） | — |
| `V1V2Packet` 字段顺序与类型 | 未定死：V1V2 错误状态枚举存在，但 V1V2 包体类在 S1 未独立定位到字段布局；仅有错误状态码表 | A01 `V1V2ErrorStatus` 全量枚举 | A03 仅 `qf/*` V3 包体被反编译 | S3 无 V1V2 包体类名命中 |
| checksum 字段宽度 | 未定：尾部校验和字节数未在 Java 指令定死（算法 supplier 抽象，疑似 native） | A02 装配返回数组长度 `payloadLen+8+checksumFlag`（L109–111） | A02 解析 `CHECKSUM` 预期长度 `+=8`（L243–244、L282–286） | — |

---

## TODO#2　命令表数值 opcode（主文档 L575–L583）

> 说明：App 层派发按 VIPC 字符串名匹配（`SettingsServer.handleCommand`），内部 case 号 55…77 为进程内编号，**非**空中命令号。仅双连 6 个响应号在 Java 控制流中取到数值；其余 feature_id/command_id 位于下层 service/native，Java 常量层未见。

| 原 TODO（命令名） | 结论 | 证据1（类·方法 / 行） | 证据2 | 证据3 |
|---|---|---|---|---|
| `set_anc_mode` | 消息名已定，落点 `EarbudSettingsFetcher.fetchEarbudsSettingsFromCommand(String,String)V` + `SettingsServer.handleCommand`；数值 opcode 未在 Java 取到 | A05 xref `set_anc_mode`（TWS） | A09 dispatch 反编译 | A10 case 表（未见独立 case） |
| `set_noise_mode` | 落点 `NoiseSkillImpl.processSettingEvent(c,j,EarbudSettings,String,I)V`、`NoiseSkillShortcut.perform()`；数值未在 Java 取到 | A05 xref `set_noise_mode` | A09 | — |
| `set_listening_mode` | 落点 `EarbudSettingsFetcher`、`conn.service.n.o(c,j,EarbudSettings,String,I)V`、`SettingsServer`；数值未在 Java 取到 | A05 xref `set_listening_mode` | A09 | — |
| `set_audio_effect` | 落点 `appfunctions.o.invoke(Object)Object`、`TwsProvider`；VIPC case 62；数值未在 Java 取到 | A05 xref `set_audio_effect` | A10 case 62 | 含变体 `set_audio_effect_with_customized_sound` |
| `set_spatial_audio` | 落点 `conn.service.p.o(...)V`、`EarbudSettingsFetcher`；数值未在 Java 取到 | A05 xref `set_spatial_audio` | A09 | DB 列 `spatial_audio` BLOB（A11） |
| `set_low_latency_gaming` | 落点 `EarbudSettingsFetcher`、`hp.z.g(Preference,Object)Z`；VIPC case 75；数值未在 Java 取到 | A05 xref | A10 case 75 | 回调 `low_latency_gaming_changed` |
| `COMMAND_GET_DUAL_CONNECTION_ENABLE` | **数值 330 (0x14A)**，响应回使能开关；`oj.a.handleEarbudResponse` 分支，`DualConnectionData.setEnable(Z)` | A14 表第1行；A13 L512–550 | A05 标签串 `COMMAND_GET_DUAL_CONNECTION_ENABLE state:` | 回调 `dual_connection_changed` |
| `COMMAND_SET_DUAL_CONNECTION_ENABLE` | 请求侧消息名 `set_dual_connection_enable`，落点 `cn.o.w(Z)V`、`cn.e.onClick(DialogInterface,I)V`、`wifiaudio.g.d(I)V`；**请求数值未在 Java 取到** | A05 xref `set_dual_connection_enable` | A13 `setDualConnectionEnable` 日志 L861–893 | A10 case 58 |
| `COMMAND_SET_DUAL_CONNECTION_DEVICES_STATE` | **数值 332 (0x14C)**，响应设备清单/各设备连接态；`oj.a` 解析 `copyOfRange` 逐设备 `setConnected(Z)` | A14 表第3行；A13 L569–602 | A05 标签串 `COMMAND_SET_DUAL_CONNECTION_DEVICES_STATE:` | — |
| `COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT` | **数值 333 (0x14D)**，响应设备连接结果上报 | A14 表第4行；A13 L613–615 | A05 标签串 `COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT error:` | — |
| `GAIA_DUAL_LINK_REJECT` | App 字符串表无命中；数值未在 Java 取到（可能在 native） | A05 全量 xref 无 `dual_link_reject` | A14 未列 | S3 无对应方法名 |
| `setCodecIndexToEarbud` | 落点 `yp.b.f(I)V`；数值未在 Java 取到 | A05 xref `setCodecIndexToEarbud` | 回调 `hq_codec_index_changed`（A05 `aq.h.a`） | — |
| `setPhoneLHDC` | 落点 `A2dpHelper.setPhoneLHDC(BluetoothDevice)V`；数值未在 Java 取到 | A05 xref `setPhoneLHDC` | A06 LHDC 优先级字段 | — |
| `FindEarphone*` | 通道枚举 `ServiceId.FIND_EARPHONE`，mId=`twsconn_find_earphone`；为字符串通道名，非数值 opcode；`find_earphone` 特征键在 `FeatureDataProcess.mergeData` | A13 ServiceId L61–64；A14 表 | A05 xref `find_earphone` | S3 `PowerOffFindingManager` 名字旁证 |
| `set_wear_monitor` | 落点 `EarbudSettingsFetcher`、`screenadapter.c.invoke`；VIPC case 74；ACK 键 `key_earbud_wear_monitor`；数值未在 Java 取到 | A05 xref `set_wear_monitor` / `key_earbud_wear_monitor` | A10 case 74 | 回调 `monitor_changed` / `ear_state_changed` |
| `set_volume_auto_adapt_switch` | 落点 `exoplayer.s.p(SimpleEarInfo)V`、`EarbudSettingsFetcher`、`SettingsServer`；数值未在 Java 取到 | A05 xref `set_volume_auto_adapt_switch` | A09 | — |

### 双连响应号三源对照

| 命令号 | S1 intact App（控制流重建） | S2 OPlus 基线 | S3 损坏 apex | 判定与采用 |
|---|---|---|---|---|
| 330 / 0x14A | `handleEarbudResponse` if-eq 330 → setEnable + 标签 `COMMAND_GET_DUAL_CONNECTION_ENABLE` | 无 vivo 双连命令号 | 类名 `DualPhoneInterconnection` 旁证存在 | 采用 S1：330=GET_DUAL_CONNECTION_ENABLE；分支与标签同段，强度强 |
| 585 / 0x249 | if-eq 585 → setConnecting | 无 | — | 采用 S1：连接中状态；经跳转表到达，强度中 |
| 332 / 0x14C | if-eq 332 → 设备列表解析 | 无 | — | 采用 S1：设备清单态；强度中 |
| 333 / 0x14D | if-eq 333 → 结果错误标签 | 无 | — | 采用 S1：连接结果上报；强度强 |
| 607 / 0x25F、608 / 0x260 | 并列分支，标签合并为 `GET_LOCAL_BLUETOOTH_MAC_AND_NAME` | 无 | — | 采用 S1：MAC/名称交换；两号未细分，强度弱 |

> 采用片段：`if-eq v0, v1(330) … DualConnectionData.setEnable(Z)`（A13 L512–550）。

---

## TODO#3　codec specific3 / specific4 位定义（主文档 L335）

| 原 TODO | 结论 | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| `mCodecSpecific3=8192=0x2000`(bit13) 位语义 | Java 层不划分位段：`BluetoothCodecConfig.specific3` 为不透明 int，native/AVDTP 能力透传；bit13 的 vendor 语义**未在 Java 证实**，不得硬编码解释 | A06 `A2dpCodecConfig` 字段表（仅优先级 + `BluetoothCodecConfig[]`） | A06 仅 `sameCodecSpecificParameters(...)` 整对象比较 | 全 dex 未检出 `buildCodecSpecific3/4` 方法名 |
| `mCodecSpecific4=167772160=0x0A000000`(bit25+bit27) 位语义 | 同上：Java 服务层不命名/不解析 specific4 位；r2.1/lossless 等位段属 Qualcomm 规范与 native codec 库 | A06 反编译全方法 | A11 无 codec 位映射列 | S3 `AptxLLHQCodecConfig`/`NotifyCodec` 名字旁证（弱） |

### 三源对照

| 项 | S2 OPlus intact（可复核） | S1 vivo App | S3 vivo apex | 判定 |
|---|---|---|---|---|
| specific3/4 位划分 | 无位划分，仅透传比较 | 无 codec 位映射类 | 仅类名 `AptxLLHQCodecConfig` | Java 层无位语义；位段解释须回 native codec 库/Qualcomm 规范，本轮静态闭环内不定死 |

---

## TODO#4　metadata DB 字段与取值域（`connection_policy` 之外）

| 原 TODO 列 | 结论（类·方法·列名·取值域） | 证据1 | 证据2 | 证据3 |
|---|---|---|---|---|
| 连接策略列（`*_connection_policy`，19 个 int） | DAO `MetadataDao`；实体 `Metadata`；列：a2dp/a2dp_sink/hfp/hfp_client/hid_host/pan/pbap/pbap_client/map/sap/hearing_aid/hap_client/map_client/le_audio/volume_control/csip_set_coordinator/le_call_control/bass_client/battery `connection_policy`。取值域：UNKNOWN=-1 / ALLOWED=0 / FORBIDDEN=1（AOSP SDK） | A11 L6–24（19 列） | A08 `ProfilePrioritiesEntity` 字段表 | A07 `Metadata` 实体字段 |
| 音频策略列（3 个 int） | `call_establish_audio_policy`、`connecting_time_audio_policy`、`in_band_ringtone_audio_policy`；实体 `AudioPolicyEntity` | A11 L27–29 | A08 `AudioPolicyEntity` 字段 | — |
| 其余标量/偏好列 | address、last_active_time(J)、is_active_a2dp_device(Z)、isActiveHfpDevice(Z)、preferred_output_only_profile、preferred_duplex_profile、active_audio_device_policy、is_preferred_microphone_for_calls(Z)、key_missing_count、a2dpSupportsOptionalCodecs、a2dpOptionalCodecsEnabled、le_audio_unicast_client_input/output_codec_config_preference_list | A11 L32–73 | A07 `Metadata` 字段 | A08 codec preference 实体 |
| 二进制元数据列（BLOB `[B`） | `CustomizedMetadataEntity`：manufacturer_name/model_name/software_version/hardware_version/companion_app/main_icon/is_untethered_headset/untethered_left·right·case_icon·battery·charging·low_battery_threshold/enhanced_settings_ui_uri/device_type/main_battery/main_charging/main_low_battery_threshold/spatial_audio/fastpair_customized/le_audio/gmcs_cccd/gtbs_cccd/exclusive_manager/zoomed_in_icon | A11 L41–71 | A07 `CustomizedMetadataEntity` 字段 | — |
| `ServiceLe`（任务假设 vivo 私有列） | 未证实：intact schema 与损坏 apex 字符串均未检出该列 | A11 全 64 列无此名 | A05 apex 字符串无命中 | — |
| `LeAudioAutoconnect` | 未证实：未检出同名列 | A11 无 | A05 无命中 | 旁证：LEA 策略走 `le_audio_connection_policy` 标准列 |
| `LeAudioHandlesBin` | 未证实：未检出同名列 | A11 无 | A05 无命中 | — |

### DB schema 三源对照

| 项 | S2 OPlus intact（基线，可复核） | S1 vivo App | S3 vivo apex | 判定 |
|---|---|---|---|---|
| metadata 表 | Room `metadata` 64 列，DAO `MetadataDao`，实体 `Metadata`/`CustomizedMetadataEntity` | App 侧 `TwsProvider` 回调写入 | 同名 `btservice.storage.Metadata/MetadataDao/MetadataDatabase/CustomizedMetadataEntity` 存在（方法体损坏） | 采用 S2 schema 作可复核基线；S3 同名类旁证 vivo 沿用 AOSP metadata 结构；私有扩展列未取证到 |

---

## 附：本轮未关闭、需下一轮（native / 抓包）取证的边界

1. 除双连 6 个响应号外全部空中 GAIA/VSCP feature_id、command_id 数值。
2. 帧 seq/ack、校验和算法与位宽、加密鉴权握手。
3. specific3/4 各 bit vendor 语义。
4. `ServiceLe`/`LeAudioAutoconnect`/`LeAudioHandlesBin` 是否为 vivo 私有列。
5. V1V2 包体字段布局；长度扩展装配/解析宽度不一致的对包复核。
