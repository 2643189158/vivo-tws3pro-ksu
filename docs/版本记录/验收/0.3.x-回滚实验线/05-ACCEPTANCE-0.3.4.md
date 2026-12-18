# vivo / iQOO TWS for ColorOS 17 — 0.3.4 验收单

设备：OnePlus 13 / PJZ110（SDK 37，Android 17），耳机 A4:90:CE:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.4-test.zip` |
| 大小 | 96,336,615 B |
| SHA256 | `b451f529bb2521f6af4ace87467091f6c2f8a64d544e9fde451fd3b640050a7f` |
| 条目 | 41 |
| versionCode | 52 |
| payload/bootstrap.dex | 113,280 B，SHA256 `eac1be686275952f73ee6508296bd743cd4117e21325b5f4db43c7553dcf554d` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so / libcaseguard.so | 530,088 B / 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.4-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print(len(z.namelist()))"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');d=z.read('payload/bootstrap.dex');print([s for s in [b'vcp warm set',b'vcp bounce',b'le early volume write detected',b'le connecting vol='] if s not in d] or 'ALL PRESENT');print(b'bounce-le' in z.read('le.sh'))"
```

## 2. 改动清单（相对 0.3.3）

**1) CONNECTING 阶段绝对不写音量**（`PolicyKeeper.leVolumeWatch`）
- 删掉 0.3.3 在 `STATE_CONNECTING` 里的种子调用。CONNECTING 现在只记录一行 `le connecting vol=N (no write until connected +2000ms)`，不再碰 `STREAM_MUSIC`——0.3.3 的早写正是这次 op 0 永久 pending 的来源。
- `STATE_CONNECTED` 那一 tick 只记录连接值与 `earlyWrite` 判定（`vol==0` 说明系统 Persisted 0 已经在连接瞬间发出去过），**同样不写**。

**2) +2000 ms 暖队列**（`leWarm`）
- `STATE_CONNECTED` 后 2000 ms 执行一次：若此刻 `STREAM_MUSIC==0` 才从 `volume.state` 种子恢复（无缓存取 `max/2`），然后把当前值再 `setStreamVolume` 推一次，日志 `vcp warm set vol=N`。此时 VCS Control Point 应已就绪（对照你成功那次"连接后约 20 s 才第一次下发"的时序），首条真写能被应答。
- 若 2000 ms 时 LE 已不在 CONNECTED，打 `vcp warm skipped: le not connected` 直接放弃，不硬写。

**3) 早写则弹跳一次**（`bounce`）
- 条件：`earlyWrite`（连接瞬间 `vol==0`，或连接后 2200 ms 内检测到音量值变化）。满足则在暖写后再等 400 ms，做一次 **profile 级** `disconnect` → **1200 ms** → `connect`（不重启蓝牙栈），日志 `vcp bounce: early write in first 2s vol=N` / `vcp bounce: reconnect requested vol=N`。
- 每次连接最多一次（`leBounced`），重新连接前再查一次音量，`<=0` 就先种子，保证新会话首写值可应答。
- 无早写时打 `vcp heal not needed (no early write)`，不会断一下。
- 手工入口：`sh /data/adb/modules/vivotws_ksu/le.sh bounce` → 写 `cache/vivotws-ksu/bounce-le`，PolicyKeeper 下一 tick（≤2.5 s）消费该标志并执行同样的一次弹跳（`vcp bounce: le.sh bounce`）。

**4) 断连侧保住音量**（`PolicyKeeper`）
- ACL `DISCONNECTED` 分支补 `rememberVolume()`；LE 从 CONNECTED 掉到其它状态时也 `rememberVolume()`（日志 `le volume watch end vol=N cached`）。`rememberVolume()` 只写非零值，所以 `volume.state` 不会再被 0 覆盖（你看到的 `storeVolumeForDevice volume=0` 是系统自己那份持久化，不是我们的文件；我们这份现在只在断连瞬间抓最后一次非零值）。

**未改**：`enable-le` / `disable-gate` 语义、`le.sh on|off|status|sync`、`vcp_check` 自检行、`HookRuntime.installNativeGate` 跳过逻辑、`syncArmed` 的 100/0 通路、`customize.sh` 清配对、采样率 `hzArgument()`、`post-fs-data.sh` 键缺失兜底、`VolumeSync` 仍封。

