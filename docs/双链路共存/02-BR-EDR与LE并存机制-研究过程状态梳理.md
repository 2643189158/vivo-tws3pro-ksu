# Codex 项目既有状态与结论梳理（ColorOS 17 × vivo TWS 3 Pro LE Audio）

> 梳理时间：2026-12-13。全程只读：未修改/移动/删除 Codex 项目与 `~/.codex` 下任何文件，未执行写手机的 adb 命令，未复制大文件。
>
> **路径缩写**
> - `ROOT` = `工作区\work\ksu-vivo`
> - `OUT`  = `...\github-plugin-github-openai-curated-remote-4\outputs`
> - `S1`   = `~/.codex/sessions/2026/12/13/rollout-2026-12-13T08-55-12-...-01a26ce5-....jsonl`（15.7 MB，00:56–11:52）
> - `S2`   = `~/.codex/sessions/2026/12/13/rollout-2026-12-13T19-56-23-...-01a26f42-....jsonl`（12:02 起）
>
> **结论分级**
> - ✅ **已验证事实**：有 on-device 日志转储、源码/脚本原文或 zip 内构件可直接佐证。
> - ⚠️ **设计意图 / 未验证**：脚本注释、方案设计、会话陈述中提及但未在本机证据中复核到的部分。

---

## A. 模块到底做什么（一句话 + 关键机制）

**一句话**：这是一个 KernelSU 模块，在 ColorOS 17（Android 17 / SDK 37，一加 13，PJZ110）上把原本只走 BR/EDR（aptX Adaptive）的 vivo TWS 3 Pro（QCC517X 固件 2.12.2）引导到 LE Audio / LC3 双流播放，并在 A2DP 与 LE Audio 之间可切换；同时重建 vivo 原版耳机弹窗与电量桥。

**分层机制（5 层）**

