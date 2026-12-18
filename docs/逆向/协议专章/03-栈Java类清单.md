# vivo X200 Ultra 蓝牙栈 Java/APK 层清单（只读分析）

镜像：`images/vivox200u_system.raw` / `vivox200u_system_ext.raw` / `vivox200u_product.raw` / `vivox200u_odm.raw`（EROFS，zstd 外层 + LZ4 内层）。
缺件：无 vendor 分区；BT HAL/JNI 在 native 分区或 odm，不在本 Java 层范围内。

## 1. APK / Jar 枚举结果

| 分区 | 路径 | 大小 | 判定 | 说明 |
|---|---|---|---|---|
| system | `/system/apex/com.android.bt.apex` | 34,718,184 B | **蓝牙服务主栈 APK（核心）** | apex 内为 ext4 payload；内嵌 1 个 APK，700 个 zip 条目，`classes.dex` 10,003,628 B + `classes2.dex` 2,467,942 B，未捆绑 .so（native 库在 apex `/lib64`，属 native 层）。代码：11,399 类型 / 74,953 方法；其中 `com.android.bluetooth.*` AOSP 类 2,977，`com.android.bluetooth.vivo.*` 私有类 598。 |
| system | `/system/app/BluetoothMidiService/BluetoothMidiService.apk` | 16,663 B | AOSP 附属 | 蓝牙 MIDI over BT，与双链路决策无关。 |
| system | `/system/app/VivoTws/VivoTws.apk` | 47,348,420 B | 耳机配套 App（应用层） | 由 `part_vivo_app` 子任务分析，本层不重复。 |
| system | `/system/app/AudioEffect.apk` | 19,488,784 B | 音频效果 App | 非蓝牙栈；未发现 BT 策略类。 |
| product | `/product/app/RideModeAudio/RideModeAudio.apk` | 8,210,971 B | 骑行模式音频 App | 非双链路栈；zip 中央目录近似解码失败，仅按名称归类。 |
| system | `/system/framework/ext.jar` | 2,328,949 B | 非 BT | 内容为 AOSP i18n `com.android.i18nphonenumbers`，无蓝牙类。 |
| system_ext | `/framework/extphonelib.jar` | 1,622,916 B | 非 BT | AOSP 电话扩展库，无蓝牙条目名命中。 |
| system_ext | `/framework/audiosphere.jar` | 4,718 B | **未能还原** | 提取后全 0 字节（inode 数据布局未能解出），内容不可判读。 |

> 说明：system.raw 中 `/system/priv-app` 目录项的 inode nid 为越界值（目录名可读、inode 不可 stat），AOSP 历史上若存在的 `priv-app/Bluetooth/Bluetooth.apk` 在本机已并入 bt apex；未在 priv-app 取到可解析的独立蓝牙 APK。

## 2. bt apex APK 包内主要分组（来自 dex 类型表）

- AOSP 原生：`com.android.bluetooth.le_audio.*`、`btservice.ActiveDeviceManager/PhonePolicy/PeripheralPolicyManager`、`bass_client.*`、`hfp_client.*`、`a2dp.*`、`storage.*`（metadata DB）。设置 UI Fragment 不在本 APK（独立 Settings 应用，未还原）。
- vivo 私有：`com.android.bluetooth.vivo.*`（598 类），关键决策/观测类见 `12_key_class_members.txt`。
- 其它私有包：`com.vivo.wifiaudio.*`、`osmo.audio.txcontroller.*`（无线麦）、`com.vivo.connbase.*`、`com.vivo.vipc.*`、`com.app.trclibrary.*`。

## 3. 可靠性备注

- 目录树 100% 可靠；ELF/文本配置已验证可还原。
- 该 APK 的两个 dex 条目 CRC32 与本地头不符（EROFS 压缩索引近似解码导致），**dex 级方法体/字符串可能存在个别字节误差**；本报告结论优先依据：类名/方法名/字段名（类型表、方法表、字段表，结构稳定）、字符串常量、SQL/属性键/UUID、以及其它 zip 条目。AndroidManifest.xml 为 deflate + data-descriptor，本地头未存压缩大小，**未能还原包名与 versionName**。
