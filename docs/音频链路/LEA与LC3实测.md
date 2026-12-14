# vivo TWS 3 Pro 在 ColorOS 17（一加 13）上的 LE Audio / LC3 链路实测与 A2DP 编码对照

> 取证根目录：`github-plugin-github-openai-curated-remote-4/`（下文证据路径均相对该目录，记为 `work/…`、`outputs/…`）。
> 测试机型：一加 13，ColorOS 17；耳机：vivo TWS 3 Pro，日志地址后缀 `CD:AF`，正文统一打码为 `XX:XX:XX:XX:CD:AF`。
> 口径：码率、SDU、延迟、采样率、octets 均逐字取自素材日志；素材未实测的项目一律标注「未验证」。本文不替换蓝牙/音频 HAL、APEX 或 DSP 固件，也不改全局配置。

## 一、结论先行：分阶段可达状态

最重要的一条：**BLE / GATT 能连 ≠ LC3 音频流已建立 ≠ 达到官网标称的 55 ms 延迟**。「LC3 已出声」只在 CIS 建立 + SDU 计数增长 + LE 输出设备指向耳机时才记为成立。

| 阶段 | 可达状态 | 判定依据（命令 / 日志关键字） | 证据 |
|---|---|---|---|
| BLE 连接 / GATT 服务发现 | 可达 | `GATT 0 state=2`、`services status=0`；仅代表 LE 链路与 GATT 枚举完成 | `outputs/lc3-direct-le.txt` |
| ASCS、PACS 发现 | 可达（枚举层） | 出现 `00001850`(PACS)、`0000184e`(ASCS)、`00001844`(VCP/VCS)、`0000184f`(BASS)、`00001853`；无特权进程读 PAC 被 `SecurityException` 拦截 | `work/le-investigation/le-filter.txt`、`outputs/lc3-direct-le.txt`、`outputs/switch-28.txt` |
| LE 组建立 | 部分可达 | `state=1 group=1`、`state=2 group=1`；`LeAudioService: Device: …, already exists` | `outputs/lc3-20261213.txt` |
| CIS 建立 | 有成功样本 | `ConfigureAses: … activated ASE id=…, direction=Sink`；`CIS established status:0`；组状态 `STREAMING (0x04)`、`cig state: CREATED (0x02)` | `outputs/lc3-streaming-25.txt` |
| LC3 流真正出声 | 有成功样本（非必然） | `currentlyActiveGroupId: 1`、`mActiveAudioOutDevice: XX:XX:XX:XX:CD:AF`；`media block=… confirmed=true type=26 frames=…` 增长；`Stream config: "Two-OneChan-SnkAse-Lc3_…"` | `outputs/lc3-streaming-25.txt`、`outputs/lc3-music-25.txt`、`outputs/lc3-case-27.txt` |
| aptX Adaptive 出声 | 可达（A2DP 侧） | `mCodecConfig: {codecName:aptX-adaptive,…}`；同次转储 `currentlyActiveGroupId: -1`，此时走经典蓝牙 | `outputs/lc3-20261213.txt` |

只连到 BLE / GATT 而未形成 LC3 流的反例：

```
12-13 09:33:38.652  8387  8387 I TwsLeCheck: GATT 0 state=2
12-13 09:33:38.695  8387  8387 I TwsLeCheck: services status=0
12-13 09:34:47.096  23657  23657 I btif_on_gatt_results: LE audio not supported, no need to report any UUIDs
```

边界提醒：GATT 上看到 PACS / ASCS UUID 只代表服务可枚举，不代表 ASE 已配置、CIS 已建立；`CIS established status:0` 只代表链路层流已建，是否出声还要看 `mActiveAudioOutDevice` 与播放帧计数；日志「呈现延迟 40 ms」是耳机侧呈现延迟口径，**端到端延迟未测**，官网 55 ms 标称值本批未对照测量，记为未验证。

## 二、设备侧能力：PACS / ASCS 端点与 UUID 清单

### 2.1 PACS 原文摘录

取自 `outputs/lc3-pac-live.txt`，CodecId 均为 `Coding format: 0x06`(LC3)、Vendor company ID `000000`、Vendor codec ID `000000`。