| 层 | 位置 | 做了什么 | 来源 |
| --- | --- | --- | --- |
| 1. 配置写入层（shell/awk） | `ROOT\module\eligible.awk`、`discover.sh`、`discover.awk`、`eligible.sh`（会话中变体 lea21/23/25） | 探测耳机 GATT 服务，把 LE 服务 UUID 合并写进 `/data/misc/bluedroid/bt_config.conf` 的 `ServiceLe`；写前关蓝牙、停蓝牙进程、替换后 `restorecon` | `eligible.awk:11-14`；`discover.awk:11`；S1 `[11:08:24]`、`[11:08:56]` |
| 2. Java / ART 注入层 | `ROOT\java\org\local\vivotws\ksu\`（`AudioRoute.java`、`LeReconnect.java`、`VolumeSync.java`、`LeDiscovery.java`）；产物 `ROOT\module\payload\bootstrap.dex`；加载器 `ROOT\HookRuntime.java`；入口 `ROOT\module\activate.sh` | 在 `com.oplus.wirelesssettings` 与 `com.android.bluetooth` 进程拉起时，经 `app_process --java-export` 加载运行时：路由/策略切换（AudioRoute）、开盖自动回连（LeReconnect）、VCS 音量同步（VolumeSync）、GATT 服务探测（LeDiscovery） | `activate.sh:18-52`；`HookRuntime.java:1-16`；`AudioRoute.java:1-30` |
| 3. Native hook / 守护层 | 源码 `ROOT\native\main.cpp`、`art_symbol_resolver.*`；打包产物 `ROOT\module\payload\libcaseguard.so`、`libdexkit.so`、`libvivotws_ksu.so`；守护 `ROOT\module\monitor.sh`；关盒保护 `ROOT\module\caseguard.sh` | 守护进程常驻；caseguard hook 蓝牙进程的移除配对路径，在 CSIS 缺失时阻止关盒/断连后被自动 removeBond | `caseguard.sh:21`；`monitor.sh:1-37`；native 目录清单 |
| 4. 应用兼容层（vivo 弹窗/电量桥） | `ROOT\origin-compat\`（`PairEntry.java`、`Popup.java`、`build.ps1`、`tool\Rewrite.java`）；`origin-lib\`、`origin-native\` 为解包/覆盖构件 | 重建 `local.vivo.tws` 兼容 APK：匹配 vivo/iQOO TWS 名称、唤起原版隐私/弹窗组件，RFCOMM SPP 自定义命令读左右耳/盒电量 | `PairEntry.java:11-13`；`Popup.java:172-195`；`origin-compat\build.ps1:18-24` |
| 5. WebUI 诊断层 | `ROOT\module\webroot\`（`index.html`、`app.js`）；`ROOT\module\diagnostics.sh` | KSU WebUI 展示运行状态、PAC/码率/帧长/SDU/延迟、各 profile 策略、GATT/CSIS/服务缓存状态；动作经 `diagnostics.sh` 执行，不直接写蓝牙配置 | `diagnostics.sh:1-40`；`app.js:1-30` |

> 说明：`ROOT\lecheck\`（`Check.java`、`LeAudioTrial.java`、`report.py`、`check4x.py`、`VolTest.java`、`baseline.log`、`route28.txt`）是独立的 LE 资格探针 / 日志解析工具；`ROOT\origin-*`、`java-classes/dex`、`*-classes`、`*-dex`、`build-native*.log`、`configure*.log` 为各阶段编译/解包产物；`ROOT\bt.xml` 是一次 uiautomator 界面转储（系统蓝牙列表，显示 "vivo TWS 3 Pro … aptX Adaptive … 电量：97%"），不是配置文件。

---

## B. 已确立事实清单

### B.1 设备、链路与服务身份

| # | 结论 | 分级 | 来源 |
| --- | --- | --- | --- |
| F1 | 主机：一加 13，PJZ110，ColorOS V17.0.0，SDK 37，arm64-v8a；耳机：vivo TWS 3 Pro，地址尾号 `CD:AF`，固件 QCC517X 2.12.2 | ✅ 已验证 | `OUT\lc3-20261213.txt:38`；`OUT\firmware24.txt:2-4`；S2 `[12:03:19]` |
| F2 | 耳机 BLE 广播 UUID：`1853`、`184f`、`184e`、`1844`；GATT 缓存另有 `1850`(PACS)；**广播与 GATT 均未见 `1846`(CSIS)** | ✅ 已验证 | `ROOT\lecheck\baseline.log:17-19`；`OUT\lc3-direct-le.txt:46-52` |
| F3 | 初次配对后原生日志：`LE audio not supported, no need to report any UUIDs`；BR/EDR SDP UUID 仅 `110b`(HFP)、`110e`(A2DP)、`111e`(AVRCP)、`eb05/06/07`(vivo GAIA)、`2587db3c…`，不含 LE Audio | ✅ 已验证 | `OUT\lc3-direct-le.txt:38-55`；S1 `[01:10:47]` |
| F4 | 配对算法 BR/EDR=3、LE=3；BR 加密 keySize 16 / algorithm 2；直连 LE 首次 `createBond` 失败（security flags cleared），二次才 Bonded SC(0x4) | ✅ 已验证 | `OUT\lc3-direct-le.txt:18-42`；S1 `[01:39:51]` |
| F5 | 设备类别码（DevClass）存在两种取值：成功 DUAL 会话 `0x248404`；直连 LE 会话 `0x240404`。两者差异含义在项目内未被解释 | ✅ 已验证（取值）；⚠️ 含义未验证 | S1 `[01:35:18]`、`[06:13:01]`；`OUT\lc3-direct-le.txt` |

### B.2 资格识别与 bt_config 写入

| # | 结论 | 分级 | 来源 |
| --- | --- | --- | --- |
| F6 | ColorOS 是否把设备识别为 LE Audio，依赖 bt_config 中 `ServiceLe` 含 ASCS `0x184E`；**仅写 `184E` 即足够**，其余服务由 LE profile 自行发现；缺 `184E` 时 LE Audio 策略被禁 | ✅ 已验证（脚本逻辑 + 日志） | `ROOT\module\eligible.awk:11-14`；`discover.awk:11`；S1 `[11:08:24]`（lequal.sh 注释："ASCS alone is enough"）；S1 `[01:10:47]` |
| F7 | bt_config 相关键：`Name`、`ServiceLe`、`LeAudioAutoconnect`、`LinkKey`、`LE_KEY_PENC/PID/LENC/LID` 等；写入必须先关蓝牙、确认 `com.android.bluetooth` 进程退出，再替换文件并 `chmod 660` / `restorecon` | ✅ 已验证 | S1 `[01:11:56]`、`[11:08:56]`；`ROOT\module\activate.sh` 引用的写配置流程 |
| F8 | 成功会话落盘结果：`LeAudioAutoconnect = 1`；`ServiceLe = 1844 184e 1850`；**未写 `1846`(CSIS)、未写 `1853`、未写 `180f`(BAS)** | ✅ 已验证 | S1 `[06:27:58]`、`[06:30:01]`、`[11:10:13]` |
| F9 | Native 存储层：`btif_storage_migrate_services` 把 `Services => ServicesLe` 迁移；已绑定 LE Audio 设备走 `btif_storage_load_bonded_leaudio` 加载路径 | ✅ 已验证（日志函数名） | S1 `[01:11:20]`、`[01:11:27]`、`[07:14:53]`；`OUT\lc3-20261213.txt` 诊断 grep 关键字 |
| F10 | `NegativeArraySizeException: -1` 出现在 `BluetoothServiceJni`，紧邻 `LE_AUDIO policy changed: -1 -> 0`；涉及类 `OplusLeAudioRemoteDevice`（oplus 蓝牙扩展包）。线索称"UUID 数组少于 4 时抛该异常"，但数组长度条件未在本机反编译复核 | ✅ 异常/类已验证；⚠️ "数组少于 4"机制未验证 | `OUT\lc3-20261213.txt:1-4`；`ROOT\module\caseguard.sh:21`；S1 `[01:20:05]` |

### B.3 双模共存（BR/EDR ↔ LE Audio）实测状态

| # | 结论 | 分级 | 来源 |
| --- | --- | --- | --- |
| F11 | 栈内 `CheckNeedBrCoexist: true`，但 `deviceDualModeSupport: false`，`group is_br_coexist_support_: false`；`SetGameConfigAndStartStream: BR coexist not supported, skip` | ✅ 已验证 | `OUT\lc3-24.txt:2-4`；S1 `[06:12:27]`、`[06:12:36]` |
| F12 | 双模判定来源：pref `/data/user_de/0/com.android.bluetooth/shared_prefs/dual_mode_support.xml`；属性 `persist.sys.bt.leacoexist`；`OplusDualModeManagerImpl.isSupportDualConnection(...)` 读该 pref 与内存缓存。会话实验曾向 pref 写入设备 `boolean=true` 并 `resetprop` 置 true，**随后回滚还原** | ✅ 读取/脚本已验证；⚠️ 该实验是否让栈承认双模未验证 | S1 `[01:23:30]`、`[01:23:46]`、`[01:38:13]`、`[06:10:25]` |
| F13 | 策略切换实测：授予 LE 时 `VOLUME_CONTROL / LE_AUDIO / CSIP_SET_COORDINATOR / BATTERY` policy `-1 → 100`；回 BR/EDR 时上述四项 `100 → 0`，`HEADSET / A2DP` `0 → 100` | ✅ 已验证 | S1 `[06:13:13]`；S1 `[11:09:46]` |
| F14 | 转 LE 后 ColorOS 原生分支会禁用 HFP/A2DP（对照 Encore 方案注释："in its own non-coexistence branch, forbids HFP and A2DP"）；本模块通过注入路由/策略实现切换，未改栈共存判定 | ✅ 日志佐证策略翻转；⚠️ "原生分支禁用 HFP/A2DP"为反编译注释，未逐条复核 | F13；S1 `[01:23:17]`（`OplusLeAudioPhonePolicyExt.oplusInitProfilePriorities` 注释） |

### B.4 LC3 / 音频能力实测

| # | 结论 | 分级 | 来源 |
| --- | --- | --- | --- |
| F15 | 成功 LC3 双流：48 kHz，2 个下行端点（双耳），**124 kbps/耳、合计 248 kbps**，155 字节/帧，10 ms SDU 间隔，呈现延迟 40 ms；组 `group_id=1`，`Current state: STREAMING (0x04)`，`cig state: CREATED (0x02)`，`isLeOutput: true` | ✅ 已验证 | `OUT\switch-28.txt:5-10`；`OUT\lc3-124-live.txt:12-17`；S1 `[06:14:44]` |
| F16 | PAC 下行能力：48 kHz 记录帧长 7.5/10 ms（10 preferred），单声道/耳，75–100 octets；另有 16/24/32/48 kHz 记录 30–155 octets；`Max Codec Frames Per SDU = 2` | ✅ 已验证 | `OUT\lc3-pac-live.txt:1-31`；`OUT\lc3-pac-decoded.json:25-37` |
| F17 | A2DP 实测：aptX Adaptive，44100 Hz / 24 bit / stereo，`mCodecType=16`，`codecSpecific3=8192`（R2.2 marker）；AAC、SBC 能力亦在 | ✅ 已验证 | `OUT\lc3-20261213.txt:24`；`OUT\switch-28.txt:1-3`；S1 `[11:16:40]` |
| F18 | 固件内含 `csisi`、`lc3 encode/decode/iso`、`edkcs`、`aptX adaptive r3` 模块；TWS4 对应 QCC308X。固件服务表中列有 `1846`，但未通过 BLE 广播/GATT 对外暴露 | ✅ 已验证 | `OUT\firmware24.txt:2-4`；`OUT\qcc-firmware-map.json:319-324` |

### B.5 CSIS 缺失、配对保护与电量

| # | 结论 | 分级 | 来源 |
| --- | --- | --- | --- |
| F19 | 模块**不伪造、不本地自建 CSIS 组**；依赖单设备两个 ASE（双耳双流），由系统栈建立 group 1；`OnGroupAddedCb` 上报的组 UUID 为 `00001853-…`（`1853` 在本项目内未进一步定性，需主研究核对是 BASS 还是其他服务） | ✅ 组已建立；⚠️ `1853` 语义未核实 | S1 `[01:40:09]`；`caseguard.sh:21`；`discover.awk:11` |
| F20 | CSIS 缺失时，关盒/ACL 断连后栈存在 `removeBond` 风险（`OplusLeAudioRemoteDevice: removeBond without any uuid or csip uuid but bonded when acl disconnect`）；`libcaseguard.so` 为该风险的缓解 hook | ✅ 风险日志已验证；⚠️ hook 是否覆盖全部移除路径未验证 | `OUT\lc3-124-live.txt:11`；`caseguard.sh:21`；S1 `[01:16:32]`、`[06:16:30]` |
| F21 | 音量走 VCS `0x1844`：`VolumeSync.java` 读/写/回读校验；`VOLUME_CONTROL` 策略单独授予；曾出现音量队列超时、耳机停在 128/32 不跟随；v0.2.22 改为事件触发、双向同步 | ✅ 已验证 | `ROOT\java\…\VolumeSync.java`；S1 `[07:11:27]`；S2 `[12:43:18]`、`[12:44:55]` |
| F22 | **电量不走 GATT BAS（0x180F）/ BASS**：走 RFCOMM SPP，服务 UUID `00000837-d102-11e1-9b23-00025b00a5a5`，vendor=27、cmd=`0x8207`，`buf[1]/buf[2]/buf[3]` = 左耳/右耳/盒；`PairEntry` 另从 vivo 弹窗 JSON 取 `left_battery/right_battery/box_battery` | ✅ 已验证 | `ROOT\origin-compat\Popup.java:172-195`；`PairEntry.java:81-83` |

---

## C. 版本演进与产物核对

### C.1 pack 脚本 ↔ 模块版本映射（源码核对）

| pack 脚本 | 内部 version | versionCode | 备注 |
| --- | --- | --- | --- |
| `pack26.py` | 0.2.3-test | 15 | 脚本原文 `version='0.2.3-test', versionCode='15'` |
| `pack27.py` | 0.2.4-test | 16 | 同上 |
| `pack28.py` | 0.2.5-test | 17 | 同上 |
| `pack29.py` | 0.2.6-test | 18 | outputs 有对应 zip |
| `pack30.py` | 0.2.8-test | 20 | **跳过 0.2.7** |
| `pack44.py` | 0.2.22-test | 34 | 当前工作目录 `module.prop` 同为 0.2.22-test / 34 |

> 映射来源：`ROOT\pack26.py`、`pack27.py`、`pack28.py`、`pack29.py`、`pack30.py`、`pack44.py` 内 `version=…, versionCode=…`；`ROOT\module\module.prop`。

### C.2 关键 zip 核对（只读解包 `module.prop`，未解压大文件到研究目录）

| zip（`OUT\`） | 大小（字节） | SHA-256 | 包内 module.prop |
| --- | --- | --- | --- |
| `vivo-iqoo-coloros17-ksu-v0.2.6-test.zip` | 96,043,882 | `38091c1873c3603e045e081a7905126db4fe86718fe6ea752bb8eea8b4847238` | 0.2.6-test / versionCode 18 |
| `vivo-iqoo-coloros17-ksu-v0.2.22-test.zip` | 96,069,048 | `99427dc134aa746230dde93abdf04a702ea5473f48a3e8ca1643d982d35c7bc3` | 0.2.22-test / versionCode 34 |
| `…-v0.1.10-test.zip` | — | — | 0.1.10-test / 11 |

### C.3 版本说明留存情况

- `OUT\README-vivo-tws3pro-ksu.md` 对应早期 **v0.1.5** 基线说明（限制：仅 TWS 3 Pro、ColorOS 17；盒电量非实时；低延迟/跨机型未验证）。
- **0.2.7 在 outputs 中没有 zip**：versionCode 19 为缺口；S1 `[11:09:08]` 提到手机上曾运行 0.2.7，其被批评的行为是"默认写 ASCS，未先探测耳机是否真支持"，后续版本改为先 GATT 探测资格再写配置。
- v0.2.17–v0.2.22 的逐条 changelog 留存于 S2 `[12:41:00]` 与 `[12:49:01]`（分组式：LC3/音量/配对回连/WebUI/安装流程）。
- ⚠️ **v0.2.6–v0.2.10 的逐条改动说明在 outputs 与会话中均未留存**，仅有分组 changelog 与 pack 版本号可考；主研究引用这几版具体改动时应标注为未核实。

### C.4 已知版本脉络（来自会话 changelog，✅ 为会话陈述、未逐条回日志复核）

- **v0.2.17** WebUI 边界滑动优化；**v0.2.16** 滑动切换/动画；**v0.2.15** 三页重构（状态/偏好/日志）；**v0.2.14** 布局；**v0.2.13/v0.2.12** 原版控制页恢复兼容；**v0.2.11** LC3 修复流程优化。
- **v0.2.18** 修复关盒保护已加载却被误判未加载；新增蓝牙进程就绪确认；修复重启蓝牙后未继续 LC3 连接；切换后媒体输出校验。
- **v0.2.19** 刷入流程：音量减确认、15 s 超时取消、清除配对提示与校验。
- **v0.2.20** 修复 ColorOS 提前自启蓝牙导致配置写失败；配置预处理提前；重配后 LC3 补全；配置变化检测避免覆盖系统最新配置；实测双耳 124 kbps。
- **v0.2.21** LC3 后台无感连接；修复 Root 管理器后台冻结守护进程；修复 LC3 音量仅静音/固定档；音量队列超时检测与恢复；暂停恢复音量同步。
- **v0.2.22** 音量改为事件触发、支持双向、暂停恢复时核对、连续调节只处理最新档、丢弃过期音量请求；实际听感仍待用户验证。

---

## D. 未决问题与失败尝试

| # | 尝试 / 问题 | 结果与原因 | 来源 |
| --- | --- | --- | --- |
| D1 | 早期两次直接写 LE 服务缓存 | 重连后被清掉，LE 资格未持久化；后改为关蓝牙、停进程、整体替换 bt_config 并 restorecon | S1 `[01:01:…]`、`[01:10:…]` |
| D2 | 已配对状态下再走 LE `createBond` | 返回 false，无法重走 LE 配对；必须先删配对 | `OUT\lc3-direct-le.txt:36` |
| D3 | 直连 LE 配对路径 | Bonded 成功但栈不报告 LE UUID（"LE audio not supported"），直连 LE 未被承认为 LE Audio | `OUT\lc3-direct-le.txt:55` |
| D4 | 双模共存实验（写 dual_mode pref + `persist.sys.bt.leacoexist=true`） | 双连卡在 `GETTING_READY` 两次、30 s 超时；`deviceDualModeSupport=false`；栈判定 `BR coexist not supported, skip`；LE GATT 断开 reason `0x16`。**未解决，实验配置已回滚** | S1 `[01:40:09]`；`OUT\lc3-24.txt:5`；S1 `[01:38:13]` |
| D5 | 单 LE 回连超时后的 removeBond | ACL 断连时无 uuid/csip uuid 仍被 `OplusLeAudioRemoteDevice` 移除配对；关盒自动删配对风险未根除，caseguard 为缓解措施，拦截完备性未验证 | `OUT\lc3-124-live.txt:11`；S1 `[01:42:…]`；F20 |
| D6 | VCS 音量 | 队列超时、只能调低、旧版 20 s 修复间隔；音乐暂停后恢复播放音量失灵；v0.2.22 修复后**实际听感仍待验证** | S1 `[07:11:27]`；S2 `[12:43:18]`、`[12:44:55]` |
| D7 | v0.2.9 首次安装 | 服务报错、守护被停；"跳过已同构件"方案失败，需覆盖安装 | S1 `[11:21:27]`、`[11:24:03]` |
| D8 | 历史已修复但值得主研究注意的坑 | v0.2.18 误判保护未加载；v0.2.20 ColorOS 提前自启蓝牙冲掉配置写入；v0.2.21 守护进程被 Root 管理器后台冻结 | S2 `[12:41:00]` changelog |
| D9 | 未覆盖范围 | 跨机型 / 其他 ColorOS 17 未实测；后台长期回连稳定性未验证；盒内电量非实时；7.5 ms 低延迟配置未实测；游戏低延迟模式 GAIA 状态查询无应答 | `OUT\README-vivo-tws3pro-ksu.md` 限制段；S1 `[06:41:32]` |
| D10 | 对照方案 Encore（X4 LE Audio 路由 APK，未在本机落地） | 其 LE-only 分支在固件内禁 HFP/A2DP；无 CSIS 缺失处理；Native Filter 依赖 Zygisk + Xposed APK，不能直接复用 | S1 `[01:22:44]`、`[01:23:17]` |

---

## E. 与本次「BR/EDR 与 LE Audio 双链路共存」研究的潜在冲突点核对

> 下表供主研究逐条比对；凡模块内既有陈述，均附原始出处。注意区分**模块注入侧结论**与**栈原生侧结论**，二者不要混为一谈。

| 研究议题 | 项目内既有结论 | 性质 | 原始出处 | 核对提示 |
| --- | --- | --- | --- | --- |
| **LE Audio 优先** | 注入侧 `AudioRoute` 仅在 LE 活跃、或已发现 ASCS 且通过保护校验时才展示/选择 LE；`LeReconnect` 负责开盖回连与协议记忆；栈原生侧 `oplusInitProfilePriorities` 只在自连接 profile 受支持或 OPPO 双模设备时才放行 LE，否则禁止 LE Audio | ✅ 注入逻辑已验证；⚠️ 原生放行条件为反编译注释 | `AudioRoute.java:84-87,163,245`；`LeReconnect.java`；S1 `[01:23:17]` | 主研究需确认 ColorOS 原生判定 LE 优先的完整分支，不要把模块注入的优先当作原生行为 |
| **A2DP 让位** | 授予 LE 策略后栈侧策略翻转（HFP/A2DP 让位）；回 BR 时 LE 四项策略清零、HFP/A2DP 授予；模块注入路由在切 LE 时不主动保留 A2DP 音频 | ✅ 策略翻转日志已验证；⚠️ 让位是栈策略结果，非模块强制 | F13；`AudioRoute.java:24-30`；S1 `[06:13:13]`、`[11:09:46]` | 需核对共存场景下 A2DP 与 LE 是否可同时激活；现有日志为二选一翻转，未见双链路同时活跃证据 |
| **CSIS 缺失自建组** | 模块**不建本地 CSIS 组**；单设备双 ASE 双耳双流，栈仍建 group 1；风险靠 `libcaseguard.so` hook 移除配对路径缓解；固件内有 csisi 但未对外暴露 `1846` | ✅ 现状已验证；⚠️ 自建组方案在本项目中被放弃，未尝试过伪造 CSIS | F19、F20；`caseguard.sh:21`；`OUT\firmware24.txt:2`；`qcc-firmware-map.json:319-324` | 主研究若提"CSIS 缺失自建组"，需注明：本项目无实现，仅有断连删配对的缓解 hook |
| **电量不走 BAS** | 电量经 RFCOMM SPP 自定义命令（vendor 27 / cmd 0x8207）读取，字段左右耳/盒；未使用 GATT BAS 0x180F；`BATTERY` profile 策略虽在 dump 中出现（-1→100 / 100→0），但模块电量读取路径不依赖它 | ✅ 读取路径已验证；⚠️ `BATTERY` 策略为何被授予，项目内未解释 | F22；`Popup.java:172-195`；`PairEntry.java:81-83`；F13 | 需核对 `BATTERY` 策略对应的是 BAS 还是其他 battery profile；`1853` 的服务定性也待主研究确认 |
| **双链路共存判定入口** | 关键栈入口：`OplusDualModeManagerImpl.isSupportDualConnection` / `isSupportDualConnectionInternal`；pref `dual_mode_support.xml`；prop `persist.sys.bt.leacoexist`；native `client.cc CheckNeedBrCoexist / connectionReady(deviceDualModeSupport) / GroupSetActive(is_br_coexist_support_) / SetGameConfigAndStartStream` | ✅ 类名/日志行已验证；⚠️ 内部判定布尔逻辑未反编译复核 | S1 `[01:23:30]`、`[01:23:35]`、`[06:12:27]`、`[06:12:36]`；`OUT\lc3-24.txt:2-4` | 这是本次共存机制研究的首选切入点 |
| **资格/存储入口线索** | `ServiceLe`、`LeAudioAutoconnect` 为 bt_config 键；`btif_storage_load_bonded_leaudio`、`btif_storage_migrate_services` 为 native 存储路径；`OplusLeAudioRemoteDevice` UUID 数组处理疑似 NAS 异常点 | ✅ 键名/函数名已见日志；⚠️ 数组长度异常机制未复核 | F7、F8、F9、F10；S1 `[01:10:33]`、`[01:13:04]` | 与 organizer 提示的 oplus_bluetooth_common_ext.jar / libbluetooth_jni.so 线索一致 |

---

## 附：本次未纳入证据的构件（仅登记用途，未深入）

- `ROOT\origin-lib\`、`ROOT\origin-native\`：vivo 原版 APK / so 解包覆盖构件；`origin-compat\rebuild.py` + `tool\Rewrite.java` 负责 dex 改写重打包。
- `ROOT\*-classes\`、`*-dex\`：各注入类（route / probe / vol / popup / le-trial）的编译中间产物。
- `ROOT\build-native.log`、`build-native2.log`、`build-native3.log`、`configure*.log`：native 编译/NDK 配置历史。
- `ROOT\bridge-aligned.apk`、`bridge-unsigned.apk`、`local.apk`、`compat.apk`：兼容桥 APK 各签名阶段产物。
- `ROOT\*.log`、`OUT\*.txt`、`OUT\*.json`、`OUT\*.ps1`：历史设备转储、PAC 解码、固件映射、检查脚本。
