# ColorOS 蓝牙 native 栈 BR/EDR 与 LE Audio 双链路共存 —— 静态逆向分析报告

> 分析对象：`libbluetooth_jni.so`（17.9 MB，`/system/lib64`，机型 PJZ110 / 一加13，ColorOS / Android 17）
> 分析方式：只读静态分析（pyelftools 读符号表/重定位，capstone 反汇编 AArch64，字符串与 xref 扫描）。未修改手机与任何原始文件。
> 样本佐证：`bt_config.conf.txt`、`bt_remote_dev_info.conf.txt`、`a_bt_remote_dev_info.conf.txt`、`dumpsys_bt.txt`（观察记录，与二进制证据分开标注）。
> 证据标记：【二进制证据】= 符号/地址/反汇编/字符串 xref 直接支持；【推断】= 由相邻证据或 AOSP 同名惯例推得，未在本二进制内逐条落地。

---

## 0. ELF 基本事实（二进制证据）

| 项 | 值 |
|---|---|
| ELF 类型 | ELF 64-bit，AArch64（ARM64），`ET_DYN` 共享库 |
| `.dynsym` 条目 | 806 条：已定义 7 个导出，未定义（导入）491 个 |
| `.dynsym` 已定义导出 | `android::getCallbackEnv` `0x469d1c`、`android::isCallbackThread` `0x469d2c`、`android::getBluetoothInterface` `0x469d0c`、`JNI_OnLoad` `0x469e14`、`stack_config_module` `0x1071978`、`collector_module` `0x1076bd8`、`oplus_iot_list_module` `0x1077e20` |
| 内部符号 | `.dynsym` 已 strip；完整函数名/地址/大小保存在 `.gnu_debugdata`（XZ 压缩的 mini-ELF，内含 `.symtab` 28 420 条）。本报告所有内部函数地址、大小均来自该 debugdata 符号表 |
| 关键段 | `.text` `0x3ab000` 大小 `0xc8e7b0`；`.rodata` `0xa800`；`.data.rel.ro` `0x103d070`；`.got` `0x10807b8` |
| 源码路径线索 | 日志/源文件字符串：`packages/modules/Bluetooth/system/btif/src/btif_profile_storage.cc`、`vendor/oplus/packages/modules/Bluetooth/system_unify/soc/qcom/bta/le_audio/client.cc`、`device_groups.cc`、`oplus_classic_impl.cc`、`oplus_dm_dec.cc` 等 |

> 说明：`btif_storage_load_bonded_leaudio` 等内部函数**不在** `.dynsym` 动态导出表，只能被本库内部调用；不属于 JNI 导出。JNI native 方法通过 `RegisterNatives` 注册，符号名不出现在动态符号表。

---

## 1. 符号与函数清单表

### 1.1 LE Audio 存储读写（debugdata 符号；非动态导出）

| 地址 | 大小 | 绑定/类型 | 符号（mangled）/ 角色 |
|---|---|---|---|
| `0x89b038` | `0x888` | FUNC/GLOBAL | `btif_storage_load_bonded_leaudio()` —— 开机/启用时从 bt_config 还原已配对 LE Audio 设备 |
| `0x89bd70` | `0x2a4` | FUNC/GLOBAL | `btif_storage_load_bonded_leaudio_has_devices()` —— 判断是否存在 LE Audio 配对设备 |
| `0x89aa70` | `0x8c` | FUNC/GLOBAL | `btif_storage_set_leaudio_autoconnect(RawAddress const&, bool)` —— 写 `LeAudioAutoconnect` |
| `0x89aafc` | `0xc0` | FUNC/GLOBAL | `btif_storage_leaudio_update_handles_bin(RawAddress const&)` —— 写 `LeAudioHandlesBin` |
| `0x89abbc` | `0xc0` | FUNC/GLOBAL | `btif_storage_leaudio_update_gmap_bin(RawAddress const&)` —— 写 `LeAudioGmap` |
| `0x89ac7c` | `0x150` | FUNC/GLOBAL | `btif_storage_leaudio_update_pacs_bin(RawAddress const&)` —— 写 `SinkPacsBin` / `SourcePacsBin` |
| `0x89adcc` | `0xc0` | FUNC/GLOBAL | `btif_storage_leaudio_update_ase_bin(RawAddress const&)` —— 写 `AsesBin` |
| `0x89ae8c` | `0x8c` | FUNC/GLOBAL | `btif_storage_set_leaudio_sink_audio_location(RawAddress const&, uint)` |
| `0x89af18` | `0x8c` | FUNC/GLOBAL | `btif_storage_set_leaudio_source_audio_location(RawAddress const&, uint)` |
| `0x89afa4` | `0x94` | FUNC/GLOBAL | `btif_storage_set_leaudio_supported_context_types(RawAddress const&, ushort, ushort)` |
| `0x89ba34` | `0x9c` | FUNC/GLOBAL | `btif_storage_remove_leaudio(RawAddress const&)` —— 解绑/清除 LE Audio 持久化 |
| `0x89bad0` | `0xb8` | FUNC/GLOBAL | `btif_storage_add_leaudio_has_device(RawAddress const&, vector<uchar>, ushort, ushort)` |
| `0x89b8c0` | — | FUNC/GLOBAL | `btif_storage_leaudio_clear_service_data(RawAddress const&)` —— 清除 PACs/Gmap/Handles 等 bin |
| `0x89c6b0` | `0x274` | FUNC/GLOBAL | `btif_storage_load_bonded_groups()` —— 还原 LE Audio 分组（读 `DeviceGroupBin`） |
| `0x89c618` | — | FUNC/GLOBAL | `btif_storage_remove_groups(RawAddress const&)` |
| `0x8c8224` | `0xc70` | FUNC/GLOBAL | `btif_storage_load_bonded_devices()` —— BR/EDR 已配对设备加载 |
| `0x8c79a8` | `0x71c` | FUNC/GLOBAL | `btif_storage_load_le_devices()` —— LE 已配对设备加载 |

