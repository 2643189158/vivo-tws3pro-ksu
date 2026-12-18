# VIPC / Binder 全量字段级解析（vivo TWS App）

> 本文补齐旧版“VIPC/Binder 只到命令/枚举级”的缺口。结论来自 `01_vivo_tws_app/raw/dex/classes.dex`、`classes2.dex`、`classes3.dex` 的 androguard 字节码静态解析，并与 `01_vivo_tws_app/jadx_sources` 源码交叉核对。未连接真机抓包；文末列出静态解析无法替代的真机验证项。

## 1. 链路总览

vivo TWS 3 Pro 的控制面不是单一协议，而是三层：

1. **IVivoTws Binder（App 对外接口）**：`VivoAdapterService` 进程中的 `VivoTwsStub`（实现类 `x6.i`，Stub 基类 `u6.d`）实现 `com.android.vivo.tws.vivotws.IVivoTws`。接口 descriptor 为 `com.android.vivo.tws.vivotws.IVivoTws`，`u6.d.onTransact` 使用 packed-switch 分发 **TX 1–82**。调用方可以是 Settings/WirelessSettings/系统蓝牙桥接组件等。
2. **VIPC DataBus（App 内跨进程/跨模块总线）**：包名规范 `content://<authority>/...`，provider 为 `com.vivo.vipc.producer.provider.VipcProvider`，authority 后缀为 `.vipc`。请求数据放入 Storage，再通过 `data_bus_server` / `data_bus_client` 的 notify URI 触发服务端/客户端处理。业务载荷主要是 `TwsVipcPacket`。
3. **GAIA/VSCP（App → 耳机）**：`SettingsServer` 等 VIPC server 或 `VivoTwsStub` 最终调用 `EarbudSettingsFetcher` / `uh.a` / `uh.b`，把命令序列化成 GAIA 帧经 SPP/BLE 发给耳机。查找耳机的完整字节帧见 `FIND_EARPHONE_FULL.md`。

## 2. IVivoTws Binder：82 个事务码

### 2.1 权限与异常

- `x6.i.n()` 是绝大多数接口的权限闸门：`Binder.getCallingUid() == 1000`，或调用方 UID 与 App 同签名，或与包名 `android` 同签名，或持有 `com.vivo.tws.permission.SETTINGS_EARBUD`。失败时打印 `<方法>: permission denied`，返回 0/空串/null。
- `u6.d.onTransact` 每个分支先 `Parcel.enforceInterface("com.android.vivo.tws.vivotws.IVivoTws")`，业务后 `writeNoException()`；返回值为 `void` 时只写 noException，其余按表写 `writeInt`/`writeString`。
- `BluetoothDevice` 和 `Bundle` 通过 `Parcelable.Creator` 读取（调用 `Lz/a;->b(Parcel, Creator)`），下表中记作 `Parcelable<BluetoothDevice>` / `Parcelable<Bundle>`。
- 字符串与 int 参数在部分事务中虽然被 `readString()/readInt()` 读出，但实现方法无参（如 TX28 `K0()`、TX38 `t0()`、TX39 `u0()`），即参数被读取后丢弃，这是原实现行为。
- 空实现方法（只打印 `ERROR: <name> NO IMPLEMENT, calling pid=`，不做实际业务）共 38 个：`A0`, `C0`, `D`, `D0`, `E0`, `F0`, `G0`, `H`, `H0`, `I0`, `J`, `K0`, `M`, `N0`, `O`, `P0`, `Q`, `Q0`, `R`, `V`, `W`, `X`, `Y`, `b0`, `h0`, `k0`, `l0`, `r`, `s`, `t`, `t0`, `u`, `u0`, `v`, `w`, `w0`, `x`, `z0`。调用这些事务只会走权限检查/日志，不应期待功能生效。

### 2.2 事务码逐条表（Parcel 入参按读取顺序）

