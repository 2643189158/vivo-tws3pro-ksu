# vivo TWS 3 Pro 设备控制协议：GAIA 命令 + dcpkg 设备定义包与模块桥接实现

> 取证根目录：本机 Codex 2026-11-02 输出目录（`github-plugin-github-openai-curated-remote-4`）。下文证据路径均为相对该目录的形式，不写绝对盘符路径。
> 适用机型：vivo TWS 3 Pro（`manifest.id = vendor.vivo.tws3pro`，`displayName = vivo TWS 3 Pro`）。
> 口径：命令号、载荷、回包结论只登记素材中确有依据的条目；未覆盖的标「未验证」。第三方 PC 端记录基于 TWS 3e / TWS 5 真机，与本机 TWS 3 Pro 不能直接划等号，差异见第 8 节。
> 蓝牙地址一律打码，例：`A4:90:CE:**:**:AF`。

## 1. 协议分层总览

控制链路分四层：系统蓝牙服务只负责底层链路，GAIA 帧与命令语义由桥接应用（bridge.apk）解释，设备功能表由 dcpkg 定义包声明，系统耳机面板经 hook 转发到桥接应用。

| 层 | 职责 | 主要实现方 | 素材依据 |
|---|---|---|---|
| 蓝牙链路层 | BR/EDR RFCOMM 建链，私有 UUID 提供字节流；GATT 通道仅为 iOS/第三方记录，本项目 Android 路径未使用 | 系统蓝牙服务 `com.android.bluetooth`（AOSP 蓝牙栈 + vivo 扩展） | `work/tws3pro-package/definition.json` → `protocol.transport`；`work/TWS-Pods-PC/vivo/PROTOCOL.md` §1、§1.1 |
| vivo 厂商帧层 | GAIA 封装：前导 `FF`、版本、flags、长度、vendor、命令号、载荷；拆包/粘包重组、可选异或校验 | 桥接应用 `com.Fusion.Btremix`（bridge.apk）内协议栈；编解码对照 `work/TWS-Pods-PC/vivo/vivo_protocol.py` 的 `frame()` / `Decoder` | `definition.json` → `protocol.framing`；`vivo_protocol.py` 第 267–357 行 |
| 命令/事件层 | 命令号 → 载荷字段 → 回包解码映射；查询（QUERY）、设置（SET）、ACK、REPORT 的对应关系 | dcpkg `definition.json` 的 `messages` / `transactions` / `states` / `actions`，桥接层按表解释 | `definition.json` → `protocol.transactions`、`states`、`actions` |
| 系统 UI 层 | 面板分段控件、进度条、文本、按钮；读写请求经 ART hook 转发到桥接应用 | `com.oplus.melody`（系统耳机服务）、`com.oplus.wirelesssettings`（蓝牙设置）；桥接 `com.Fusion.Btremix`；配套组件 `com.android.vivo.tws.vivotws` | 仓库 `module/common.sh`、`module/activate.sh`；`definition.json` → `ui` |

链路要点：

- RFCOMM 私有服务 UUID：`00000837-d102-11e1-9b23-00025b00a5a5`（不是标准 SPP `00001101-…`）。
- 命令位段：`0x01xx`=设置、`0x02xx`=查询、`0x8xxx`=响应/通知；`report = query | 0x8000`。
- vendor：GAIA 通用 `0x000A`（握手用），vivo 私有 `0x001B`（其余命令用）。

## 2. GAIA 帧结构

### 2.1 帧头字段（Compact GAIA）

RFCOMM 路径帧格式：`FF [ver] [flags] [len] [vendor_hi] [vendor_lo] [cmd_hi] [cmd_lo] [payload...] [(checksum)]`。

