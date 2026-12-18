# 一加 13：vivo TWS 3 Pro 重新配对后没有 LE Audio（LC3）

您好，想请帮忙确认一下一加 13 和 vivo TWS 3 Pro 的 LE Audio 兼容性。耳机能正常连上并通过传统蓝牙播放，但配对后蓝牙详情里没有 LE Audio / LC3 选项，媒体也无法走 LE Audio。

**设备与环境**

- 手机：国行一加 13（PJZ110），ColorOS `PJZ110_17.0.1.202(CN01)`，Android 17。
- 耳机：vivo TWS 3 Pro，左、右耳固件均为 `3.10.1`，充电盒为 `1.5.8`。
- 测试手机已 Root，并装有耳机适配模块，未做无 Root 的原厂手机对照。下面第 1 项使用系统蓝牙设置；第 2、3 项只使用经过用户授权的 [Android 公开蓝牙 API](https://developer.android.com/sdk/api_diff/37/changes/android.bluetooth.BluetoothDevice)，不改系统蓝牙服务记录、不写耳机 GATT 特征值。

**复现与结果（2026-12-16，UTC+8）**

1. **普通重配，约 21:17。** 在一加系统蓝牙设置取消这副耳机的配对，将耳机置于配对模式，再从系统页面连接并播放音乐。传统蓝牙 A2DP（aptX Adaptive）可用，但未出现 LE Audio / LC3 选项。
2. **加密后的服务发现，约 21:13。** 对已配对耳机建立 LE GATT 连接，等系统确认链路已加密，再读取服务并通过 `fetchUuids(TRANSPORT_LE)` 请求系统重新发现。发现了 14 项 GATT 服务，包括 ASCS（`184E`）、PACS（`1850`）和 VCS（`1844`）；系统没有上报 LE UUID 列表，LE Audio profile 未连接。
3. **先以 LE 配对，约 21:19。** 对同一副耳机调用 `createBond(TRANSPORT_LE)`，日志确认 LE Secure Connections 配对先完成。系统蓝牙发现记录再次出现上述服务，但仍没有上报 LE UUID，LE Audio profile 未连接，也没有建立 LE 媒体输出。随后 A2DP 仍可用。

**希望达到的验收结果**

正常连接和切换编码时，已建立的 BR/EDR ACL 或 LE ACL 都不应在底层断开，即使另一条仍保持连接也算失败；手机蓝牙服务也不应重启。切到 LE Audio 后要实际以 LC3 播放出声，允许切换时短暂断音。临时 GATT 会话关闭或 CIS 音频流结束、底层 ACL 仍保持，不算蓝牙断开；若因此关闭了任何已建立的 ACL，仍算失败。主动取消配对或把耳机放回盒内合盖属于另一个测试场景。

[vivo 产品说明](https://www.vivo.com.cn/vivo/vivotws3pro)标明耳机支持 LE Audio / LC3，但没有说明该组合是否受支持。请问这一组合在国行一加 13 上是否支持标准 LE Audio 媒体？如果有已知的兼容条件或修复版本，请告知**准确的 CN01 版本号、需要满足的条件及验证方法**。如果尚未适配，也请帮忙确认能否在后续版本支持。谢谢。
