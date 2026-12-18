# vivo / iQOO TWS for ColorOS 17 — 0.3.6 双链路版 验收单（versionCode 55）

设备：OnePlus 13 / PJZ110（SDK 37，Android 17），耳机 A4:90:CE:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

> 版本名仍是 `0.3.6`，**versionCode 55**。上一轮那份 `0.3.6`（versionCode 54，只含每连接弹跳）未装，本包已把它全部包含并叠加双链路，装这一个即可。文件名相同，按 versionCode 55 判新旧。

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip` |
| 大小 | 96,340,616 B |
| SHA256 | `85a41b274dc19dc9f7b040a5daf4a256cd2fcfdee5b2c1886052ad633ca5cea5` |
| 条目 | 41 |
| versionCode | 55 |
| payload/bootstrap.dex | 119,084 B，SHA256 `8e2e8b1a800b76972116354ccc5d5c6c1e4ed3d71fa93e716914ee1748c7e916` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（未改） |
| payload/libvivotws_ksu.so / libcaseguard.so | 530,088 B / 529,368 B（未改） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip'
Get-FileHash $zip -Algorithm SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());d=z.read('payload/bootstrap.dex');print(len(d),hashlib.sha256(d).hexdigest());print(len(z.namelist()));print(b'versionCode=55' in z.read('module.prop'))"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');d=z.read('payload/bootstrap.dex');print([s for s in [b'dual armed',b'route: ',b'setActiveAudioDevicePolicy',b'route policy:'] if s not in d] or 'ALL PRESENT');print(b'dual on|off' in z.read('le.sh'))"
```

## 2. 结论修正（重要，写在这里避免以后再绕回去）

- **耳机的 VCS 不驱动响度**。实测：手机侧下发正常（`OnWriteControlResponse status 0x0`，回读为写入值 `0x8f`/`0xff`，`change_counter` 递增），说明耳机收到并更新了 VCS 状态；但 `dumpsys media.audio_flinger` 里 LE 输出线程 `Master volume: 1.000000`，手机侧没有本地增益，所以 VCS 不一致 = 条动声音不动。
- **耳机本体按键能调**，说明耳机侧音量通路正常，缺的是"手机 → 耳机响度"这一路。
- 正解与 `vivo双链路移植-逆向成果.md` 第 753 行一致：音量本体走 **AVRCP absolute volume**，VCP 只当状态同步。因此 0.3.6 之前 armed 模式把 `a2dp/hfp` 压成 FORBIDDEN 等于亲手掐掉 AVRCP，无论怎么调都不会响。
- 所以 `vcp check` 从本版起**只作 VCS 状态一致性判据**（输出里已注明 `OK (VCS state only, loudness is AVRCP)`），不再当响度判据。

## 3. 改动清单（相对 0.3.5 / vC54）

**1) armed 不再禁 A2DP/HFP（双链路）**（`PolicyKeeper.syncArmed`）
- armed 分支现在对 `a2dp`、`hfp`、`le_audio` **三档全部写 100**，日志/证据：`dual armed a2dp=100 hfp=100 le=100`。BR 侧只承载 AVRCP，音频仍走 LE。
- disarm（删除开关）时仍是 `le_audio -> 0` 回 BR-only，`dualLogged`/`lastRoute` 一起复位。

**2) 媒体路由钉在 LE**（`PolicyKeeper.dualRoute`）
- 每个 tick：LE 已连接但 `LE_AUDIO.getActiveDevice() != 本机` → 调 `setActiveDevice`（与 A2DP 上已验证可用的同一反射路径，日志 `policy activate LE_AUDIO ok=…`），然后按结果写证据 `route: le` / `route: br`（写进 `vcp-warm.state`，状态变化才写一次）。
- A2DP 把媒体抢走（`route: br`）时，若存在 `cache/vivotws-ksu/route-policy` 标志，则走 `IBluetooth.setActiveAudioDevicePolicy` 兜底：从 `BluetoothAdapter` 私有字段抓 `IBluetooth`，按实际签名尝试 `(BluetoothDevice,int)` 传 1 或 `(BluetoothDevice)`，结果全部记进 `vcp-warm.state`（`route policy: …`）。
- 该兜底**默认关闭**：`setActiveAudioDevicePolicy` 的 policy 整型语义在本机没验证过，盲传可能把音频路由搞乱。要试就 `touch /data/adb/vivotws_ksu/route-policy`（`le.sh sync` 会镜像），失败/异常只写证据不动别的。