| 字段 | 宽度 | 取值 / 说明 | 素材依据 |
|---|---|---|---|
| 前导 `header` | 1 字节 | 固定 `0xFF`（255） | `definition.json` → `framing.header = 255`；`vivo_protocol.py` `PREAMBLE` |
| `ver` | 1 字节 | 握手、注册通知链、电量为 v4；其余控制帧为 v3 | `framing.controlVersion = 3`、`handshakeVersion = 4`；`PROTOCOL.md` §1 |
| `flags` | 1 字节 | 实际通信恒 `00`；`0x01`=末尾附 1 字节异或校验，`0x02`=长度域扩为 2 字节 | `lengthExtensionFlag = 2`、`checksumFlag = 1`；`PROTOCOL.md` §1 |
| `len` | 1（或 2）字节 | 载荷长度，不含帧头与命令字；Compact GAIA 载荷上限 254 字节 | `vivo_protocol.py` `frame()` 校验 |
| `vendor` | 2 字节，大端 | `0x000A`=GAIA 通用，`0x001B`=vivo 私有 | `framing.vendor = 27` |
| `cmd` | 2 字节，大端 | 命令号，大端排列 | `framing.commandWidth = 2` |
| `payload` | `len` 字节 | 命令参数，结构见第 3 节 | `protocol.messages` |
| `checksum` | 0/1 字节 | 启用校验标志时对前面所有字节异或，附末尾；本项目定义未声明启用 | `vivo_protocol.py` `_xor()`、`Decoder.offer()` |

版本用错不会报错，耳机直接不回包，表现为「超时」，易误判成「该型号不支持」。电量查询 `0x0207` 恒为 v4，不随代际变化，不要归进「其余控制帧 v3」。

### 2.2 分包与重组

重组逻辑对照 `vivo_protocol.py` `Decoder.offer()`，桥接层口径相同：

| 步骤 | 处理 |
|---|---|
| 去前导噪声 | 缓冲区头部非 `FF` 的字节按噪声丢弃，直到找到前导 |
| 判头长 / 取长度 | 按 `flags & 0x02` 判头部 4 或 5 字节；普通帧长度取第 3 字节，扩展帧取第 3、4 字节拼 16 位；整帧 = 头部 + 4 字节（vendor 2 + cmd 2）+ 载荷 + 校验字节（0/1），单帧上限 65544 字节 |
| 粘包/拆包 / 坏帧 | 不足一帧等待后续；够一帧拆出并循环处理；启用校验时异或不符的整帧丢弃，不向上抛 |
| 命令字复用 | `0x0202` 兼注册通知-开始与双击查询，`0x0203` 兼注册通知-查询与佩戴查询；按载荷形态区分（空/短帧=注册 ACK，`[00 L R]`=双击配置，`[.. state]`=佩戴检测） |

### 2.3 帧示例（字段拆解）

标注「拼装示例」的帧，字节顺序依据帧格式与定义字段，真机回包以实际收到的 `0x8xxx` 帧为准。

**握手请求**（v4 / vendor `0x000A`，拼装示例）：`FF 04 00 00 00 0A 03 00`——`FF` 前导、`04` ver=4、`00` flags、`00` len=0、vendor `0x000A`、cmd `0x0300`；事务 `handshake` 请求 768（`0x0300`），回包期望 33536（`0x8300`），超时 1500 ms。

**电量查询**（v4 / vivo vendor，`PROTOCOL.md` §1 真机记录）：`FF 04 00 00 00 1B 02 07`——ver=4，len=0，vendor `0x001B`，cmd `0x0207`。

**电量回包 `0x8207` 载荷**（`PROTOCOL.md` §4.1；本机日志 `twstrace.log` 读数 94/94/255、91/92/255）：

| 字节序 | 含义 | 本机记录 |
|---|---|---|
| `[0]` | 保留/状态字节 | `00`（依据 `PROTOCOL.md`） |
| `[1]` | 左耳电量百分比 | `0x5E`=94、`0x5B`=91 |
| `[2]` | 右耳电量百分比 | `0x5E`=94、`0x5C`=92 |
| `[3]` | 充电盒电量；`0xFF`=无效 | `FF`=255（盒电量未回传） |
| `[4]` | 充电位：bit0=左、bit1=右、bit2=仓 | 本机日志未拆解，未验证 |

解析闸门：百分比 >100 或字节 `0xFF` 视为部件缺失/无效，不显示成 0；无效值保留旧读数并置灰（缓存策略 `PROTOCOL.md` §11）。

**降噪设置**（v3，拼装示例）：`FF 03 00 02 00 1B 01 30 02 03`——ver=3，len=2，vendor=0x001B，cmd=0x0130；载荷 `mode=02`（通透）、`reduceModel=03`（本项目固定后缀 3）。

## 3. 命令面（按本项目实际功能整理）

命令号同时给 `definition.json` 十进制原值与十六进制；「回包结论」按 `expectsResponse` 与 `expectedCommands` 登记：有回包=等待 ACK/REPORT；只写=不等 ACK；无回包=查询已发出但本机未收到状态帧。

