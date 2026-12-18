# vivo / iQOO TWS for ColorOS 17 — 0.3.2 验收单

设备：PJZ110（SDK 37，Android 17），耳机 A4:90:CE:1D:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.2-test.zip` |
| 大小 | 96,334,098 B |
| SHA256 | `2504c0e0cffbf429e3104452544535bedf9dcbb2a3a49af7d1111e63592e06a7` |
| 条目 | 41（新增 `le.sh`） |
| versionCode | 50 |
| payload/bootstrap.dex | 109,688 B，SHA256 `7b3fcaae015bfb3510ce1142747829babd85a7bd80a3145a2e15347607e0df12` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so | 530,088 B（未改） |
| payload/libcaseguard.so | 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.2-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print('le.sh' in z.namelist(),len(z.namelist()))"
py -c "import zipfile;d=zipfile.ZipFile(r'$zip').read('payload/bootstrap.dex');print([s for s in [b'le-armed',b'enable-le',b'le_audio policy -> 100',b'volume restored',b'hz-arg'] if s not in d] or 'ALL PRESENT')"
```

## 2. 改动清单（相对 0.3.1）

**1) 原生闸门不再挡 `enable-le`**（`HookRuntime.installNativeGate`）
- 除 `disable-gate` 外，`cache/vivotws-ksu/enable-le` 存在时同样整段跳过：不加载 `libvivotws_gate.so`，因此 `btif_storage_set_leaudio_autoconnect` 不再被恒置 false，BR 闸门也不装。
- 该判断在注入时只做一次，所以 `le.sh on/off` 会自动重启蓝牙栈以重新注入（见第 2 条）。日志判据：`native gate skipped: enable-le armed`。

**2) per-device `le_audio` 策略的 100/0 通路**（`PolicyKeeper.syncArmed`）
- 走的就是你说的那条：`BluetoothProfile`(LE_AUDIO) 代理的 `setConnectionPolicy(dev, 100)`。没有用 binder，`IBluetoothManager` 上没有 `setProfileConnectionPolicy` 这点已在代码里绕开。
- 布防时：读到 `enable-le` → 若当前策略 ≠ 100，执行一次 `setConnectionPolicy(dev,100)` 并打 `le-armed: le_audio policy -> 100`，随后本 tick 只调 `observe()`（不再维持 0、不 recover、不 heal、不 releaseLe），并落下 `cache/vivotws-ksu/le-armed` 标记。
- 撤防时：`enable-le` 消失而 `le-armed` 标记还在 → 执行一次 `setConnectionPolicy(dev,0)`，打 `le-armed cleared: le_audio policy -> 0`，删标记，回落到 0.3.1 的 BR-only 维持逻辑。
- 标记跨蓝牙重启保留，所以"撤防后中途重启"也不会把设备卡在 LE。
- 代理尚未连上时（`proxies.get(LE_AUDIO)==null`）本 tick 直接返回，下个 tick（2.5 s）重试。

**3) 新增 `le.sh on|off|status|sync`**（`module/le.sh`，已进 `activate.sh` 拷贝列表、已进包）
- `on`：建 `/data/adb/vivotws_ksu/enable-le` → 镜像到蓝牙与设置两个 cache（`chown`/`chmod 644`/`restorecon`）→ `cmd bluetooth_manager disable/enable` 重启栈（等 `STATE_OFF` 再开）。
- `off`：先删 `enable-le` 并清镜像（**保留** `le-armed` 标记，让 PolicyKeeper 还能写回 0）→ 重启栈。
- `status`：开关状态、镜像与标记、`Connection Policies`、LE 连接相关行、VCP 段。
- `sync`：只镜像不重启，monitor 每 3 tick 调一次（幂等兜底，替代原来的内联 `mirror_experiment`）。
- 注意：`le.sh on/off` 会断一次耳机，这是为了让原生闸门/策略在干净栈上重新注入，属预期。

**4) `le-probe.sh` 的 VCP grep 修好**
- `\bvcp\b` 在 toybox BRE 下报 `trailing backslash`，改成 `(^|[^a-z])vcp([^a-z]|$)`（ERE），已用 `sh -n` 过语法。

**未改**：`customize.sh` 的清配对与音量键确认行为保持原样；`AudioRoute.apply()` 的掩码匹配/`hzArgument()`/8192 无损逻辑、`post-fs-data.sh` 的键缺失兜底、`fix_bt_label`、`restoreVolume()` 均与 0.3.1 一致。

## 3. 安装（热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.2-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.2.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.2.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
```

（`ksud module install` 会走 `customize.sh` 清配对，别用。）

## 4. 装完必看（BR-only 常态回归）

```powershell
$adb='adb'
& $adb shell su -c "grep -E 'route hooks injected|policy keeper ready|native gate|enable-le' /data/adb/vivotws_ksu/monitor.log | tail -20"
& $adb logcat -d -s VivoTwsKsu TwsRoute | tail -40
& $adb shell su -c "ls -Zd /data/misc/bluedroid/bt_config.conf; grep -n LeAudioAutoconnect /data/misc/bluedroid/bt_config.conf"
& $adb shell su -c "dumpsys bluetooth_manager | grep -A12 'Connection Policies'"
& $adb shell su -c "ls -l /data/adb/modules/vivotws_ksu/le.sh"
```

判据：`le.sh` 存在；`bt_config.conf` 标签为 `u:object_r:bluetooth_data_file:s0`；`LeAudioAutoconnect = 0`；策略 `a2dp/hfp: ALLOWED`、`le_audio: FORBIDDEN`；开盖仍是 aptX-adaptive 44.1/24 lossless、`connection_counter` 不涨。

## 5. LE/LC3 实测（`le.sh` 流程，单独一节）

目标：真连一次 LE Audio，读 VCP 段，回答"LC3 下手机侧能不能调音量"。

```powershell
$adb='adb'

