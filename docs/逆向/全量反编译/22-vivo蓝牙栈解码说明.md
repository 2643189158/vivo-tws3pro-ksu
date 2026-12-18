# vivo_bluetooth_stack — 二进制 XML 解码结果

- 源 APK: `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\Bluetooth.apk` (14042879 bytes)
- 解码器: `vivo_full_reverse/06_tools/decode_apk_xml.py` (androguard 4.1.4 AXMLPrinter + 自研 ARSC 名称映射)
- 资源名表: parsed (3399 ids)

## 统计

| 指标 | 数值 |
|---|---|
| .xml 条目总数 (res/** + AndroidManifest.xml) | 612 |
| 二进制 AXML 解码成功 | 600 |
| 明文/非 AXML 原样复制 | 5 |
| 失败 | 7 |
| 资源引用替换成功 (@type/name) | 1423 |
| 未能解析的引用 (保留 @0x...) | 11 |

## 按顶层目录分布

| 目录 | 总数 | 解码成功 | 明文复制 | 失败 |
|---|---|---|---|---|
| . | 1 | 1 | 0 | 0 |
| anim | 67 | 67 | 0 | 0 |
| animator | 82 | 82 | 0 | 0 |
| color | 9 | 9 | 0 | 0 |
| drawable | 340 | 333 | 0 | 7 |
| drawable-night-v8 | 31 | 31 | 0 | 0 |
| layout | 65 | 65 | 0 | 0 |
| menu | 2 | 2 | 0 | 0 |
| mipmap-anydpi-v21 | 1 | 1 | 0 | 0 |
| raw | 5 | 0 | 5 | 0 |
| xml | 9 | 9 | 0 | 0 |

## 失败清单

- `res/drawable/originui_vtoolbar_icon_shop_cart_rom13_5.xml` — zip read: error('Error -3 while decompressing data: invalid distance too far back')
- `res/drawable/originui_vtoolbar_icon_sort_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_sort_rom13_5.xml')
- `res/drawable/originui_vtoolbar_icon_timer_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_timer_rom13_5.xml')
- `res/drawable/originui_vtoolbar_icon_traffic_switch_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_traffic_switch_rom13_5.xml')
- `res/drawable/originui_vtoolbar_icon_unlock_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_unlock_rom13_5.xml')
- `res/drawable/originui_vtoolbar_icon_video_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_video_rom13_5.xml')
- `res/drawable/originui_vtoolbar_icon_voice_rom13_5.xml` — zip read: BadZipFile('bad local header for res/drawable/originui_vtoolbar_icon_voice_rom13_5.xml')

## 补充说明（独立校验 / 损坏条目恢复 / A-B 对比）

> 本节为追加校验与恢复记录；上方「统计 / 按顶层目录分布 / 失败清单」为解码脚本原始输出，未改动。

### 1. 独立校验（ZIP 对账 + lxml 解析）

| 校验项 | A（vivo_bluetooth_stack） | B（vivo_iqoo13_bluetooth） |
|---|---|---|
| ZIP 内 `res/**/*.xml` + `AndroidManifest.xml` 条目数 | 612 | 612 |
| 落盘 `.xml` 文件数 | 612 | 612 |
| 脚本计数对账（binary_ok + text_copied + failed == total） | 600 + 5 + 7 = 612 ✓ | 607 + 5 + 0 = 612 ✓ |
| `lxml.etree` 解析成功 | 612 | 612 |
| 解析错误 | 0 | 0 |
| 空文件 / 空 XML 根 | 0 / 0 | 0 / 0 |
| 残留二进制 AXML 魔数（`03 00 08 00`） | 0 | 0 |
| ZIP 有而落盘缺失 | 0（恢复后） | 0 |
| 落盘多余条目 | 0 | 0 |

恢复后口径：A 实际解码成功 607（二进制 AXML 600 + B 侧恢复 7），明文复制 5，未恢复失败 0；对应 `stats.json` 的 `recovered_from_B=7`、`still_failed=0`、`decoded_ok=607`。

### 2. 损坏条目诊断与恢复（A 侧 7 条）

源 APK：`vivo_full_reverse/02_bluetooth_stack/raw/Bluetooth.apk`（14,042,879 bytes）。中央目录中 7 条记录的 `file_size / compress_size / CRC32` 完整，但本地 ZIP 侧已损坏：

- `originui_vtoolbar_icon_shop_cart_rom13_5.xml`：本地文件头存在（offset 13871060，名称匹配），但 deflate 流损坏（`invalid distance too far back`），载荷无法解压；
- 其余 6 条：中央目录 `header_offset` 指向的位置不是 `PK\x03\x04`（本地文件头被覆盖/缺失），偏移处为压缩载荷或随机字节，本地头无法定位。

APK 内未发现可用完整副本：12.7MB 附近的条目名命中来自二进制 XML/ARSC 字符串池拼接，不是第二个 ZIP；11.54MB 处的 `PK\x05\x06` 为压缩数据内巧合字节（其记录的中央目录偏移指向 1.19GB，非法）。

恢复来源：B APK（`Bluetooth@CP2A.260605.016/Bluetooth.apk`）同名条目。恢复前逐条校验：

1. A/B 中央目录 `file_size`、`compress_size`、`CRC32` 完全一致（解压后字节必然相同）；
2. B 条目解压后 CRC32 与记录值一致；
3. B 解码明文经 `lxml.etree` 解析通过；
4. 旁证：两版 605 个共同已解码条目明文逐字节相同（SHA1 一致）。

| 条目 | A header_offset | 本地头状态 | A 记录 size / comp / CRC32 | 恢复结果 |
|---|---|---|---|---|
| `res/drawable/originui_vtoolbar_icon_shop_cart_rom13_5.xml` | 13871060 | 存在，流损坏 | 4580 / 1762 / d1748ea3 | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_sort_rom13_5.xml` | 13872925 | 缺失（非 PK 头） | 1420 / 678 / 9bcd1036 | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_timer_rom13_5.xml` | 13873701 | 缺失（非 PK 头） | 1628 / 768 / 63543c98 | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_traffic_switch_rom13_5.xml` | 13874568 | 缺失（非 PK 头） | 1340 / 642 / 07e9acfd | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_unlock_rom13_5.xml` | 13875318 | 缺失（非 PK 头） | 1272 / 658 / 9d6554e7 | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_video_rom13_5.xml` | 13876076 | 缺失（非 PK 头） | 1108 / 557 / 58ced550 | 已从 B 恢复并校验 |
| `res/drawable/originui_vtoolbar_icon_voice_rom13_5.xml` | 13876732 | 缺失（非 PK 头） | 1660 / 772 / e756ed5b | 已从 B 恢复并校验 |

逐条证据（B 侧原始流 SHA1、解码明文 SHA1、偏移处头字节）见 `recovery_manifest.json`；脚本原始失败记录保留在 `failures.txt`（已标注 RECOVERED）。

### 3. A / B 条目集合与失败集合对比

- 条目集合：两侧均为 612 条，完全相同（交集 612，仅 A 有 0，仅 B 有 0）。
- 失败集合：B 无失败；A 原始 7 条 ZIP 层损坏，经 B 侧校验恢复 7 条，残留未恢复失败 0。
- 解码文本：605 个共同条目明文逐字节一致；7 条恢复条目与 B 侧明文 SHA1 一致。
- 资源引用：两侧 `refs_resolved=1423`、`refs_unresolved=11`，未解析引用情况一致。

### 4. 已知边界

- 恢复条目以 B 同名条目为准；A 侧原始压缩流在 APK 内已不可读，无法从 A 字节本身还原，恢复依据为中央目录 CRC32/大小匹配 + B 侧 CRC 校验。
- 11 个未能解析的资源引用保留为 `@0x........` 形式（ARSC 未覆盖对应 id）。
- 源 APK 未做任何修改。