| # | 采样率 | 帧长 | 声道 | Octets/帧 min–max | MaxFramesPerSDU | Metadata |
|---|---|---|---|---|---|---|
| 1 | 48 kHz | 7.5\|10，7.5 优先 | 1 | 75 – 100 | 2 | type:1 len:2 data:9800 |
| 2 | 16\|24\|32 kHz | 7.5\|10，10 优先 | 1 | 40 – 80 | 2 | type:1 len:2 data:D200 |
| 3 | 16\|24\|32\|48 kHz | 7.5\|10，10 优先 | 1 | 30 – 155 | 2 | — |
| 4 | 16 kHz | 7.5\|10，7.5 优先 | 1 | 30 – 40 | 2 | — |
| 5 | 48 kHz | 7.5\|10，10 优先 | 1 | 75 – 100 | 2 | — |
| 6 | 16\|24\|32 kHz | 7.5\|10，10 优先 | 1 | 40 – 80 | 2 | — |

句柄（`outputs/switch-28.txt`）：

```
● PACS [xx:xx:xx:xx:cd:af]: Value handle: 0x002e/CCC 0x002f；Value handle: 0x0031/CCC 0x0032
```

### 2.2 ASCS 端点表（成功流样本）

字段顺序与 dumpsys 一致：使能、方向、CIS/ASE 编号、octets/帧、max SDU、max frames、状态；端点上下文为 `Configuration context type: MEDIA`（`outputs/lc3-music-25.txt`、`outputs/lc3-streaming-25.txt`）。

| 样本 | ASE | 方向 | 编号 | Octets/帧 | Max SDU | Max frames | ASE / CIS 状态 |
|---|---|---|---|---|---|---|---|
| 155 字节档 | 1 | sink | 0 / 5 | 155 | 120 | 15 | STREAMING (0x04) / CONNECTED (0x03) / CONFIGURED (0x02) |
| 155 字节档 | 2 | sink | 1 / 6 | 155 | 120 | 15 | 同上 |
| 120 字节档 | 1 | sink | 0 / 9 | 120 | 120 | 15 | 同上 |
| 120 字节档 | 2 | sink | 1 / 10 | 120 | 120 | 15 | 同上 |

上行 source 端点未通话时保持 IDLE（`outputs/switch-28.txt`）：

```
  5    false    source  255 / 65535       0     0         0     IDLE (0x00) …
  8    false    source  255 / 65535       0     0         0     IDLE (0x00) …
```

可用上下文位：`descriptor.mAvailableContexts: 223`（`outputs/lc3-20261213.txt`）。

### 2.3 服务 UUID 清单

- 已出现：`0x1801` GATT 服务变更、`0x1800` GAP、`0x1850` PACS、`0x184E` ASCS、`0x184F` BASS、`0x1844` VCP/VCS（特征 `2b7d` 读 / `2b7e` 写）、`0x1853` LE Audio 相关服务（角色未在素材中拆解）。
- 协调集 `0x1846` CSIS/CSIP：未出现在本批实时 GATT 列表，脚本中作为协调集判据；`0x1855` HAS：未验证。
- vivo 私有 UUID：`0x1100`、`0xeb10`、`0xfd92`、`0x8fd0`、`0x0837`。

## 三、系统侧状态机：LE_AUDIO policy 与组状态

### 3.1 policy 取值含义

对照桥接代码 `work/ksu-vivo/lecheck/route28.txt` 的 `setConnectionPolicy` 调用：

| policy | 含义 | 观测记录 |
|---|---|---|
| 100 | 允许连接（allowed）；`enable()` 先 `allow(p,100)` 再 `connect` | `LE_AUDIO policy changed: 0 -> 100` |
| 0 | 阻止 / 已禁用；切回经典链路时把 LE profile 置 0 | `-1 -> 0`、`100 -> 0` |
| -1 | 未设置 / 回落默认；ACL 断开且无 csip uuid 时回落至此 | `0 -> -1` |

policy 变化原文（`outputs/lc3-20261213.txt`）：