# 1) 布防（自动重启蓝牙栈；会断一次耳机）
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh on"

# 2) 等栈起来（约 10-20 s），确认闸门被跳过、策略已写 100
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
& $adb logcat -d -s VivoTwsKsu | grep -E 'native gate skipped|le-armed' | tail -10
& $adb shell su -c "dumpsys bluetooth_manager | grep -A12 'Connection Policies'"

# 3) 开盖连接，等 15 s，取第一份探针
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le-probe.sh" > le-probe-before.txt

# 4) 用音量键（或下面这条）把媒体音量改一档，再取第二份
& $adb shell su -c "cmd media_session volume --stream 3 --set 5"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le-probe.sh" > le-probe-after.txt
```

判读表：

| 字段 | 期望 | 说明 |
|---|---|---|
| `le-armed: le_audio policy -> 100` | 出现一次 | 策略写入成功；若一直不出现，先看 `proxies.get(LE_AUDIO)` 是否为空（LE_AUDIO 代理没连上） |
| `Connection Policies` 的 `le_audio` | `ALLOWED` | 在此之前是 `FORBIDDEN`，这条是 0.3.1 切不过去的根因 |
| `Profile: VolumeControlService` | 段内出现 `state=Connected` / `connected=true` | LE 真连上才有；整段消失说明 LE 没起来 |
| `Group volumes {...{1={3=N}}}` | N 非 0 | 记录 N |
| `le-probe-after.txt` 的 N | 与 before 不同 | N 变了 = 平台 VCP 真的在改音量，即"LC3 下手机侧可调"成立 |
| `vcp:` 行 | 变 `ALLOWED` | 若 `le_audio` 变 ALLOWED 后 `vcp` 仍是 `FORBIDDEN`，说明不是连带关的，需要另查 |

收尾（务必执行，恢复 BR-only）：

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
```

判据：`le.sh off` 后日志有 `le-armed cleared: le_audio policy -> 0`，`Connection Policies` 回到 `le_audio: FORBIDDEN`，开盖回连仍是 BR/aptX-adaptive。

把 `le-probe-before.txt` / `le-probe-after.txt` 和两段 logcat 发我，据此定 `VolumeSync` 去留。

## 6. LC3 音量：结论状态"待验证"（不写死）

- 上一轮"耳机没有 VCS(0x1843)、GATT 音量不可行"的结论**作废**：依据是 `bt_config.conf` 的 `ServiceLe` 快照，那只是已发现 GATT 服务的缓存，LE 未真连时本就不全；且 VCS 对 LE Audio sink 是强制的。
- 现场反证保留在案：`dumpsys bluetooth_manager` 有活的 `Profile: VolumeControlService` 与 `Group volumes {GroupId={VolumeControlStreamType=Volume}}: {1={3=32}}`；`vcp: FORBIDDEN` 与 `le_audio: FORBIDDEN` 同时出现（0.3.0 之前 vcp 是 ALLOWED）。
- 归因：全仓策略写入只涉及 A2DP / HEADSET / LE_AUDIO（`AudioRoute:86/162`、`LeReconnect:111`、`PolicyKeeper:399`），**没有一处写 VCP**，所以 `vcp: FORBIDDEN` 是系统在 `le_audio=0` 时连带设置的；0.3.2 也没有任何代码去关 VCP。这一条在本轮 `le.sh` 实测里可被直接证实（`le_audio` 回 ALLOWED 后看 `vcp` 是否跟着回 ALLOWED）。
- `VolumeSync` 的 GATT 直写路线继续封着（`watch()` 无 `enable-vcs` 直接返回），结论为"待 LE 实测后决定改走系统 VCP 还是彻底删除"，不是"路线作废"。
- 全局开关 `persist.sys.oplus.bt.le_audio`：仍只由可选的 `force-br-only` 使用（默认关），本次**没有**在 `post-fs-data.sh` 里钉死——因为 `enable-le` 实验需要它能被翻回 true，钉死会与实验互相打架。等实验结论出来再决定是否默认钉 false。

## 7. 回滚

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "rm -f /data/adb/vivotws_ksu/enable-le /data/adb/vivotws_ksu/force-br-only /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/le-armed"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/disable-gate"   # 反过来：touch 该文件即停原生闸门
```

## 8. 边界与已知项

- `enable-le` 期间模块对 LE 完全放行，`le_audio` 策略由实验接管，开盖回连/协议记忆退化为系统行为，不代表 0.3.2 常态。
- 原生闸门按固定偏移 + 32 字节签名校验安装，系统更新后签名不符会静默跳过（仅日志）；`enable-le` 触发的是"整段跳过"，与签名无关。
- `ServiceLe` 缺失导致 `eligible.awk` 匹配不到该耳机、case guard 不启动，属已知现状；LE 压制下不影响 BR 路径，LE 实验期间也不依赖它。
- 采样率仍走"位掩码优先"，48/96 kHz 是否真生效仍等你 `hz-arg` A/B 的 `codec request` / `codec now` 两段日志。
- `le.sh on/off` 内部会重启蓝牙栈，若当时正戴着耳机通话请先断开。