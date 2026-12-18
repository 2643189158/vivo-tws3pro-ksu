# 02 · LC3 / LE Audio 落地脚本

| 文件 | 作用 | 用法 |
|---|---|---|
| `lc3_155_inject.sh` | 向 `audio_set_configurations_qcom.json` / `audio_set_scenarios_qcom.json` 注入 LC3 48k/10ms/155oct（124 kbps）或 48k/7.5ms 档，bind-mount 生效，可回退 | `lc3_155_inject.sh status｜155｜75｜stock` |
| `pac_check.awk` | 解析 `dumpsys bluetooth_manager` 的 PACS，确认耳机 Sink PAC 接受 155/75 octets | `dumpsys bluetooth_manager \| awk -v bytes=155 -f pac_check.awk; echo $?` |
| `route_check.awk` | 解析 ASCS/ISO 播放态：是否真的 LEA 出声、octets/interval/presentation delay | `dumpsys bluetooth_manager \| awk -f route_check.awk` |
| `servicele_merge.awk` | 给 `bt_config.conf` 的耳机段补 `ServiceLe`（1844/1846/184e/1850） | 见文件头注释 |
| `discover.awk` / `devices.awk` | 设备/能力发现辅助 | 同上 |

## LC3 参数速查

- 48k / 10ms / 100 octets = 80 kbps（stock 已有）
- 48k / 10ms / 155 octets = 124 kbps（本脚本 `155`）
- 48k / 7.5ms / 75 octets = 80 kbps（本脚本 `75`）
- 48k / 7.5ms / 155 octets = 165 kbps

LTV 编码：type1 采样率=`[8]`(48k)、type2 帧长=`[1]`(10ms) 或 `[0]`(7.5ms)、type4 octets=`[155,0]`、type5 blocks=`[1]`；`ase_cnt=2`、`ase_channel_cnt=1`、`codec_id={coding_format:6, vendor_company_id:0, vendor_codec_id:0}`。

注入后需 `bluetooth_manager disable → enable` 并让耳机重新进入 LEA（手动开关 ON）。回退执行 `lc3_155_inject.sh stock`。