# 08_apk_xml_decoded — 二进制 XML 全量解码总览

本目录汇总 5 个 APK 的全部 `res/**/*.xml` 与 `AndroidManifest.xml` 二进制 AXML 解码结果（保留原始相对路径），每个 APK 一个子目录，内含 `README.md`、`stats.json`、`failures.txt` 及独立校验记录。

- 解码脚本：`vivo_full_reverse/06_tools/decode_apk_xml.py`（androguard 4.1.4 `AXMLPrinter` + 自研容错 `resources.arsc` 映射，支持 SPARSE / OFFSET16 / compact entry，ZIP CRC 容错）
- 引用解析：`@7Fxxxxxx` / `?7Fxxxxxx` 替换为 `@type/name`；未解析项保留 `@0x........`（几乎全为 `@0x00000000` 空引用，或框架 `android:` 引用）

## 总览

| 子目录 | 源 APK | 包名 / 版本 | XML 总数 | AXML 解码 | 明文复制 | 失败（净） | 引用解析/未解析 | 校验 |
|---|---|---|---:|---:|---:|---:|---:|---|
| `01_vivoTwsApp` | `01_vivo_tws_app/raw/vivoTwsApp.apk` | com.android.vivo.tws.vivotws 9.2.41.6 | 3474 | 3460 | 14 | 0 | 13078 / 66 | lxml 3474/3474 通过 |
| `02_vivo_bluetooth_stack` | `02_bluetooth_stack/raw/Bluetooth.apk`（=`Bluetooth_intact.apk`） | com.android.bluetooth 17（BBK/vivo 签名） | 612 | 607* | 5 | 0* | 1423 / 11 | lxml 612/612 通过 |
| `03_coloros_bluetooth` | `coloros_dual_link_research/Bluetooth.apk` | com.android.bluetooth 16.0.0（Oplus 签名） | 1537 | 1537 | 0 | 0 | 5221 / 34 | lxml 1537/1537 通过 |
| `04_coloros_wirelesssettings` | `03_wirelesssettings/raw/WirelessSettings.apk` | com.oplus.wirelesssettings 17.6.5 | 1876 | 1876 | 0 | 0 | 7545 / 72 | lxml 1876/1876 通过 |
| `05_vivo_iqoo13_rom_bluetooth` | `vivo_port_research/romfix/iqoo13_bt_ext4/app/Bluetooth@CP2A.260605.016/Bluetooth.apk` | com.android.bluetooth 17（BBK/vivo 签名） | 612 | 607 | 5 | 0 | 1423 / 11 | lxml 612/612 通过 |

\* `02_vivo_bluetooth_stack` 脚本原始统计为 failed=7：这 7 个 `res/drawable/originui_vtoolbar_icon_*_rom13_5.xml` 在源 APK 中本地 ZIP 数据损坏；其中央目录记录（`file_size/compress_size/CRC32`）与 `05_vivo_iqoo13_rom_bluetooth` 同名条目逐条一致，且两 APK 605 个共同条目解码明文逐字节一致，故经 CRC/大小校验后从 05 同源条目恢复，恢复证据见 `02_vivo_bluetooth_stack/recovery_manifest.json`（`failures.txt` 保留原始记录并标注 RECOVERED）。净失败 0。

## 关键处理说明

1. **NTFS 大小写冲突**：`01_vivoTwsApp` 有 108 组 220 条仅大小写不同的混淆资源路径，`04_coloros_wirelesssettings` 有 370 组 818 条（其中 367 组内容不同）。默认大小写不敏感 NTFS 会静默覆盖；已在对应子目录开启目录级大小写敏感（`fsutil file setCaseSensitiveInfo ... enable`）后重跑，所有文件以原始相对路径共存。`03_coloros_bluetooth` 无冲突。
2. **ARSC 损坏容错**：`02_vivo_bluetooth_stack` 的 `resources.arsc` ZIP CRC 损坏但为 STORED，直接取原始字节解析出资源名称映射；三组 vivo 蓝牙 APK 与 ColorOS 资源表均支持 Android 12+ 稀疏/16 位偏移表项。
3. **校验口径**：每个子目录均独立对账 `ZIP 条目数 == total == 落盘 XML 数`，`binary_ok + text_copied + failed == total`，lxml 严格解析 0 失败，无残留 AXML 魔数 `03 00 08 00`。
4. **未修改原 APK 与旧成果**；`02` 的 `Bluetooth_intact.apk` 与 `Bluetooth.apk` sha256 完全相同（`901BB1EB…F3BA7`），未重复解码。