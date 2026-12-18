# 双设备 over-air 响应命令号重建（intact vivoTwsApp.apk，TWS_classes2.dex）

来源类：`Loj/a;`（DualConnectionManager），方法 `handleEarbudResponse(Ljc/a;)Z`。
派发入口：`v0` = 解码后包内首字段命令号（int），`if-eq` / `packed-switch` 与字面常量比较。
证据指令行号见 `A13_cmd_ids.txt`（下同）。

| 命令号 | 十六进制 | 分支附近日志/字段 | 推断语义 | 强度 |
|---|---|---|---|---|
| 330 | 0x14A | `COMMAND_GET_DUAL_CONNECTION_ENABLE state: `（A13 L541–550，`DualConnectionData.setEnable(Z)`） | 回：双连使能开关状态 | 强（命令号与标签同分支） |
| 585 | 0x249 | `setConnecting(Z)`（A13 L556）；`handleMessage` what=1 置 connecting | 回：双连连接中状态 | 中（分支经跳转表到达，标签为字段写入） |
| 332 | 0x14C | 解析设备列表：`Arrays.copyOfRange([B, v5, v7])`，逐设备 `setConnected(Z)`（A13 L569–602） | 回：双连设备清单/各设备连接态 | 中 |
| 333 | 0x14D | `COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT error: `（A13 L613） | 回：设备连接结果上报 | 强 |
| 607 | 0x25F | `handleEarbudResponse onGET_LOCAL_BLUETOOTH_MAC_AND_NAME`（A13 L617） | 回：本机 MAC / 名称（双连配对用） | 中 |
| 608 | 0x260 | 同上 MAC/名称分支（A13 L527–528 与 607 并列） | 回：本机 MAC / 名称（第二形态） | 弱（两分支标签合并，未细分） |

## 未取到的命令号（同批 TODO 条目）
- `COMMAND_SET_DUAL_CONNECTION_ENABLE`：请求侧构造在下层 `com.vivo.service.settings.c` / `conn.service` 或 native .so，本 App 层只见 VIPC 消息名 `set_dual_connection_enable`（`Lcn/o;.w(Z)V`、`Lcn/e;.onClick`、`com/vivo/tws/settings/wifiaudio/g;.d(I)V`），未见其 over-air 数值。
- `GAIA_DUAL_LINK_REJECT`：App 字符串表无命中。
- 请求→响应号对应关系：响应号取自响应包首字段；请求号未在 Java App 层常量化。

## ServiceId 枚举（通道字符串，非数值 opcode）
类：`Lcom/vivo/tws/conn/service/IConnApiService$ServiceId;`，字段 `mId: String`，`<clinit>` 内构造：

| 枚举 | mId 字符串 | 日志标签 |
|---|---|---|
| BATTERY | `battery` | BATTERY |
| NOISE_CONTROL | `twsconn_noice_reduction` | NOISE_CONTROL |
| SPATIAL_AUDIO | `twsconn_spatial_audio` | SPATIAL_AUDIO |
| SPATIAL_AUDIO_3D | `twsconn_3d_panorama_audio` | SPATIAL_AUDIO_3D |
| UPGRADE | `tws_upgrade_status` | UPGRADE |
| FIND_EARPHONE | `twsconn_find_earphone` | FIND_EARPHONE |
| DEEPX_AUDIO_EFFECT | `twsconn_deepx_effect` | DEEPX_AUDIO_EFFECT |
| LISTENING_MODE | `twsconn_listening_mode` | LISTENING_MODE |

注意：这是“功能通道名”字符串，不是 GAIA feature_id / command_id 数值。
