# vivo TWS 3 Pro × 一加 13 — KernelSU v0.1.5 测试记录

- 适用：当前实测 PJZ110 / Android 17 (SDK 37) / arm64 / ColorOS 对应 Melody 与 WirelessSettings 版本。
- 安装文件：vivo-tws3pro-ksu-v0.1.5-test.zip
- 无需整机重启，安装时刷新 com.oplus.melody 和 com.oplus.wirelesssettings。模块附带 GAIA 协议桥和独立弹窗 APK，使用独立 ART hook 引擎，未注册 LSPosed 模块。
- 当前仍是测试版；跨系统更新、开机后的首次启动、长期后台稳定性尚未验证。
- 已加进程级熔断保护：一分钟内同一目标进程最多尝试注入三次，超限暂停，模块重新激活动作重置保护。
- 连接动画是独立 Activity，使用 ROM 中对应深色机型的开/关盒素材；不是 OriginOS 系统弹窗实现。v0.1.1 实际开盖重连由用户确认触发了弹窗，v0.1.3 更换深色素材后的真实重连也已由用户确认触发。该弹窗不是 OriginOS 原版。

## 实测结果

| 功能 | 状态 |
|---|---|
| 一加系统「蓝牙 > 已配对设备 > 耳机功能」 | 已进入真实系统页面；首次载入可能需要返回并重新进入，个别情况需要刷新 WirelessSettings 进程 |
| 左右耳电量、盒电量 | 已读取；盒未返回时不能显示实时盒电量 |
| 降噪/关闭/通透 | 已发送成功；原先听感测试正常 |
| 手势 | 可读取左/右双击、捏按；设置动作已被桥接层接受，改变后实际回读仍需逐项确认 |
| 测温 | v0.1.3 实际耳机响应测量成功（2026-12-11）；增加先佩戴至少五分钟提示 |
| 持续测温 | 实际打开、回读开启及恢复关闭 |
| 佩戴检测 | 读取为开启，写入尚未实测 |
| 抗风噪 | 查询无状态回包，暂时只读提示 |
| 游戏低延迟 | GAIA 通用命令查询无状态回包，暂时只读提示 |
| 耳机专有编码状态 | 查询无状态回包；不等同实际 A2DP 协商编码 |
| 手机原生 A2DP | 实测 aptX Adaptive 48 kHz/24 bit；双方可选能力还包含 96 kHz、AAC、SBC |
| BLE / LE Audio | 实际连接成功并发现 ASCS(0x184E)、PACS(0x1850)；不是 LC3 音频流已建立。手机原生 LeAudioService 尚未建立音频组 |

## 音频适配边界

不替换一加原生 Bluetooth APK、蓝牙 HAL、音频 HAL、APEX、DSP/固件，也不修改系统全局蓝牙配置。 
下一阶段在现有 Bluetooth profile 上针对设备适配 LE Audio：系统缓存 UUID、LeAudioService 连接策略、组建立、音频路由、游戏 context 与实际音频延时；若失败立即恢复原有 A2DP。TWS 3 Pro 官网上的 55ms 指标依赖手机适配，不能把 BLE/GATT 检测算作达到该指标。

## 调试

手机已开启 root 情况下：
- 查看状态：`adb shell su -c 'cat /data/adb/vivotws_ksu/monitor.log'`
- 查看 LE Audio（只读）：`adb shell am start -n local.vivo.connection/.LeProbeActivity --es address <自身已配对地址>`
- 日志：`adb logcat -s VivoTwsLeProbe:I`
- 关闭模块：KernelSU 管理器中禁用模块。后台会检测禁用标记并停止目标进程与辅助 App。卸载脚本会清理该模块自身缓存/辅助应用；无需删除其他无关模块。
- vivo 官方 App 与 GAIA bridge 同时占用控制通道可能导致请求超时，短期不建议同时运行。

源代码在 work/ksu-vivo（安装脚本、ART 运行时、弹窗与 BLE 检测）和 work/tws3pro-package（设备协议定义）。