### 1.2 native 对象与取数器（还原后写入的结构）

| 地址 | 大小 | 符号 / 角色 |
|---|---|---|
| `0x4fd530` | `0x5a8` | `LeAudioClient::AddFromStorage(RawAddress const&, bool, optional<int>, ..., vector<uchar>..., ...)` —— 把配置还原进 `bluetooth::le_audio::LeAudioDevice` |
| `0x4fdad8` | — | `LeAudioClient::GetHandlesForStorage(RawAddress const&, vector<uchar>&)` |
| `0x4fdb84` | — | `LeAudioClient::GetSinkPacsForStorage(RawAddress const&, vector<uchar>&)` |
| `0x4fdc30` | — | `LeAudioClient::GetSourcePacsForStorage(RawAddress const&, vector<uchar>&)` |
| `0x4fdcdc` | — | `LeAudioClient::GetAsesForStorage(RawAddress const&, vector<uchar>&)` |
| `0x4fdd88` | — | `LeAudioClient::GetGmapForStorage(RawAddress const&, vector<uchar>&)` |

### 1.3 双链路 / 共存仲裁相关（OPlus 定制，节选）

| 地址 | 大小 | 符号 / 角色 |
|---|---|---|
| `0xc82fbc` | `0x3e8` | `acl_manager::oplus_acl_manager_should_reject_br_when_le_acl_exists(Address, bool&, function<bool(AddressWithType)>)` —— LE ACL 已存在时拒绝 BR/EDR ACL |
| `0xc7ec88` | `0xc4` | `hci::oplus::oplus_acl_manager_impl::is_le_link_already_connected(AddressWithType)` |
| `0xc82cc8` | `0x2f4` | `acl_manager::oplus_acl_manager_should_remain_peripheral_on_incoming_connection(Address)` |
| `0x51306c` | `0x958` | `LeAudioClientImpl::connectionReady(LeAudioDevice*)` —— LE Audio 连接就绪，内含 `CheckNeedBrCoexist` 与 A2DP 探测 |
| `0x5e5684` | `0x11c` | `oplus_btif_av_is_connected(RawAddress const&)` —— 探测同地址 A2DP(AV) 是否已连接 |
| `0x516060` | `0x26e8` | `LeAudioClientImpl::OnStateMachineStatusReportCb(int, GroupStreamStatus)` —— 流状态上报，含 COEXIST 状态机 |
| `0x592a7c` | `0x1f34` | `LeAudioGroupStateMachineImpl::StartStream(...)` —— 启动流，含 COEXIST QOS/AF 切换 |
| `0x5958b4` | `0x35a8` | `LeAudioGroupStateMachineImpl::ProcessGattNotifEvent(...)` —— ASE 通知处理，含 COEXIST |
| `0x5253c8` | `0x2d8` | `LeAudioClientImpl::SetGameConfigAndStartStream(int, bool)` |
| `0x51a3b0` | `0x414` | `LeAudioClientImpl::SetGameContextAndGroupStream(int)` |
| `0x63a7fc` | `0xc8` | `oplus_handle_le_audio_dual_device_bond(RawAddress const&, uchar&)` —— 双模设备配对处理 |
| `0x63a9c8` | `0x580` | `oplus_handle_le_audio_lea_bit_processing(tBTA_DM_SP_CFM_REQ*)` |
| `0x4bed4c` | — | `bta_dm_remove_device(RawAddress const&)` —— 移除设备前等待 LE/BR/EDR 双链路断开 |