| TX | Parcel 入参（按读取顺序） | 返回（Parcel 写出） | x6.i 分发目标 | 备注 |
|---:|---|---|---|---|
| 1 | StrongBinder | 无 | M0(Lu6/n;)V |  |
| 2 | int | 无 | x0(I)V |  |
| 3 | 无 | int | u()V | u 为空实现 |
| 4 | 无 | 无 | R0()V |  |
| 5 | StrongBinder | 无 | L0(Lu6/k;)V |  |
| 6 | 无 | String | C()Ljava/lang/String; |  |
| 7 | 无 | int | G()I |  |
| 8 | 无 | int | F()V |  |
| 9 | 无 | int | P()I |  |
| 10 | 无 | int | O()V | O 为空实现 |
| 11 | 无 | int | R()V | R 为空实现 |
| 12 | 无 | int | w()V | w 为空实现 |
| 13 | 无 | int | t()V | t 为空实现 |
| 14 | 无 | int | E()I |  |
| 15 | 无 | int | N()I |  |
| 16 | 无 | int | y()I |  |
| 17 | 无 | int | b0()V | b0 为空实现 |
| 18 | 无 | int | D()V | D 为空实现 |
| 19 | 无 | int | M()V | M 为空实现 |
| 20 | 无 | int | X()V | X 为空实现 |
| 21 | 无 | int | J()V | J 为空实现 |
| 22 | 无 | int | n()Z |  |
| 23 | 无 | int | W()V | W 为空实现 |
| 24 | int | 无 | w0()V | w0 为空实现 |
| 25 | int | 无 | A0()V | A0 为空实现 |
| 26 | int | 无 | N0()V | N0 为空实现 |
| 27 | int | 无 | v0(I)V |  |
| 28 | String | 无 | K0()V | K0 为空实现 |
| 29 | int | 无 | C0()V | C0 为空实现 |
| 30 | int | 无 | D0()V | D0 为空实现 |
| 31 | int | 无 | E0()V | E0 为空实现 |
| 32 | int | 无 | F0()V | F0 为空实现 |
| 33 | int | 无 | I0()V | I0 为空实现 |
| 34 | 无 | int | Z()Z |  |
| 35 | 无 | int | V()V | V 为空实现 |
| 36 | 无 | int | r()V | r 为空实现 |
| 37 | Parcelable<BluetoothDevice> | int | f0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 38 | int | 无 | t0()V | t0 为空实现 |
| 39 | int×3 | 无 | u0()V | u0 为空实现 |
| 40 | Parcelable<BluetoothDevice> | int | k0()V | k0 为空实现 |
| 41 | Parcelable<BluetoothDevice> | String | U(Landroid/bluetooth/BluetoothDevice;)Ljava/lang/String; |  |
| 42 | 无 | int | Y()V | Y 为空实现 |
| 43 | 无 | int | z()I |  |
| 44 | Parcelable<BluetoothDevice> | int | n()Z |  |
| 45 | 无 | int | l0()V | l0 为空实现 |
| 46 | 无 | int | S()I |  |
| 47 | Parcelable<BluetoothDevice> | int | K(Landroid/bluetooth/BluetoothDevice;)I |  |
| 48 | Parcelable<BluetoothDevice> | int | x()V | x 为空实现 |
| 49 | int | 无 | z0()V | z0 为空实现 |
| 50 | 无 | int | v()V | v 为空实现 |
| 51 | Parcelable<BluetoothDevice> | int | O0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 52 | String | 无 | s()V | s 为空实现 |
| 53 | int | 无 | P0()V | P0 为空实现 |
| 54 | int | 无 | G0()V | G0 为空实现 |
| 55 | 无 | int | H()V | H 为空实现 |
| 56 | int | 无 | H0()V | H0 为空实现 |
| 57 | 无 | int | Q()V | Q 为空实现 |
| 58 | 无 | int | h0()V | h0 为空实现 |
| 59 | 无 | 无 | Q0()V | Q0 为空实现 |
| 60 | 无 | int | n()Z |  |
| 61 | Parcelable<BluetoothDevice> | int | n()Z |  |
| 62 | int, Parcelable<BluetoothDevice> | 无 | y0(I Landroid/bluetooth/BluetoothDevice;)V |  |
| 63 | Parcelable<BluetoothDevice> | int | i0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 64 | 无 | int | j0()Z |  |
| 65 | Parcelable<BluetoothDevice> | int | I(Landroid/bluetooth/BluetoothDevice;)I |  |
| 66 | Parcelable<BluetoothDevice> | int | n()Z, g0(Landroid/bluetooth/BluetoothDevice;)Z, L()Landroid/bluetooth/BluetoothDevice;, U(Landroid/bluetooth/BluetoothDevice;)Ljava/lang/String;, a0(Landroid/bluetooth/BluetoothDevice;)Z | 读 BluetoothDevice，返回右耳电量 |
| 67 | String | int | n()Z |  |
| 68 | Parcelable<BluetoothDevice> | int | n()Z, c0(Landroid/bluetooth/BluetoothDevice;)Z, d0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 69 | int, String | String | n()Z, T(Ljj/b; Lcom/vivo/service/settings/c; Lyj/c; Landroid/bluetooth/BluetoothDevice;)Ljava/util/HashMap;, B(Ljava/lang/String;)Landroid/bluetooth/BluetoothDevice;, T(Ljj/b; Lcom/vivo/service/settings/c; Lyj/c; Landroid/bluetooth/BluetoothDevice;)Ljava/util/HashMap; |  |
| 70 | String | int | n()Z |  |
| 71 | String, boolean | int | r0(Ljava/lang/String; Z)I | 查找耳机链路，见 FIND_EARPHONE_FULL.md |
| 72 | 无 | int | n()Z, L()Landroid/bluetooth/BluetoothDevice; |  |
| 73 | 无 | int | n()Z |  |
| 74 | 无 | String | n()Z |  |
| 75 | Parcelable<Bundle>, StrongBinder | 无 | n()Z | Bundle + StrongBinder，分发 SettingsFeatures |
| 76 | String, StrongBinder | String | B0(Ljava/lang/String; Lu6/h;)Ljava/lang/String; |  |
| 77 | Parcelable<BluetoothDevice> | int | n()Z, e0(Lcom/vivo/commonbase/bean/TwsConfig$TwsConfigBean; Ljava/lang/String;)Z |  |
| 78 | Parcelable<BluetoothDevice> | int | n()Z, g0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 79 | Parcelable<BluetoothDevice> | int | n()Z, g0(Landroid/bluetooth/BluetoothDevice;)Z |  |
| 80 | 无 | String | n()Z |  |
| 81 | Parcelable<BluetoothDevice>, String | int | n()Z |  |
| 82 | String, int | int | n()Z, B(Ljava/lang/String;)Landroid/bluetooth/BluetoothDevice;, f0(Landroid/bluetooth/BluetoothDevice;)Z, q0(Ljava/lang/String; Ljava/lang/String; Ljava/lang/String;)Z | 查找耳机链路，见 FIND_EARPHONE_FULL.md |