### 3.1 电量

| 功能 | 事务 | QUERY | 回包 | 载荷 / 解码 | 实测结论 | 证据 |
|---|---|---|---|---|---|---|
| 左耳电量 | `queryBattery` | `0x0207`（519） | `0x8207`（33287） | 回包 `[1]`；`0xFF` 无效 | 有回包；日志读到 94/91 左右 | `states.battery.left`；`twstrace.log` |
| 右耳电量 | `queryBattery` | `0x0207` | `0x8207` | 回包 `[2]`；`0xFF` 无效 | 有回包；日志读到 94/92 左右 | `states.battery.right` |
| 充电盒电量 | `queryBattery` | `0x0207` | `0x8207` | 回包 `[3]`；`0xFF` 无效 | 有查询路径；盒位恒 `FF`，未回传实时值 | `states.battery.case`；`twstrace.log` |

### 3.2 降噪模式（降噪 / 关闭 / 通透）

| 功能 | 事务 | SET | QUERY | 回包 | 载荷 / 解码 | 实测结论 | 证据 |
|---|---|---|---|---|---|---|---|
| 当前降噪模式 | `setAnc` / `queryAnc` | `0x0130`（304） | `0x0230`（560） | `0x8130`（33072）、`0x8230`（33328） | SET `[mode, reduceModel]`；模式 `0`降噪、`1`关闭、`2`通透；本项目 `reduceModel=3`；回包 `[1]` 映射模式 | 有回包；README 记录三档已发送成功、听感正常 | `actions.setAnc`、`states.ancMode`；`PROTOCOL.md` §4.2 |

注意（`PROTOCOL.md` §4.2 仲裁结论）：

- 切当前模式一律用 `0x0130`。`0x0131` 是长按/三击命令（`set_long_press`/`set_triple_press`），不是独立降噪命令；`0x010C` 只改降噪配置项，不出声切换。
- `0x0131` 相关事务：`queryLong`（载荷 `05`）、`queryTriple`（载荷 `06`），命令 `0x0231`（561），回包 `0x8231`（33329）；本项目只登记查询，未登记对应 SET 写入。

### 3.3 手势（左/右双击、捏按）

| 功能 | 事务 | SET | QUERY | 回包 | 载荷 / 解码 | 实测结论 | 证据 |
|---|---|---|---|---|---|---|---|
| 左耳双击 | `setGestureleft` / `queryGestures` | `0x0102`（258） | `0x0202`（514） | `0x8202`（33282） | 左耳动作码 `0x00`语音助手、`0x01`播放/暂停、`0x02`上一首、`0x03`下一首、`0x06`无；回包 `[1]` | 查询有回包；写入 `expectsResponse=false`（只写），实际回读待确认 | `messages.gestureleft`、`states.gesture.left` |
| 右耳双击 | `setGestureright` / `queryGestures` | `0x0102`（258） | `0x0202` | `0x8202` | 右耳动作码 `0x10`语音助手、`0x11`播放/暂停、`0x12`上一首、`0x13`下一首、`0x16`无；回包 `[2]` | 同左耳：查询有回包，写入只写，回读未完全确认 | `messages.gestureright`、`states.gesture.right` |
| 捏按（触摸操作映射） | `setHold` / `queryButtons` | `0x0150`（336） | `0x0250`（592） | `0x8150`（33104）、`0x8250`（33360） | SET `[selector, function]`；功能码 `0`全部关闭、`1`仅拒接来电、`2`仅接听/挂断、`3`通话控制、`4`仅播放/暂停、`5`播放与拒接、`6`播放与接听、`7`播放及通话控制；回包 `[2]` | 有回包；手势可读取，写入被桥接接受，回读待确认 | `messages.holdSet`、`states.gesture.hold` |

> `0x8202` 是配置变更上报，不是「敲一下耳机」的触摸事件；耳机不推送敲击事件帧（`PROTOCOL.md` §4.3）。

### 3.4 测温（单次测量 / 持续测温）