```
[16:59:28.261][09:12:55.920][I][01807] [BluetoothStorageManager] XX:XX:XX:XX:CD:AF: LE_AUDIO policy changed: -1 -> 0
[17:00:10.925][09:13:38.584][I][02095] [BluetoothStorageManager] XX:XX:XX:XX:CD:AF: LE_AUDIO policy changed: 0 -> 100
[17:00:30.923][09:13:58.582][I][02181] [BluetoothStorageManager] XX:XX:XX:XX:CD:AF: LE_AUDIO policy changed: 100 -> 0
[17:00:32.021][09:13:59.680][I][01807] [BluetoothStorageManager] XX:XX:XX:XX:CD:AF: LE_AUDIO policy changed: 0 -> -1
```

### 3.2 组 id、当前组与输出设备观测方法

- 组 id：`LeAudioService` 回调 `group`，桥接侧 `getGroupId()`，成功样本 `group=1`；当前活动组看 `currentlyActiveGroupId:`（`-1` = 无活动 LE 组），输出设备看 `mActiveAudioOutDevice:`，A2DP 活动行为 `vivo TWS 3 Pro <- ACTIVE`。

```
adb shell dumpsys bluetooth_manager | grep -E 'currentlyActiveGroupId|mActiveAudioOutDevice|mCodecConfig|Group \(gID\)|Current state:|Stream config:'
```

### 3.3 一次成功接管的时间轴

关盒回连场景（`outputs/lc3-case-27.txt`，时间戳为 `SystemClock.elapsedRealtime()` 口径）：

| 时刻 | 事件 | 日志原文 |
|---|---|---|
| 1797143831.742 | 上一次 LC3 活动组仍在 | `TwsRoute: LC3 active group=1 output=BluetoothLeAudioCodecConfig [codecName=LC3,…]` |
| 1797143836.006 | 盒体 ACL 回连，检查 policy | `TwsRoute: LC3 case ACL connected, checking policy` |
| 1797143836.017 | policy=100，state=0 | `TwsRoute: LC3 policy=100 state=0` |
| 1797143836.017 | 判定需要重连 | `TwsRoute: LC3 reconnect=true` |
| 1797143839.023 | 激活成功 | `TwsRoute: LC3 activate=true` |
| 1797143840.027 | LE 组 1 成为活动输出 | `TwsRoute: LC3 active group=1 output=…` |

推算间隔：ACL 回连到 policy 生效约 11 ms；policy 允许到 activate 约 3.006 s；activate 到活动输出约 1.004 s。间隔为日志时间戳相减，不含人耳可感知的出声时刻。

CIS 建立侧时间轴（`outputs/lc3-streaming-25.txt`）：

```
14:14:41.580  ConfigureAses: device=xx:xx:xx:xx:cd:af, activated ASE id=1, direction=Sink, max_sdu_size=120, cis_id=255, target_latency=3
14:14:41.580  ConfigureAses: device=xx:xx:xx:xx:cd:af, activated ASE id=2, direction=Sink, max_sdu_size=120, cis_id=255, target_latency=3
14:14:41.799  ProcessHciNotifCisEstablished: CIS established status:0
14:14:41.986  ProcessHciNotifCisEstablished: CIS established status:0
```

## 四、LC3 实际配置与码率口径

### 4.1 配置名读法

`Two-OneChan-SnkAse-Lc3_48_4_High_Reliability` 按 `work/ksu-vivo/lecheck/config26.json` 字段拆分：

| 段位 | 含义 |
|---|---|
| `Two` / `OneChan` / `SnkAse` | 双 ASE、每个 ASE 单声道、Sink 端点（手机 → 耳机下行） |
| `Lc3` / `48` | 编码 LC3（codec format 0x06）、采样率 48 kHz |
| `4` | codec configuration 子配置档位编号（`codec_config_name: Two-OneChan-SnkAse-Lc3_48_4`） |
| `High_Reliability` | QoS 档位（`qos_config_name: QoS_Config_High_Reliability`） |

素材中另见 `Two-OneChan-SnkAse-Lc3_48_6_High_Reliability`（`outputs/lc3-124-live.txt`、`outputs/lc3-case-27.txt`），同为 48 kHz 下行，子配置档位不同。