---

## 2. 逐函数机制说明

### 2.1 `btif_storage_load_bonded_leaudio`（`0x89b038`，大小 `0x888`）

#### 2.1.1 符号是否存在 / 调用关系
- 【二进制证据】符号存在：`_Z32btif_storage_load_bonded_leaudiov`，`STT_FUNC` / `STB_GLOBAL`，地址 `0x89b038`，大小 `0x888`；仅在 debugdata 符号表，**未**进入 `.dynsym`（非动态导出）。
- 【二进制证据】全 `.text` 未扫描到对该地址的直接 `BL` 调用，也未扫描到 `ADR` 取地址；函数指针以相对重定位落在 `.got` 槽 `0x1082280`（相邻槽 `0x1082288` 为 `btif_storage_remove_leaudio`），属于 profile 加载/移除回调指针表的一项，由适配器启用流程间接遍历调用。
  - 【推断】直接调用者是该指针表的遍历器（位于 BTIF 启用 / 加载已配对设备路径）；静态范围内未定位到遍历器代码，故“直接调用者”证据强度为中。
- 【二进制证据】被调用者（反汇编 `BL` 解析）：`btif_config_get_paired_devices`、`btif_storage_get_services(addr, BT_TRANSPORT_LE)`、`btif_config_get_int`、`btif_config_get_bin_length`、`btif_config_get_bin`，以及主线程投递 `do_in_main_thread`；最终回调目标为 `LeAudioClient::AddFromStorage`（`0x4fd530`，其 Invoker 符号 `0x89e6f0` 持有该成员函数指针）。

#### 2.1.2 从 bt_config 还原设备的键值映射（二进制证据）

反汇编顺序与字符串 xref 如下（键字符串 vaddr 已在 `.rodata` 定位）：

| bt_config 键 | 类型 | 读取函数 / 证据地址 | 写入 native 结构的位置 |
|---|---|---|---|
| `ServiceLe`（LE 服务 UUID 列表，非本函数直读，经 `btif_storage_get_services(addr, BT_TRANSPORT_LE)`） | bin/UUID 列表 | `0x89b0fc` `btif_storage_get_services`；样本 `ServiceLe = 00001844-... 0000184e-... 00001850-...` | 先判定该设备是否具备 LE Audio 服务（1844 UAS / 184e TAS / 1850 BAP），无则跳过 |
| `LeAudioAutoconnect` | int | `0x89b1e0` 引用字符串 `0xe5d16`；`btif_config_get_int`；缺省值预置 `wzr`（0） | 回调入参 `bool autoconnect`，落到 `LeAudioDevice` 自动连接标志 |
| `SinkAudioLocation` | int | `0xef09a`；`btif_config_get_int` | sink 音频位置位图 |
| `SourceAudioLocation` | int | `0xe5d29`；`btif_config_get_int` | source 音频位置位图 |
| `SinkSupportedContextType` | int | `0x10b67e`；`btif_config_get_int` | sink 可用上下文类型 |
| `SourceSupportedContextType` | int | `0x1869f`；`btif_config_get_int` | source 可用上下文类型 |
| `LeAudioHandlesBin` | bin | `0x89b3a0` 引用 `0xcab99`；`get_bin_length` + `get_bin` | `LeAudioDevice` 句柄表（`DeserializeHandles`） |
| `SinkPacsBin` | bin | `0x89b47c` 引用 `0xef0ac`；`get_bin` | sink PACs 记录（`DeserializeSinkPacs`） |
| `SourcePacsBin` | bin | `0x89b53c` 引用 `0xc0df2`；`get_bin` | source PACs 记录（`DeserializeSourcePacs`） |
| `AsesBin` | bin | 键名由立即数拼装：`"Ases"` + `"sBin"`（`w25=0x4273`/`movk 0x6e69`），`0x89b618` 附近 `get_bin` | ASE 列表（`DeserializeAses`） |
| `LeAudioGmap` | bin | `0x89b6e4` 引用 `0xaf699`；`get_bin` | GMAP（广播/分组映射）数据 |

