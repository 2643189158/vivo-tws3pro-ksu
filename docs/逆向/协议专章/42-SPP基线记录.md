# 动态取证基线记录（2026-12-14，ColorOS 17 / OnePlus 13）

> 隐私：耳机 MAC 仅保留末 4 位 `CD:AF`；完整地址只在本机 dumpsys/conf 中，未写入本报告。

## 设备与权限
- `adb devices`：`<设备序列号>  device`（已授权）
- `id`：`uid=0(root) ... context=u:r:ksu:s0`（KernelSU，adb shell 即为 root）
- HCI 日志：`persist.bluetooth.btsnooplogmode = full`；`settings get secure bluetooth_hci_log = 1`
- 已装相关包：`com.android.vivo.tws.vivotws`、`com.vivo.vivotws`、模块桥 `com.Fusion.Btremix`（包名见 bridge.apk dex）
- 耳机：`vivo TWS 3 Pro`（QCC5171），在线，末位 `CD:AF`；dumpsys 标记 `ACL BR/EDR:Y LE:Y`，双链路

## 耳机 BR/EDR 上报 UUID（dumpsys_bt.txt，脱敏）
- `00000837-d102-11e1-9b23-00025b00a5a5`（私有 GAIA_NEO）
- `0000110b-0000-1000-8000-00805f9b34fb`（标准音频/HFP 类）
- `0000110e-0000-1000-8000-00805f9b34fb`（HSP）
- `0000111e-0000-1000-8000-00805f9b34fb`
- `0000eb05-d102-11e1-9b23-00025b00a5a5`
- `0000eb06-d102-11e1-9b23-00025b00a5a5`
- `0000eb07-d102-11e1-9b23-00025b00a5a5`
- `8486eb04-d102-11e1-9b23-00025b00a5a5`

## RFCOMM 状态日志片段（dumpsys_bt.txt）
- `STATE_LISTENING ROLE_LISTEN 12 RFCOMM`（本机 SPP 监听，channel 12）
- `STATE_CONNECTING ROLE_CONNECTION -1 RFCOMM 00000837-...`（-1 = 经 SDP 解析 channel）
- `STATE_CONNECTED ROLE_CONNECTION 11 RFCOMM 00000837-...`
- `STATE_CONNECTED ROLE_CONNECTION 12 RFCOMM 00000837-...`
- App 侧 ServiceUuid 过滤同时出现短基数变体 `00000837-0000-1000-8000-00805f9b34fb`、`00008486-...`、`00003333/6667/3331/8881-...`（后四者为 App 内其它过滤器，角色未定位）

## HFP 私有 AT（STACK_EVENT / 日志观察到）
- `+BIEV`（电量/状态上报）、`EVENT_TYPE_VOLUME_CHANGED`、`EVENT_TYPE_AT_CLCC`
- 私有 AT：`+VLWEAR = 1`（佩戴检测）；固件侧私有 AT 见 part_firmware 结论（`AT+VIVOMULTIPOINT`、`AT+LE_LOSSLESS_BITRATE` 等，静态字符串）
- 本次未在日志中截到 `AT+VIVOMULTIPOINT` 的实时收发帧。

## 抓取物
- 目录：`captures/cached_hci/`，16 个 `.cfa` btsnoop H4 + 对应 `event_record_*.txt`（栈侧结构化记录）+ `event_record_gatt_*.txt`
- 记录数（H4 packet 计数）：见 `evidence/scans/aggregate_summary.txt` 与各子目录 `summary.txt`
- 本地旧抓包：`coloros_dual_link_research/btsnoop_204644.cfa`（230KB，片段化）