> 说明：
> - TX41 旧解析曾漏记 `BluetoothDevice` 入参；对照 `u6/d.onTransact` 首段确认是 `Parcelable<BluetoothDevice>` 后调用 `x6.i.U(BluetoothDevice)`。
> - TX62 入参顺序为 `int, BluetoothDevice`，对应 `y0(int, BluetoothDevice)`（异步通话降噪状态）。
> - TX75 入参顺序为 `Parcelable<Bundle>, StrongBinder`：`Bundle` 内放 `SettingsCode.getCode()`（键字符串 `"code"`）与业务参数（`mac`/`feature`/`eidList`/`sn`/`state` 等），随后按 `SettingsFeatures` 枚举分发到 `wm.c.a(...)` / `FindNetworkService` / `BindAccountManager` 等。`SettingsFeatures` 仅 3 项：`SET_FIND_NETWORK_SWITCH("set_find_network_switch")`、`SET_FIND_NETWORK_EID("set_find_network_eid")`、`SET_UNBIND_ACCOUNT("device_unbind_account")`；返回码枚举 `SettingsCode`：0 成功、1 失败、2 无权限、3 服务未创建、4 不支持、5 参数非法、6 任务已存在、7 设备断开、8 超时。
> - TX71 是查找耳机 Binder 入口：`r0(String mac, boolean ringing)` → `int`（1 成功/0 失败）。
> - TX82 是带 V3 语义的查找/响铃入口：`sendToDeviceBellV3(String macOrName, int state)`，内部固定用 `set_audio_play_state` 命令与 `int` 值转字符串调用 `q0(...)`。