### 4.2 ConfigureAses 参数

| 参数 | 实测值 | 说明 |
|---|---|---|
| activated ASE id | 1 / 2 | 两个下行端点 |
| direction | Sink | 耳机为接收端 |
| max_sdu_size | 120 | 协商得到的最大 SDU 字节数 |
| cis_id | 255 | 建立前占位值，建立后以 CIS 行编号为准 |
| target_latency | 3 | 目标延迟档位，具体映射未验证 |

### 4.3 实测码率 / SDU / 延迟口径

汇总行（`outputs/switch-28.txt`）与原始字段（`outputs/lc3-124-live.txt`）：

```
ok|系统 LE 组 1|LC3 · 48 kHz · MEDIA · 正在传输，2 个下行端点
ok|下行码率|124 kbps × 2 · 合计 248 kbps
info|SDU|155 字节 · 间隔 10 ms
info|呈现延迟|40 ms · 端到端延迟未测

Stream config: "Two-OneChan-SnkAse-Lc3_48_6_High_Reliability"
Presentation delay for playback (sink): 40000 us
  1    true     sink    0   / 5           155   120       15    STREAMING (0x04)  …
  2    true     sink    1   / 6           155   120       15    STREAMING (0x04)  …
        SDU Interval: 10000
        Sequence number mismatch (count): 0
        Event lost (count): 0
```

口径说明：码率 = 155 字节/帧 × 8 bit × 100 帧/s = 124 kbps/声道，两路合计 248 kbps；SDU 155 字节、间隔 10 ms（`SDU Interval: 10000`，µs）；呈现延迟 `40000 us` = 40 ms，为耳机 sink 侧呈现延迟，**端到端延迟未测**；该样本序列号失配 0、事件丢失 0。另一档 octets/帧为 120（`outputs/lc3-music-25.txt`），对应更低码率档位，未反推未列出的码率数值。

播放确认计数（`outputs/lc3-streaming-25.txt`，`type=26` = BLE_HEADSET 输出）：

```
media block=0   confirmed=true type=26 frames=0
media block=10  confirmed=true type=26 frames=38400
media block=75  confirmed=true type=26 frames=353280
```

## 五、A2DP 侧对照：aptX Adaptive 与其它编码边界

### 5.1 aptX Adaptive 实测转储

```
mCodecConfig: {codecName:aptX-adaptive,mCodecType:16,mCodecPriority:5001,mSampleRate:0x1(44100),mBitsPerSample:0x2(24),mChannelMode:0x2(STEREO),mCodecSpecific1:0,mCodecSpecific2:0,mCodecSpecific3:8192,mCodecSpecific4:167772160}
```

| 字段 | 实测值 | 备注 |
|---|---|---|
| 采样率 / 位深 / 声道 | 0x1(44100) / 0x2(24) / STEREO(0x2) | 该样本 44.1 kHz、24 bit 立体声 |
| codecSpecific3 | 8192 | r22 / 无损优先标记位（桥接代码按 `==8192L` 判定 `r22`） |
| codecSpecific4 | 167772160 | 素材未拆解 |

### 5.2 44.1 kHz 作为 Lossless 候选的判据

探测脚本 `outputs/check-tws-audio.ps1` 同时读取 r22 属性与当前编码：

```powershell
AdaptiveR22Flag=(adb shell getprop persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support)
Adaptive44100=[bool]($active -and $codec -match 'aptX-adaptive.*0x1\(44100\)')
Note='44.1 kHz indicates a candidate Lossless mode only. This does not measure live bitrate or bit accuracy.'
```

- `persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support` 为属性开关，本批未保留返回值（未验证）；44.1 kHz 仅判作「Lossless 候选」，不代表实时码率、位深精度已实测。桥接代码采样率掩码位序 `44.1 / 48 / 88.2 / 96 / 176.4 / 192 / 16 / 24 / 8 / 32`（`work/ksu-vivo/lecheck/route28.txt`）仅为能力枚举位序，不等于全部协商成功。

### 5.3 AAC / SBC / 96 kHz 能力边界

