# vivo TWS 3 Pro CSIS（GATT 0x1846）只读取证报告

## 0. 取证环境与只读约束

- 机型：PJZ110（一加 13），ColorOS / Android 17；对象：vivo TWS 3 Pro，地址 `a4:90:ce:1d:cd:af`，取证时处于 LE Audio 串流状态。
- 使用的设备端命令仅限：`ls` / `cat` / `stat` / `grep` / `dumpsys bluetooth_manager` / `getprop` / `logcat -d`。未修改任何配置、未开关蓝牙、未重启蓝牙服务。
- 本地材料目录：`原始取证\coloros_dual_link_research\`（`bt_config.conf.txt`、`dumpsys_bt.txt`、`getprop.txt`、`gatt_cache_a490ce1dcdaf`、`Bluetooth.apk`、`oplus_bluetooth_common_ext.jar`、`libbluetooth_jni.so` 等）。

---

## 1. 结论先行

**结论：该耳机在 ColorOS 侧的 GATT 缓存、持久化配置、协议栈日志和栈内 CSIS 检查四个层面，均未发现 CSIS（0x1846，Coordinated Set Identification Service）。证据强度：强。**

- 替代分组机制：无 CSIS 时协议栈走栈内 fallback——按 CAS 服务 UUID **0x1853（Common Audio Service）** 自建本地分组 **gID=1**，把两条 CIS（conn_handle 19 / 20）挂到同一单地址设备上，分组策略为 `STEREO_TWO_CISES_PER_DEVICE`。
- `DeviceGroupBin` 落盘的是该 CAS 分组记录，**不是** CSIP SIRK；CSIS SIRK 的专用存储键 `CsisSetInfoBin` 在本设备配置中不存在。
- 漏检可能性与检测局限见第 5 节。

---

## 2. 六项取证逐条结果

### 2.1 GATT 服务缓存

**路径 1：`/data/misc/bluetooth/gatt_cache_a490ce1dcdaf`**
- 3462 字节，mtime `2026-12-12 20:37:32`；同名硬链接 `/data/misc/bluetooth/gatt_hash_BC303BFCC8C88600EE66227B04186424` 同为 3462 字节、同 mtime，两者 MD5 相同：`408A350F71902E5D45021F794A72D8D4`（同一文件）。
- 对原始二进制扫描 16-bit UUID `0x1846`（含大小端 `18 46` / `46 18`）：**命中 0 次**。
- 缓存中检测到的服务型 UUID：`0x1800`、`0x1801`、`0x1844`、`0x184e`、`0x184f`、`0x1850`、`0x1853`（特征级 UUID 未单独分类；`0x1800/0x1801` 多为本机 GATT/GAP 条目）。

**路径 2：`/data/misc/bluedroid/bt_config.conf`**
- 本设备 `ServiceLe` 原始行：
  `ServiceLe = 00001844 0000184e 00001850`（**无 `00001846`**）。
- 同文件 grep `1846` / `CsisSetInfoBin` / `csis` / `Sirk`：无任何命中（grep 退出码 1）。

**路径 3：`/data/misc/bluetooth/devices_for_metrics_v3`**
- 为加密/编码二进制，无可读明文服务列表，不能作为 1846 存在或缺失的判据。

**路径 4：系统设置与应用缓存**
- `/data/system/users/0/settings_global.xml`、`settings_secure.xml`：检索 `gatt` / `csis` / `1846`，命中均为 SIM KPI 数字串（31846）与时间戳，无 GATT/CSIS 相关设置项。
- `/data/data/com.android.bluetooth/cache/vivotws-ksu/`：为 KSU 模块 `bootstrap.dex` 与会话临时文件（`case-session`、`case-target`），不是 GATT 服务缓存；无 1846 记录。

**检测局限**：本次重连复用缓存（见 2.2 第 7 条），未重新发起 GATT 主服务发现；缓存写于 2026-12-12 20:37。

### 2.2 持久化协议栈日志

文件：`/data/misc/bluetooth/logs/bluetooth_20261213_204644_03419.log`（21MB）。原始行（时间戳 | 级别 | 来源 | 内容）：

| # | 时间戳 | 级别 | 来源 | 原始内容 | 行号 |
|---|--------|------|------|----------|------|
| 1 | 20:46:49.074 | E | CsipSetCoordinatorService | `Cannot connect to xx:xx:xx:xx:CD:AF : Remote does not have CSIS UUID` | 18127 |
| 2 | 20:46:49.320 | I | client.cc:5175 | `OnServiceSearchComplete: xx:xx:xx:xx:cd:af Not a CSIS member. Create group by our own` | 18985 |
| 3 | 20:46:49.320 | D | csis_client.cc:246 | `OnGroupAddedCb: address: xx:xx:xx:xx:cd:af, uuid: 00001853-0000-1000-8000-00805f9b34fb, group_id: 1` | 18986 |
| 4 | 20:46:49.320 | D | csis_client.cc:210 | `AssignCsisGroup: Device: xx:xx:xx:xx:cd:af, group_id: 1` | 18987 |
| 5 | 20:46:49.320 | D | csis_client.cc:215 | `AssignCsisGroup: : Create a new group 1` | 18988 |
| 6 | 20:46:51.995 | E | CsipSetCoordinatorService | `Cannot connect to xx:xx:xx:xx:CD:AF : Remote does not have CSIS UUID`（重复一次） | 24753 |
| 7 | 20:46:49.170 | D | bta_gattc_cache.cc:732 | `bta_gattc_read_db_hash_cmpl: hash is the same, skip service discovery`（重连未重新发现服务） | 18697 |
| 8 | 20:46:51.099 | I | device_groups.cc:1745 | `FindGroupStrategyForConfig: Group strategy set to: STEREO_TWO_CISES_PER_DEVICE`（后续多次重复） | 23937 |

- 全量 11 个 `bluetooth_*.log` 检索 `1846` / `00001846`：仅命中运行时长数字串（184634、184679 等），无 GATT UUID 命中。
- **实时 logcat 环形缓冲状态**：采集时缓冲共 28162 行，范围为 21:10 之后（最早为 crash buffer 起始）；20:46 的 CSIS 决策事件已被轮转覆盖。缓冲内 grep `csis` / `coordinated` / `1846` 的 18 条命中全部为 netstats/modem 数字与 TelephonyManager 子串误匹配，无真实 CSIS 记录。

### 2.3 LE 广播 / 扫描响应

- 解析 `/data/misc/bluetooth/cached_hci/` 下 12 个 btsnoop（`*.cfa`）：未出现 LE Advertising Report（HCI LE Meta subevent `0x02`）或 Extended Advertising Report（`0x13`）；捕获起点在绑定/连接建立之后。
- **结论：空口广播/扫描响应数据本次不可得**，无法从 LE 广播侧独立验证或排除 1846；当前判断依据为缓存 GATT 库 + `bt_config` ServiceLe + 栈内检查（见 2.1 / 2.2）。

### 2.4 栈内代码定位

**（A）APK（`Bluetooth.apk` / `classes.dex`）**

- `Lcom/android/bluetooth/csip/CsipSetCoordinatorService;`（CSIP 协调服务；方法 `connect` / `handleDeviceAvailable` / `handleSetMemberAvailable` 等）
- `Lcom/android/bluetooth/le_audio/LeAudioService$LeAudioGroupDescriptor;`（分组描述符：group id、active state、上下文）
- APK 内硬编码 CSIS 目标 UUID 常量 `00001846-0000-1000-8000-00805F9B34FB`（这是客户端查找目标，**不代表耳机暴露该服务**）。

**（B）Oplus 扩展（`oplus_bluetooth_common_ext.jar` / `ext_classes.dex`）**

- `Lcom/oplus/bluetooth/leaudio/OplusLeAudioUtils$CsipSetMemberPairTask;`
- `OplusLeAudioUtils`：`createBondCsipSetMemberIfUnbonded` / `isCsipGroupConnected` / `checkAndRemoveInvaildGroupNumber` / `scheduleCsipSetMemberPairIfUnbonded` 等
- `OplusLeAudioRemoteDevice`：`oplusSetLeAudioDeviceCsipInfo` / `oplusSetLeAudioDeviceCsipInfoBasedByCache` / `oplusSavedCsipInfoWhenFirstBond` 等
- `OplusLeAudioServiceExt`：`handleTwoEarBudsConnected` / `oplusSetLeAudioGroupEnabled` 等

**（C）原生库 `libbluetooth_jni.so`**（符号地址来自 `.gnu_debugdata` 小符号表）

| 符号（demangle） | 地址 | 作用 |
|---|---|---|
| `CsisClientImpl::OnCsisServiceFound(shared_ptr<CsisDevice>, gatt::Service*, Uuid, bool)` | 0x556364 | CSIS 服务发现回调 |
| `CsisClientImpl::AssignCsisGroup(RawAddress, bool, Uuid)` | 0x54e81c | 日志 `AssignCsisGroup` / `Create a new group 1` |
| `DeviceGroupsImpl::AddDevice(RawAddress, Uuid, int)` | 0x52ef70 | 把设备加入分组 |
| `DeviceGroupsImpl::get_or_create_group_with_id(int, Uuid)` | 0x52f818 | 按 id 取/建分组 |
| `DeviceGroupsImpl::GetGroupId(RawAddress, Uuid)` | 0x52f318 | 查设备分组 id |
| `CsisClientImpl::GetGroupId(RawAddress, Uuid)` | 0x5507f8 | CSIS 侧查分组 id |
| `le_audio_gattc_callback(BTA_GATTC_EVT*, tBTA_GATTC*)` | 0x520484 | GATT 事件回调 |
| `LeAudioClientImpl::verifyIfValidCsisDevice(RawAddress)` | 0x52b1c8 | CSIS 设备有效性校验 |

字符串交叉引用：
- `"Not a CSIS member. Create group by our own"` @ 0x6cd29 → 交叉引用 0x523238（`le_audio_gattc_callback`）、0x52b3d4（`verifyIfValidCsisDevice`）。
- `"waiting for CSIS to create group for device"` @ 0xbd7ae → 交叉引用 0x5231f8。
- `"AssignCsisGroup"` @ 0x123321 → 交叉引用 0x54e878（`AssignCsisGroup` 内）；`": Create a new group {}"` @ 0xa3203 → 0x54e93c。
- `"No csis instance available"` @ 0x4963f → `CsisClient::DebugDump` 0x54dcc8；`"csis instance: data:"` @ 0x2776e。

**存储路径**：
- 分组（DeviceGroups/CAS）：`btif_storage_add_groups` @ 0x89ed38 / `btif_storage_load_bonded_groups` @ 0x89c6b0 / `btif_storage_remove_groups` @ 0x89c618，配置键 `DeviceGroupBin`。
- CSIS SIRK：专用键 `CsisSetInfoBin`，走 `btif_storage_update_csis_info` 调用链 / `btif_storage_load_bonded_csis_devices` @ 0x89ccbc / `btif_storage_remove_csis_device` @ 0x89cf24。

**fallback 分组产生路径**（据上述符号与日志还原）：
1. CSIS 客户端在 GATT 库中查找 `0x1846` → 未命中；
2. `le_audio_gattc_callback` 判为 "Not a CSIS member"，自建分组；
3. `AssignCsisGroup` → `DeviceGroupsImpl::get_or_create_group_with_id`，在 CAS UUID `0x1853` 下创建/复用分组，group id=1；
4. `LeAudioGroupDescriptor` 绑定 gID=1，两条 CIS 挂到同一地址；策略 `STEREO_TWO_CISES_PER_DEVICE`。

### 2.5 DeviceGroupBin 解码

- 键值：`DeviceGroupBin = 100101fb349b5f800000800010000053180000`（19 字节）。
- 归属：原生 `groups.cc`（DeviceGroups/CAS 分组）持久化记录；CSIS SIRK 应存于 `CsisSetInfoBin`，本设备配置中不存在该键。逐字节拆解表见第 3 节。

### 2.6 是否存在 1846

**不存在（在当前缓存与配置可观测范围内）。**

---

## 3. DeviceGroupBin 逐字节拆解表

hex：`10 01 01 fb 34 9b 5f 80 00 00 80 00 10 00 00 53 18 00 00`

| 偏移 | 字节 (hex) | 字段 | 解释 |
|---|---|---|---|
| 0 | `10` | 格式标签 / 版本 | `groups.cc` `GetForStorage` 写死 `0x10`（0x52e5d4：`mov w9,#0x10; strb w9,[x8]`） |
| 1 | `01` | 分组数量 | 该设备所属分组数 = 1（0x52e5dc：`strb w27,[x8,#1]`，w27 为分组计数） |
| 2 | `01` | group id | 分组 id = 1（记录内首字节，对应 `DeviceGroupsImpl::AddDevice` 的 group id 参数） |
| 3..18 | `fb 34 9b 5f 80 00 00 00 80 00 10 00 00 53 18 00` | 16 字节 UUID（`To128BitLE` 小端存储） | 按 128 位小端反转 → `00 00 18 53 00 00 10 00 80 00 00 80 5f 9b 34 fb` = `00001853-0000-1000-8000-00805f9b34fb`（CAS，Common Audio Service） |