**3) `le.sh dual on|off` + `status` 增补**
- `dual on`：同时建 `enable-le` + `enable-dual` 并重启栈；`dual off`：两个都删、`le_audio -> 0`。
- `status` 新增：`== links`（A2DP/Headset/LeAudio profile 行、`mLeAudioConnectedDeviceNum`、`codec`、`ble_headset`）和一行 **`avrcp: connected volume=<AVRCP 音量>`**（取 `dumpsys bluetooth_manager` 的 `Profile: Avrcp…`、`AVRCP Settings volume`/`absolute volume`，兜底 `settings get secure avrcp_absolute_volume`）。
- `status` 同时打印 `enable-dual`、`route-policy` 镜像状态。

**4) 保留项**
- 每连接 2.5 s 一次 LE_AUDIO 弹跳、10 s 未回连记 `bounce failed`、`le.sh bounce`、warm 重试/看门狗、`warm.at` + `autocheal`、`vcp-warm.state`、0.3.5 的 media_session 取值，全部保留。

**未改**：`HookRuntime.installNativeGate` 跳过逻辑、`post-fs-data.sh`（`LeAudioAutoconnect` 默认 0 保持）、`customize.sh` 清配对、采样率 `hzArgument()`、`VolumeSync` 仍封。

## 4. 安装（热更新，不清配对）

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.6-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.6-dual.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.6-dual.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
& $adb shell su -c "grep -E '^versionCode' /data/adb/modules/vivotws_ksu/module.prop"
```

判据：`versionCode=55`。

## 5. 验收步骤与判据

```powershell
$adb='adb'
# 1) 开双链路（会重启栈并断开一次耳机）
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh dual on"
# 开盖连接，等 10 s（2.5 s 弹跳 + 回连 + warm）
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh status"
```

| 观察点 | 期望 |
|---|---|
| `== policies` | `a2dp: ALLOWED`、`hfp: ALLOWED`、`le_audio: ALLOWED`（三档同时 ALLOWED） |
| A2DP 与 LE 同时在线 | `== links` 里 A2DP `STATE_CONNECTED` 且 `mLeAudioConnectedDeviceNum: 1`，`ble_headset` 出现 |
| `avrcp:` 行 | `avrcp: connected volume=<N>`（不是 `unknown`/`not-connected`） |
| `route:`（`vcp-warm.state`） | `route: le`；若变 `route: br`，说明媒体被 A2DP 抢走 |
| `vcp check` | `OK (VCS state only, loudness is AVRCP)` |
| **响度**（唯一真判据） | 按手机音量键，**耳机响度跟着变**；同时 `AVRCP Settings volume` 的数值跟着变 |
| `OperationMonitorTimeoutFired` | 不出现 |

继续看 AVRCP 音量与路由：

```powershell
& $adb shell su -c "dumpsys bluetooth_manager | grep -iE 'AVRCP Settings volume|absolute volume|Profile: Avrcp' | head -10"
& $adb shell su -c "tail -15 /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/vcp-warm.state"
& $adb shell su -c "dumpsys media.audio_flinger | grep -A3 'ble_headset' | grep -i 'master volume' | head -3"
```

若响度仍不变但 `avrcp: connected`：把上面三段贴我，重点看 `route:` 是 `le` 还是 `br`，以及 AVRCP 的 volume 是否随按键变化——这决定了是"AVRCP 没连上"还是"AVRCP 连上了但耳机不用它"。

若媒体被 A2DP 抢走（`route: br` 反复出现），再开兜底：

```powershell
& $adb shell su -c "touch /data/adb/vivotws_ksu/route-policy; sh /data/adb/modules/vivotws_ksu/le.sh sync"
& $adb shell su -c "tail -10 /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/vcp-warm.state"   # 看 route policy 行
```

## 6. 收尾

```powershell
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/le.sh dual off"
```

回到 BR-only：`le_audio: FORBIDDEN`、`a2dp/hfp: ALLOWED`、aptX-adaptive 正常。

## 7. 边界

- 双链路下 BR 只跑 AVRCP+HFP，媒体走 LE；两条 ACL 同时存在会增加一点功耗，属预期。
- `setActiveAudioDevicePolicy` 兜底默认关闭且未验证签名语义，只在 `route: br` 反复出现时按第 5 节手动打开；它的每次调用结果都会写进 `vcp-warm.state`，不会静默改路由。
- 每连接一次的 1.2 s 弹跳仍在，位置在连接后约 2.5 s。
- `vcp check` 只反映 VCS 状态一致，**不代表响度**；响度只认听感 + `AVRCP Settings volume`。
- `LeAudioAutoconnect` 默认 0 保持，否则 LE/BR 乒乓。