| 编码 / 档位 | 素材结论 | 状态 |
|---|---|---|
| aptX Adaptive 48 kHz / 24 bit | README 记录档位；能力枚举含该位 | 档位有记录，活流样本本批为 44.1 kHz |
| aptX Adaptive 44.1 kHz / 24 bit | 活转储实测出现 | 已观测协商结果，音质未测 |
| 96 kHz / 88.2 / 176.4 / 192 kHz | 仅在可选能力位清单 / 位序表 | 未验证（无协商成功日志） |
| AAC | README 列为可选能力 | 未验证 |
| SBC | README 列为可选能力；私有库 `libSbcLibWrapper.so` 见于 `work/ksu-vivo/origin-lib/` | 未验证（无协商成功日志） |

README 记录「aptX Adaptive 48 kHz / 24 bit」，本批活转储为 44.1 kHz / 24 bit：48 kHz 见于能力/配置记录，44.1 kHz 见于单次活转储，两者不冲突。

## 六、固件与 codec 支持：六版固件对照

清单取自 `outputs/firmware24.txt`，平台取 APPUHDR 头内字符串，模块清单为固件内 `download_*.edkcs` 符号。

| 固件文件 | 体积（B） | SHA256（前 16 位） | 版本串 | 平台 | 固件内 codec 模块（摘录） |
|---|---|---|---|---|---|
| 2.12.2.bin | 3,134,320 | 1ee048624fb970ed5 | 7.129 | QCC517Xx | `csisi`、`download_aptx_adaptive_r3_decode.edkcs`、`download_lc3_decode_sco_iso.edkcs!`、`download_lc3_encode_sco_iso.edkcs` ×2 |
| 2.12.6.bin | 3,138,388 | a5be342e7a07a821 | 7.13 | QCC517Xx | 同上 |
| 3Pro3.8.6.bin | 3,579,636 | 7c8b0b52129f6b5f | 7.144 | QCC517Xx | 同上 |
| 3Pro3.9.7.bin | 3,594,184 | 5e1c74fed7486cfb | 7.144 | QCC517Xx | 同上 |
| 2.58.3.bin | 3,479,068 | 639cee03a1a8e469 | 7.022 | QCC308Xx | `csisi`、`download_aptx_adaptive_decode_sco_iso.edkcs&`、`download_aptx_adaptive_r3_decode.edkcs`、`download_lc3_decode_sco_iso.edkcs!`、`download_lc3_encode_sco_iso.edkcs!` |
| 2.58.5.bin | 3,589,480 | 2d077ef3e994b39 | 7.014 | QCC308Xx | 同 2.58.3 |

平台头摘录：

```
QCC517Xx: b'APPUHDR5\x00\x00\x00$QCC517Xx…' ｜ QCC308Xx: b'APPUHDR5\x00\x00\x00(QCC308Xx…'
```

静态 PAC 解析对照见 `outputs/lc3-pac-decoded.json`：前四版（517x）PAC 偏移可与实时 6 条 PAC 对应；2.58.3 / 2.58.5（308x）`matches_to_live_6_PACs` 为空数组，PAC 行结构不完全一致。**「固件里带 LC3 解码/编码模块」不等于「手机侧能协商 LC3」**：固件模块只说明耳机侧具备下载能力，手机侧能否走通 ASCS → ConfigureAses → CIS → 活动 LE 输出，仍取决于 ColorOS 栈的 policy、组建立与双链路共存判定（见第三、七章）；517x 与 308x 固件分别对应哪只耳机、在哪台手机上协商，素材未逐项标注，记为未验证。

## 七、失败模式与根因