> 【二进制证据】`DeviceGroupBin` **不在**本函数读取；它由 `btif_storage_load_bonded_groups`（`0x89c6b0`，`0x89c6f0` 引用 `0xef0b8`）经 `get_bin_length` + `get_bin` 还原分组（SIRK/成员）。`SourcePacsBin` 字符串 `0xc0df2` 即 `SourcePacsBin`（前缀 `Source`，`PacsBin` 从 `0xc0df8` 起）。

#### 2.1.3 写入的 native 结构
- 【二进制证据】`AddFromStorage`（`0x4fd530`）内：`LeAudioDevices.Add(device, DeviceConnectState, -1)`；`SetAvailableContexts`（sink/source 上下文，对象偏移 `0x12c`）；`DeserializeHandles`；`DeserializeSinkPacs` / `DeserializeSourcePacs` / `DeserializeAses`；GMAP 回填。解析出的字节序列按句柄/PACS/ASE/GMAP 反序列化进 `bluetooth::le_audio::LeAudioDevice` 对象（栈上捕获对象偏移 `0x28/0x2c` 地址、`0x30` 上下文、`0x40` 句柄、`0x48/0x58` PACs、`0x68/0x78` ASE、`0x88/0x98` 分组、`0xa8/0xb8` GMAP）。

#### 2.1.4 失败返回值语义
- 【二进制证据】函数签名为 `void`，不向调用者返回状态码。单个设备解析失败：打日志（`bt_btif_profile_storage` / `Remote device:{}`）后跳过该设备；成功项经 `do_in_main_thread` 投递到主线程回调 `AddFromStorage`。
- 【二进制证据】`LeAudioAutoconnect` 缺省读取为 0（false）；bin 长度为 0 / 键不存在时对应字段保持空容器，不报错上抛。
- 【推断】AOSP 同名惯例下，加载结果由后续 `OnConnectionStateChanged` / metrics 上报体现；本二进制内未见独立的“加载失败”返回码路径。

#### 2.1.5 相关辅助判断
- 【二进制证据】`btif_storage_load_bonded_leaudio_has_devices`（`0x89bd70`）：遍历配对设备，用 `btif_config_exist` 检查 `LeAudioHasIsAcceptlisted`（`0xf878e`）、`LeAudioHasFlags`（`0x10b697`），再 `get_int` 读取，最后投递主线程回调；用于在上层判断“是否存在 LE Audio 配对设备”。

---

### 2.2 `ServiceLe` 与 `LeAudioAutoconnect` 完整读写路径

#### 2.2.1 `LeAudioAutoconnect`（二进制证据）

**读取路径**
- `btif_storage_load_bonded_leaudio`（`0x89b038`）`btif_config_get_int(addr, "LeAudioAutoconnect", &out)`，缺省 0；bool 经 `AddFromStorage` 入参保存到设备对象。

**写入/删除时机**
- 【二进制证据】`btif_storage_set_leaudio_autoconnect(addr, bool)`（`0x89aa70`）：构造 `BindState`（Invoker `0x89db94` / Destroy `0x89dca8`），把地址与 bool 存入回调对象，经 `do_in_jni_thread` 投递；Invoker `RunOnce`（`0x89db94`）内调用 `btif_config_set_int(addr, "LeAudioAutoconnect", 0/1)`（`0x89dc5c` `btif_config_set_int`，键串 `0xe5d16`）。日志串 `"saving le audio device: {}"`。
- 【二进制证据】调用时机：
  - `LeAudioDeviceGroup::Disable`（`0x58bcd4`）：`set_leaudio_autoconnect(addr, false)` → `BTA_GATTC_CancelOpen`，移出后台连接；
  - `LeAudioDeviceGroup::Enable`（`0x58bec4`）：`set_leaudio_autoconnect(addr, true)` → `BTA_GATTC_Open`，加入后台连接。
- 【二进制证据】`btif_storage_remove_leaudio`（`0x89ba34`）：把 `LeAudioAutoconnect` 写 0（`0x89ba88` `btif_config_set_int`），其投递回调清除其余 LE Audio 持久化键。

**谁消费该标志**
- 【二进制证据】bool 传入 `AddFromStorage`，保存在 `LeAudioDevice`；`Enable/Disable` 直接用它决定是否把设备加入后台自动连接（GATT 后台扫描 / 自动回连）。即：开机或配对后是否自动发起 LE Audio 连接，由该标志 + 分组 Enable 状态共同决定。
- 【推断】缺省 0 表示未“记住自动连接”；实际自动回连还受设备是否在白名单 / 分组状态影响。