## 3. TwsVipcPacket 字段与 Parcel 布局

类：`com.vivo.tws.command.TwsVipcPacket`（注意 App 中另有同名 `com.vivo.config.data.command.TwsVipcPacket`，VIPC 总线用前者）。

| 字段 | Java 类型 | JSON 名 | Parcel 写入顺序 | 说明 |
|---|---|---|---|---|
| `a` | String | `param` | 第 1 个 `writeString` | 命令参数（多数为 JSON 字符串或纯文本） |
| `b` | String | `command` | 第 2 个 `writeString` | 命令名（如 `set_noise_mode`、`set_audio_play_state`） |
| `c` | int | `type` | 第 3 个 `writeInt` | 包类型，配合 `CommandType` 使用：请求/响应/通知等 |
| `d` | String | `device` | 第 4 个 `writeString` | 设备 MAC/标识；部分 server 用 device 字段路由 |

构造顺序为 `TwsVipcPacket(command, type, device, param)`；`writeToParcel` 严格写 `param, command, type, device`，`CREATOR` 按同顺序读回。Parcelable 经 `ParcelBody.data()` 序列化为 `Parcel.marshall()` 字节串后可放入 VIPC Storage。

## 4. VIPC DataBus 流程与字段

### 4.1 请求参数

`com.vivo.vipc.databus.request.Request.obtain(serverPkgName, serverSchema)` 创建请求，关键字段：

| 字段 | 枚举/取值 | 说明 |
|---|---|---|
| `action` | 1=`REQUEST_ONLY`（默认）、2=`LISTEN_ONLY`、3=`REQUEST_AND_LISTEN` | 只请求/只监听/双向 |
| `requestMode` | 1=`SYNC`、2=`REQUEST_ASYNC`（默认） | 同步或异步 |
| `serverPkgName` | 服务端包名 | 拼出服务端 authority：`<serverPkgName>.vipc` |
| `serverSchema` | schema 字符串 | 如 `settings_feature`、`information_feature`、`ota_feature`、`config_feature`、`log_feature`、`other_feature`、`fast_learning` |
| `storage` | 默认 `BusConfig.getDefaultStorageKey()` | 数据暂存键 |
| `body` | `ParcelBody` / `StringBody` / `StringMapBody` | `ParcelBody` 放 `TwsVipcPacket` 等 Parcelable；通过 `ParcelHelp.parcelData(...)` 写入 Storage |
| `Param` headers | `version=bus/1.0.0` | 总线协议版本头 |

`com.vivo.vipc.databus.Bus` 关键常量：`BUS_CLIENT="data_bus_client"`、`BUS_SERVER="data_bus_server"`、`BUS_VERSION="bus/1.0.0"`、`KEY_ACTION/KEY_SCHEMA/KEY_SIGN/KEY_STORAGE/KEY_WORD`；authority 后缀 `.vipc`。

### 4.2 调用与回包

1. 客户端 `CallProxy.realExecuteRequest` 把 `Param` 的 Parcelable 字节或 complex bundle 写入 Storage（`put` / `putComplex`）。
2. 服务端 authority 为 `serverPkgName + ".vipc"`；客户端构造并 notify：
   `content://<serverPkg>.vipc/<schema>/data_bus_server?schema=<schema>&storage=<storage>&keyword=<sign>&sign=<sign>`
