# vivo / iQOO TWS for ColorOS 17 — 0.3.1 验收单

设备：PJZ110（SDK 37，Android 17），耳机 A4:90:CE:1D:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.1-test.zip` |
| 大小 | 96,332,577 B |
| SHA256 | `8AA0022267C341E09E1EC22E5C071A2BFA616819B89C3E0FF597F2C389CDA541` |
| 条目 | 40（新增 `le-probe.sh`） |
| versionCode | 49 |
| payload/bootstrap.dex | 109,112 B，SHA256 `24ad00b12a92a30ac5d8af6e73001f9483f2f401c5400469a2b63ea9c08fb3a5` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（与 0.3.0 相同，未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.1-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print('le-probe.sh' in z.namelist(),len(z.namelist()))"
py -c "import zipfile;d=zipfile.ZipFile(r'$zip').read('payload/bootstrap.dex');print([s for s in [b'hz-arg',b'enable-le',b'le-exp',b'volume restored',b'route recover ok'] if s not in d] or 'ALL PRESENT')"
```

## 2. 改动

**A. 采样率传参**（`AudioRoute.apply`）
- 改动点：`pick` 后缀（1/2/8…）现在只用于 `getSampleRate()` 位图匹配；构造器实参由 `hzArgument()` 决定。
- 需要你判断的点：本机 dump 里 `mCodecConfig: mSampleRate:0x1(44100)`、`mCodecsSelectableCapabilities: mSampleRate:0xb(44100|48000|96000)`，说明这个字段存的是 `SAMPLE_RATE_*` 位常量（44100 显示为 0x1），构造器按 AOSP 也要位常量。若直接传 44100（0xAC44）大概率被判非法，反而把现在正常的 44.1/24bit/8192 无损弄坏。所以默认仍是位掩码，只有当读到的当前采样率 >0x3F（即真·Hz 型栈）才自动切 Hz。
- 给你一个不改包就能验证的开关：`touch /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/hz-arg` → 强制按 Hz 传；删掉文件恢复。日志会打 `codec request 16-2 arg=2 mode=mask capRate=0xb`，1.5 秒后再打 `codec now 16-2 bits=24 spec3=0`，48/96 到底有没有被接受一眼可见。
- `type==16 && mask==1 && r22` 的 8192 无损逻辑、`16-0`(auto) 路径传 0 均未改。

**B. `LeAudioAutoconnect` 缺失兜底**（`post-fs-data.sh` + `monitor.sh:pin_autoconnect`）
- 键存在→改 0；键缺失且存在 `[Adapter]`→插到该段后；连 `[Adapter]` 都没有→插到文件头。
- 统一走 tmp → `chown bluetooth:bluetooth` + `chmod 660` + `chcon u:object_r:bluetooth_data_file:s0` → 校验 `ls -Z` 命中 `bluetooth_data_file` 才 `mv`；校验不过就放弃并记 `autoconnect pin skipped: label check failed`。
- 新增 `monitor.sh:fix_bt_label`（每 30 tick）：发现整份配置标签不是 `bluetooth_data_file` 就 `chcon` 回来，并记 `bt_config SELinux label repaired`。`post-fs-data.sh` 开机也做一次同样的修复。

**C. 连接后音量恢复**（`PolicyKeeper`）
- A2DP+HFP 都 connected 且走完 `setActiveDevice` 后，若 `STREAM_MUSIC==0`，用 `volume.state` 里缓存的上次非零值恢复；无缓存取 `max/2`；只在该次连接触发一次，之后用户操作不再插手。日志 `volume restored 0 -> N (cached=X, max=Y)`。
- `volume.state` 由每次 tick 的 `rememberVolume()` 维护（`cache/vivotws-ksu/volume.state`）。

**D. `enable-le` 受控实验开关**（新增）
- 存在 `/data/adb/vivotws_ksu/enable-le` 时：PolicyKeeper 只读不写（打 `le-exp a2dp=…/state hfp=…/state le=…/state active=…`）、不 `recover`、不 `heal`、不 `releaseLe`；LeaGuard 的 `disableBrEdrProfiles` 拦截失效（放行原逻辑）；`post-fs-data.sh` 不改 `LeAudioAutoconnect`，并把 `persist.sys.oplus.bt.le_audio` 若为 false 恢复 true。
- 开关由 monitor 每 3 tick 镜像进蓝牙与设置两个 cache，删除即恢复 BR-only。
- 新增 `le-probe.sh`：一条命令打印策略、VCP 段、LE 状态、当前媒体音量、相关 prop 与开关状态。

**E. `force-br-only` 硬开关**（可选，默认关闭）
- 存在 `/data/adb/vivotws_ksu/force-br-only` 时 `post-fs-data.sh` 执行 `setprop persist.sys.oplus.bt.le_audio false`，全局压制 LE Audio。这是绕过不是修复，会影响其它 LEA 耳机，且需重启蓝牙/开机生效；与 `enable-le` 同时存在时 `enable-le` 优先。

**未改**：`customize.sh` 的清配对与音量键确认行为保持原样。