#### 2.2.2 `ServiceLe`（二进制证据 + 推断）

- 【二进制证据】`ServiceLe` 是该设备 LE 侧 GATT 服务 UUID 列表（样本含 1844/184e/1850），与 BR/EDR 侧 `Service`（经典服务 UUID）分键存储。
- 【二进制证据】xref 命中：`storage::Device::GetServiceUuidsLe`、`cfg2prop`、`prop2cfg`、`migrate_services`（读写/迁移路径）；读取经 `btif_storage_get_services(addr, BT_TRANSPORT_LE)`，供 `load_bonded_leaudio`、`load_le_devices` 判断 LE 能力。
- 【推断】写入时机为配对/服务发现完成后，由 `prop2cfg` 把 LE 服务 UUID 列表落盘；它不是单个布尔开关，而是“LE Audio 能力名册”，上层据此判断是否对该设备发起 LE Audio 连接。

---

### 2.3 双链路共存 / 仲裁逻辑

#### 2.3.1 native 是否同时维护 BR/EDR ACL 与 LE ACL
- 【二进制证据】存在独立的 LE ACL 管理者（`AclManagerLeImpl`），并持有 `ClassicAclCountProvider`（经典 ACL 计数提供者），说明 native 层同时跟踪两条 ACL 链路。
- 【二进制证据】`bta_dm_remove_device`（`0x4bed4c`）日志串 `"Waiting for disconnection over LE:{}, BR/EDR:{} for pseudo address: {}, identity address: {}"`：移除设备前必须等 LE 与 BR/EDR 两条链路都断开，反证双链路在 native 层并存管理。
- 【二进制证据】`oplus_handle_le_audio_dual_device_bond`（`0x63a7fc`）读取 LE 设备信息，日志 `"LE Audio dual device: device_type={} addr_type={}"`；`DeviceType` 断言字符串 `"device_type == DeviceType::LE || DeviceType::DUAL"`。

#### 2.3.2 BR/EDR 与 LE ACL 的互斥 / 拒绝策略
- 【二进制证据】`oplus_acl_manager_should_reject_br_when_le_acl_exists`（`0xc82fbc`）：
  - 日志串 `"Not accept BR ACL connection when LE ACL already exist"`（`0x355a3`），函数名串 `oplus_acl_manager_should_reject_br_when_le_acl_exists`（`0xfb57b`）；
  - 先查 `is_oplus_bt_use_origin`、系统属性（`GetSystemProperty`），再经 dumo 伪地址/身份地址映射（`get_le_device_addr`，`"Find dumo BD_ADDR"` / `"Not find dumo BD_ADDR"`），最后通过谓词回调 `function<bool(AddressWithType)>` 给出是否拒绝 BR 连接；
  - 源文件 `oplus_classic_impl.cc`。
- 【二进制证据】`is_le_link_already_connected`（`0xc7ec88`）供上述判断查询 LE 链路是否已存在；`should_remain_peripheral_on_incoming_connection`（`0xc82cc8`）处理入连接时角色保持（平板 + `rf_high_speed_mode` 保持从机）。
- 结论（二进制证据）：**ACL 层存在“LE ACL 已在则拒绝 BR/EDR ACL”的闸门**；这是链路级仲裁，不是 profile 级互斥。

#### 2.3.3 LE Audio 与 A2DP / HFP 的互斥、优先级与 CIS 前后动作
- 【二进制证据】`LeAudioClientImpl::connectionReady`（`0x51306c`）在 LE Audio 连接就绪时：
  - `0x51317c` 调 `oplus_btif_av_is_connected(addr)`（`0x5e5684`，内部 `btif_av_find_peer` + `BtifAvPeer::IsConnected`），先探测同地址 A2DP 是否在连；
  - `0x513408`/`0x51355c`/`0x513604` 标注 `CheckNeedBrCoexist`，读取属性 `persist.sys.bt.coexist_optimization`（`0x7e87b`，缺省 `"true"`），日志 `"CheckNeedBrCoexist : {}"`、`"group_id:{}, deviceDualModeSupport: {} CheckNeedBrCoexist: {}"`；
  - 记录 metrics：`record_lea_profile_state_event`、`record_lea_switch_state_event`、`record_le_device_connected_event`。
