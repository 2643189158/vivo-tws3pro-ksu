# vivoTwsApp — 二进制 XML 解码结果

- 源 APK: `原始取证\vivo_full_reverse\01_vivo_tws_app\raw\vivoTwsApp.apk` (87682344 bytes)
- 解码器: `vivo_full_reverse/06_tools/decode_apk_xml.py` (androguard 4.1.4 AXMLPrinter + 自研 ARSC 名称映射)
- 资源名表: parsed (17157 ids)

## 统计

| 指标 | 数值 |
|---|---|
| .xml 条目总数 (res/** + AndroidManifest.xml) | 3474 |
| 二进制 AXML 解码成功 | 3460 |
| 明文/非 AXML 原样复制 | 14 |
| 失败 | 0 |
| 资源引用替换成功 (@type/name) | 13078 |
| 未能解析的引用 (保留 @0x...) | 66 |

## 按顶层目录分布

| 目录 | 总数 | 解码成功 | 明文复制 | 失败 |
|---|---|---|---|---|
| . | 1 | 1 | 0 | 0 |
| color | 181 | 181 | 0 | 0 |
| color-night-v8 | 3 | 3 | 0 | 0 |
| color-v19 | 1 | 1 | 0 | 0 |
| color-v23 | 9 | 9 | 0 | 0 |
| res | 3279 | 3265 | 14 | 0 |

## 失败清单

无。

## 独立校验备注

- 对账：ZIP 内 `res/**/*.xml` + `AndroidManifest.xml` 条目 3474 条，与 `stats.json` 的 `total=3474` 一致；`binary_ok 3460 + text_copied 14 + failed 0 = 3474`。
- 落盘对账：输出目录内 `.xml` 文件 3474 个，与 total 相等（无缺失、无多余）；lxml.etree 逐个解析全部通过（0 失败、0 空文件）；首字节均非 AXML 魔数 `03 00 08 00`。
- 大小写冲突处理：APK 内有 108 组（共 220 条）仅大小写不同的资源路径（如 `res/-tN.xml` 与 `res/-tn.xml`）。NTFS 默认大小写不敏感会导致后写覆盖先写；本输出目录已通过 `fsutil file setCaseSensitiveInfo <目录> enable` 开启目录级大小写敏感（含全部 5 个子目录），两组变体均独立落盘且解析通过。
- 未解析引用：66 处全部为 `@0x00000000`（空资源 id，分布在 49 个文件），属原 AXML 中的 null 引用，非解码失败，ARSC 名称表中无对应条目可映射；其余 13078 处引用已解析为 `@type/name`。
- 抽查样本：`AndroidManifest.xml`（包名 `com.android.vivo.tws.vivotws`，versionName 9.2.41.6）、`res/gKb.xml`（RelativeLayout 布局，含 `@layout/bbktoolbar`、`@id/toolbar` 等解析后引用）、`res/color/abc_background_cache_hint_selector_material_dark.xml`（color selector）、`res/3sj.xml`（明文 shrink-keep 规则，原样复制）、`res/X5m.xml`（PreferenceScreen），均为可读明文 XML。
