# vivo / iQOO TWS for ColorOS 17 — 0.3.3 验收单

设备：OnePlus 13 / PJZ110（SDK 37，Android 17），耳机 A4:90:CE:1D:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.3-test.zip` |
| 大小 | 96,335,834 B |
| SHA256 | `508274588c8bb9c22545926d32adbceff563f2733a055aa59d5eeff1e590ecc1` |
| 条目 | 41 |
| versionCode | 51 |
| payload/bootstrap.dex | 112,032 B，SHA256 `94afc866f11304ac991f8cf9f29f15e63ebf43db734c3637c274c8ac98f9562` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so / libcaseguard.so | 530,088 B / 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.3-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print(len(z.namelist()))"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');d=z.read('payload/bootstrap.dex');print([s for s in [b'vcp heal',b'le seeding volume',b'le volume watch end',b'le connected vol'] if s not in d] or 'ALL PRESENT');print(b'vcp queue suspect' in z.read('le.sh'))"
```

## 2. 改动清单（相对 0.3.2）

**1) 连接前把音量抬起来（根因修复，`PolicyKeeper.leVolumeWatch`）**
- LE_AUDIO 进入 `STATE_CONNECTING` 时就检查 `STREAM_MUSIC`：为 0 则立即用 `volume.state` 的上次非零值恢复（无缓存取 `max/2`），日志 `le seeding volume before connect -> N`。这样首条 `SetVolume` 不是 0，不会把 VCP 队列堵在 operation 1。
- 若 tick（2.5 s）错过了 CONNECTING，在 `STATE_CONNECTED` 那一 tick 也会做同样的种子（`le volume was 0, seeded N`），只是此时可能已经发出过一次 0，由第 2 条兜。
- 触发条件从"仅 A2DP+HFP connected"扩展为"LE_AUDIO CONNECTING/CONNECTED"，`restoreVolume()` 本身（含 `volume.state` 缓存与只执行一次的语义）未改。

**2) VCP 队列自愈（`PolicyKeeper.leHealCheck`）**
- LE_AUDIO 连上后 2.2 s 检查一次：若本次连接期间 `STREAM_MUSIC` **曾为 0**（即中招条件），执行**一次** LE_AUDIO `disconnect` → 1.5 s → `connect` 的弹跳（约 1~2 s 断音），日志 `vcp heal: bouncing LE_AUDIO vol=N` / `vcp heal: LE_AUDIO reconnect requested`。
- 每次连接最多一次（`leHealDone`），LE 断开时复位；音量从未为 0 时打 `vcp heal skipped: volume never zero (vol=N)` 直接跳过，因此正常连接不会被断一下。
- 走的是 `BluetoothProfile`(LE_AUDIO) 代理的 `disconnect(BluetoothDevice)`，方法不存在时回退无参 `disconnect()`（纯反射，不碰 binder）。
- 计时基准用 tick + `postDelayed(2200)`，不依赖 logcat。

**3) 自检行（`le.sh status`，`le-probe.sh` 也调用）**
- 新增 `vcp_check`：取 `Group volumes` 的 `N`（`{1={3=N}}`）与 `STREAM_MUSIC/Max`，按你确认的比例 `expected = round(media/max*255)` 折算（容差 ±2），输出
  - `vcp check: group=191 expected=191 (media=120/160) OK`
  - `vcp check: group=32 expected=191 (media=120/160) -> vcp queue suspect`
  - LE 没连时 `vcp check: no group volume (LE not connected) media=…/…`
- `Max` 从 `dumpsys audio` 实测解析（兼容单行 `- STREAM_MUSIC: c:m` 与多行块两种格式），解析不到才回落 160。

**未改**：`enable-le` / `disable-gate` 语义与 `le.sh on|off|sync`、`HookRuntime.installNativeGate` 跳过逻辑、`syncArmed` 的 100/0 通路、`customize.sh` 清配对、采样率 `hzArgument()`、`post-fs-data.sh` 键缺失兜底、`VolumeSync` 仍封（`enable-vcs` 闸保持）。