- 【二进制证据】COEXIST 状态机落点（`OPLUS_LE_A2DP_COEXIST` 日志前缀）：
  - `SourceCallbacksImpl::OnAudioResume`（`0x500f6c`）；
  - `LeAudioClientImpl::OnStateMachineStatusReportCb`（`0x516060`）；
  - `LeAudioGroupStateMachineImpl::StartStream`（`0x592a7c`）：QOS/AF/TargetState、GameMode、conversational、recodec、reconfig；
  - `ProcessGattNotifEvent`（`0x5958b4`）：ASE 通知流中的 COEXIST 处理；
  - `SetGameConfigAndStartStream`（`0x5253c8`）：`"BR coexist not supported, skip"`；`SetGameContextAndGroupStream`（`0x51a3b0`）：`"group {} don't support br coexist, exit"`。
- 【二进制证据】属性 / 特性开关：`persist.sys.bt.coexist_optimization`、`persist.sys.bt.coexist_oct_control`（`0x88433`）、`persist.bluetooth.enable_dual_mode_audio`（`0x9abbd`）、`bluetooth.leaudio.dual_bidirection_swb.supported`（`0x76013`）。
- 【二进制证据】CIS 清理相关字符串：`"Disconnecting orphaned CIS connection {}"`（`0x450c4`）、`"CIS is already disconnecting, nothing to do here."`、`"got CIS is in disconnecting state"`；AVRCP 断开 `"Peer {} : Disconnecting AVRCP"`；SCO 超时挂起断开路径存在。
- 【关键结论（证据强度区分）】
  - **本 native 库内未发现**“CIS 建立后主动断开 A2DP / HFP”的直接调用：`LeAudioClientCallbacksImpl::OnConnectionState`（`0x4957e0`）只把连接状态经 JNI 上抛到 `BluetoothLeAudioServiceJni`（`CallVoidMethod`），profile 级让位/切换由 Java / 服务层决策。证据强度：中（上抛路径为二进制证据；“native 不断 A2DP/HFP”为未在本库命中的否定性结论）。
  - 【推断】dumpsys 观察到的“LE Audio 连上后 A2DP/HEADSET 转 DISCONNECTING”，其触发点应在 Bluetooth 服务 / Audio HAL 层，而非本 `libbluetooth_jni.so`；本库仅通过 `oplus_btif_av_is_connected` 探测 A2DP 状态并上报。
  - 【二进制证据】HFP 侧 `hfp_fallback`（`0x9910a4`，被 SDP server `sdp_server_handle_client_req` 调用）是 HFP 版本协商回退（如 1.7→1.6），**不是** LE Audio→HFP 的音频 profile 回退；`codec_fallback` / `sco_codec` 字符串属于 SCO / 编码器选择。
  - 【弱证据 / 未解】未在本库定位到“LE Audio 失败后回切 A2DP”的显式分支；A2DP 侧存在 `oplus_a2dp_recovery_complete` / `arm_recovery_alarm` 恢复路径（断线重连/恢复，非 profile 回切）。

#### 2.3.4 观察佐证（来自 dumpsys，非二进制证据）
- 【观察】`dumpsys_bt.txt`：`...vivo TWS 3 Pro [ DUAL ] [0x248404] [Pairing Algorithm BR/EDR: 3 LE: 3] [ACL BR/EDR:Y LE:Y]`，并见 `isDualModeAudioEnabled: false`。与二进制结论一致：双模设备双 ACL 并存，LE Audio 与经典音频 profile 的最终占用由上层仲裁。

---

## 3. 双链路共存与仲裁结论

1. **存储层（强证据）**：`btif_storage_load_bonded_leaudio` 从 `bt_config` 读取 `LeAudioAutoconnect`、`SinkAudioLocation`、`SourceAudioLocation`、`Sink/SourceSupportedContextType`、`LeAudioHandlesBin`、`Sink/SourcePacsBin`、`AsesBin`、`LeAudioGmap`，经 `LeAudioClient::AddFromStorage` 还原进 `LeAudioDevice`；分组数据 `DeviceGroupBin` 由 `load_bonded_groups` 还原。`ServiceLe` 保存 LE 服务 UUID 名册，用于能力判定。
2. **链路层（强证据）**：native 同时跟踪 BR/EDR 与 LE 两条 ACL；存在 `should_reject_br_when_le_acl_exists` 闸门——LE ACL 已存在时拒绝 BR/EDR ACL 建链。双模配对由 `oplus_handle_le_audio_dual_device_bond` 等处理。
3. **profile 层（中证据）**：LE Audio 就绪时探测 A2DP 是否在连（`oplus_btif_av_is_connected`），并按 `CheckNeedBrCoexist` / 分组 BR 共存能力决定后续流路径；COEXIST 状态机在流启动 / ASE 通知 / 音频恢复中维护 QOS 与目标状态。
4. **让位与回切（弱证据）**：本库不直接断开 A2DP/HFP，也未发现 LE Audio→A2DP 的显式回切分支；profile 互斥/让位决策在 Java/服务层，HFP 与 codec 的 fallback 属于版本/编码协商，不等同音频 profile 回退。