3. `ServerProxy` 收到通知后 `storage.take(authority, schema, keyword)`，调用 `server.process(param)`；`BaseServer.process` 用 `param.getParcelData(TwsVipcPacket.class)` 取业务包。
4. 服务端生成 `Response.obtainData(...)`，把结果 Parcelable 经 `ParcelHelp.parcelData(proceed)` 写回 Storage，再 notify 客户端：
   `content://<clientAuthority>/<schema>/data_bus_client?...&action=RETURN_DATA...`
5. `VipcProvider` 权限检查 `checkProviderPermission()`：调用方签名需与 `com.android.settings` 匹配，或包名在 `assets/whitelist.properties` 的 `whitelistapp` 白名单中。

### 4.3 VIPC Server、schema 与命令清单

| Server 类 | schema | 命令数 | 命令名 |
|---|---|---:|---|
| `SettingsServer` | `settings_feature` | 79 | `set_tmp_close`, `set_mic_mode`, `cancel_temperature_notify`, `update_long_press`, `get_hearing_notice_sound`, `set_spatial_audio`, `set_quick_voice_switch`, `set_dual_connection_device_change`, `set_touch_operation_button`, `get_single_ear_anc_enable`, `set_continuous_temperature_measure_switch`, `set_noise_mode`, `update_double_click`, `set_self_speech_recognition_switch`, `test_set_earbuds_version`, `set_audio_play`, `set_anc_mode`, `set_preview_effect`, `set_auto_play`, `get_health_auth_state`, `set_audio_effect_with_customized_sound`, `set_drop_reminder`, `measure_temperature`, `update_slide_ear`, `set_ear_scanner`, `get_spatial_audio`, `set_single_ear_anc_enable`, `set_find_network_state`, `set_left_right_auto_adapt`, `set_audio_play_state`, `set_triple_press`, `get_theme_tone`, `set_listening_mode`, `get_tem_chart_data`, `get_settings`, `set_hearing_protection_switch`, `set_volume_adjust`, `get_customized_sound_effect`, `exit_preview_effect`, `remove_dual_connection_device`, `set_noise_anti_wind`, `theme_tone_changed`, `set_headwear_list_press`, `get_hearing_protection_switch`, `add_test_temperature`, `set_double_click`, `set_temperature_reminder`, `get_dual_connection_delete_result`, `get_audio_play_state`, `set_talkback_recognition_switch`, `get_continuous_temperature_measure_switch`, `get_latest_temperature`, `set_aov_mode`, `set_wlan_audio_enable`, `set_volume_auto_adapt_switch`, `get_dual_connection_enable`, `get_hq_current_codec`, `set_hq_codec_index`, `set_dual_connection_enable`, `get_theme_tone_flash`, `update_settings`, `send_broadcast_find`, `set_audio_effect`, `set_long_press`, `set_scanner_preview_effect`, `request_health_auth_permission`, `query_fit_test_status`, `fetch_scanner_effect`, `show_deep_x_dialog`, `set_scanner_effect`, `set_hearing_notice_sound`, `delete_dual_connection_device`, `start_fit_test`, `fetch_effect`, `set_wear_monitor`, `set_low_latency_gaming`, `set_theme_tone`, `set_ear_effect`, `get_dual_connection_devices` |
| `TwsConfigServer` | `config_feature` | 10 | `update_config`, `get_config_by_model`, `check_config_update_only`, `download_resume`, `get_config`, `download_pause`, `check_config_updates`, `is_tws_upgrade_downloading`, `get_config_by_name`, `get_res_bean` |
| `TwsInformationServer` | `information_feature` | 12 | `disconnect_device`, `get_earbud_status`, `get_connection_state`, `get_earbuds_connect_state`, `force_handover`, `remove_dongle_device`, `get_current_active_earbud_status`, `conn_dongle_device`, `get_earbud_res_online`, `connect_device`, `get_earbud_attr`, `register_phone_state_listener` |
| `TwsOtaServer` | `ota_feature` | 11 | `switch_smart_ota`, `check`, `get_update_info`, `install_single_manual`, `stop_upgrade`, `install_bg`, `get_state`, `switch_smart_ota_notify`, `download`, `install_low_phone_battery`, `install`（另有网络开关 `switch_smart_ota_net` 字符串与实际分支） |
| `LogServer` | `log_feature` | 3 | `get_state`, `retry`, `upload_log` |
| `OtherServer` | `other_feature` | 15 | `stop_collect_phone_and_earbud_log`, `fetch_collecting_log_time`, `start_collect_phone_and_earbud_log`, `upload_phone_and_earbud_log`, `earbud_offline_log_export`, `earbud_offline_log_switch`, `exit_earbud_settings_page`, `update_find_network_info`, `get_current_uploading_log_code`, `earbud_log_set_log_level`, `earbud_live_log_switch`, `upload_phone_and_earbud_log_retry`, `earbud_click_UNBOUND`（另有 `tws_activity_top_count`、`EARBUD_TWS_ACTIVITY_ON_TOP_COUNT`、`releaseE2EBind` 字符串/分支） |
| `FastLearningServer` | `fast_learning` | 6 | `fast_learning_set_model`, `fast_learning_set_operation`, `fast_learning_inquire_model`, `fast_learning_invalid_data`, `fast_learning_report_model`, `fast_learning_report_operation` |