| # | 现象 | 日志原文 | 触发条件 | 规避做法 |
|---|---|---|---|---|
| 1 | `NegativeArraySizeException(-1)` | `[BluetoothServiceJni] java.lang.NegativeArraySizeException: -1`（`09:12:55.816`） | policy 仍为 `-1` 时进入读取/分配路径，拿到长度 `-1`；完整堆栈未拿到，根因细节未验证 | 先由桥接层把 LE policy 置 100 并重连，再读取 LE 组/端点状态 |
| 2 | BR coexist 不支持，跳过游戏配置 | `client.cc:1501]SetGameConfigAndStartStream: BR coexist not supported, skip` | `connectionReady: group_id:1, deviceDualModeSupport: false CheckNeedBrCoexist: true`（`outputs/lc3-24.txt`） | 本批只能依赖常规 MEDIA 高可靠档位；BR/LE 双链路同时保持未验证 |
| 3 | policy 回落 -1 | `LE_AUDIO policy changed: 100 -> 0`；`0 -> -1` | ACL 断开后策略回退；协调集（CSIS）信息缺失时进一步回落 `-1` | 重连前确认 `0x1846` 已被系统记录；脚本侧用关盒保护保持既有配对 |
| 4 | removeBond 无 csip uuid | `OplusLeAudioRemoteDevice] removeBond without any uuid or csip uuid but bonded when acl disconnect` | ACL 断开时仍 bonded，但内存中无任何 UUID / csip uuid，触发去绑 | 保留关盒保护；未发现 CSIS 时不要反复断开重连，避免配对被清 |
| 5 | 直连 LE 配对失败 / 不报 LE UUID | `Clearing security flags for xx:xx:xx:xx:cd:af on pairing failure`；`LE audio not supported, no need to report any UUIDs` | `createBond transport=2`(LE) 首配失败（NONE）；二次 LE 配成（SC）后栈仍判非 LE Audio，不上报 UUID | 先走 BR/EDR 完成基础配对，再由桥接层接管 LE profile；不依赖裸 LE 直配建 LEA |
| 6 | 无特权进程读 PAC 被拒 | `PAC read unavailable java.lang.SecurityException: Neither user 10542 nor current process has android.permission.BLUETOOTH_PRIVILEGED.` | 普通应用进程读 PACS 特征，缺 `BLUETOOTH_PRIVILEGED` | PAC 能力以 `dumpsys bluetooth_manager` 系统转储为准；普通应用只读广播与服务列表 |
| 7 | GATT 主动断开 reason 0x16 | `OnGattDisconnected: xx:xx:xx:xx:cd:af, autoconnect false, reason 0x16, connection state DISCONNECTING (0x03)` | 探测链路主动断开，`autoconnect false`，样本未进入 ConfigureAses | 重连走系统 LE profile 与桥接重连脚本，不复用裸 GATT 连接 |

## 八、复现步骤（只读探测 + 模块脚本）

前提：开发者选项、USB 调试已开，耳机已配对；除模块自身脚本外不写系统分区。

### 8.1 系统侧只读探测

```
adb shell dumpsys bluetooth_manager | grep -E 'State:|Profile:|mActiveDevice|mCodecConfig|Group \(gID\)|Current state:|Configuration context type:|Stream config:|== CISes|currentlyActiveGroupId|mActiveAudioOutDevice|SDU Interval|Presentation delay'
adb shell getprop persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support; adb shell getprop | grep -iE 'leaudio|le_audio|aptxadaptive|bt.lea.'
```

### 8.2 只读探测 Activity

独立探测包 `local.vivo.lecheck`（`work/ksu-vivo/lecheck/AndroidManifest.xml`，组件 `.Check`，导出且需 `android.permission.DUMP`）：

```
adb shell am start -n local.vivo.lecheck/.Check                                            # 扫描已配对 vivo / iQOO 耳机，不改配对
adb shell am start -n local.vivo.lecheck/.Check --ez pair true                             # 等待已核实 LE Audio 广播并尝试 LE 配对
adb shell am start -n local.vivo.lecheck/.Check --es inspect "<设备后缀>"                  # 读取目标 GATT 服务
adb shell am start -n local.vivo.lecheck/.Check --ez media true                            # 48 kHz 双声道测试音，确认 BLE_HEADSET 输出
adb shell am start -n local.vivo.lecheck/.Check --ez volume true                           # 读 VCS（0x1844 / 2b7d 读、2b7e 写）
```

桥接面板入口（模块安装后）：

```
adb shell am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix CD:AF --ez openPanel true
```

### 8.3 模块内诊断与链路脚本（root）