| 功能 | 事务 | SET / QUERY | 回包 | 载荷 / 解码 | 实测结论 | 证据 |
|---|---|---|---|---|---|---|
| 单次测温触发 | `measureTemperature` | 触发 `0x0240`（576），载荷 `00` | `0x8240`（33344） | 状态字节 `[1]` 映射测量完成/采集中/请保持佩戴/失败/环境温度不适/请重新佩戴；温度由 `[6]`、`[7]` 两段查表得 30.72–35.83 °C | 有回包，超时 10000 ms；已能触发实测，需先佩戴五分钟以上 | `transactions.measureTemperature`、`states.temperature`、`states.temperature.status` |
| 持续测温开关 | `setTempSwitch` / `queryTempSwitch` | SET `0x0141`（321）；QUERY `0x0241`（577） | `0x8241`（33345） | `[1]`：`0`关闭、`1`开启 | 查询有回包；SET 只写；开/回读/关均正常 | `messages.temperatureSwitch`、`states.temperature.continuous` |

### 3.5 佩戴检测、抗风噪、游戏低延迟、编码状态

| 功能 | 事务 | SET | QUERY | 回包 | 载荷 / 解码 | 实测结论 | 证据 |
|---|---|---|---|---|---|---|---|
| 佩戴检测开关 | `setWearMonitor` / `queryWearMonitor` | `0x0103`（259） | `0x0203`（515） | `0x8103`（33027）、`0x8203`（33283） | `[1]`：`0`关闭、`1`开启 | 查询有回包；SET 有回包期望；读取正常，写入尚未实测。第三方记录另有实时佩戴 `0x020D`/`0x820D`（bit0 左在盒、bit1 右在盒、bit2 左佩戴、bit3 右佩戴），本项目未登记、未验证 | `messages.WearMonitorValue`、`states.extra.wearmonitor`；`PROTOCOL.md` §4.6 |
| 抗风噪 | `queryAntiWind` | — | `0x025E`（606） | `0x825E`（33374） | `[1]`：`0`关闭、`1`开启 | 已登记查询；本机未收到状态回包，只读提示 | `states.extra.antiwind`；README 已知限制 |
| 游戏低延迟 | `queryLowLatency` | — | `0x0251`（593） | `0x8251`（33361） | `[1]`：`0`关闭、`1`开启 | 已登记查询；本机未收到状态回包，只读提示 | `states.extra.lowlatency` |
| 编码/音质模式 | `queryCodec` | — | `0x025C`（604） | `0x825C`（33372） | `[1]`：`0`关闭或未选择、`1`aptX Adaptive、`2`aptX Lossless、`3`LDAC、`4`AAC、`5`LHDC V5、`6`LHDC Lossless | 已登记查询；本机未收到状态回包，只读提示 | `states.extra.codec` |

### 3.6 固件版本查询（第三方记录）

| 功能 | 命令（第三方记录） | 回包 | 本机状态 | 证据 |
|---|---|---|---|---|
| 固件版本 | QUERY `0x021C` | REPORT `0x821C` | 定义表未登记该事务；`0x021C` 来自 TWS 3e 实测，本机未验证 | `PROTOCOL.md` §4.8；`protocol.initialize` |

第三方回包为紧凑二进制（非字符串），例 `00 01 02 03 04 05 09 0C` → 2.5.9（`[2]`主、`[5]`次、`[6]`修订）；解析应加合理性闸门，三段都 ≤99 才当版本号。

### 3.7 初始化序列

`protocol.initialize` 登记的建链后发送顺序：

| 序 | 事务 | 命令 | 版本 | 说明 |
|---|---|---|---|---|
| 1 | `handshake` | `0x0300` | v4 / vendor `0x000A` | 等 `0x8300`；握手超时说明通道不是活的 GAIA 通道 |
| 2–6 | `registerStart/Query/Enable/Notify/End` | `0x0202`~`0x0206` | v4 | 注册通知链，空载荷；不发则耳机不主动推 report 帧 |
| 7 | `queryBattery` | `0x0207` | v4 | 查电量 |
| 8 | `queryAnc` | `0x0230` | v3 | 查降噪 |
| 9 | `queryGestures` | `0x0202` | v3 | 查双击 |
| 10 | `queryButtons` | `0x0250` | v3 | 查捏按 |
| 11–12 | `queryLong` / `queryTriple` | `0x0231` 载荷 `05` / `06` | v3 | 查长按 / 三击循环集合 |
| 13 | `queryTempSwitch` | `0x0241` | v3 | 查持续测温 |
| 14 | `queryWearMonitor` | `0x0203` | v3 | 查佩戴检测开关 |
| 15–17 | `queryAntiWind` / `queryLowLatency` / `queryCodec` | `0x025E` / `0x0251` / `0x025C` | v3 | 本机均无状态回包 |