---

## 4. OPlus / ColorOS 定制符号与字符串（与双链路 / LE Audio 相关，节选）

### 4.1 存储 / 设备信息定制
| 地址 | 符号 / 字符串 | 作用 |
|---|---|---|
| `0x66b908` | `shim::ACL_OplusAddStorage(RawAddress, bt_property_t*)` | 把 OPlus 设备信息写入存储 |
| `0x66b9fc` | `shim::ACL_OplusRemoveStorage(RawAddress)` | 移除 OPlus 设备存储信息 |
| `0x66ba64` | `shim::ACL_OplusToPairedDevicesList(RawAddress)` | 加入已配对列表 |
| `0x66bacc` | `shim::ACL_OplusClearStorageInfo()` | 清空 OPlus 存储缓存 |
| `0x678ba0` | `hci::oplus::oplus_storage_impl::~oplus_storage_impl()` | OPlus 远程信息（时钟偏移等）存储实现 |
| `0x6410a4` | `btif_storage_add_shim_dumo_addr_info(...)` | dumo 伪地址/身份地址绑定信息落盘 |
| `0x641118` | `btif_storage_add_dumo_addr_info(...)` | 双模地址映射落盘 |
| `0x678d74` | `oplus_storage_impl::add_clock_offset_info(Address, uint)` | 记录时钟偏移 |
| `0x00e27938` | `storage::oplus_config_cache()` | OPlus 配置缓存 |
| 字符串 | `RemoteIsOplus = true`（见 remote_info 样本） | 设备是否 OPlus 系远端标记 |

### 4.2 双链路 / ACL 定制
| 地址 | 符号 | 作用 |
|---|---|---|
| `0xc82fbc` | `oplus_acl_manager_should_reject_br_when_le_acl_exists` | LE ACL 存在时拒绝 BR ACL |
| `0xc82c3c` | `oplus_acl_manager_apply_role_switch_on_create_connection` | 建链时角色切换策略 |
| `0xc82cc8` | `oplus_acl_manager_should_remain_peripheral_on_incoming_connection` | 入连接保持从机 |
| `0x657228` | `oplus_bta_dm_handle_acl_down_cleanup(RawAddress, tBT_TRANSPORT)` | ACL 断开清理（按链路） |
| `0x657290` | `oplus_bta_dm_handle_fast_connect_on_acl_up(RawAddress, tBT_TRANSPORT)` | ACL 上行后快速回连 |
| `0x637860` | `oplus_handle_acl_evet`（二进制内原拼写即 `evet`，疑似 OPlus 笔误；`tBTA_DM_ACL_EVT, ...`） | ACL 事件 OPlus 处理 |
| `0x63a7fc` | `oplus_handle_le_audio_dual_device_bond` | 双模 LE Audio 配对 |
| `0x63a9c8` | `oplus_handle_le_audio_lea_bit_processing` | LE 授权位处理 |
| `0xb07d20` | `oplus_btm_handle_le_audio_config(array<uchar,3>)` | LE Audio 配置处理 |

### 4.3 A2DP / HFP 定制（共存与恢复）
| 地址 | 符号 | 作用 |
|---|---|---|
| `0x5e5684` | `oplus_btif_av_is_connected(RawAddress const&)` | 探测 A2DP 在连 |
| `0x5e2ab8` | `oplus_btif_av_report_connect_state(...)` | A2DP 连接状态上报 |
| `0x602c3c` | `oplus_btif_a2dp_on_started(RawAddress, tBTA_AV_START*)` | A2DP 启动回调 |
| `0x72acc4` | `oplus_a2dp_do_start(RawAddress, uchar)` | A2DP 启动 |
| `0x72c2ec` | `oplus_a2dp_recovery_complete()` | A2DP 断线恢复完成 |
| `0x604db8` | `headset::oplus_btif_hf_disconnect_other_sco(int)` | 断开其他 SCO |
| `0x60555c` | `headset::oplus_btif_hf_connect_int(RawAddress*)` | HFP 内部连接 |
| `0x605918` | `headset::oplus_btif_hf_is_device_connected(RawAddress const&)` | HFP 在连查询 |
| `0x68b7fc` | `GLOBAL__sub_I_oplus_bt_dual_sync.cc` | 双模 BR/LE 身份与链路同步模块初始化 |
| `0x68089c` | `stack_down_sync_action(int, char*)` | 下行同步动作（dumo/身份/链路状态） |
| `0x687320` | `do_stack_up_sync(int, bool, map<...>)` | 上行同步 |

