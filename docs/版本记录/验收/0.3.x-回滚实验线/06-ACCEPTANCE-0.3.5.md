# vivo / iQOO TWS for ColorOS 17 — 0.3.5 验收单

设备：OnePlus 13 / PJZ110（SDK 37，Android 17），耳机 A4:90:CE:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.5-test.zip` |
| 大小 | 96,338,046 B |
| SHA256 | `95cd90df8a604df36a18c2e534c80dbfc1a3c1dc6a5668685a35e45d5eba9b98` |
| 条目 | 41 |
| versionCode | 53 |
| payload/bootstrap.dex | 115,296 B，SHA256 `409390d99710e8e3d866aa84eb9e5bee337eed070b0f9d69589bd72aad4a995f` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so / libcaseguard.so | 530,088 B / 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.5-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print(len(z.namelist()))"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');d=z.read('payload/bootstrap.dex');print([s for s in [b'vcp warm attempt',b'vcp-warm.state',b'watchdog: vol still 0',b'vcp warm seed'] if s not in d] or 'ALL PRESENT');l=z.read('le.sh');print(b'media_session volume --stream 3 --get' in l, b'vcp-warm.state' in l)"
```

## 2. 改动清单（相对 0.3.4）

**1) 自检取音量改走 media_session（误报修复）**
- `le.sh` 新增 `media_read`：优先 `cmd media_session volume --stream 3 --get`，用 `volume is N` 取当前值、`range [0..M]` 取上限——这就是音量键实际作用的那个索引，不再从 `dumpsys audio` 里随便抓一条 `Current`。
- 只有 media_session 拿不到值时才回落 `dumpsys audio`，且解析限定在 `STREAM_MUSIC` 块内（块内按 `Max:`/`Current:` 顺序读，遇到下一个 `- STREAM_` 立即停止），不会再串到别的 stream。
- 结果：`vcp check` 现在应该是 `group=48 expected=48 (media=30/160) OK`。

**2) 种子确定性 + 可见证据（`leWarm` 重写）**
- `+2000 ms` 的暖写改成带重试：`vol<=0` → 读 `volume.state` 缓存（无则 `max/2`）→ 直接 `setStreamVolume(target)` → 重读确认；若仍为 0，每 900 ms 重试，最多 3 次（`attempt=0/1/2`）。
- 新增**看门狗**：tick 里若 `LE connected` 且距连接 ≥2000 ms、还没暖过、`STREAM_MUSIC==0`，直接同步执行一次 `leWarm`——即使 `postDelayed` 那条任务被丢掉（上一版“没跑起来”的可能原因），也一定会写一次。
- 每一步都追加到 `cache/vivotws-ksu/vcp-warm.state`（滚动保留 40 行，`HH:mm:ss` 前缀），格式示例：
  ```
  19:49:56 attempt=0 state=2 vol=0
  19:49:56 seed cached=30 target=30 now=30
  19:49:56 warm set vol=30
  ```
  跳过/放弃也会写（`skip: le not connected`、`give up: volume still 0 after seed`）。
- `le.sh status` 新增两段：`== media`（原始 `media_session` 输出 + `volume.state` 内容）、`== warm log`（`vcp-warm.state` 末 8 行）。
- 暖写成功且 `earlyWrite` 时的弹跳逻辑不变（仍是一次 profile 级 `disconnect → 1.2 s → connect`）。

**未改**：`enable-le` / `disable-gate` 语义、`le.sh on|off|bounce|status|sync` 命令面、`HookRuntime.installNativeGate` 跳过逻辑、`syncArmed` 的 100/0 通路、`customize.sh` 清配对、`post-fs-data.sh`（`LeAudioAutoconnect=0` 默认保持）、采样率 `hzArgument()`、`VolumeSync` 仍封。

## 3. 安装（热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.5-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.5.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.5.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh on"
```

`enable-le` 仍保持你现在的状态（在就无需重开）；`LeAudioAutoconnect=0` 与 `persist.sys.oplus.bt.le_audio=true` 按你当前组合不动。

## 4. 判据 A：自检不再误报

```powershell
$adb='adb'
& $adb shell su -c "cmd media_session volume --stream 3 --get"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status" | sed -n '/== vcp selftest/,/== warm log/p'
```

期望（媒体 30、组音量 48 的静息态）：

| 行 | 期望 |
|---|---|
| `media_session: volume is 30 in range [0..160]` | 与自检一致 |
| `vcp check:` | `group=48 expected=48 (media=30/160) OK`，**不再出现 `media=1` / `vcp queue suspect`** |
| `volume.state:` | `30`（最后一次非零值） |

## 5. 判据 B：连接时音量为 0 也一定被种子

```powershell
$adb='adb'
& $adb shell su -c "cmd media_session volume --stream 3 --set 0"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off; sh /data/adb/modules/vivotws_ksu/le.sh on"
# 开盖连接，等 5 s
& $adb shell su -c "cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/vcp-warm.state | tail -10"
& $adb shell su -c "cmd media_session volume --stream 3 --get"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status" | sed -n '/== vcp selftest/,$p'
```

期望：

| 观察点 | 期望 |
|---|---|
| `vcp-warm.state` | 有 `attempt=0 state=2 vol=0` → `seed cached=30 target=30 now=30` → `warm set vol=30` |
| 若第一条任务是看门狗触发的 | 出现 `watchdog: vol still 0 at +Nms` 后再跟 seed/warm 行 |
| `cmd media_session volume --stream 3 --get` | `volume is 30`（不是 0） |
| `vcp check` | `OK`；再按音量键 5 次数值仍与 group 一致 |
| `OperationMonitorTimeoutFired` | 不出现 |

失败时的判读（`vcp-warm.state` 里会直接写出来）：
- `skip: le not connected (state=X)` → 2 s 时 LE 状态不是 2，说明连接慢于 2 s；看门狗会在后续 tick 重试。
- `give up: volume still 0 after seed` → 三次写都没落地，说明该进程内 `setStreamVolume` 被拒（需要抓 `audio` 侧日志）。
- 文件完全不存在 → 说明注入的 dex 不是 0.3.5，或 `observe()` 没被调用（先确认 `policy keeper ready`）。

## 6. 已确认的成果（回归项，别退化）

- LC3 音量在 0.3.4 已通：`le_audio ALLOWED`、`mLeAudioConnectedDeviceNum: 1`、`ble_headset codec 2b000000`，连按音量 5 次 `OperationMonitorTimeoutFired` 计数 0，`OnWriteControlResponse: handle 0x56 status 0x0` + `change_counter` 连续递增。
- 换算关系固定为 `vcp = round(media/max*255)`（30↔48、120↔191）。
- `LeAudioAutoconnect` 默认 0 必须保持：置 1 会 LE/BR 乒乓。

## 7. 回滚

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh off"
& $adb shell su -c "rm -f /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/{bounce-le,vcp-warm.state}"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
```

回退 0.3.4 按同一流程装 `v0.3.4-test.zip`；`vcp-warm.state`、`volume.state`、`le-armed`、`bounce-le` 均兼容。

## 8. 边界

- `vcp-warm.state` 只记录暖写路径（最多 40 行滚动），不替代 logcat；写入失败静默忽略，不影响主流程。
- 看门狗与 `postDelayed` 可能都触发，`leWarmed` 保证只真正写一次（重复进入只会再打 `attempt=` 行，不会重复 Set）。
- 若 `media_session volume --get` 在某个 ROM 版本上不可用，自检自动回落 `dumpsys audio` 的 `STREAM_MUSIC` 块解析，判据不变。