> 第三方记录存在「不发注册链」的代际分支（TWS 5 家族默认 v4），本项目定义表按上面的发链路径实现。

## 4. dcpkg 设备定义包

### 4.1 包结构

`.dcpkg` 是 ZIP 容器（魔数 `PK\x03\x04`），内部由清单、定义 JSON、可选资源组成。以 `work/vivo-tws3pro-v8a.dcpkg` 为例：

| 内部条目 | 大小（解压后） | 作用 |
|---|---|---|
| `package.json` | 92 B | 包清单：`packageFormat`、`id`、`version`、`entry`（入口定义文件名） |
| `definition.json` | 226803 B | 设备定义主文件：协议、状态、动作、UI 树 |
| `assets/icon.png` | 77612 B | 设备图标资源 |

`package.json`（`work/tws3pro-package/package.json`）：`{"packageFormat":1,"id":"vendor.vivo.tws3pro","version":"1.3.1","entry":"definition.json"}`。

### 4.2 definition.json schema 与关键字段

| 节点 | 关键字段 | 说明 |
|---|---|---|
| `manifest` | `id`、`displayName`、`version`、`schemaVersion`、`capabilities`、`matchers`、`description` | 设备身份与能力；`matchers` 名称精确匹配（`nameExact` = `vivo TWS 3 Pro`，优先级 200） |
| `protocol` | `endianness`（big）、`transport`、`framing`、`messages`、`transactions`、`initialize` | 链路与帧参数、事务表、启动序列；`messages` 定义载荷字段（`ancSet`、`gestureleft`、`gestureright`、`holdSet`、`temperatureSwitch`、`WearMonitorValue`），`transactions` 登记命令号、版本、载荷、期望回包、是否等响应、超时 |
| `states` | `type`/`displayName`/`unit`/`notify.commands`/`notify.decode`/`default` | 回包解码：订阅命令号、取字节位置、枚举映射、无效默认文案 |
| `actions` | `displayName`/`parameters`/`transaction`/`refresh`/`arguments` | 写操作：绑定事务、入参映射、写完刷新哪些查询 |
| `ui` | 节点 `section`/`progress`/`segmented`/`text`/`button`，带 `state`/`action`/`options` | 面板布局；`text` 只读，`segmented` 可写 |
| `melody` | `panel`、`anc`、`support` | 面板标题、降噪档位映射、桥接模式（`mode = bridge`、`supportSpp = false`、产品 ID、UUID） |

解码示例：`states.battery.left` 订阅 `33287`（`0x8207`），取载荷第 1 字节，等于 `255` 判无效；`states.ancMode` 订阅 `33072`/`33328`，取第 1 字节映射 `0→anc、1→off、2→transparency`。

### 4.3 为什么桥接应用要把 dcpkg 塞进自己的数据目录

bridge.apk 是通用协议中心，设备定义不编译进 APK；运行时按私有数据目录下的 dcpkg 加载。激活链路（仓库 `module/common.sh` `seed_bridge()`、`module/activate.sh`）：

| 步骤 | 路径 / 动作 |
|---|---|
| payload 暂存 | 模块 `payload/device.dcpkg` → `$ACTIVE/payload/device.dcpkg`（`/data/adb/vivotws_ksu/payload/`），权限 600 |
| 桥接数据目录 | 桥接包 `com.Fusion.Btremix` 私有目录 `/data/user/0/com.Fusion.Btremix/files/` |
| 定义包落点 | `files/device-packages/vendor.vivo.tws3pro.dcpkg`（先写 `.tmp`、改属主权限、再原子改名） |
| 设置偏好 | `files/datastore/device_center_settings.preferences_pb`，首次从 `initial.preferences_pb` 播种 |

文件名与 `manifest.id` 对应，桥接据此识别设备定义；定义不进 APK，换设备定义时只替换数据包、不动桥接程序。

### 4.4 dcpkg 版本演进（v2 → v8a）

