#!/system/bin/sh
umask 077
A=/data/adb/vivotws_ksu
ase_target(){
 local file="$1" addr
 [ "$(getprop ro.build.display.id)" = 'PJZ110_17.0.1.202(CN01)' ] || return 1
 [ -f "$file" ] && [ ! -L "$file" ] || return 1
 addr=$(awk -f "$A/eligible.awk" "$file") || return 1
 [ "${#addr}" = 17 ] && echo "$addr"|grep -Eq '^([0-9A-F]{2}:){5}[0-9A-F]{2}$' || return 1
 awk -v a="$addr" '
 /^\[/{matchdev=(toupper($0)=="[" a "]"); n+=matchdev}
 matchdev && /^Name = vivo TWS 3 Pro$/{name++}
 matchdev && /^LinkKey = ./{br++}
 matchdev && /^LE_KEY_PENC = ./{le++}
 matchdev && /^GattServerSupportedFeatures = /{count++; if($0=="GattServerSupportedFeatures = 1")flag++}
 END{if(n==1 && name==1 && br==1 && le==1 && count==1 && flag==1)print a;else exit 1}' "$file"
}
ase_repair(){
 set -eu
 cfg=/data/misc/bluedroid/bt_config.conf
 target=$(ase_target "$cfg") || { echo '设备或缓存已变化，未操作' >&2;exit 1; }
 pidof com.android.bluetooth >/dev/null || exit 1
 lock="$A/.ase-lock"
 mkdir -m 700 "$lock" || exit 1
 restart=0
 trap 'if [ "$restart" = 1 ];then cmd bluetooth_manager enable >/dev/null || echo "请手动开启蓝牙" >&2;fi; rmdir "$lock"' EXIT
 trap 'exit 1' HUP INT TERM
 backup=$(mktemp -d "$A/ase-backup.XXXXXX")
 cp "$cfg" "$backup/before"
 cmp -s "$cfg" "$backup/before"
 restart=1
 cmd bluetooth_manager disable >/dev/null
 timeout 15 cmd bluetooth_manager wait-for-state:STATE_OFF >/dev/null
 for i in $(seq 1 30);do pidof com.android.bluetooth >/dev/null || break;sleep .3;done
 if pidof com.android.bluetooth >/dev/null;then exit 1;fi
 cp "$cfg" "$backup/stopped"
 [ "$(ase_target "$backup/stopped")" = "$target" ] || exit 1
 awk -v a="$target" '/^\[/{dev=(toupper($0)=="[" a "]")} !(dev && /^GattServerSupportedFeatures = 1$/)' "$backup/stopped" >"$backup/candidate"
 [ "$(wc -c < "$backup/stopped")" -eq "$(($(wc -c < "$backup/candidate")+32))" ] || exit 1
 tmp=$(mktemp "$cfg.tws.XXXXXX")
 cat "$backup/candidate" >"$tmp"
 chown bluetooth:bluetooth "$tmp"
 chmod 660 "$tmp"
 restorecon "$tmp"
 cmp -s "$tmp" "$backup/candidate"
 cmp -s "$cfg" "$backup/stopped"
 if pidof com.android.bluetooth >/dev/null;then exit 1;fi
 mv -f "$tmp" "$cfg"
 cmd bluetooth_manager enable >/dev/null
 restart=0
 timeout 15 cmd bluetooth_manager wait-for-state:STATE_ON >/dev/null
 echo '已清理该耳机的能力缓存并重新开启蓝牙，请回连后再选 LC3'
}
if [ "$1" = ase_repair ];then ase_repair;exit 0;fi
case "${1:-}" in
 prepare|reconnect|mark_left|mark_right|mark_both|capture53)
  printf '%s\n' '该入口已移除，未执行任何操作' >&2
  exit 64;;
esac
# Only a bounded status snapshot is visible to the WebView, never the trace.
# Session descriptor is identity, not a bitrate. The monitor publishes it
# privately and atomically; only the known same device may schedule DSP.
paired_adaptive_identity(){
 local cfg="/data/misc/bluedroid/bt_config.conf"
 [ -r "$cfg" ] || return 1
 awk -v wanted="$1" '
 function flush(){if(key&&substr(addr,13,5)==suffix){same++;if(addr==target&&bredr)exact++}}
 BEGIN{target=tolower(wanted);suffix=substr(target,13,5)}
 /^\[/{flush();addr=tolower(substr($0,2,length($0)-2));key=(addr~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/);bredr=0;next}
 /^LinkKey = /{bredr=1}
 END{flush();exit !(same==1&&exact==1)}
 ' "$cfg"
}
adaptive_descriptor(){
 local addr bp proc hz gen born seen extra ts target key
 [ -s "$A/adaptive.session" ] && [ ! -L "$A/adaptive.session" ] || return 1
 read -r addr bp proc hz gen born seen extra < "$A/adaptive.session" || return 1
 [ -z "$extra" ] || return 1
 case "$bp:$proc:$born:$seen" in *[!0-9:]*|:*|*::*|*:) return 1;;esac
 case "$hz" in 44100|48000|96000);;*) return 1;;esac
 case "$gen" in ''|*[!0-9.]*|.*|*..*|*.) return 1;;esac
 [ "$proc" = "$(awk '{print $22}' "/proc/$bp/stat" 2>/dev/null)" ] || return 1
 ts=$(date +%s)
 [ "$born" -le "$seen" ] && [ "$seen" -le "$ts" ] && [ $((ts-seen)) -le 6 ] || return 1
 read -r target < /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null || return 1
 [ "$target" = "$addr" ] || return 1
 key=$(printf '%s' "$addr" | cut -c13-17 | tr A-F a-f)
 printf '%s aptxadaptive %s %s %s\n' "$key" "$hz" "$gen" "$born"
}
adaptive_track(){
 local key codec hz gen born rotate
 read -r key codec hz gen born rotate <<EOF
$1
EOF
 [ "$codec" = aptxadaptive ] && [ -z "$rotate" ] || return 1
 printf 'BR-%s-%s-%s\n' "$key" "$hz" "$gen"
}
media_session(){
 local addr key path
 addr=$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null) || return
 echo "$addr" | grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$' || return
 key=$(echo "$addr"|cut -c13-17|tr A-F a-f)
 path=$(awk -v k="$key" '$1=="path"{cnt++;if($2==k&&$6=="busy")mode=$5}
  $1=="live"&&$2==k&&$6>=1&&$6<=2&&$3>0&&$3<=400&&($4==7500||$4==10000){oct=$3;it=$4;streams=$6;live++}
  END{if(cnt==1&&mode=="LC3"&&live==1)print "LE-"k"-"oct"-"it"-"streams;else if(cnt==1&&mode=="A2DP")print "BR"}' "$stable_timing" 2>/dev/null)
 case "$path" in
   BR) adaptive_track "$(adaptive_descriptor)";;
  LE-*) echo "$path";;
 esac
}
ui_read(){
 [ -s "$A/status.web" ] || return 0
 {
 IFS='|' read -r mark ts sid || return 0
 case "$ts" in ''|*[!0-9]*) return 0;;esac
 t=$(date +%s)
 [ "$t" -ge "$ts" ] && [ $((t-ts)) -lt 20 ] || return 0
 case "$sid" in
  BR-*) if [ "$(adaptive_track "$(adaptive_descriptor)")" != "$sid" ];then
    awk -F'|' '$1=="accepted"||$2=="系统 A2DP"||$2=="codec"||$1=="rate" || ($1=="source"&&$2~/^(rate|rateEpoch|rateTtl|losslessFrames)$/) || $2=="下行码率" || $2=="aptX Lossless"{next} {print}'
    echo 'rate|unknown|--'
    echo 'source|rate|媒体会话已变化，等待新采样'
    return 0
   fi;;
 esac
 case "$sid" in
 LE-*) if [ "$(media_session)" != "$sid" ];then
    awk -F'|' '$1=="rate"||$2=="rate"||$2=="codec"||$2=="下行码率"||$2=="SDU"{next}{print}'
    echo 'rate|unknown|--';echo 'source|rate|等待当前 LE 输出';return 0
   fi;;
 esac
 trim=0
 case "$sid" in
 BR-*) if [ -s /dev/.vivotws-rate ];then
   {
    IFS='|' read -r kind when live
    if [ "$kind" = mode6 ] && [ "$live" = "$sid" ];then
      data=$(awk -F'|' -v t="$(date +%s%3N)" '{s=s $0 ORS} $1=="rate"&&$2=="encoder"{enc=1} $2=="rateEpoch"{age=t-$3;ok=age>=0&&age<(enc?150:300)} END{if(ok)printf "%s",s}')
      if [ -n "$data" ];then trim=1;echo "$data";fi
    fi
   } </dev/.vivotws-rate
 fi;;
 esac
 if [ "$trim" = 1 ];then
  # Only the fresh batch owns the card. No duplicate rate/age/ratio, no
  # contradictory unknown-rate fallback in the same reply.
  awk -F'|' '$1=="rate" || ($1=="source"&&$2~/^(rate|rateEpoch|rateTtl|losslessFrames)$/) || $2=="下行码率" || $2=="aptX Lossless"{next} {print}'
 else cat;fi
 } < "$A/status.web"
}
case "$1" in status_cache|refresh_live)
 stable_timing=/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/timing;;