## 3. 安装（热更新，不清配对；两个开关都不动，保持回归环境）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.3-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.3.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.3.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
```

（`ksud module install` 会走 `customize.sh` 清配对，别用。）
注意：热更新后蓝牙进程里的 dex 要重新注入才生效，`activate.sh` 会重启相关进程；若 `dumpsys` 里仍是旧行为，`le.sh on`（或 `le.sh off/on`）重启一次蓝牙栈即可。

## 4. 装完判据

```powershell
$adb='adb'
& $adb shell su -c "ls -l /data/adb/modules/vivotws_ksu/payload/bootstrap.dex; grep -c . /data/adb/vivotws_ksu/monitor.log"
& $adb logcat -d -s VivoTwsKsu | grep -E 'policy keeper ready|le connected vol|le seeding volume|vcp heal' | tail -20
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
```

判据：`policy keeper ready` 出现（新 dex 已进蓝牙进程）；`le.sh status` 的 `== vcp selftest` 有且只有一行 `vcp check:`。

## 5. LE 音量验证（你要验的"重连后音量键能不能调"）

前提：`/data/adb/vivotws_ksu/enable-le` 与 `disable-gate` 都保持现状。

```powershell
$adb='adb'
# 0) 先把媒体音量压到 0，制造原始故障条件
& $adb shell su -c "cmd media_session volume --stream 3 --set 0"

# 1) 重连（重启栈 -> 开盖）
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh on"
# 开盖后等 20 s

# 2) 看模块有没有在连接前把音量抬起来
& $adb logcat -d -s VivoTwsKsu | grep -E 'le seeding volume|le volume was 0|le connected vol|vcp heal' | tail -20

# 3) 按音量键加减几档，然后自检
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
```

判据：

| 观察点 | 期望 |
|---|---|
| logcat `le seeding volume before connect -> N` | 出现，N>0（= `volume.state` 里缓存值） |
| logcat `le connected vol=N` | N>0 |
| logcat `vcp heal: bouncing LE_AUDIO` | **不出现**（说明 0 已被提前拦住，不需要弹跳）；若出现，说明种子晚了一步，看后续是否恢复 |
| `le.sh status` 的 `vcp check` | `OK`；按键后 `group` 与 `expected` 同步变化且始终 `OK` |
| 按键时 logcat（可选，需要看 stack 的 verbose） | `OnWriteControlResponse: handle 0x56 status 0x0` + 后续 `SetVolume` 不再伴随 `OperationMonitorTimeoutFired` |

反过来验自愈：手动制造卡队列——`cmd media_session volume --stream 3 --set 0` 后立刻开盖（让种子来不及），若 logcat 出现 `vcp heal: bouncing LE_AUDIO vol=N`，之后按键应能调；此时 `le.sh status` 的 `vcp check` 从 `vcp queue suspect` 回到 `OK`。

收尾（若不需要 LE）：

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
```

## 6. 音量语义（已按你的实测固化）

- 这副耳机 VCP volume 为 `0..255`，映射 `vcp = round(media/max*255)`：`0xbf=191 ↔ 120/160`、`0x80=128 ↔ 80/160`。
- 自检用的就是这个换算；MAX 从 `dumpsys audio` 动态解析，若某版本 max 不是 160，折算仍成立。
- 已知：`Group volumes` 里的 N 是**手机侧乐观值**，队列卡死时它照样跟着变——所以"看着有反应"不等于耳机收到，自检里 `OK` 只代表两侧一致，真正落地要看按键后的实际听感 + `OnWriteControlResponse`。

## 7. 回滚

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/le-armed"
```

回退到 0.3.2 直接按同一流程装 `v0.3.2-test.zip` 即可（`volume.state`、`le-armed` 兼容）。

## 8. 边界

- 自愈的弹跳会让音频中断约 1~2 s，且每次连接最多一次；只在"音量曾为 0"时发生。
- 自愈只动 LE_AUDIO profile 连接，不改 policy、不改 `LeAudioAutoconnect`、不碰 VCP 策略。
- 若种子与自愈都执行了但音量键仍无效，那么问题不在队列堵塞，需要抓 `vcp_controller` 的完整 verbose（`SetVolume/PrapareVolumeControlOperation/OnWriteControlResponse` 三行成组）再定位。
- 原生 gate 仍按固定偏移 + 签名校验安装，签名不符会静默跳过；`enable-le` 触发的是整段跳过，与签名无关。