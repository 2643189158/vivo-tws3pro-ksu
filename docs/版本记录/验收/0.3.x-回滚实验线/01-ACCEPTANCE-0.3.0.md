# vivo / iQOO TWS for ColorOS 17 — 0.3.0 验收单

设备：PJZ110（SDK 37，Android 17），耳机 A4:90:CE:1D:CD:AF（vivo TWS 3 Pro）
adb：`adb`，序列 `<设备序列号>`，`su` 可用

## 0. 包

| 项 | 值 |
|---|---|
| 路径 | `工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.0-test.zip` |
| 大小 | 96,328,849 B |
| SHA256 | `6A82D40337665CC0F83DF486E2BFE9D1B07177A8C2E44ACCB698A55AD418E61A` |
| 条目 | 39（含 `post-fs-data.sh`、`payload/libvivotws_gate.so`） |
| payload/bootstrap.dex | 106,088 B，SHA256 `56eba17ad5388f8ab026e95831f52590da36086a9b4a921dc4e61946a81b822f` |
| payload/libvivotws_gate.so | 687,880 B，SHA256 `cca912f76131898c3304e1501145d0525cac08c6b261e7c4814dc150b5cebe26`（ELF64 AArch64） |

## 1. 本地校验

```powershell
$zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.0-test.zip'
Get-FileHash $zip -Algorithm SHA256            # 必须等于上面的 SHA256
py -c "import zipfile,hashlib;z=zipfile.ZipFile(r'$zip');print(z.testzip());print(hashlib.sha256(z.read('payload/bootstrap.dex')).hexdigest());print(hashlib.sha256(z.read('payload/libvivotws_gate.so')).hexdigest())"
py -c "import zipfile;z=zipfile.ZipFile(r'$zip');n=z.namelist();print('post-fs-data.sh' in n,'payload/libvivotws_gate.so' in n,len(n))"
```

DEX 里应能查到这些字符串（改 dex 后必须重查）：

```powershell
py -c "import zipfile;d=zipfile.ZipFile(r'$zip').read('payload/bootstrap.dex');print([s for s in [b'PolicyKeeper',b'LeaGuard',b'nativeGate',b'route recover ok',b'route recover fail',b'policy keeper ready',b'heal attempt',b'UUID callback guarded',b'LEA suppressor',b'VCS off: no 0x1843'] if s not in d] or 'ALL PRESENT')"
```

`monitor.sh` 里必须有 `stage_bt` 和 `load_route`。

## 2. 安装

**注意：`ksud module install` 会执行 customize.sh，确认后清空全部蓝牙配对**（音量下键确认，15 秒超时）。要保留配对就走热更新：

```powershell
$adb='adb'; $zip='工作区\outputs\vivo-iqoo-coloros17-ksu-v0.3.0-test.zip'
& $adb push $zip /data/local/tmp/vivotws-0.3.0.zip
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu; mkdir -p /data/adb/modules_update/vivotws_ksu && cd /data/adb/modules_update/vivotws_ksu && unzip -o /data/local/tmp/vivotws-0.3.0.zip >/dev/null && sh /data/adb/modules_update/vivotws_ksu/activate.sh /data/adb/modules_update/vivotws_ksu"
```

热更新会重装 bridge/popup/origin 三个包并重启面板服务，约 30–60 秒。`post-fs-data.sh` 只在下次开机生效；本次会话内 `LeAudioAutoconnect` 由 monitor 在蓝牙空闲时补写（下面的第 3 条可以直接手改一次）。

`customize.sh` 里的配对清理与 CTA 确认是 0.2.x 遗留行为，本次未改。

## 3. 立即可判的生效条件