**判定**：该记录是 DeviceGroups/CAS 分组信息（group id=1，UUID=0x1853），**不是 CSIP SIRK**；不含 `0x1846` 服务 UUID，也不含 SIRK 16 字节随机值。

---

## 4. 不存在 CSIS 时的替代机制

1. **栈内 CAS fallback 分组（主路径，证据：强）**：无 1846 时按 `0x1853` 自建本地分组 gID=1；同一地址两条 CIS（conn_handle 19 / 20，LC3 48kHz；`dumpsys_bt.txt` 行 2094-2101）组成立体声双 CIS；策略 `device_groups.cc:1745 STEREO_TWO_CISES_PER_DEVICE`。日志、dumpsys、代码符号三方互证。
2. **BR/EDR SDP 私有 UUID（证据：中）**：`bt_config.conf.txt` 行 46 原始记录，BR/EDR 服务集含 `0x0837`、`0x110b`、`0x110e`、`0x111e`、`0xEB05`、`0xEB06`、`0xEB07`、`8486EB04`（厂商私有）。这些用于 BR/EDR 侧配对与功能协商，**不是 LE 分组协议**；本次未解析 SDP 记录体。
3. **BIEV（证据：强，与 TWS 分组无关）**：HFP AT 指示响应（`bta_ag_parse_biev_response`；`bluetooth_stack_204644.log:11443` `BIEV indicator id 2, value 81`，11478 `BTA_AG_AT_BIEV_EVT`）。属 HFP 语音信令通道，与左右耳 LE 分组无关。
4. **Oplus 厂商分组层（证据：中）**：`OplusLeAudioUtils` / `OplusLeAudioServiceExt` 维护 `deviceGroupId`、`beSameGroup`、双耳连接处理；但本设备 LE 分组落盘仍走原生 DeviceGroups（`DeviceGroupBin`），未发现独立的厂商私有 LE 分组存储格式。