esac
if [ "$1" = refresh_live ];then
 if mkdir /dev/.vivotws-refresh 2>/dev/null;then
  nohup sh -c 'trap "rmdir /dev/.vivotws-refresh" EXIT; timeout 12 sh /data/adb/modules/vivotws_ksu/diagnostics.sh status_live' </dev/null >/dev/null 2>&1 &
 fi
 ui_read;exit 0
fi
if [ "$1" = status_cache ];then ui_read;exit 0;fi

M=/data/adb/modules/vivotws_ksu
[ -d "$M" ] || M=/data/adb/modules_update/vivotws_ksu
[ -d "$M" ] || exit 2
D="$M/logs"
S="$D/saved"
mkdir -p "$D" || exit 3
chmod 700 "$D"
now=$(date +%s)
# monitor.sh streams a many-line report into timing.tmp, then publishes timing
# with rename(2). Never race the truncate/write gap. A stale or missing monitor
# cannot be used to carry peer data into the next playback session.
stable_timing=/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/timing
case "$1" in
 status|status_live|dsp_sample|media_*|shared_read )
  mtime=$(stat -c %Y "$stable_timing" 2>/dev/null || echo 0)
  if [ ! -f "$stable_timing" ] || [ -L "$stable_timing" ] || [ "$mtime" -gt "$now" ] || [ $((now-mtime)) -gt 22 ];then
   stable_timing=/dev/null
  fi;;