回包统一形态：`Response.obtainData(new TwsVipcPacket(command, CommandType.TYPE_RESPONSE.value(), device, paramString))`；`paramString` 通常是业务 JSON，`device` 是 MAC/设备标识。

## 5. 与 GAIA/VSCP 的交界

- `SettingsServer` / `TwsInformationServer` 的很多命令并不直接发字节，而是转给 `VivoAdapterService` / `EarbudSettingsManager` / `EarbudSettingsFetcher`。
- 最终发送函数是 `uh.b.c(jc.a)`：`jc.a.a()` 按大端写 2 字节 vendor、2 字节 command（bit15 可置响应/错误标志），再追加 payload。
- 具体例子（查找耳机）：`set_audio_play_state` → VSCP cmd **288 (0x0120)**，payload 为空，帧 `00 1B 01 20`；`set_audio_play` → VSCP cmd **535 (0x0217)**，payload 1 字节（1/0），帧 `00 1B 02 17 01` 或 `00 1B 02 17 00`。详见 `FIND_EARPHONE_FULL.md`。

## 6. 证据文件与复现入口

- 原始字节码解析：`romfix/ivivotws_tx_table.json`、`romfix/ivivotws_tx_raw.json`、`romfix/ivivotws_tx_table.txt`、`romfix/u6d_ontransact.txt`、`romfix/x6i_method_info.json`、`romfix/x6i_method_info.txt`
- VIPC 命令表：`romfix/vipc_servers_commands.json`
- 源码：`01_vivo_tws_app/jadx_sources/com/vivo/vipc/**`、`01_vivo_tws_app/jadx_sources/com/vivo/tws/command/TwsVipcPacket.java`、`x6/i.java`、`u6/d.java`
- 新补齐方法级 Java：`02_bluetooth_stack` 与 `01_vivo_tws_app` 的 CFR/Vineflower 源码树（见 `README_全量反编译说明.md`）

## 7. 仍需真机闭环的部分（不隐瞒）

- 82 个 Binder 事务的 **权限实测**（不同 UID/签名/ColorOS 权限模型下哪些调用被允许）需要真机注入 Binder 调用验证。
- VIPC 跨进程 notify 的 **实际 URI 编码/签名算法**（`keyword`/`sign` 具体生成）已在源码中定位到 `Request/Param/CallProxy`，但未在 ColorOS 上抓取真实 provider 交互。
- `setEarbudFeature`（TX75）的业务分支只对 `SettingsFeatures` 三个枚举做了源码级还原；EarbudSettingsDispatcher 更深的任务执行链（FindNetwork/BindAccount）需结合账号与网络服务状态实测。
- 各 server 命令的完整 `param` JSON 字段因命令数多（79+）未逐命令列枚举；源码位置已给出，可在 `SettingsServer.java` 等文件中逐 case 查字段。