---

## 5. 证据强度与不确定性

### 5.1 强度分级

- **强**：无 1846——GATT 缓存二进制零命中 + `bt_config` ServiceLe + 日志 `Remote does not have CSIS UUID` / `Not a CSIS member` + 栈内 CSIS 检查，四处一致。
- **强**：替代路径为 CAS `0x1853` 自建分组 + 单设备双 CIS——日志 `OnGroupAddedCb uuid=1853 group_id=1`；dumpsys `Device Groups Manager Uuid=1853 gID=1`；CIS 19/20 同地址。
- **中**：BR/EDR 私有 UUID 仅见配置行，未解析 SDP 记录体；Oplus 厂商分组层依据类名/方法名与字符串推断，未做完整反编译。
- **弱 / 不可得**：LE 广播/扫描响应（btsnoop 未捕获 adv report）；`devices_for_metrics_v3` 加密不可读。

### 5.2 可能漏检点

1. **缓存复用**：20:46:49.170 日志显示 DB hash 一致、跳过 service discovery；本次结论依赖 2026-12-12 20:37 写入的缓存。若首次绑定时服务发现不完整，理论上存在旧缓存遮蔽新服务的可能；但 DB hash 由对端上报且本次匹配，协议层面认为缓存仍与对端当前库一致，该风险较低。
2. **空口未观测**：没有任何 LE Advertising Report 被抓到，无法从广播服务 UUID 列表侧独立排除 1846。要彻底排除，需在耳机处于可被扫描 / 未连接状态时重新做一次 GATT 主服务发现（本次为只读取证，未执行）。
3. **日志轮转**：20:46 的决策细节只在持久化 `bluetooth_*.log` 留存；实时 logcat 环形缓冲已轮转，缓冲内无相关记录属正常现象。
4. **未读取 CSIS 实例特征值**：CSIS 的 SIRK / Size / Rank 特征未被读取（缓存与日志均无 CSIS instance）；dumpsys "Coordinated Set Service Client" 对 cd:af 显示 `No csis instance available`（`dumpsys_bt.txt` 行 2026-2027），与上述一致。

### 5.3 本次取证引用的本机文件

- `bt_config.conf.txt`：ServiceLe、DeviceGroupBin、BR/EDR Service 行
- `dumpsys_bt.txt`：`CsipSetCoordinatorService` 空映射；Coordinated Set Service Client；Device Groups Manager；LE Audio Group gID=1、CIS 19/20；Flag `leaudio_fallback_group_selection=ON`
- `getprop.txt`：`persist.sys.oplus.bt.le_audio=true`、`persist.sys.oplus.bt.le_audio_white_list_enable=true`、`persist.vendor.qcom.bluetooth.dualmode_transport_support=true`
- `gatt_cache_a490ce1dcdaf`：3462B，与设备端 MD5 一致
- `Bluetooth.apk` / `oplus_bluetooth_common_ext.jar` / `libbluetooth_jni.so`：类名、方法、符号地址、字符串交叉引用
