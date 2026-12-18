# vivo_iqoo13_bluetooth — 二进制 XML 解码结果

- 源 APK: `原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk` (14042879 bytes)
- 解码器: `vivo_full_reverse/06_tools/decode_apk_xml.py` (androguard 4.1.4 AXMLPrinter + 自研 ARSC 名称映射)
- 资源名表: parsed (3399 ids)

## 统计

| 指标 | 数值 |
|---|---|
| .xml 条目总数 (res/** + AndroidManifest.xml) | 612 |
| 二进制 AXML 解码成功 | 607 |
| 明文/非 AXML 原样复制 | 5 |
| 失败 | 0 |
| 资源引用替换成功 (@type/name) | 1423 |
| 未能解析的引用 (保留 @0x...) | 11 |

## 按顶层目录分布

| 目录 | 总数 | 解码成功 | 明文复制 | 失败 |
|---|---|---|---|---|
| . | 1 | 1 | 0 | 0 |
| anim | 67 | 67 | 0 | 0 |
| animator | 82 | 82 | 0 | 0 |
| color | 9 | 9 | 0 | 0 |
| drawable | 340 | 340 | 0 | 0 |
| drawable-night-v8 | 31 | 31 | 0 | 0 |
| layout | 65 | 65 | 0 | 0 |
| menu | 2 | 2 | 0 | 0 |
| mipmap-anydpi-v21 | 1 | 1 | 0 | 0 |
| raw | 5 | 0 | 5 | 0 |
| xml | 9 | 9 | 0 | 0 |

## 失败清单

无。

## 补充说明（与 A 版对比）

- 本包 612 条 XML 全部解码成功：0 失败、0 解析错误、0 空文件、0 AXML 残留（独立 lxml 校验）。
- 与 A 版（`02_vivo_bluetooth_stack`，label `vivo_bluetooth_stack`）条目集合完全一致：612 条交集，无仅单侧存在的条目；605 个共同条目明文逐字节相同。
- A 版另有 7 条 ZIP 层损坏的 drawable 矢量图，已依据本包同名条目（`file_size / compress_size / CRC32` 一致）校验后恢复；明细见 A 目录 README「补充说明」与 `recovery_manifest.json`。