```powershell
$adb='adb'
# a) 注入与 hooks 是否真的在蓝牙进程里跑起来
& $adb shell su -c "grep -E 'policy keeper (ready|listening)|LEA suppressor|UUID crash guard|native gate|route hooks injected|route connect|route recover' /data/adb/vivotws_ksu/monitor.log | tail -30"
& $adb logcat -d -s VivoTwsKsu | tail -40

# b) 策略是否被拉回 100/100/0
& $adb shell su -c "dumpsys bluetooth_manager | grep -A12 'Connection Policies'"

# c) 自动拉起是否关掉
& $adb shell su -c "grep -n 'LeAudioAutoconnect' /data/misc/bluedroid/bt_config.conf"

# d) 路由是否传到蓝牙进程
& $adb shell su -c "cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/route.state; ls -l /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/lib/"
```

判据：

| 观察点 | 期望 |
|---|---|
| `logcat -s VivoTwsKsu` | 有 `policy keeper ready pid=`、`LEA suppressor … hooks=N`、`UUID crash guard hooks=N`；若原生库加载成功还有 `native gate mask=3`（或 1/2），失败只应出现 `native gate unavailable` 而不影响其它 |
| 策略 | `a2dp: ALLOWED`、`hfp: ALLOWED`、`le_audio: FORBIDDEN`（`vcp/csip` 不动） |
| `LeAudioAutoconnect` | `= 0` |
| `route.state` | `A4:90:CE:1D:CD:AF 16-1` |
| `cache/vivotws-ksu/lib/libvivotws_gate.so` | 存在，属主 `bluetooth`，权限 500 |

若 `monitor.log` 里出现 `route inject failed pid=`：蓝牙进程这次没注入成功，策略不会维持；把该行连同 `inject-bt.log` 发我。

## 4. 实测场景

1. **开盖回连**（核心）：盖盒 >30 秒 → 开盖。期望 `ACL BR/EDR: Y` 且 2–3 秒内 A2DP 起来；`logcat -s VivoTwsKsu` 若 ACL 通了但音频协议没起，会看到 `route connect A2DP`/`route connect HEADSET`，成功则 `route recover ok a2dp=2 hfp=2`，三次都失败才是 `route recover fail`。
2. **过夜/长时间未连**：断开 10 分钟以上再开盖（或先重启蓝牙）。期望日志出现 `heal attempt 1 after 6xxs`，同一设备 1 小时内最多 3 次，之后静默。
3. **LE→BR 切换**：在面板里从 LC3 切回 aptX-adaptive。0.3.0 不再要求关盒保护就能切，顺序是 A2DP 先起、再 `LE released after BR is live`，不应再抛 `case guard unavailable`。
4. **音量**：VCS 路线已封（`VCS off: no 0x1843 on this earbud`），音量只走 AVRCP 绝对音量；LE 下不要期待手机侧控音量。
5. **回归脚本**：`work\ksu-vivo\verify\check-regression.ps1`，耳机连上后应 1–5 项全 PASS（检查 3/4 在未连接时必然 FAIL）。

## 5. 回滚

```powershell
& $adb shell su -c "rm -rf /data/adb/modules_update/vivotws_ksu"
& $adb shell su -c "sh /data/adb/modules/vivotws_ksu/cleanup.sh; rm -rf /data/adb/modules/vivotws_ksu"
```

单独关掉原生闸门（不动其它功能）：`touch /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/disable-gate`，然后重启蓝牙。

## 6. 边界

- `post-fs-data.sh` 只在开机时改 `LeAudioAutoconnect`；本次会话靠 monitor 空闲补写，或手动改一次（改前必须蓝牙 off，改后属主 `bluetooth:bluetooth`、权限 660）。
- 原生闸门按固定偏移 + 32 字节签名校验安装；系统更新后签名不匹配会静默跳过（只记日志），需要重跑 `native-gate/analysis/*.py` 复核偏移。
- 未做 CSIS(0x1846) 注入，也未做 PAC 上下文改写；这副耳机没有 CSIS，补 UUID 会污染判定。
- framework jar 的 `-1` 是进程内吞异常兜底（`UUID callback guarded`），没有覆盖系统 jar。