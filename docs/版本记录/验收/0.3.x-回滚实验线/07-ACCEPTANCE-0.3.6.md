# vivo / iQOO TWS for ColorOS 17 — 0.3.6 验收单

设备：OnePlus 13 / PJZ110（SDK 37，Android 17），耳机 A4:90:CE:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

> 0.3.6 基于 0.3.5 打包（含 0.3.5 的自检取值修正、种子重试与 `vcp-warm.state`），装这一个即可到 0.3.6。

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip` |
| 大小 | 96,338,858 B |
| SHA256 | `2b8382147862917d165b0ceeb03a228865455a50ba9a919ccce3e04ec8f45e78` |
| 条目 | 41 |
| versionCode | 54 |
| payload/bootstrap.dex | 116,664 B，SHA256 `e7ce333940cd2bc788f7653bb390102f7d862f89bed457a6264ea537818a6fda` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so / libcaseguard.so | 530,088 B / 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print(len(z.namelist()))"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');d=z.read('payload/bootstrap.dex');print([s for s in [b'pre-bounce vol=',b'post-bounce connected',b'bounce failed: state=',b'warm.at'] if s not in d] or 'ALL PRESENT');l=z.read('le.sh');print(b'autocheal' in l,b'autoheal.done' in l)"
```

## 2. 改动清单（相对 0.3.5）

**1) 每次连接无条件弹跳一次（`PolicyKeeper.preBounce`）**
- `LE_AUDIO` 进入 `STATE_CONNECTED` 后 **2.5 s**，不再看 `earlyWrite`，直接做一次 profile 级 `disconnect → 1.2 s → connect`。原因是堵源在系统侧：`vcp_notify_volume_on_each_device_connection` 在连接瞬间主动下发一次音量，得不到应答就永久 pending，我们无法预判、也无法通过 device_config 关掉它。
- 弹跳后重新 `CONNECTED` 才做 warm set（`leWarm`）：`vcp-warm.state` 里的完整链条是
  ```
  HH:mm:ss le connected vol=N
  HH:mm:ss pre-bounce vol=N
  HH:mm:ss bounced
  HH:mm:ss post-bounce connected vol=N
  HH:mm:ss attempt=0 state=2 vol=N
  HH:mm:ss warm set vol=N
  ```
- 若 2.5 s 时 LE 已不在 CONNECTED（例如期间掉了），打 `pre-bounce skipped: state=X` 并直接走 warm（不弹）。

**2) 每连接只弹一次，10 s 未回连即放弃**
- `leBounced` 每连接置一次，弹跳路径中的 `disconnect` 不会被误判成"新的断开/新连接"，也不会触发第二次弹跳。
- 弹跳后 10 s 仍未回到 `CONNECTED`：`vcp-warm.state` 记 `bounce failed: state=X`，`awaitReconnect` 清掉，不再重试（避免循环）；下一次真正的新连接才会再弹。
- tick 级看门狗兜住 `postDelayed` 丢任务：`watchdog: pre-bounce not run at +Nms` 后同步补一次。

**3) 轻量自愈（shell 侧，`le.sh autocheal`，monitor 每 3 tick 调用）**
- `leWarm` 成功后 Java 写 `cache/vivotws-ksu/warm.at`（epoch 秒）。shell 侧若 `now - warm.at ≤ 8 s` 且 `mLeAudioConnectedDeviceNum: 1`，用 `vcp_check` 比对 `Group volumes` 与 `round(media/max*255)`，偏差 >2（即 `vcp queue suspect`）→ 写 `bounce-le` 并落 `autoheal.done`，PolicyKeeper 下一 tick 消费再弹一次。
- 每连接最多一次：新连接时 Java 清 `autoheal.done`。
- 成本很低：`warm.at` 不在 8 s 窗口内直接返回，不做 dumpsys。

**4) `le.sh status` 增补**
- `== media` 段新增 `warm.at`（epoch）与 `autoheal.done` 状态；
- `vcp check` 沿用 0.3.5 的 media_session 取值，判据不变。

**未改**：`enable-le` / `disable-gate` 语义、`le.sh on|off|bounce|status|sync` 命令面、`HookRuntime.installNativeGate` 跳过、`syncArmed` 的 100/0 通路、`customize.sh` 清配对、`post-fs-data.sh`（`LeAudioAutoconnect` 默认 0 保持）、采样率 `hzArgument()`、`VolumeSync` 仍封。

## 3. 安装（热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.6.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.6.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh on"
```

`enable-le` 保持现状；`LeAudioAutoconnect=0`、`persist.sys.oplus.bt.le_audio=true` 按你当前组合不动。

## 4. 判据（你要验的三条）

```powershell
$adb='adb'
# 开盖连接，等 8 s（2.5 s 弹跳 + 1.2 s 断 + 回连 + warm）
& $adb shell su -c "cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/vcp-warm.state | tail -12"

# A. 不按键时的自检
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status" | sed -n '/== vcp selftest/,$p'

# B. 连按 5 次音量再自检
# 用音量键按 5 次（40/80/120/160/30 那种节奏），然后
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status" | sed -n '/== vcp selftest/,$p'

# C. 队列是否还在超时
& $adb shell su -c "dumpsys bluetooth_manager | grep -c OperationMonitorTimeoutFired"
& $adb shell su -c "dumpsys bluetooth_manager | grep -E 'Current operation_id|Group volumes' | tail -5"
```

| 观察点 | 期望 |
|---|---|
| `vcp-warm.state` 链条 | `le connected` → `pre-bounce vol=N` → `bounced` → `post-bounce connected vol=N` → `warm set vol=N`，全在 8 s 内 |
| `bounce failed` | 不出现 |
| A. `vcp check` | `OK`，且 `media_session` 与 `volume.state` 一致 |
| B. 按 5 次后 `vcp check` | 仍 `OK`，`group` 随 `expected` 一起变 |
| C. `OperationMonitorTimeoutFired` | 计数 **0** |
| `Group volumes` | 与媒体折算值一致（不再停在某个旧值） |

## 5. 交互预期（重要）

- 每次开盖连接会有一次约 **1.2 s 的音频中断**（弹跳），这是清队列的代价，不是 bug；断点在连接后约 2.5 s 处，不在播放最开始的瞬间。
- `le.sh bounce`（手工）仍可用，走的也是同一条 `preBounce` → 返回后 warm 的路径。
- 自愈只在 warm 后 8 s 窗口内、且 group 与媒体不一致时触发，最多一次。

## 6. 回滚

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/{bounce-le,vcp-warm.state,warm.at,autoheal.done}"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
```

回退 0.3.4 按同一流程装 `v0.3.4-test.zip`。

## 7. 边界与已知项

- 弹跳是 LE_AUDIO profile 级（不重启栈），不影响 BR 侧；但在纯 LE 播放时会断约 1.2 s。
- 若某次连接 `bounce failed: state=X`（10 s 未回连），本次会话队列大概率仍堵，手工 `le.sh bounce` 可再试一次。
- `vcp_notify_volume_on_each_device_connection` 仍是系统行为，我们只是每次连接后清一次队列；如果 ColorOS 更新改成"每次切换设备都下发"，需要把弹跳挂到 `setActiveDevice` 之后而不是连接之后。
- `vcp-warm.state` 滚动 40 行，`warm.at` 是 epoch 秒，`autoheal.done` 每连接清一次。
- 原生 gate 仍按固定偏移 + 签名校验安装；`enable-le` 触发整段跳过，与签名无关。