## 3. 安装（同 0.3.0，热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.1-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.1.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.1.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
```

（`ksud module install` 会走 `customize.sh` 清配对，别用。）

## 4. 装完必看

```powershell
$adb='adb'
& $adb shell su -c "grep -E 'route hooks injected|policy keeper ready|LEA suppressor|UUID crash guard|native gate' /data/adb/vivotws_ksu/monitor.log | tail -20"
& $adb logcat -d -s VivoTwsKsu TwsRoute | tail -40
& $adb shell su -c "ls -Zd /data/misc/bluedroid/bt_config.conf; grep -n LeAudioAutoconnect /data/misc/bluedroid/bt_config.conf"
& $adb shell su -c "dumpsys bluetooth_manager | grep -A12 'Connection Policies'"
```

判据：标签必须是 `u:object_r:bluetooth_data_file:s0`；`LeAudioAutoconnect = 0`（本次会话由 monitor 在蓝牙空闲时补写，若蓝牙一直开着就等下次开机由 `post-fs-data.sh` 写）；策略 `a2dp/hfp: ALLOWED`、`le_audio: FORBIDDEN`。

## 5. `enable-le` 验证步骤（单独一节）

目的：在真机连一次 LE Audio，确认平台 VCP 是否连通、手机侧音量能否改，而不是继续猜"耳机没有 VCS"。

```powershell
$adb='adb'
# 1) 布防（切 BR-only -> 观察模式，不写任何 LE 策略）
& $adb shell su -c "touch /data/adb/vivotws_ksu/enable-le"
& $adb shell su -c "sleep 10; ls -l /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/enable-le /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/enable-le"

# 2) 重启蓝牙拿到干净状态（这一步会断开耳机）
& $adb shell su -c "cmd bluetooth_manager disable; cmd bluetooth_manager wait-for-state:STATE_OFF; sleep 2; cmd bluetooth_manager enable; cmd bluetooth_manager wait-for-state:STATE_ON"

# 3) 开盖连接，等 15 秒，跑探针
& $adb shell su -c "sh /data/adb/vivotws_ksu/le-probe.sh" > le-probe-before.txt
```

要看的字段（`le-probe-before.txt`）：

| 字段 | 期望/判读 |
|---|---|
| `Profile: VolumeControlService` 段 | 有 `connected=true` 或类似状态；若整段没有，说明这台机器 LE 根本没起来 |
| `Group volumes {GroupId={VolumeControlStreamType=Volume}: {1={3=N}}}` | `N` 非 0 即组音量有值；记录 N |
| `le_audio: ALLOWED`、`vcp: ALLOWED` | 实验模式下这两条应回到 ALLOWED（说明 `vcp` 是被 `le_audio` 连带关的） |
| `le-exp le=…/2` | `PolicyKeeper` 观测到的 LE 连接状态为 2 |

然后改音量再取一次：

```powershell
& $adb shell su -c "cmd media_session volume --stream 3 --set 5"   # 或直接用音量键
& $adb shell su -c "sh /data/adb/vivotws_ksu/le-probe.sh" > le-probe-after.txt
```

判读：`le-probe-after.txt` 的 `{1={3=N}}` 里 N 变化 → 手机侧确实能控 LE 音量（VCP 生效），那么 `VolumeSync` 的 GATT 直写路线可以彻底删除，改由系统 VCP 承担；N 不变 → 再看按键是否走 AVRCP、耳机端是否另有一套；此时才需要讨论 VCP 是否被 ColorOS 拦住。

收尾（务必执行，恢复 BR-only）：

```powershell
& $adb shell su -c "rm -f /data/adb/vivotws_ksu/enable-le; cmd bluetooth_manager disable; cmd bluetooth_manager wait-for-state:STATE_OFF; sleep 2; cmd bluetooth_manager enable"
```

采集完请把 `le-probe-before.txt` / `le-probe-after.txt` 发我，再决定 0.3.2 是"改走系统 VCP"还是"删掉 GATT 路线"。

## 6. LC3 音量：结论改为"待验证"

- 不再声称 LC3 下手机侧不可调音量。此前依据是 `bt_config.conf` 的 `ServiceLe` 快照（1844/184E/1850），那是已发现 GATT 服务的缓存，LE 未真正连接时本就不全，不能据此判定耳机没有 VCS(0x1843)；VCS 对 LE Audio sink 是强制的。
- 现场反证：`dumpsys bluetooth_manager` 有活的 `VolumeControlService` 与 `Group volumes {1={3=32}}`；同时 `vcp: FORBIDDEN` 与 `le_audio: FORBIDDEN` 同时出现，符合"系统随 le_audio 连带把 vcp 关掉"。
- 归因：我们所有策略写入只涉及 A2DP / HEADSET / LE_AUDIO 三个 profile（`AudioRoute:86/162`、`LeReconnect:111`、`PolicyKeeper:399`），没有任何一处写 VCP，所以 `vcp: FORBIDDEN` 是系统在 `le_audio=0` 时连带设置的。0.3.1 未改动这一点，`le-probe.sh` 会把两者一起打出来供你复核。
- `VolumeSync` 的 GATT 直写路线继续封着（`watch()` 无 `enable-vcs` 直接返回），但结论改为"等 LE 实测后决定改走系统 VCP 还是彻底删除"，不再写死作废。

## 7. 回滚

```powershell
& $adb shell su -c "rm -f /data/adb/vivotws_ksu/enable-le /data/adb/vivotws_ksu/force-br-only"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/disable-gate"   # 需要时反过来：touch 该文件即可停原生闸门
```

## 8. 边界

- `enable-le` 下模块对 LE 完全放行，`LeAudioAutoconnect`、`le_audio` policy 都交回系统；此时"开盖回连/协议记忆"由系统行为决定，不代表 0.3.1 常态。
- 原生闸门按固定偏移 + 32 字节签名校验安装，系统更新后签名不符会静默跳过（仅日志），需重跑 `native-gate/analysis/*.py` 复核。
- 采样率实参走"位掩码优先"，如你实测 `hz-arg` 模式下 48/96 才生效、且默认模式不生效，请把两次 `codec request / codec now` 日志发我，0.3.2 直接切死。
- 未做 CSIS(0x1846) 注入，也未改 PAC 上下文；`ServiceLe` 缺失导致 `eligible.awk` 匹配不到、case guard 不启动，属已知现状，LE 压制下不影响 BR 路径。