| 包文件 | 包体积 | definition.json | 资源 | 说明 |
|---|---|---|---|---|
| `work/vivo-tws3pro-v2.dcpkg` | 2055 B | 9789 B | 无 | 最小定义：仅电量、降噪框架 |
| `work/vivo-tws3pro-v3`~`v6.dcpkg` | 1843–2275 B | 同量级 | 无 | 最小定义，条目未扩充 |
| `work/vivo-tws3pro-v7.dcpkg` | 90762 B | 102001 B | `icon.png` 77612 B | 开始带图标，定义条目扩充 |
| `work/vivo-tws3pro-v8` / `v8a.dcpkg` | 93887 / 98533 B | v8a 226803 B | 图标 77612 B | 当前包为 v8a；`outputs/vivo-tws3pro.dcpkg`（98533 B）与 v8a 同体积 |
| `work/tws3pro-package/definition.v1.2.backup.json` | — | 226803 B | — | 旧版备份，`version = 1.2.0`，已含手势、测温能力 |
| `work/failed-package/definition.json` | 包内 9789 B | 9789 B | 无 | 失败包：`version = 1.0.0`，能力仅电量、降噪，事务只到查询按钮；缺测温/佩戴/抗风噪/低延迟/编码等条目 |

体积从约 2 KB 到 98 KB 说明：早期包只描述电量与降噪最小回路；v7 起并入图标；v8a 定义体积主要来自手势、测温两段枚举查表、佩戴、抗风噪、低延迟、编码状态等解码表。失败包条目不全，桥接加载后面板缺定义可映射；具体加载校验报错文本素材未留存，标未验证。

## 5. 桥接实现要点

### 5.1 系统 UI 请求 → GAIA 命令的翻译

桥接层以 `definition.json` 为唯一映射表：

| 方向 | 定义表依据 | 桥接动作 |
|---|---|---|
| 读（状态展示） | `states.<state>.notify.commands` 与 `notify.decode` | 订阅 `0x8xxx` 回包，按 `decode` 取字节、查枚举，回填面板；无效值走 `default` 或置灰 |
| 写（控件操作） | `actions.<action>.transaction` → `transactions.<tx>`；`arguments` 映射入参 | 组装 `0x01xx` 设置帧，载荷取自 `messages` 结构；写完按 `refresh` 列表重发查询 |
| 面板布局 | `ui` 树节点 `type` + `state`/`action`/`options` | `segmented` 绑定可写动作；`text` 只读；`button` 触发一次性动作（测量体温、刷新） |

实例：降噪分段控件绑定 `state = ancMode`、`action = setAnc`；`setAnc` 事务 `0x0130`，消息 `ancSet`，`mode` 来自选项，`reduceModel` 固定 `3`；写完刷新 `queryAnc`。

### 5.2 超时与重试

各事务登记的超时（`timeoutMs`）：

| 事务类别 | 超时 | 备注 |
|---|---|---|
| 握手、电量、降噪、长按/三击、测温开关、佩戴开关 | 1500 ms | `handshake`/`queryBattery`/`queryAnc`/`setAnc`/`queryLong`/`queryTriple`/`queryTempSwitch`/`setTempSwitch` |
| 手势/按钮查询、捏按设置 | 1200–1800 ms | 查询 1200 ms；`setGestureleft`/`setGestureright`/`setHold` 1800 ms；佩戴写入 `setWearMonitor` 2200 ms |
| 佩戴查询、抗风噪、低延迟、编码查询 | 1100 ms | 等待窗口短，未回包即按无状态处理 |
| 单次测温 | 10000 ms | 测量耗时最长 |

- `expectsResponse = false` 的事务（左右双击写入、持续测温写入）不等 ACK，发完即走；不代表耳机一定接受，需靠后续查询回读确认。
- 素材未见桥接层单条命令的重试计数与退避策略，标未验证。`caseguard.sh` 是进程注入熔断（一分钟内同目标最多注入三次，超限暂停），属加载保护，不是协议重试。

### 5.3 与官方 App 争抢控制通道导致超时

- GAIA 控制通道独占：官方配套应用（`com.android.vivo.tws.vivotws` 及原版组件）与 bridge.apk 同时占用时，耳机只响应其中一条链路，另一方查询/设置等到超时；README 已知限制：不建议同时开。
- 超时不等于不支持：也可能是帧版本用错、通道退化（建链成功但不回 GAIA 帧），或耳机未实现该路径（见第 6 节）。

## 6. 已确认不可用 / 无状态回包的查询清单

下列条目面板只能给只读提示：查询已登记但本机未收到状态回包，或命令路径在第三方记录中已被证伪。

