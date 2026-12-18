# 工具脚本索引

本目录收录实机诊断、编译组包与排查用的配套脚本，均为开发期辅助工具，不属于模块运行时（运行时脚本在 `module/`，注入源码在 `src/`）。脚本按字节复制，未重写正文。

## 来源与口径

- 来源根目录 A：`工作区\outputs`
- 来源根目录 B：`工作区\rollback-20261216`
- 部分脚本写死了本机构建环境路径、设备地址或临时目录，复用时需先核对。

## 脚本清单

| 文件 | 用途 | 原始来源路径 |
|---|---|---|
| check-tws-audio.ps1 | 经 adb 读取 dumpsys bluetooth_manager：当前编码、LE 组、输出设备与 TWS 激活状态，输出只读清单；注明 44.1 kHz 只是候选 Lossless 模式，不代表实时码率 | `A:\check-tws-audio.ps1` |
| open-origin-tws.cmd | 经 adb 拉起 vivo 原厂耳机设置 Activity（包名 `com.android.vivo.tws.vivotws`，固定目标地址） | `A:\open-origin-tws.cmd` |
| PJZ110-ADSP.py | ADSP qmdl 日志抓取与解析：提取 Adaptive 帧类型、无损帧状态与码率相关行，支持实时采样与离线文件解析 | `A:\PJZ110-ADSP.py` |
| build-route.ps1 | 编译注入 dex：javac 编译 `java/org/local/vivotws/ksu/*.java`，d8 打成 `route-dex/classes.dex`；写死本机 android-build-env 路径 | `B:\build-route.ps1` |
| check.py | 用 androguard 对比 `module/payload/bootstrap.dex` 与 `route-dex/classes.dex` 的方法指令差异；依赖 androguard、loguru | `B:\check.py` |
| fix-autoconnect.sh | root shell 下改写 `bt_config.conf` 的 `LeAudioAutoconnect = 0`，恢复属主、权限与 SELinux 上下文后回写 | `B:\fix-autoconnect.sh` |
| pack65.py | 0.3.6 版临时组包脚本：复制 dex、硬编码 module.prop 版本与输出路径、打 zip 并断言条目集合；保留作历史参照 | `B:\pack65.py` |

## 组包脚本：pack65.py 与仓库 tools/pack.py 的关系

仓库正式组包脚本是 `tools/pack.py`，`pack56.py` ~ `pack65.py` 是 0.2.34 → 0.3.6 逐版本打的临时脚本，两者高度重复。本次只保留末版 `pack65.py` 作参照，`pack56.py` ~ `pack64.py` 未入库。

差异对照：

| 项 | `tools/pack.py`（正式，现行） | `pack65.py`（临时，参照） |
|---|---|---|
| 版本号 | 从 `module/module.prop` 的 `version=` 读取 | 硬编码 `version=0.3.6-test` / `versionCode=55` 写入 module.prop |
| 参数 | argparse：`--pair-reset`、`--out` | 路径固定写死 `../../outputs/...zip` |
| 前置校验 | 检查 payload 必填条目齐全，缺项直接退出 | 仅断言 zip 内含关键条目集合 |
| dex 处理 | 不复制 dex，由调用方备好 `payload/bootstrap.dex` | 先 `shutil.copyfile('route-dex/classes.dex', .../bootstrap.dex)` 再打包 |
| 完整性 | `testzip` 校验，断言 `module.prop`、`bootstrap.dex`、`index.html` 在包内，打印 SHA256 | `testzip` 校验，断言 dex 与源文件字节一致、版本字节在包内，打印大小与 SHA256 |
| 适用范围 | 当前主线 0.2.70 组包 | 仅对应 0.3.6 实验线，该线已回滚 |

后续组包以 `tools/pack.py` 为准；`pack65.py` 中按版本硬编码的条目断言与版本字节检查，不作为现行流程。