```
adb shell su -c 'sh /data/adb/modules/vivotws_ksu/diagnostics.sh'        # 汇总快照：系统信息、属性、组与端点、原生日志关键字
adb shell su -c 'sh /data/adb/vivotws_ksu/lc3.sh status'                 # LC3 档位：normal / high(155) / low(75) / unknown
adb shell su -c 'sh /data/adb/vivotws_ksu/reconnect.sh CD:AF auto'       # 后台请求 LE 重连（参数：地址后缀 + auto）
```

PC 侧编码对照：`powershell -ExecutionPolicy Bypass -File outputs/check-tws-audio.ps1`。

### 8.4 复现观测点

广播 `ids=` 是否含 `184e 1850 1844 184f 1853`；GATT `services status=0`；policy 三档取值；组 `group=1` / `currentlyActiveGroupId` / `mActiveAudioOutDevice`；流 `ConfigureAses`、`CIS established status:0`、`STREAMING (0x04)`、`media block=… confirmed=true`；A2DP `mCodecConfig` 的 codecName / 采样率 / 位深 / 声道。

## 九、边界声明与未验证项

### 9.1 本次改动范围

未替换蓝牙 HAL、音频 HAL；未替换 APEX；未刷写或修改耳机 DSP / 耳机固件；未修改全局系统配置。模块通过 ART hook 注入系统设置类应用，脚本只在 `/data/adb/vivotws_ksu` 与模块目录内写状态与日志；LC3 档位脚本通过 `mount --bind` 挂载两份 LE Audio JSON 配置，`stock` 档可解绑还原（`module/lc3.sh`）。

### 9.2 「链路已建」与「音质 / 延迟已达标」的分界

| 结论等级 | 本批可下的结论 | 不能据此推出 |
|---|---|---|
| 链路已建 | GATT 可枚举 PACS/ASCS；组 1 可建立；样本中 CIS `status:0`、两路 ASE `STREAMING`、SDU 间隔 10 ms、无失配/丢失 | 不能推出音质达标、延迟达标 |
| 编码已协商 | LC3 48 kHz 下行，155 字节/帧档 124 kbps ×2；aptX Adaptive 活样本 44.1 kHz / 24 bit | 不能推出码率恒定、位深精度无损 |
| 未验证项 | 端到端延迟；官网 55 ms 对照；96 kHz / AAC / SBC / 88.2 / 176.4 / 192 kHz 协商结果；HAS(0x1855)；517x 与 308x 固件对应耳机；`target_latency=3` 映射；VCS 写入回读逐项稳定性 | — |

### 9.3 主要证据文件（相对取证根目录）

- 取证脚本与反编译参考：`work/le-investigation/le-filter.txt`（GATT 枚举与 PAC 权限拒绝）、`work/le-investigation/ext.txt`、`work/lea-review/core.txt`（定点检索）；`work/ksu-vivo/lecheck/route28.txt`（policy、能力位序、链路判定）、`config26.json`、`scenes26.json`、`Check.java`、`AndroidManifest.xml`（探测组件）。
- 实时日志：`outputs/lc3-20261213.txt`（policy 回落、aptX Adaptive 转储、崩溃点）、`lc3-streaming-25.txt`（ConfigureAses、CIS、播放计数）、`lc3-direct-le.txt`（扫描、GATT 列表、LE 直配失败）、`lc3-124-live.txt`（155 字节档 SDU、呈现延迟）、`lc3-music-25.txt`（120 字节档 ASE 行）、`lc3-case-27.txt`（回连接管时间轴）、`lc3-24.txt`（dualModeSupport / reason 0x16）。
- 能力与固件：`outputs/lc3-pac-live.txt`（实时 PACS）、`lc3-pac-decoded.json`（静态 PAC 偏移）、`switch-28.txt`（句柄、IDLE 端点、汇总行）、`firmware24.txt`（六版固件体积/哈希/版本/平台/模块）、`qcc-firmware-map.json`（分区映射）、`check-tws-audio.ps1`（只读探测）。
- 仓库内脚本：`module/lc3.sh`、`module/reconnect.sh`、`module/diagnostics.sh`。