esac
hour=$((now/3600))
file="$D/$hour.log"
# Backward compatible: absence is default ON, only user OFF is durable.
# A full archive remains suspended separately until explicitly re-enabled.
saving(){ [ ! -f "$D/save.off" ] && [ ! -f "$D/full" ]; }
mask(){ sed -E 's/([0-9a-fA-F]{2}:){4}([0-9a-fA-F]{2}:[0-9a-fA-F]{2})/XX:XX:XX:XX:\2/g'; }
prune(){
 for f in "$D"/[0-9]*.log; do
  [ -f "$f" ] || continue
  n=$(basename "$f" .log)
  case "$n" in *[!0-9]*) continue;; esac
  if [ "$n" -le $((hour-12)) ] || [ "$n" -gt "$hour" ]; then rm -f "$f"; fi
 done
}
gatt(){
 cfg=/data/misc/bluedroid/bt_config.conf
 [ -r "$cfg" ] || return 0
 awk '/^\[/{addr=tolower($0);gsub(/[^a-f0-9]/,"",addr)}
  /^Name = / && tolower($0)~/^name = (vivo|iqoo)/ && length(addr)==12{print addr}' "$cfg" |
 while read -r addr; do
  f=/data/misc/bluetooth/gatt_cache_$addr
  [ -r "$f" ] || continue
  data=$(head -c 65536 "$f" |od -An -tx1 -v |tr -d ' \n')
  suffix=$(echo "$addr" |cut -c9-12)
  case "$data" in
   *0000185000001000800000805f9b34fb*0000184e00001000800000805f9b34fb*|*0000184e00001000800000805f9b34fb*0000185000001000800000805f9b34fb*)
    echo "ok|GATT · $suffix|已发现 PACS 和 ASCS"
    case "$data" in *0000184600001000800000805f9b34fb*) echo "ok|协调集 · $suffix|发现 CSIS";;
    *) if [ -s "$A/case.pid" ] && [ "$(cat "$A/case.pid")" = "$(pidof com.android.bluetooth)" ]; then echo "info|协调集 · $suffix|未发现 CSIS · 关盒保护已开启";else echo "warn|协调集 · $suffix|未发现 CSIS，断开有丢配对风险";fi;; esac;;
   *) echo "info|GATT · $suffix|无法确认 PACS 和 ASCS";;
  esac
 done
}
snap(){
 gatt
 echo "=== $(date '+%F %T') $(getprop ro.product.model) $(getprop ro.build.version.oplusrom) sdk=$(getprop ro.build.version.sdk) $(getprop ro.product.cpu.abi) ==="
 grep '^version=' "$M/module.prop"
 getprop | grep -iE '^\[(bluetooth.profile.(bap|csip|vcp)|[^]]*(leaudio|le_audio|aptxadaptive|bt.lea\.))'
 for pkg in com.oplus.wirelesssettings com.oplus.melody com.android.bluetooth com.android.vivo.tws.vivotws com.Fusion.Btremix; do
  echo "$pkg pid=$(pidof "$pkg") $(dumpsys package "$pkg" |grep versionName |head -1)"
 done
 dumpsys bluetooth_manager 2>&1 | grep -iE '^  State:|^Profile:|^  mActiveDevice:|Dual mode audio:|mA2dpConnectedDeviceNum:|mLeAudioConnectedDeviceNum:|ACL BR/EDR:.*(vivo|iqoo)|^  === A2dpStateMachine|^    mIsPlaying:|transmission bitrate .*kbps|^    mCodecConfig:|Group \(gID\):|Current state: [A-Z_]+ \(0x|Configuration context type:|Stream config:|== CISes|true +sink +[0-9]|Device \[.*GETTING_READY|Group sink available contexts:|SDU Interval:|Presentation delay for playback|Current Codec ID:|currentlyActiveGroupId|^    mActiveAudioOutDevice|mActiveAudioInDevice|mGroupDescriptors|mDeviceDescriptors|^  Profile: (LeAudio|Csip)|LeAudioCodecConfig|^    mCodecStatus|^    mConnectionPolicy|^    mActiveDevice|^    mGroupId|permission denial|dump timeout' |cut -c1-800 |head -55
 for f in "$A"/guard/*.result "$A"/guard/*.blocked; do [ -f "$f" ] && echo "$f $(cat "$f")"; done
 echo "=== end ==="
}
collect(){
 last=$(cat "$A/log.cursor" 2>/dev/null)
 case "$last" in ''|*[!0-9]*) last=$((now-30));; esac
 if [ "$last" -gt "$now" ] || [ "$last" -lt $((now-300)) ]; then last=$((now-30)); fi
 {
 for src in "$A/trace"; do
  [ ! -s "$src" ] || awk -v end="$now" -v start="$last" '$1+0>=start && $1+0<end' "$src"
 done | awk '!/ Bluetooth: / || /vcp_controller.cc/' | tail -c 125000
 native=$(ls -t /data/misc/bluetooth/logs/bluetooth_*.log 2>/dev/null |head -1)
 if [ -f "$native" ]; then
  offset=0; old=""
  [ ! -s "$A/native.cursor" ] || read old offset < "$A/native.cursor"
  n=$(stat -c %s "$native")
  if [ "$native" != "$old" ] || [ "$offset" -gt "$n" ] || [ $((n-offset)) -gt 512000 ]; then offset=$((n-512000)); fi
  [ "$offset" -ge 0 ] || offset=0
  coff=0; prior=""
  [ ! -s "$A/codec.cursor" ] || read prior coff < "$A/codec.cursor"
  if [ "$native" != "$prior" ] || [ "$coff" -gt "$n" ];then coff=0;fi
  if [ "$n" -gt "$coff" ];then
    if [ $((n-coff)) -gt 4194304 ];then coff=$((n-4194304));fi
    tail -c +$((coff+1)) "$native" |head -c $((n-coff)) |grep -E 'GetPeerEncoderParameters: peer_address=|ahal_codec_configuration:|codec_config: . codec:|codec_bitrate:|A2DP policy changed:|[Aa]2dp.*STATE_DISCONNECTED' |awk -v ts="$now" '
     /[Aa]2dp.*STATE_DISCONNECTED|A2DP policy changed: 100 -> 0/{result="disconnected";id="";ready=0}
     /GetPeerEncoderParameters: peer_address=/{id=$0;sub(/^.*peer_address=/,"",id);sub(/ .*/,"",id);id=tolower(substr(id,length(id)-4))}
     /ahal_codec_configuration: [{]/{ready=1;name="";next}
     ready && /codec_config: [{] codec:/{
      name=$0;sub(/^.*codec: /,"",name);sub(/ priority:.*/,"",name);name=tolower(name);gsub(/[^a-z0-9]/,"",name)
      hz=$0;sub(/^.*sample_rate: /,"",hz);hz+=0
     }
     ready && /codec_bitrate:/ && name!=""{ready=0; result=id " " name " " hz " " ($2+0) " " ts}
     END{if(result!="")print result}' >"$A/codec.new"
    if [ -s "$A/codec.new" ];then mv -f "$A/codec.new" "$A/codec.live";fi
    echo "$native $n" > "$A/codec.cursor"
  fi
  if [ "$n" -gt "$offset" ]; then
    tail -c +$((offset+1)) "$native" |head -c $((n-offset)) |grep -iE 'vcp_controller.cc.*(OperationMonitorTimeoutFired|SetVolume: group_id|StartQueueOperation: Current operation_id)|OplusLeAudioRemoteDevice|NegativeArraySizeException|btif_storage_migrate_services|btif_storage_load_bonded_leaudio|LE_AUDIO policy|ConnectionPolicy.*LE_AUDIO|Remote does not have LE_AUDIO|ACTION_UUID Intent: device|config: MEDIA|connectionReady: group_id|OnGattDisconnected: .*reason|SetConnectionState: .*GETTING_READY|ConfigureAses: .*activated ASE|SetTargetState: .*STREAMING|Chosen ASE Configuration|CIS established|CIS disconnected|CIS establishment|SetCigParameters|startStream|LE Audio device is in WhiteList|LeAudioStateMachine|LeAudioService.*(fail|error)|btif_dm.*(skip lea|lea uuid|btif_on_gatt_results|btif_dm_create_bond)|bta_gattc_display_cache_server: Service:.*uuid=000018(4e|46|50)|OplusLeAudioPhonePolicyExt|BR coexist not supported|OplusDualModeManagerImpl.*isSupportDualConnection|oplus_bta_dm_should_skip|removeBond without|aptx.*(bitrate|lossless)|[Aa]udio[Hh]al.*(fail|error)' |cut -c1-600 |tail -c 48000
    echo "$native $n" > "$A/native.cursor"
  fi
 fi
 for f in "$A"/inject-*.log; do
  [ -f "$f" ] || continue
  echo "=== $f ==="; tail -c 12000 "$f"; rm -f "$f"
 done
 if [ -s "$A/monitor.log" ]; then tail -c 16000 "$A/monitor.log"; : > "$A/monitor.log"; fi
 if [ ! -f "$A/log.snap" ] || [ $((now-$(stat -c %Y "$A/log.snap"))) -ge 300 ] || ! cmp -s "$A/links.tmp" "$A/log.snap"; then
   snap
   cp "$A/links.tmp" "$A/log.snap"
 fi
 } | mask > "$A/log.batch"
 # Require two distinct timestamps for the same operation in the live stack.
 bp=$(pidof com.android.bluetooth)
 if [ -n "$bp" ] && [ -s "$A/trace" ];then
  awk -v t="$now" -v pid="$bp" '
   $2==pid && $1+0>=t-12 && $1+0<=t+1 && /OperationMonitorTimeoutFired:/ {
    if(/Operation [0-9]+ is taking too long/){
     op=$0;sub(/^.*Operation /,"",op);sub(/ .*/,"",op);stamp=$1;tid=$3;next
    }
    if(op!="" && $3==tid && $1-stamp<0.5 && /:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f],/){
     sub(/,.*/,"");key=tolower(substr($0,length($0)-4));id=pid "-" op
     if(id!=last || key!=prior){first=stamp;prior=key;last=id}
     latest=stamp;op=""
    }
   }
   END{if(latest>=t-5)print prior,last,(latest-first>=2?"stuck":"wait"),int(latest)}' "$A/trace" > "$A/vcp.new"
  if [ -s "$A/vcp.new" ];then mv -f "$A/vcp.new" "$A/vcp.last";fi
 fi
 cat "$A/log.batch" >> "$file" || return 1
 if [ -f "$A/trace" ] && { [ "$(stat -c %s "$A/trace")" -gt 262144 ] || [ $((now-$(stat -c %Y "$A/trace"))) -gt 43190 ]; }; then
   : > "$A/trace"
 fi
 echo "$now" > "$A/log.cursor"
 if saving && mkdir -p "$S"; then
   if [ "$(du -sk "$S" |cut -f1)" -ge 65536 ]; then
    rm -f "$D/save"; touch "$D/full"
   else
    cat "$A/log.batch" >> "$S/$hour.log" || { rm -f "$D/save"; touch "$D/full"; }
   fi
 fi
 rm -f "$A/log.batch"
 if [ "$(stat -c %s "$file")" -gt 1048576 ]; then tail -c 900000 "$file" > "$file.tmp" && mv "$file.tmp" "$file"; fi
 prune
}
# Bind callback samples to the paired target and the current media session.
sample_adaptive(){
 [ "$(getprop ro.product.model)" = PJZ110 ] || return
 ! pidof diag_mdlog diag_socket_log twsrate twsdiag_raw twsdiag_rt >/dev/null || return
  session=$(adaptive_descriptor) || return
  [ "$session" = "$2" ] || return
  track=$(adaptive_track "$session") || return
  [ "$(media_session)" = "$track" ] || return
  # Revalidate the target before starting the bounded callback session.
  target=$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null) || return
  hz=$(printf '%s\n' "$session" | awk '{print $3}')
  active_media(){
   paired_adaptive_identity "$target" || return 1
   dumpsys bluetooth_manager | awk -v target="$target" -v hz="$hz" '
    function peer(v){v=tolower(v);return v==target||v=="xx:xx:xx:xx:" substr(target,13,5)}
    BEGIN{target=tolower(target)}
    /^ *Bonded devices: [0-9]+ *$/{bonded=1;next}
    /^ *Other devices: [0-9]+ *$/{bonded=0;next}
    bonded&&peer(substr($1,1,17))&&substr($1,18,1)=="("&&/\[ACL BR\/EDR:Y LE:[YN]\]/{acl++}
    /^ *Profile:/{bonded=0;keep=($2=="A2dpService");matchdev=0;next}
    keep&&/^  mActiveDevice: /{ok=peer($2);ar++}
    keep&&/^  === A2dpStateMachine/{matchdev=peer($4);if(matchdev)mr++}
    keep&&matchdev&&/^    mConnectionState: STATE_CONNECTED([, ]|$)/{conn++}
    keep&&matchdev&&/^    mIsPlaying: true *$/{play++}
    keep&&matchdev&&/^    mCodecConfig:/{
      c=$0;sub(/^.*codecName:/,"",c);sub(/,.*/,"",c);c=tolower(c);gsub(/[- _]/,"",c)
      sr=$0;sub(/^.*mSampleRate:[^(]*[(]/,"",sr);sub(/[)].*/,"",sr);configs++;adaptive=(c=="aptxadaptive"&&sr==hz)
    }
    /^ *mA2dpConnectedDeviceNum: [0-9]+ *$/{n=$NF;nr++}
    /^ *currentlyActiveGroupId: -?[0-9]+ *$/{g=$NF;ng++}
    /^    mActiveAudioOutDevice: /{la=$2;nl++}
    END{exit !(acl==1&&ar==1&&ok&&mr==1&&conn==1&&play==1&&configs==1&&adaptive&&nr==1&&n==1&&ng==1&&g==-1&&nl==1&&la=="null")}'
  }
  active_media || return
  [ "$(media_session)" = "$track" ] || return
  export LD_LIBRARY_PATH=/system/lib64:/vendor/lib64
  # The WebUI host may be frozen before the 7 s lease ends. Only move
  # this dedicated sampler, never the manager or its other children.
  if grep -q '^0::/apps/' /proc/$$/cgroup; then
    [ "$(id -u)" = 0 ] || return
    echo "$$" > /sys/fs/cgroup/cgroup.procs || return
    grep -qx '0::/' /proc/$$/cgroup || return
  fi
  exec "$M/payload/twsrate" "$M/payload/audio.cfg" "$track"
}
# Read only the bonded target's numeric fields. XML mtime is cache age.
# Existing paired-media status only. No packet bytes, MAC or peer names cross to UI.
ear_dir=/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu
ear_context(){
 [ -d "$ear_dir" ] && [ -f "$ear_dir/case-auto" ] && [ ! -L "$ear_dir/case-auto" ] || return 1
 ear_addr=$(cat "$ear_dir/case-auto") || return 1
 echo "$ear_addr"|grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$' || return 1
 [ "$ear_addr" = "$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null)" ] || return 1
 ear_key=$(echo "$ear_addr" | cut -c13-17 | tr A-F a-f)
 [ "$(grep -c '^path ' "$stable_timing")" = 1 ] && grep -Eq "^path $ear_key BR (LE|-) (A2DP|LC3) busy$" "$stable_timing" || return 1
}
ear_plan(){
 ear_context || return 1
 [ -f "$ear_dir/earbuds.read" ] && [ ! -L "$ear_dir/earbuds.read" ] || return 1
 awk -v id="$ear_addr" -v now="$(date +%s)" 'NR==1&&$1=="peer"&&$2==id&&$3~/^[0-9]+$/&&now>=$3&&now-$3<45{same=1}
  $1=="fw"&&NF==4&&($2>0||$3>0){supported=1}
  END{exit !(supported&&same)}' "$ear_dir/earbuds.read" || return 1
 # The selectable mask is a bitfield; only a set LSB supports the 44.1 family.
 awk -v k="$ear_key" '$1=="cap"&&$2==k&&tolower($5)~/^aptx[-_]?adaptive$/&&tolower($4)~/[13579bdf]$/{ok=1}END{exit !ok}' "$stable_timing"
}
bridge_read(){
 local d=/data/user/0/com.oplus.melody/cache/vivotws-ksu q last
 [ -d "$d" ] && [ ! -L "$d" ] || return
 q="$d/bridge-query"
 last=$(stat -c %Y "$q" 2>/dev/null || echo 0)
 if [ "$1" = status_live ] && [ $((now-last)) -ge 15 ] && pidof com.Fusion.Btremix >/dev/null;then
  (umask 077;echo "$ear_addr" >"$q.$$" && chown "$(stat -c %u:%g "$d")" "$q.$$" && restorecon "$q.$$" >/dev/null 2>&1 && mv -f "$q.$$" "$q") || return
  if [ ! -s "$d/bridge.read" ] || [ $((now-$(stat -c %Y "$d/bridge.read"))) -gt 22 ];then
   nohup sh "$M/diagnostics.sh" bridge_wake </dev/null >/dev/null 2>&1 &
  fi
 fi
 [ -f "$d/bridge.read" ] && [ ! -L "$d/bridge.read" ] || return
 awk -v id="$ear_addr" -v now="$(date +%s)" '
 NR==1{if($1!="peer"||$2!=id||$3!~/^[0-9]+$/||now<$3||now-$3>45||$4!~/^(Ready|RefreshingState)$/)exit
   print "info|共享控制通道|BtRemix · 已接入";next}
 $2~/^[0-9]+$/&&$3~/^(READ|NOTIFICATION)$/&&$4=="FRESH"&&now>=$2{
   age=now-$2;v=substr($0,index($0,"FRESH ")+6)
   if(age>86400||v~/[|]/||v=="耳机未返回状态")next
   if($1=="extra.codec"){if(age<25)print "earbud|codec|协议桥 · "v;next}
   if($1~/^battery\./){if(v!~/^[0-9]+$/||v+0>100)next;v=v"%"}
   if($1=="ancMode")v=(v=="off"?"关闭":v=="anc"?"降噪":v=="transparency"?"通透":v)
   if($1~/^(battery\.(left|right|case)|ancMode|gesture\.(left|right|hold)|extra\.(lowlatency|antiwind|wearmonitor))$/)
    print "shared|"$1"|" v (age>=60?" · "int(age/60)" 分钟前":" · "age" 秒前")
 }' "$d/bridge.read"
}
web_media(){
 local id tmp n
 ear_context || { echo "请先连接耳机";return 1; }
 if [ "$1" = list ];then
  local fast
  fast=$(awk -v k="$ear_key" '
   $2==k&&$1=="path"{mode=$5}
   $2==k&&$1=="classic-codec"{cur=$3}
   $2==k&&$1=="le-profile"{le=1}
   $2==k&&$1=="cap"{v=tolower($5);gsub(/[- _]/,"",v);if(v=="aptxadaptive")v="adaptive";a[v]=1}
   END{if(mode=="LC3")cur="le"
    if((le||mode=="LC3")&&a["sbc"]&&(cur=="le"||a[cur]))print "protocol|"cur"|le"(a["adaptive"]?",adaptive":"")(a["aac"]?",aac":"")",sbc"}' "$stable_timing")
  if [ -n "$fast" ];then echo "$fast";return;fi
 else
  if ! pidof com.oplus.wirelesssettings >/dev/null;then
   timeout 4 content gettype --uri content://com.oplus.wirelesssettings.androidx-startup/ >/dev/null 2>&1
   sleep .6
  fi
  am unfreeze com.oplus.wirelesssettings >/dev/null 2>&1
 fi
 id=$(date +%s%3N)
 tmp="$ear_dir/.media.$$"
 echo "$id $ear_addr $1" >"$tmp" && chown "$(stat -c %u:%g "$ear_dir")" "$tmp" && restorecon "$tmp" >/dev/null 2>&1 && mv -f "$tmp" "$ear_dir/media-request" || return 1
 n=0
 while [ "$n" -lt 35 ];do
  if [ -f "$ear_dir/media-response" ] && [ ! -L "$ear_dir/media-response" ];then
   read -r token peer active opts msg < "$ear_dir/media-response"
   if [ "$token" = "$id" ] && [ "$peer" = "$ear_addr" ];then
    if [ "$1" = list ];then echo "protocol|$active|$opts";else echo "$msg";fi
    return
   fi
  fi
  sleep .06;n=$((n+1))
 done
 echo "设置服务未响应，请稍后重试";return 1
}

ear_snapshot(){
 local ask last f
 ear_context || { echo 'info|耳机回读|等待单一已配对经典蓝牙链路'; return; }
 f="$ear_dir/earbuds.read"
 peer_control=0
 if grep -Fqx "control $ear_key" "$stable_timing";then
  peer_control=1
  bridge_read "$1"
  echo 'info|耳机控制通道|复用已有连接，不另开通道'
 else
  ef="$ear_dir/earbuds.err"
  if [ -f "$ef" ] && [ ! -L "$ef" ];then
   awk -v id="$ear_addr" -v now="$now" '
    NR==1{same=$1=="peer"&&$2==id&&$3~/^[0-9]+$/&&now>=$3&&now-$3<145}
    same&&$1=="unavailable"&&$2==1{print "warn|耳机回读|控制通道未建立，等待下一次低频重试"}
    same&&$1=="interrupted"&&$2==1{print "warn|耳机回读|控制通道读取中断，保留未过期的有效回执"}' "$ef"
  fi
 fi
 if [ "$1" = status_live ] && [ "$peer_control" = 0 ] && [ "$ear_addr" != A4:90:CE:1D:CD:AF ];then
  last=$(stat -c %Y "$ear_dir/earbuds-query" 2>/dev/null || echo 0)
  wait_s=12
  # On a failed socket, back off for this same target rather than opening
  # it repeatedly. Do not suppress discovery of another newly paired target.
  if [ -f "$f" ] && [ ! -L "$f" ] && awk -v id="$ear_addr" 'NR==1{same=($1=="peer"&&$2==id)}same&&$1=="unavailable"&&$2==1{bad=1}END{exit !bad}' "$f";then wait_s=45;fi
  if [ $((now-last)) -ge "$wait_s" ] || [ "$last" -gt "$now" ];then
   ask="$ear_dir/.earbuds-query.$$"
   [ ! -e "$ask" ] && [ ! -L "$ask" ] && touch "$ask" && mv -f "$ask" "$ear_dir/earbuds-query"
  fi
 fi
 [ -f "$f" ] && [ ! -L "$f" ] || { echo 'info|耳机回读|等待耳机回应，未用手机编码代替'; return; }
 if ear_plan; then
  if [ -f "$ear_dir/adaptive-441" ];then echo 'info|Adaptive 协商|已选 44.1 kHz 优先 · 无损以顶部帧比为准';fi
 fi
 awk -v id="$ear_addr" -v now="$(date +%s)" '
 function item(k,v){print "earbud|"k"|"v}
 NR==1{if($1!="peer"||$2!=id||NF!=3||$3!~/^[0-9]+$/)exit
  age=now-$3
  if(age<0||age>=25)exit
  active=1;next}
 active&&$1=="fw"&&NF==4{
  model=1;ok++;next}
 $1=="unavailable"&&$2==1{unavailable=1;next}
 !model{next}
 $1=="wear"&&$2~/^[01]$/&&$3~/^[01]$/{item("wearLeft",$2);item("wearRight",$3);ok++;next}
 $1=="fit"&&NF==4&&$2~/^[023]$/{
  if($2==2&&$3~/^[01]$/&&$4~/^[01]$/)item("fit","左耳"($3?"请调整":"良好")" · 右耳"($4?"请调整":"良好"))
  else item("fit","没有已完成的结果")
  ok++;next}
 $1=="battery"&&NF==4{
  if($2~/^[0-9]+$/&&$2<=100)item("batteryLeft",$2"%")
  if($3~/^[0-9]+$/&&$3<=100)item("batteryRight",$3"%")
  if($4~/^[0-9]+$/&&$4<=100)item("batteryCase",$4"%")
  ok++;next}
 $1=="dual"&&$2~/^[01]$/{item("dual",$2);ok++;next}
 $1=="peers"&&$2~/^[0-9]+,[0-9]+,[0-9]+$/{split($2,n,",");if(n[1]<=n[3]&&n[2]<=n[1]){item("peers","已连接 "n[1]" 台 · 耳机报告播放 "n[2]" 台");ok++}next}
 $1=="spatial"&&$2~/^[012]$/{item("spatial",$2);ok++;next}
 $1=="ring"&&$2~/^[01]$/{item("find","双耳 · "($2?"正在响铃":"未响铃"));ok++;next}
 $1=="codec"&&$2~/^[0-9]+$/&&$2<255{item("codec","私有协议 · 编码值 "$2);reported=1;ok++;next}
 $1~/^(config|index)$/&&$2~/^[0-9]+$/&&$2<255{print "info|耳机编码"($1=="config"?"配置":"索引")"|" $2;ok++;next}
 $1~/^(timeout|deferred|rejected|invalid)$/&&$2~/^[0-9]+$/{
  if($2==604){defer=($1=="deferred");reason=$1}
  issues++;next}
 END{
  if(!active){exit}
  if(!model){
   if(unavailable)print "warn|耳机回读|耳机控制通道暂不可用，不影响已连接的媒体音频"
   else print "warn|耳机回读|设备校验未通过，本轮停止后续查询"
   exit
  }
  item("stamp","耳机直接回读 · " age " 秒前")

  if(!reported)item("codecStatus",reason=="timeout"?"604 回读超时":(defer?"等待重查":"未收到编码回执"))
  if(!reported)print "info|耳机当前编码|" (defer?"本轮未返回 · 稍后重查":"未收到当前编码回执")
  print (ok==11?"ok":"info")"|耳机控制通道|已确认 "ok"/11 项 · "age" 秒前"
  if(!reported)print "info|编码回执|未以手机 A2DP 或采样率替代耳机回报"
 }' "$f"
}

vivo_request(){
 local d pkg last pid
 pkg=com.android.vivo.tws.vivotws
 d=/data/user/0/$pkg/cache
 [ -d "$d" ] && [ ! -L "$d" ] || return
 last=$(stat -c %Y "$d/webui-read" 2>/dev/null || echo 0)
 [ $((now-last)) -ge 9 ] || { echo recent;return; }
 [ "$ear_addr" = A4:90:CE:1D:CD:AF ] && grep -qx "a2dp-connected $ear_key" "$stable_timing" || return
 pid=$(pidof "$pkg")
 if [ -z "$pid" ];then
   timeout 5 content gettype --uri "content://$pkg.androidx-startup/" >/dev/null 2>&1
   sleep 1
 else
   am unfreeze "$pkg" >/dev/null 2>&1
 fi
 [ ! -L "$d/webui-read" ] && echo 1 > "$d/webui-read"
}
origin_snapshot(){
 local addr key src stamp pair
 addr=$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null)
 echo "$addr" | grep -Eq '^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$' || return
 key=$(echo "$addr"|cut -c13-17|tr A-F a-f)
 grep -Eq "^path $key .* (LC3|A2DP) busy$" "$stable_timing" || return
 local edge birth now
 now=$(date +%s)
 edge=$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/open-edge 2>/dev/null)
 birth=$(echo "$edge"|awk -v id="$addr" '$3==id&&length($2)==13{print substr($2,1,10)}')
 for field in ear dual fit spatial codec index config boxBattery; do
  cf="/data/user/0/com.android.vivo.tws.vivotws/cache/origin-$field"
  [ -f "$cf" ] && [ ! -L "$cf" ] || continue
  awk -v id="$addr" -v t="$now" -v k="$field" -v start="$birth" '$1==id&&NF==3&&$2~/^[0-9]+$/&&$3~/^[0-9]+$/&&t>=$3&&($3>=start+0)&&((k=="ear"&&start>0)||t-$3<90){
    age=" · " (t-$3) " 秒前"
    if(k=="ear"&&$2<16){
     print "origin|mask|" $2;print "origin|stamp|" $3
    }
    if(k=="dual"&&$2<128){
     print "origin|dual|" int($2/64)
     print "origin|peers|已连接 "int($2/8)%8" 台 · 播放 "($2%8)" 台"
    }
    if(k=="fit"&&($2==0||($2>=4&&$2<8)))print "origin|fit|"($2==0?"没有已完成的结果":"左耳"($2%2?"请调整":"良好")" · 右耳"(int($2/2)%2?"请调整":"良好"))
    if(k=="spatial"&&$2<3)print "origin|spatial|" $2
    if(k=="boxBattery"&&$2<=100)print "info|vivo 盒电量|"$2"%"age
    if(k=="codec"&&$2<255&&t-$3<25){print "earbud|codec|vivo 回调 · 编码值 "$2;print "earbud|stamp|vivo 原厂编码回调 · " (t-$3) " 秒前"}
    if(k~/^(codec|config|index)$/&&$2<=255)print "info|vivo 编码回调|"(k=="codec"?"当前编码":k=="config"?"配置":"选择索引")" · 原始值 "$2" · 不代表无损帧"age
  }' "$cf"
 done
 src=/data/user/0/com.android.vivo.tws.vivotws/shared_prefs/earbud_simple_info_sp.xml
 [ -f "$src" ] && [ ! -L "$src" ] || return
 stamp=$(stat -c %Y "$src") || return
 pair=$(awk '$1=="pair-charge" && NF==4 {print $4;exit}' "$stable_timing")
 grep -iF "name=\"$addr\"" "$src" | head -1 |
 grep -oE '(left_battery|right_battery)&quot;:[0-9]+' |
 awk -F'&quot;:' -v ts="$stamp" -v now="$now" -v other="$pair" '
 function pct(v){return v!=""&&v+0<=100?v"%":"--"}
 {a[$1]=$2}
 END{
  l=pct(a["left_battery"]);r=pct(a["right_battery"])
  if(now>=ts && now-ts<120 && ts>other+0 && (l!="--"||r!="--"))
    print "info|耳机电量快照|左 "l" · 右 "r" · vivo 缓存 "now-ts" 秒前更新"
 }'
}
status(){
 echo "info|系统|$(getprop ro.product.model) · $(getprop ro.build.version.oplusrom) · SDK $(getprop ro.build.version.sdk)"
 pid=$(cat "$A/monitor.pid" 2>/dev/null)
 if [ -e "$M/disable" ] || [ -e "$M/remove" ]; then echo 'bad|模块|已禁用或待卸载'
 elif [ -n "$pid" ] && grep -aq 'vivotws_ksu/monitor.sh' "/proc/$pid/cmdline" 2>/dev/null; then echo "ok|守护进程|运行中 · $pid"
 else echo 'bad|守护进程|未启动，请检查模块安装或执行模块操作'; fi
 if [ -f "$A/log.cursor" ] && [ -s "$A/stream.pid" ] && kill -0 "$(cat "$A/stream.pid")" 2>/dev/null && [ $((now-$(cat "$A/log.cursor"))) -lt 30 ]; then echo 'ok|日志采集|运行中'; else echo 'warn|日志采集|等待采样或采集已停止'; fi
 for pkg in com.oplus.wirelesssettings com.oplus.melody com.Fusion.Btremix com.android.vivo.tws.vivotws; do
  case "$pkg" in
   *wirelesssettings) label=蓝牙设置;; *melody) label=系统耳机服务;; *Btremix) label=协议桥;; *) label=原版组件;;
  esac
  guard="$A/guard/$pkg"
  proc=$(pidof "$pkg")
  if ! pm path "$pkg" >/dev/null 2>&1; then echo "bad|$label|缺少 $pkg"
  elif [ -e "$guard.blocked" ]; then echo "bad|$label|频繁重启，已暂停加载"
  elif [ -z "$proc" ]; then echo "info|$label|按需启动 · 当前未运行"
  elif [ "$pkg" = com.oplus.wirelesssettings ] || [ "$pkg" = com.oplus.melody ]; then
   if grep -qs "^0 $proc$" "$guard.result"; then echo "ok|$label|加载请求成功 · $proc"
   elif grep -qs " $proc$" "$guard.result"; then echo "bad|$label|加载失败，返回值 $(cut -d' ' -f1 "$guard.result")"
   elif grep -qs "libvivotws_ksu" "/proc/$proc/maps"; then echo "ok|$label|已加载运行库 · $proc"
   else echo "info|$label|进程 $proc，等待加载结果"; fi
  else echo "ok|$label|运行中 · $proc"; fi
 done
 bt=$(dumpsys bluetooth_manager 2>&1 |grep -iE '^  Codec location:|^  A2dpOffloadEnabled:|^  State:|^Profile:|^  mActiveDevice:|Dual mode audio:|mA2dpConnectedDeviceNum:|mLeAudioConnectedDeviceNum:|ACL BR/EDR:.*(vivo|iqoo)|^  === A2dpStateMachine|^    mIsPlaying:|transmission bitrate .*kbps|^    mCodecConfig:|Group \(gID\):|Current state: [A-Z_]+ \(0x|Configuration context type:|Stream config:|== CISes|true +sink +[0-9]|Device \[.*GETTING_READY|Group sink available contexts:|SDU Interval:|Presentation delay for playback|Current Codec ID:|currentlyActiveGroupId|^    mActiveAudioOutDevice')
 if ! echo "$bt" |grep -q 'State: *ON'; then echo 'warn|蓝牙|已关闭或无法读取系统状态'
 elif echo "$bt" |awk -f "$M/devices.awk" |grep -q ' up'; then echo 'ok|耳机|已识别已连接的 vivo / iQOO 设备'
 elif echo "$bt"|awk -f "$M/devices.awk"|grep -q ' link';then echo 'warn|耳机|底层已连接，尚无媒体输出'
 else echo 'info|耳机|等待耳机连接'; fi
 awk '$1=="path"{print "info|链路 · "$2"| 底层 BR "($3=="BR"?"在线":"离线")" · LE "($4=="LE"?"在线":"离线")" · "($5=="pending"?"等待音频":$5)}' "$stable_timing"
 if grep -q ' LC3 busy$' "$stable_timing" && [ -s "$A/sound.status" ] && [ $((now-$(stat -c %Y "$A/sound.status"))) -lt 45 ];then cat "$A/sound.status";fi
 echo "$bt" |awk '/Dual mode audio:/{print "info|系统双模音频|"($NF=="true"?"开启":"关闭")}/mA2dpConnectedDeviceNum:/{a=$NF}/mLeAudioConnectedDeviceNum:/{l=$NF} END{if(length(a)&&length(l))print "info|系统音频连接数|A2DP "a" · LE Audio "l}'
 echo "$bt" |awk '/^  A2dpOffloadEnabled: (true|false)$/{print "info|A2DP 硬件卸载|" ($2=="true"?"已开启":"已关闭")}' 
 # Prefer the active peer. HAL bitrate is a configuration, not measured throughput.
 if echo "$bt" |grep -Eq "^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$" && ! echo "$bt" |grep -Eq 'currentlyActiveGroupId: [0-9]+'; then echo 'info|下行码率|LE 音频组准备中';fi
 if ! echo "$bt" |grep -Eq "^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$|currentlyActiveGroupId: [0-9]+";then
  hal=""
  if echo "$bt"|grep -q '^    mIsPlaying: true';then
   hal=$(logcat -d -v epoch -t 600 -s BTAudioSessionAidl:I 2>/dev/null | grep 'a2dpConfig:.*encodedAudioBitrate:' |tail -1 |cut -c1-900)
  fi
  native=$(cat "$A/codec.live" 2>/dev/null)
  adaptive=$(adaptive_descriptor)
  [ -n "$adaptive" ] && [ "$(adaptive_track "$adaptive")" = "$ui_sid" ] || adaptive=""
  report=$(printf '%s\n' "$bt" |awk -v now="$now" -v hal="$hal" -v native="$native" -v adaptive="$adaptive" '
   function norm(s){s=tolower(s);gsub(/[^a-z0-9]/,"",s);return s}
   /^Profile:/{a=($2=="A2dpService")}
   a&&/^  mActiveDevice: /{peer=$2}
   /^  === A2dpStateMachine/{id=$4}
   /^    mIsPlaying:/{play[id]=$2}
   /^    mCodecConfig:/{cfg[id]=$0}
   /mA2dpConnectedDeviceNum:/{count=$NF}
   /transmission bitrate .*bps/ && $NF+0>0{rates[norm($1)]=$NF+0}
   END{
    if(!peer||peer=="null"){print "info|下行码率|无活动媒体输出";exit}
    if(!(peer in cfg)&&count==1&&("" in cfg))peer=""
    suffix=tolower(substr(peer,length(peer)-4));line=cfg[peer]
    if(!line){print "info|下行码率|等待当前编码";exit}
    name=line;sub(/^.*codecName:/,"",name);sub(/,.*/,"",name)
    hz=line;sub(/^.*mSampleRate:[^(]*[(]/,"",hz);sub(/[)].*/,"",hz)
    if(hz!~/^[0-9]+$/)hz=0
    depth=line;sub(/^.*mBitsPerSample:[^(]*[(]/,"",depth);sub(/[)].*/,"",depth)
    extra=(depth~/^[0-9]+$/?" · "depth" bit":"") (line~/[(]STEREO[)]/?" · 立体声":"")
    print "info|系统 A2DP|" name (hz>0?" · " hz/1000 " kHz":"") extra
    c=norm(name)
    print "source|codec|" (c=="aptxadaptive"?"aptX Adaptive":name) (hz>0?" · "hz/1000" kHz":"")
    if(play[peer]!="true"){print "info|下行码率|已暂停，等待播放";print "rate|unknown|--";print "source|rate|已暂停，播放后更新";exit}
    c=norm(name);k=(c~/^lhdc/?"lhdc":c)
    split(native,m," ")
    if(c=="aptxadaptive"){
     split(adaptive,a_session," ")
     valid=(count==1&&suffix!=""&&suffix==a_session[1]&&a_session[2]==c&&hz>0&&a_session[3]==hz&&a_session[5]~/^[0-9]+$/&&now>=a_session[5])
     if(valid){
      print "@sample"
      if(hz==44100)print "info|aptX Lossless|尚无有效 DSP 帧样本，不能只凭采样率判断"
      print "rate|unknown|--";print "source|rate|等待同一设备的最新编码帧"
     }else {print "info|aptX Lossless|等待同一耳机的有效编码会话";print "rate|unknown|--";print "source|rate|未取得当前编码会话"}
     # Adaptive never reports old vendor configuration as a new rate.
     exit
    }
    if(c=="aac"){
     print "rate|unsupported|--";print "source|rate|AAC 可变码率 · 当前硬件卸载路径不提供实时输出字节";exit
    }
    if(c=="sbc"){
     if(count==1&&hz==44100&&suffix==m[1]&&m[2]==c&&m[3]==hz&&m[4]>=8000&&m[4]<=1000000&&m[5]>0&&now>=m[5]){
      printf "rate|fixed|%.3f kbps\n",m[4]/1000
      print "source|rate|SBC · 蓝牙栈固定码率配置";exit
     }
     typ=hal;sub(/^.*codecType: */,"",typ);sub(/,.*/,"",typ)
     bits=hal;sub(/^.*encodedAudioBitrate: */,"",bits);bits+=0
     sr=hal;sub(/^.*sampleRateHz: */,"",sr);sr+=0
     if(count==1&&hz==44100&&now>=hal+0-1&&now-(hal+0)<5&&norm(typ)==c&&sr==hz&&bits>=8000&&bits<=1000000){
      printf "rate|fixed|%.3f kbps\n",bits/1000
      print "source|rate|SBC · HAL 固定码率配置";exit
     }
     print "rate|unavailable|--";print "source|rate|等待当前 SBC 固定码率配置";exit
    }
    if(count==1&&rates[k]>=8&&rates[k]<=3000){print "info|下行码率|" rates[k] " kbps · 系统上报";if(c!="aptxadaptive"){print "rate|estimated|"rates[k]" kbps";print "source|rate|系统上报，非净载荷测量"}exit}
    if(count==1&&suffix==m[1]&&m[2]==c&&m[3]==hz&&hz>0&&now>=m[5]&&now-m[5]<3600&&m[4]>=8000&&m[4]<=3000000){
     printf "info|下行码率|%g kbps · 蓝牙栈配置 · %d 秒前读取\n",m[4]/1000,now-m[5]
     if(c!="aptxadaptive"){printf "rate|estimated|%g kbps\n",m[4]/1000;print "source|rate|蓝牙栈配置，非净载荷测量"}exit
    }
    t=hal+0;typ=hal;sub(/^.*codecType: */,"",typ);sub(/,.*/,"",typ)
    bits=hal;sub(/^.*encodedAudioBitrate: */,"",bits);bits+=0
    sr=hal;sub(/^.*sampleRateHz: */,"",sr);sr+=0
    if(count==1&&now>=t-1&&now-t<5&&norm(typ)==c&&sr==hz&&hz>0&&bits>=8000&&bits<=3000000){
     printf "info|下行码率|%g kbps · 编码配置\n",bits/1000
     if(c!="aptxadaptive"){printf "rate|estimated|%g kbps\n",bits/1000;print "source|rate|编码配置，非净载荷测量"}exit
    }
    if((c=="aptx"||c=="aptxhd")&&line~/[(]STEREO[)]/&&hz>0){
     printf "info|下行码率|%g kbps · 固定编码推算\n",hz*(c=="aptx"?8:12)/1000
     printf "rate|estimated|%g kbps\n",hz*(c=="aptx"?8:12)/1000;print "source|rate|按固定编码规则推算";exit
    }
    if(c=="aptxadaptive")print "info|下行码率|Adaptive 硬件编码 · 未上报动态码率"
    else print "info|下行码率|" name " · 系统未提供有效数值"
   }')
  printf '%s\n' "$report" | grep -v '^@sample$'
  if echo "$report"|grep -qx '@sample'; then
   [ "$1" = status_live ] && [ "$(getprop ro.product.model)" = PJZ110 ] && {
   track=$(adaptive_track "$adaptive")
   if [ -n "$track" ] && [ "$track" = "$ui_sid" ];then
    echo "$(date +%s) $track" >/dev/.vivotws-request.$$ && mv -f /dev/.vivotws-request.$$ /dev/.vivotws-request
    if ! pidof twsrate diag_mdlog diag_socket_log >/dev/null;then
     nohup sh "$M/diagnostics.sh" dsp_sample "$adaptive" </dev/null >/dev/null 2>&1 &
    fi
   fi
   }
  fi
 fi
 g=$(echo "$bt" |awk '/currentlyActiveGroupId:/{print $2;exit}')
 case "$g" in
 -1)
  if echo "$bt" |grep -q 'Device \[.*GETTING_READY'; then echo 'info|LE Audio|正在准备音频端点，尚未激活'
  elif grep -q ' A2DP busy$' "$stable_timing" && echo "$bt"|grep -q 'mLeAudioConnectedDeviceNum: [1-9]';then echo 'info|LE Audio|待机 · 当前使用经典蓝牙'
  elif echo "$bt" |grep -q 'mLeAudioConnectedDeviceNum: [1-9]';then echo 'warn|LE Audio|已连接但未激活，请在传输协议中恢复耳机输出'
  else echo 'info|LE Audio|没有活动音频组'; fi;;
 '') echo 'info|LE Audio|系统未提供音频组状态';;
 *)
  echo "$bt" |awk '/^  Codec location:/{print "info|LC3 编码位置|" ($3=="ADSP"?"ADSP · 硬件卸载":$3)}'
  echo "$bt" |awk -v g="$g" '
   /Group \(gID\):/ {use=($0 ~ ("gID\\): " g ",") && /Active \(confirmed\)/);next}
   !use {next}
   /SDU Interval:/ {if (interval && interval!=$3) mixed=1; interval=$3;ni++}
   /Presentation delay for playback/ {delay=$(NF-1)}
   /Current state:/ {state=$3}
   /Stream config:/ {cfg=$0;sub(/^.*Stream config: /,"",cfg);gsub(/"/,"",cfg)}
   /Configuration context type:/ {ctx=$4}
   /true[[:space:]]+sink[[:space:]]+[0-9].*[[:space:]]STREAMING[[:space:]].*[[:space:]]CONNECTED[[:space:]].*[[:space:]]CONFIGURED[[:space:]]/ {if (n && oct!=$7) mixed=1; oct=$7;n++}
   END {
    label="系统 LE 组 " g
    lc3=(tolower(cfg)~/(^|[^a-z0-9])lc3([^a-z0-9]|$)/)
    if (lc3&&tolower(cfg)~/lc3_48_/) codec="LC3 · 48 kHz"
    else if (lc3) codec="LC3"
    else codec="编码未确认"
    print "source|codec|"codec
    if (state=="STREAMING" && n>0) print "ok|" label "|" codec " · " ctx " · " n " 个下行端点正在传输，非听感确认"
    else if (state=="CODEC_CONFIGURED") print "info|" label "|" codec " · 已配置，等待播放"
    else print "info|" label "|已激活，未确认下行传输 " state
    if(state=="STREAMING" && n>0 && ni==n && !mixed && interval>0 && oct>0 && lc3){
     rate=oct*8000/interval
     printf "ok|下行码率|%g kbps × %d · 合计 %g kbps · 按帧计算\n",rate,n,rate*n
     printf "info|SDU|%d 字节 · 间隔 %g ms\n",oct,interval/1000
     printf "rate|fixed|%g kbps\n",rate*n
     printf "source|rate|LC3 · 每路 %g kbps × %d 路 · %d B / %g ms\n",rate,n,oct,interval/1000
    }
    else {print "info|下行码率|" (state=="STREAMING"?"缺少一致的帧参数":"等待播放");print "rate|unknown|--";print "source|rate|" (state=="STREAMING"?"等待同步的下行流参数":"等待开始传输")}
    if(state=="STREAMING" && delay>0)printf "info|呈现延迟|%g ms · 端到端延迟未测\n",delay/1000
    else print "info|呈现延迟|暂无实时值，播放后自动读取"
   }';;
 esac
 if [ -r "$A/trace" ]; then
   recent=$(grep -E 'OriginOS headset route ready|OriginOS route unavailable|adapter_load_failed' "$A/trace" |tail -1)
   case "$recent" in *unavailable*|*failed*) echo 'bad|系统入口|最近一次适配失败，请保存日志后排查';; *ready*) echo 'ok|系统入口|最近一次路由初始化成功';; esac
 fi
 gatt
 sh "$A/discover.sh" status
 if [ -e "$A/enable-case" ] && [ -z "$(awk -v mode=list -f "$A/discover.awk" /data/misc/bluedroid/bt_config.conf)" ] && grep -qs 'removeBond without any uuid or csip uuid' "$A/trace" "$D"/[0-9]*.log; then
  echo 'warn|配对记录|系统近期执行过移除配对，未找到已配置的耳机，请先检查蓝牙配对列表'
 fi
 [ ! -e "$D/full" ] || echo 'bad|归档|写入失败或已达 64 MiB，请移走归档后再开启'
 if saving; then echo "save|1|$S"; else echo "save|0|$S"; fi
}
case "$1" in

 shared_read) ear_context && vivo_request;exit 0;;
 media_le|media_adaptive|media_aac|media_sbc|media_list) web_media "${1#media_}";;
 bridge_wake)
  d=/data/user/0/com.oplus.melody/cache/vivotws-ksu
  [ -d "$d" ] || exit 1
  timeout 3 content gettype --uri content://com.Fusion.Btremix.androidx-startup/ >/dev/null 2>&1
  am broadcast --receiver-foreground -a com.Fusion.Btremix.melody.HOST_ALIVE --ei protocol 1 -n com.Fusion.Btremix/.melody.bridge.MelodyHostHelloReceiver >/dev/null
  timeout 3 content query --uri content://com.oplus.melody.providers.MelodyProvider/ears_whitelist >/dev/null 2>&1
  if [ -f "$d/bridge-query" ] && [ ! -L "$d/bridge-query" ];then mv "$d/bridge-query" "$d/.retry.$$" && mv "$d/.retry.$$" "$d/bridge-query";fi;;
 dsp_sample) sample_adaptive "$@";;
 adaptive_auto|adaptive_441|adaptive_48)
  for cache in /data/user/0/com.oplus.wirelesssettings/cache/vivotws-ksu /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu; do
   [ -d "$cache" ] || continue
   if [ "$1" = adaptive_441 ];then touch "$cache/adaptive-441" || exit 1;else rm -f "$cache/adaptive-441" || exit 1;fi
   if [ "$1" = adaptive_auto ];then touch "$cache/adaptive-auto" || exit 1;else rm -f "$cache/adaptive-auto" || exit 1;fi
  done
  echo "下次从其他协议切到 Adaptive 时应用";;
 stream) exec logcat -b main -b system -v epoch -T 1  -s Bluetooth:W VivoTwsKsu:V TwsPanel:V TwsRoute:V OriginPair:V OriginLE:V VivoTwsLeTrial:V TwsLeCheck:V BtRemix:V LeAudioService:V BluetoothLeAudio:V BtGatt.GattService:W AdapterService:W A2dpService:W CsipSetCoordinatorService:W bt_bta_le_audio:V bt_btif:W bt_stack:W bt_gd_shim:W BluetoothManagerService:W BluetoothGatt:W AudioPolicyManager:W bt_bta_dm:W bt_btif_storage:W bt_bta_gattc:W BluetoothLeAudioCodecConfig:V OplusLeAudioRemoteDevice:V BluetoothStorageManager:W >> "$A/trace";;
 collect) collect;;
 status|status_live)
  ui_tmp="$A/.status.web.$$"
  ui_sid=$(media_session)
  {
  echo "uimeta|$now|$ui_sid"
  if [ -f /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/adaptive-441 ];then echo "choice|adaptive|adaptive_441";elif [ -f /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/adaptive-auto ];then echo "choice|adaptive|adaptive_auto";else echo "choice|adaptive|adaptive_48";fi
  if ase_target /data/misc/bluedroid/bt_config.conf >/dev/null 2>&1;then echo "feature|ase_repair|1";fi
  status "$1"

  ear_snapshot "$1"
  if ear_context && [ -x "$M/payload/twsevents" ];then
   hci=$(ls -t /data/misc/bluetooth/cached_hci/btsnoop_hci_*.cfa 2>/dev/null |head -1)
   if [ -f "$hci" ] && [ ! -L "$hci" ] && [ "$(stat -c %Y "$hci")" -ge $((now-90)) ];then
    "$M/payload/twsevents" "$hci" "$ear_addr" 2>/dev/null
   fi
  fi
  origin=$(origin_snapshot 2>/dev/null)
  [ -z "$origin" ] || echo "$origin" | grep -v "^legacy|"
  if ! echo "$origin"|grep -qF '|耳机电量快照|'; then
   source59=""
   if grep -q "^origin-charge " "$stable_timing";then source59="vivo 回调 · ";fi
   awk -v now="$now" -v src="$source59" 'function pct(v){return v~/^[0-9]+$/&&v<=100?v"%":"--"}
   $1=="pair-charge" && NF==4 && now>=$4 && now-$4<120 && (pct($2)!="--"||pct($3)!="--"){print "info|耳机电量快照|"src"左 "pct($2)" · 右 "pct($3)" · "now-$4" 秒前"}' "$stable_timing"
  fi
  awk -v now="$now" '$1=="charge" && now>=$3 && now-$3<300{print "info|耳机电量同步|"$2"% · "now-$3" 秒前读取"}' "$stable_timing"
  vcp_state=$(awk -v t="$(date +%s)" '$1=="vcp-timeout"&&$5<=t&&t-$5<=9{print $4;exit}' "$stable_timing")
  if [ "$vcp_state" = stuck ];then echo 'warn|LE 音量|音量同步持续超时，若音量不跟手请先调低一档'
  elif [ "$vcp_state" = wait ];then echo 'info|LE 音量|正在确认耳机音量'
  elif grep -q '^live ' "$stable_timing";then echo 'info|LE 音量|近期未检测到控制队列超时';fi
  if [ -e "$A/enable-case" ];then echo 'choice|guard|case_on';else echo 'choice|guard|case_off';fi
  sh "$A/caseguard.sh" status || echo "info|关盒保护|蓝牙未启动"
  case "$(head -1 "$A/reconnect.stage" 2>/dev/null)" in
   no-acl) echo 'info|回连阶段|目标耳机尚未建立 BR/LE 蓝牙链路';;
   acl-no-le-profile) echo 'info|回连阶段|已有蓝牙链路，LE 音频尚未连接';;
   classic-no-le-profile) echo 'info|回连阶段|A2DP 正在输出，LE 音频未连接';;
   classic-le-standby) echo 'info|回连阶段|A2DP 正在输出，LE 配置已连接待机';;
   le-profile-idle) echo 'info|回连阶段|LE 音频已连接，等待确认媒体输出';;
   le-stream) echo 'info|回连阶段|LC3 下行媒体已确认';;
   *) echo 'info|回连阶段|还未核实设备底层链路与媒体状态';;
  esac
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then sh "$A/lc3.sh" status
  else nsenter -t 1 -m -- /system/bin/sh "$A/lc3.sh" status || echo 'warn|LC3 配置|无法核实系统挂载'; fi
  } >"$ui_tmp" && mv -f "$ui_tmp" "$A/status.web" || exit 3
  case "$ui_sid" in
   BR-*) if ! grep -q '^source|codec|aptX Adaptive' "$A/status.web" || grep -q '已暂停' "$A/status.web";then rm -f /dev/.vivotws-request;fi;;
   *) rm -f /dev/.vivotws-request;;
  esac
  ui_read;;
 case_on) rm -f "$A/case-disabled"; touch "$A/enable-case"; sh "$A/caseguard.sh" start || { [ "$(cat "$A/case.pid" 2>/dev/null)" = "$(pidof com.android.bluetooth)" ] && [ -s "$A/case.pid" ] || { echo '当前系统或配对不符合条件' >&2;exit 1; }; }; echo '已请求关盒保护';;
 case_off) touch "$A/case-disabled"; rm -f "$A/enable-case"; sh "$A/caseguard.sh" off;echo '已停止关盒保护，请关开蓝牙后再重新启用';;
 high|normal|low)
  case "$1" in high) mode=155;;normal) mode=stock;;low) mode=75;;esac
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then
    sh "$A/lc3.sh" "$mode" || exit 1
  else
    nsenter -t 1 -m -- /system/bin/sh "$A/lc3.sh" "$mode" || exit 1
  fi
  echo '配置已更新。关开蓝牙后重新连接，再播放音乐并刷新核实。';;
 save_on)
  mkdir -p "$S" || exit 4
  prune
  [ "$(du -sk "$S" |cut -f1)" -lt 53000 ] || { echo '归档空间不足，请移走旧日志' >&2;exit 5; }
  if ! saving;then
   { snap |mask; for f in "$D"/[0-9]*.log; do [ ! -f "$f" ] || cat "$f"; done; } > "$S/start-$now.log" || exit 7
  fi
  touch "$D/save" || exit 6
  rm -f "$D/save.off" "$D/full" || exit 6
  echo "已开启保存，位置 $S/";;
 save_off)
  touch "$D/save.off" && rm -f "$D/save" || exit 6
  echo "已停止保存，已有文件保留在 $S/";;
 panel) k=$(dumpsys bluetooth_manager |awk -f "$M/devices.awk" |awk '$2=="up"{print $1}')
  echo "$k" |grep -Eq '^[0-9a-f]{2}:[0-9a-f]{2}$' && [ "${#k}" = 5 ] || { echo '请只连接一副可识别耳机' >&2; exit 2; }
  am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix "$k" --ez openPanel true;;
 *) exit 1;;
esac