## 3. 安装（热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.4-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.4.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.4.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
```

新 dex 要在蓝牙进程里重新注入：`activate.sh` 会重启相关进程；若 logcat 里没有 `policy keeper ready`（新进程），`sh /data/adb/modules/vivotws_ksu/le.sh on` 重启一次栈即可。
注意：你现在是 BR 态（`le.sh off`），要验 LE 得再 `le.sh on`；这一轮**不需要**先 `--set 0` 造故障（造故障只在"反向验弹跳"时用）。

## 4. 主判据（你要验的那条）

```powershell
$adb='adb'
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh on"
# 开盖连接，等 3 s，连按音量键 5 次
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
& $adb logcat -d -s VivoTwsKsu | grep -E 'le connecting vol|le connected vol|vcp warm set|vcp bounce|le volume watch end' | tail -20
& $adb shell su -c "dumpsys bluetooth_manager | grep -iE 'OperationMonitorTimeoutFired|Current operation_id' | tail -10"
```

| 观察点 | 期望 |
|---|---|
| logcat `le connecting vol=N` | 出现，且**紧跟其后的几行里没有任何音量写入日志**（0.3.3 的 `le seeding volume before connect` 已不存在） |
| logcat `vcp warm set vol=N` | 连接后约 2 s 出现一次 |
| logcat `vcp bounce:` | 无早写时不出现；出现也只应一次 |
| `le.sh status` 的 `vcp check` | 按 5 次键后仍为 `OK`，`group` 与 `expected` 同步变化 |
| `OperationMonitorTimeoutFired` | **不出现**（这是本轮的成败判据） |

## 5. 反向验弹跳（确认自愈通路可用）

```powershell
$adb='adb'
# 1) 造故障：连接瞬间音量就是 0（会让系统 Persisted 0 抢先下发）
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off; sh /data/adb/modules/vivotws_ksu/le.sh on; cmd media_session volume --stream 3 --set 0"
# 2) 开盖连接，看 earlyWrite 与弹跳
& $adb logcat -d -s VivoTwsKsu | grep -E 'earlyWrite|vcp warm set|vcp bounce' | tail -20
```

判据：`le connected vol=0 earlyWrite=true` → `vcp warm set vol=N`（N>0，种子生效）→ `vcp bounce: early write in first 2s vol=N` → `vcp bounce: reconnect requested vol=N`；随后按键 `vcp check` 为 `OK`。

手工兜底（不动开关、只弹一次）：

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh bounce"
& $adb logcat -d -s VivoTwsKsu | grep 'vcp bounce' | tail -5
```

## 6. 时序与语义记录

- 成功会话的时序（你抓到的那次）：连接完成后约 20 s 才第一次下发音量 → `OnWriteControlResponse: handle 0x56 status 0x0` + `OnVolumeControlStateReadOrNotified volume 0xbf`。说明控制点就绪有延迟，因此 0.3.4 把首写钉在 +2000 ms 之后，并允许早写时用 profile 弹跳清队列。
- VCP 值域仍是 `0..255`、`round(media/max*255)`；`vcp check` 的容差 ±2。
- `Group volumes` 是手机侧乐观值，`vcp check: OK` 只说明两侧一致；真落地以"按键后耳机实际音量变化"和 `OnWriteControlResponse` 为准。

## 7. 回滚

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/bounce-le"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
```

回退到 0.3.3 按同一流程装 `v0.3.3-test.zip` 即可（`volume.state`、`le-armed`、`bounce-le` 兼容）。

## 8. 边界

- 弹跳会让音频中断约 1.2 s，每次连接最多一次，且只在早写发生时。
- 暖写是"把当前值再推一次"：若某版 ColorOS 对同值 set 做去重，日志仍有 `vcp warm set`，但耳机可能收不到新 Set——此时以 `OperationMonitorTimeoutFired` 是否消失来判断是否真的清掉了队列。
- 若暖写 + 弹跳都做过、`vcp check` 仍 `vcp queue suspect`，说明不是队列堵塞而是控制点侧问题，需要抓 `vcp_controller` 的 `SetVolume / PrepareVolumeControlOperation / StartQueueOperation / OnWriteControlResponse` 四行成组日志。
- 原生 gate 仍按固定偏移 + 签名校验安装；`enable-le` 触发整段跳过，与签名无关。