### 4.4 关键 OPlus 字符串 / 属性（二进制证据）
- `OPLUS_LE_A2DP_COEXIST`（多条：AF ready / TargetState / GameMode / conversational / recodec / reconfig）
- `CheckNeedBrCoexist`、`group is_br_coexist_support_ : {}`、`BR coexist not supported, skip`、`group {} don't support br coexist, exit`
- `persist.sys.bt.coexist_optimization`、`persist.sys.bt.coexist_oct_control`
- `persist.bluetooth.enable_dual_mode_audio`、`bluetooth.leaudio.dual_bidirection_swb.supported`
- `OplusDisableAutoConnect`（`0x25ea1`）、`OplusNotAutoConnectHid`（`0x123ed4`）
- 源文件前缀：`vendor/oplus/packages/modules/Bluetooth/system_unify/...`

---

## 5. 证据强度与未解疑点

### 5.1 证据强度分级
| 结论 | 强度 | 依据 |
|---|---|---|
| `load_bonded_leaudio` 符号存在、地址 `0x89b038`、大小 `0x888` | 强 | debugdata `.symtab` 直接记录 |
| 各 bt_config 键名、读取顺序、读取函数 | 强 | 反汇编 + `.rodata` 字符串 xref（键 vaddr 已列） |
| 还原目标结构为 `LeAudioDevice`，字段偏移映射 | 中-强 | `AddFromStorage` 反汇编 + 偏移访问；结构定义未在本库展开 |
| `LeAudioAutoconnect` 写路径（set → JNI 线程 → `btif_config_set_int`） | 强 | Invoker `0x89db94` 反汇编落地 |
| bin 写入键（Handles/Gmap/Pacs/Ase）落盘路径 | 中 | 取数器 `Get*ForStorage` 与 Invoker 定位；内层 lambda 的 `set_bin` 未逐条反汇编 |
| 加载函数被指针表间接调用 | 中 | `.got` 槽 `0x1082280` 函数指针；遍历器未在静态范围定位 |
| LE ACL 存在则拒绝 BR ACL | 强 | 函数反汇编 + 拒绝日志字符串 |
| native 主动断开 A2DP/HFP 让位 LE Audio | 弱（否定） | 本库仅见状态上抛；断开动作在服务/Java 层，未在本库命中 |
| LE Audio 失败回切 A2DP | 弱 | 未见显式分支；仅有 A2DP 自身恢复路径 |

### 5.2 未解疑点 / 后续可查
1. 指针表遍历器：`0x1082280` 槽所在 profile 回调数组的注册位置与遍历代码，需结合 `.data.rel.ro` 重定位表与调用 `do_in_jni_thread`/存储加载的上层函数进一步定位。
2. bin 写入 lambda：`update_*_bin` 投递到 JNI 线程后的 `btif_config_set_bin` 调用点与键名，可继续反汇编对应 Invoker RunOnce（Handles `0x89dcbc`、Gmap `0x89ddf8`、Pacs `0x89df3c`、Ase 对应 Invoker）逐条确认。
3. profile 让位决策：“CIS 建立后 A2DP/HEADSET DISCONNECTING”的触发点需到 Bluetooth Java 服务 / `BluetoothAudioManager` / Audio HAL 相关库中静态或动态追踪，本 `.so` 不含该决策代码。
4. `AsesBin` 键名由立即数拼装，未在 `.rodata` 出现完整明文；其写入侧键名需以 Invoker 反汇编复核。
5. 本报告未覆盖广播（BAP/BIS）、HFP SCO 与 LE Audio 并发的时序细节；如需双链路音频仲裁全链路图，需补充 Audio HAL / 服务层样本。

### 5.3 分析过程产物（同目录，供复核）
- `mini_symtab.txt`：debugdata 全量符号表；`step3_matched.txt` / `step8_symbols.txt`：分类符号；`step5/6/11/13/14/15` 反汇编文本；`step10/15_xref.txt`：字符串 → 函数 xref；`step16_table.txt`：报告符号表原始行。