| 功能 | 命令 | 现象 | 界面处理 | 依据 |
|---|---|---|---|---|
| 抗风噪 | `0x025E` → 期望 `0x825E` | 耳机未返回状态，默认「耳机未返回状态」 | `ui` 节点 `text`，只读 | `states.extra.antiwind`、`ui` |
| 游戏低延迟 | `0x0251` → 期望 `0x8251` | 同上 | `text`，只读 | `states.extra.lowlatency`、`ui` |
| 编码/音质模式 | `0x025C` → 期望 `0x825C` | 同上；枚举表已备但无回包 | `text`，只读 | `states.extra.codec`、`ui` |
| 双连列表 / 开关 | `0x0249`、`0x014C`（第三方记录） | TWS 3e 双双超时：双连硬件常开、无开关路径；本项目定义表未登记 | 不显示双连控件，不发起查询 | `PROTOCOL.md` §4.9；`vivo_features.py` `KNOWN_FORCED` |
| 游戏模式旧命令 | `0x0220` | TWS 3e 查询超时，语义未知，已证伪 | 不使用 | `PROTOCOL.md` §6 |
| 噪声占位命令 | `0x0132`、`0x0133` | 无响应，证伪 | 不使用 | `PROTOCOL.md` §6 |
| 实时佩戴状态 | `0x020D` → `0x820D`（第三方记录） | 定义表未登记，本机未验证 | 面板不展示实时佩戴 flags | `PROTOCOL.md` §4.6 |
| 固件版本 | `0x021C` → `0x821C`（第三方记录） | 定义表未登记，本机未验证 | 不提供版本控件 | `PROTOCOL.md` §4.8 |

只读原因：这些状态既无本机回包依据，也不能从系统音频侧反推；强行显示开关会出现「点了报错、超时后才消失」的死控件，因此按 `text` 节点只展示默认文案。

## 7. 复现与调试

### 7.1 抓帧

| 途径 | 做法 | 依据 |
|---|---|---|
| HCI btsnoop | 第三方方法：官方 App 触发单动作 → 提取新增帧 → 自行重放 → 对照耳机行为与官方 UI；能重放且状态对得上才标实测 | `PROTOCOL.md` 卷首；`work/TWS-Pods-PC/vivo/probe.py` |
| 本机模块日志 | `diagnostics.sh stream` 常驻 logcat 采集（标签含 `Bluetooth`、`VivoTwsKsu`、`TwsPanel`、`TwsRoute`、`OriginPair`、`OriginLE`、`BtRemix` 等）写入 `$ACTIVE/trace`；`collect` 汇总 trace、原生蓝牙、注入、守护日志按小时轮转，`logs` 导出近期归档 | 仓库 `module/diagnostics.sh` |

### 7.2 看回包与触发面板

| 检查项 | 命令 / 位置 | 说明 |
|---|---|---|
| 面板状态与电量回读 | `sh /data/adb/vivotws_ksu/diagnostics.sh status`；`$ACTIVE/timing.tmp` 的 `charge` 记录 | 守护进程、耳机识别、A2DP/LE 编码、电量同步时间；电量字节 `0xFF` 为无效，按置灰处理 |
| 桥接数据包 / 守护日志 | `/data/user/0/com.Fusion.Btremix/files/device-packages/`、`files/datastore/`；`$ACTIVE/monitor.log`、`$ACTIVE/guard/` | 核对 dcpkg 落点、播种偏好、桥接/宿主加载结果与熔断记录 |

`panel` 子命令内部先从 `dumpsys bluetooth_manager` 经 `devices.awk` 取唯一在线耳机地址后缀（MAC 后两字节，打码如 `:**:AF`），再拉起配套组件；多副在线时直接退出。触发命令：

```bash
adb shell su -c 'sh /data/adb/vivotws_ksu/diagnostics.sh panel'    # 打开面板（内部 am start ...PairEntry --es suffix <mac后两字节> --ez openPanel true）
adb shell su -c 'sh /data/adb/vivotws_ksu/diagnostics.sh status'   # 状态摘要
adb shell su -c 'sh /data/adb/vivotws_ksu/diagnostics.sh logs'    # 近期日志
adb shell su -c 'cat /data/adb/vivotws_ksu/monitor.log'           # 守护日志
```

第三方 PC 端探测工具（独立实现，仅作对照，不在本机模块内）：

