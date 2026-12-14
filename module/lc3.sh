#!/system/bin/sh
set -eu
umask 077
A=/data/adb/vivotws_ksu
D=$A/lc3
B=/system/etc/bluetooth/le_audio
C=audio_set_configurations_qcom.json
S=audio_set_scenarios_qcom.json
mkdir -p "$D"
cd "$D"
sum(){ sha256sum "$1"|cut -d' ' -f1; }
mounted(){ awk -v t="$B/$1" '$5==t{found=1}END{exit !found}' /proc/self/mountinfo; }
own(){ [ -f "$1" ] && [ "$(stat -c %d:%i "$1")" = "$(stat -c %d:%i "$B/$1")" ]; }
revert(){
 for f in "$S" "$C"; do
  if mounted "$f" && own "$f"; then umount "$B/$f" || return 1; fi
 done
}
case "$1" in
 status)
  selected=normal
  if own "$C" && own "$S";then
    case "$(cat choice 2>/dev/null || true)" in 155) selected=high;;75) selected=low;;*) selected=unknown;;esac
  elif own "$C" || own "$S";then selected=unknown;fi
  echo "choice|media|$selected"
  if own "$C" && own "$S"; then echo "info|LC3 配置|$(case "$(cat choice)" in 155) echo "10 ms · 124 kbps 优先";;75) echo "7.5 ms 优先";;esac) · 以协商为准"; elif own "$C" || own "$S"; then echo 'bad|LC3 配置|挂载不完整，请恢复默认'; else echo 'info|LC3 配置|系统默认'; fi;exit;;
 155|75|stock) ;;
 *) exit 2;;
esac
[ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ] || { echo '挂载命名空间不一致' >&2;exit 3; }
if [ "$1" != stock ]; then
 if own "$C" && own "$S" && [ "$(cat choice)" = "$1" ]; then exit 0; fi
 dumpsys bluetooth_manager | awk -v bytes="$1" -f "$A/pac.awk" || { echo '请先连接 LE 耳机，未确认当前设备支持此档位' >&2;exit 9; }
fi
revert
[ "$1" != stock ] || exit 0
for f in "$C" "$S";do if mounted "$f";then echo '其他模块已挂载配置' >&2;exit 5;fi;done
[ "$(sum "$B/$C")" = c41e1581df03fd345a4e8ec42f742e9bbea4816cb38398d39d532a60f63fcf40 ] &&
[ "$(sum "$B/$S")" = 57adad0b5c7235f545ded52a9d25ce0e24b5342940d237a18b28d354d3d084ed ] || { echo '蓝牙配置版本不匹配' >&2;exit 6; }
name=Two-OneChan-SnkAse-Lc3_48_6
cfg=${name}_High_Reliability
if [ "$1" = 75 ]; then
 cfg=Two-OneChan-SnkAse-Lc3_48_1_Low_Latency
 cat "$B/$C" > "$C"
else
awk -v name="$name" -v cfg="$cfg" '
{print}
/^  "configurations":/ {print "    {\"name\":\"" cfg "\",\"codec_config_name\":\"" name "\",\"qos_config_name\":[\"QoS_Config_High_Reliability\"]},"}
/^  "codec_configurations":/ {print "    {\"name\":\"" name "\",\"subconfigurations\":[{\"ase_cnt\":2,\"direction\":\"SINK\",\"ase_channel_cnt\":1,\"codec_id\":{\"coding_format\":6,\"vendor_company_id\":0,\"vendor_codec_id\":0},\"codec_configuration\":[{\"name\":\"sampling_frequency\",\"type\":1,\"compound_value\":{\"value\":[8]}},{\"name\":\"frame_duration\",\"type\":2,\"compound_value\":{\"value\":[1]}},{\"name\":\"octets_per_codec_frame\",\"type\":4,\"compound_value\":{\"value\":[155,0]}},{\"name\":\"codec_frame_blocks_per_sdu\",\"type\":5,\"compound_value\":{\"value\":[1]}}]}]},"}' "$B/$C" > "$C"
[ "$(grep -c "$name" "$C")" = 2 ] || exit 7
fi
awk -v cfg="$cfg" '{print} /"name": "Media"/{m=1} m && /"configurations":/{print "                \"" cfg "\",";m=0}' "$B/$S" > "$S"
[ "$(grep -c "$cfg" "$S")" -ge 1 ] || exit 7
echo "$1" >choice
trap 'revert' EXIT
for f in "$C" "$S";do
 chmod 644 "$f"
 chcon u:object_r:system_file:s0 "$f"
 mount --bind "$D/$f" "$B/$f"
 own "$f" || exit 8
done
trap - EXIT