```bash
python probe.py -n "vivo TWS 3e"                      # 按名称连已配对设备
python probe.py -p tws3e --set-noise off --verbose    # 选 Profile + 实测降噪 + 打印原始帧
python probe.py --raw 001B0207                         # 额外发一帧原始 content
```

## 8. 与第三方 PC 端实现的关系

`work/TWS-Pods-PC/`（Windows 桌面控制台，纯 Python 零依赖）的 `vivo/vivo_protocol.py` 与 `vivo/PROTOCOL.md` 是同一套 vivo GAIA 协议的独立实现，可与本项目 definition.json 交叉核对字段。

### 8.1 可交叉验证的字段

| 字段 | 两侧口径 | 一致性 |
|---|---|---|
| 帧头布局 | `FF ver flags len vendor(2) cmd(2) payload [xor]`，大端 | 一致：`framing` ↔ `vivo_protocol.py` `frame()` |
| vendor / UUID | vivo `0x001B`，GAIA `0x000A`；RFCOMM UUID `00000837-…` | 一致 |
| 命令位段 | `0x01xx` 设置、`0x02xx` 查询、`0x8xxx` 响应，`report = query | 0x8000` | 一致 |
| 电量 | `0x0207` / `0x8207`，载荷 `[00][L][R][仓][充电位]`，`0xFF` 无效 | 一致；本机日志 `94/94/255` 与解码规则吻合 |
| 降噪模式 | `0x0130` / `0x0230` / `0x8130` / `0x8230`；模式 `0`降噪、`1`关闭、`2`通透 | 一致；本项目后缀固定 `03` |
| 双击手势 | `0x0102` 写入、`0x0202` 查询、`0x8202` 上报；左右耳靠动作码区分 | 一致 |
| 佩戴检测开关 / 版本分层 | `0x0103` / `0x0203` / `0x8103` / `0x8203`；注册链与电量 v4，其余控制帧 v3 | 一致 |

### 8.2 两者差异点

| 维度 | 第三方 PC 端（TWS-Pods-PC） | 本项目（vivo-tws3pro-ksu） |
|---|---|---|
| 实测机型 | TWS 3e（fw 2.5.9）为主，TWS 5 补完 GATT/多连接；部分命令号来自 APK 逆向 | 目标 TWS 3 Pro；命令号以本机 `definition.json` 登记为准 |
| 传输实现 | Windows RFCOMM，`ctypes` 直调 `ws2_32.dll`；另有 GATT 裸帧路径（iOS 记录） | Android 系统蓝牙栈建链，经 bridge.apk 收发；GATT 裸帧路径未使用 |
| 测温命令 | `PROTOCOL.md` §8.1 仅列 `0x0141` 连续测温、`0x0142` 温度提醒（APK 未实现）；单次测量 `0x0240` 未展开 | 定义表登记单次 `0x0240`/`0x8240`（10 s 超时）与持续 `0x0241`/`0x8241`、`0x0141` |
| 抗风噪 / 低延迟 / 编码 | 抗风噪 `0x015E`/`0x025E` 标 APK 逆向未真机验证；低延迟 `0x0151`/`0x0251` 标推断；编码 `0x0157`/`0x0257` | 定义表用 `0x025E`、`0x0251`、`0x025C` 查询；本机均无状态回包，只读提示 |
| 能力矩阵 | `vivo_features.py` 把 `vivotws3pro` 标为仅 {降噪, 查找} | `work/origin-tws-config.json` model 64/65 声明含降噪、抗风噪、佩戴、手势、测温、双连；以官方配置为准，PC 矩阵偏旧 |
| 降噪后缀 | 三套 Profile：Air3 Pro `04 00`、TWS 3e `03`、家族 v4 `03 01` | 定义表 `reduceModel` 固定 `3` |
| 未验证项边界 | 空间音频 `0x0139`、低延迟 `0x0151` 等缺确有此功能的机型，无法验证 | 同样不当作本机可用；面板未提供对应控件 |

### 8.3 交叉验证注意事项

- PC 文档标「推断（反编译）」「APK 逆向确认但尚未实现」的命令，不能直接写进本项目定义表，需真机 HCI 抓包二次确认；PC 端能力白名单是旧快照，判断本机功能以 `origin-tws-config.json` 的 TWS 3 Pro 条目为准，再用运行期查询回包收敛。
- 命令字复用（`0x0202`/`0x0203` 一帧多用）按载荷形态区分，不要只看命令号。
