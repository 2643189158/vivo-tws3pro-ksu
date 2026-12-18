#!/system/bin/sh
ACTIVE=/data/adb/vivotws_ksu
. "$ACTIVE/common.sh"
edge_dir=/data/user_de/0/com.android.bluetooth/cache/vivotws-ksu
edge_file=$edge_dir/open-edge
if [ "$1" = y ];then
 [ "$2" = /data/user/0/com.android.vivo.tws.vivotws/cache ] && [ "$3" = origin-ear ] || exit
#!/system/bin/sh
# Invoked by the existing monitor's inotify watcher, only for origin-ear renames.
umask 077
A=/data/adb/vivotws_ksu
O=/data/user/0/com.android.vivo.tws.vivotws/cache/origin-ear
D=/data/user_de/0/com.android.bluetooth/cache/vivotws-ksu
T=/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/timing
P=$A/wear.pending
read -r peer bits ts extra < "$O" || exit
[ "$peer" = A4:90:CE:1D:CD:AF ] && [ -z "$extra" ] || exit
case "$bits" in [0-9]|1[0-5]) ;; *) exit;;esac
echo "$ts"|grep -Eq '^[0-9]{10}$' || exit
now=$(date +%s)
[ "$ts" -le "$now" ] && [ $((now-ts)) -le 2 ] || exit
edge=$(cat "$D/open-edge")
[ "$edge" = "$(pidof com.android.bluetooth) ${edge#* }" ] && [ "${edge##* }" = "$peer" ] || exit
stamp=$(echo "$edge"|cut -d' ' -f2)
echo "$stamp"|grep -Eq '^[0-9]{13}$' || exit
[ "$ts" -ge "${stamp%???}" ] || exit
route(){
 [ "$(cat "$D/open-edge")" = "$edge" ] && [ "$(cat "$D/case-target")" = "$peer" ] &&
 dumpsys bluetooth_manager 2>/dev/null |awk '
 /^    mActiveAudioOutDevice:/ {if(tolower($2)~/:cd:af$/)ok=1;else bad=1}
 END{exit !(ok&&!bad)}'
}
session(){
 dumpsys media_session |awk '
 /Media button session is /{
  id=$0;sub(/^.*Media button session is /,"",id);sub(/ [(]userId=0[)].*$/,"",id)
  if(id!~/^[a-zA-Z0-9_.]+\/.+\/[0-9]+$/)id=""
  gsub(/ /,"%20",id)
 }
 / [(]userId=[0-9]+[)]/ && !/session is /{
  row=$0;gsub(/ /,"%20",row);mine=(id!=""&&index(row,"%20"id"%20(userId=0)")>0)
 }
 /state=PlaybackState /{if(mine){sub(/^[{]/,"",$2);print id,$2,$7;mine=0}if($2~/PLAYING/)n++}
 END{if(n>1)print "conflict"}'
}
track(){
 dumpsys audio|awk -v owner="$1" -v wanted="$2" '
 /AudioPlaybackConfiguration piid:/&&/usage=USAGE_MEDIA/{
  if(index($0,"u/pid:" owner "/")&&index($0,"state:" wanted " "))hit=1
  if(/state:started /&&!index($0,"u/pid:" owner "/"))other=1
 }
 END{exit !(hit&&!other)}'
}
log(){ echo "$(date +%T) $*" >>"$A/wear82.log"; }
route || { rm -f "$P";exit; }
prev=
if [ -f "$A/wear.last" ];then read -r generation prev < "$A/wear.last";[ "$generation" = "$stamp" ]||prev=;fi
echo "$stamp $bits" > "$A/wear.last"
[ "$bits" != "$prev" ] || exit
[ "$(stat -c %s "$A/wear82.log" 2>/dev/null || echo 0)" -lt 32768 ] || mv -f "$A/wear82.log" "$A/wear82.old"
log "ear $prev -> $bits"
# A case insertion, a switch of side or a reconnect must not start playback.
if [ $((bits & 12)) = 0 ] || { [ -n "$prev" ] && [ $((bits & 12)) -ne $((prev & 12)) ] && [ $((bits & prev & 12)) = $((bits & 12)) ]; };then
 rm -f "$P"
 [ "$bits" != 3 ] && [ "$prev" != 0 ] || exit
 if [ -n "$prev" ];then [ $((prev & 3)) = $((bits & 3)) ] || exit;fi
 set -f;set -- $(session);log "session $# ${2:-none}"
 [ "$#" = 3 ] || exit
 id=$1
 owner=-
 if [ "$2" != 'state=PLAYING(3),' ];then
  [ "$2" = 'state=STOPPED(1),' ] || exit
  owner=$(cmd package list packages -U --user 0 "${id%%/*}" 2>&1 |awk -v pkg="package:${id%%/*}" '$1==pkg{sub(/uid:/,"",$2);print $2}')
  [ -n "$owner" ] && track "$owner" started || { log "no active track";exit; }
 fi
 sleep 1.65
 route && [ "$(cat "$A/wear.last")" = "$stamp $bits" ] || { log "guard 2";exit; }
 set -f;set -- $(session);log "session $# ${2:-none}"
 [ "$#" = 3 ] && [ "$1" = "$id" ] || exit
 if [ "$2" != 'state=PAUSED(2),' ];then
  [ "$2" = 'state=STOPPED(1),' ] && [ "$owner" != - ] && track "$owner" paused || exit
 fi
 logcat -d -v epoch -t 8000 -s MediaSessionService:I |awk -v t="$ts" -v pkg="${id%%/*}" '
 index($0,"callingPackage:com.android.bluetooth targetPackage:" pkg " reason:action=ACTION_DOWN;code=KEYCODE_MEDIA_PAUSE") && $1>=t && $1<t+3 {ok=1}
 END{exit !ok}' || { log "pause unconfirmed";exit; }
 echo "$stamp $bits $ts $id $3 $2 $owner" >"$P"
 log "armed"
 exit
fi
[ -f "$P" ] || exit
read -r gen out at id updated paused owner < "$P"
rm -f "$P"
[ "$gen" = "$stamp" ] && [ "$prev" = "$out" ] && [ $((ts-at)) -le 60 ] && [ "$ts" -gt "$at" ] && [ $((bits & 3)) = $((out & 3)) ] || { log "guard 0";exit; }
sleep 1.35
route && [ "$(cat "$A/wear.last")" = "$stamp $bits" ] || { log "guard 2";exit; }
dumpsys audio 2>/dev/null |grep -q 'Actual mode = MODE_NORMAL' || { log "guard 3";exit; }

tag=${id#*/};tag=${tag%/*}
case "$tag" in -*|*%25*|*/*|*%20%20*)exit;;esac
tag=$(echo "$tag"|sed 's/%20/ /g')
cmd media_session list-sessions 2>&1|awk -v tag="$tag" -v pkg="${id%%/*}" '
 {sub(/^ +/,"");if(index($0,"tag=" tag ", package=")==1){n++;if($0=="tag=" tag ", package=" pkg)ok=1}}
 END{exit !(ok&&n==1)}' || { log "ambiguous session";exit; }
if [ "$owner" != - ];then
 track "$owner" paused && ! track "$owner" started || exit
fi
current=$(session)
[ "$current" = "$id $paused $updated" ] || { log "session changed";exit; }
[ "$(cut -d' ' -f2 "$O")" = "$bits" ] || exit
printf 'play\nq\n' |timeout 2 cmd media_session monitor "$tag" 2>&1 |grep -F "Monitoring session $tag" >/dev/null || { log 'dispatch failed';exit; }
log "resume sent"


 exit
fi
bar_icons(){
 dumpsys window 2>/dev/null |awk '/mLastStatusBarAppearanceRegions=/{getline;print ($0~/LIGHT_STATUS_BARS/?"true":"false");exit}'
}
if [ "$1" = w ];then
  [ "$2" = "$edge_file" ] && [ -f "$edge_file" ] && [ ! -L "$edge_file" ] && [ -e "$ACTIVE/enable-case" ] || exit 0
  read -r pid stamp addr < "$edge_file" || exit 0
  [ "$pid" = "$(pidof com.android.bluetooth)" ] && [ "$addr" = "$(cat "$edge_dir/case-target")" ] || exit 0
  echo "$addr" |grep -Eq '^([0-9A-F]{2}:){5}[0-9A-F]{2}$' || exit 0
  echo "$stamp"|grep -Eq '^[0-9]{13}$' || exit 0
  now=$(date +%s)
  sec=${stamp%???}
  age=$((now-sec))
  [ "$age" -ge 0 ] && [ "$age" -le 3 ] || exit 0
  key=$(echo "$addr"|cut -c13-17|tr A-F a-f)
  file="$ACTIVE/links/$key"
  [ "$(cat "$file.edge" 2>/dev/null)" != "$stamp" ] || exit 0
  echo "$stamp" >"$file.edge"
  echo "$now" >"$file.card"
  rm -f "$file.off"
  log_msg "v76 popup dispatch edge=$stamp"
  result="$(am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix "$key" --ez darkIcons "$(bar_icons)" </dev/null 2>&1)"
  case "$result" in
    *"Starting: Intent"*) log_msg "v76 popup sent";;
    *) rm -f "$file.card" "$file.edge"; log_msg "v76 popup failed $result";;
  esac
  pidof "$BRIDGE" >/dev/null || start_bridge </dev/null
  exit 0
fi
if [ -n "$2" ];then exit 0;fi
watch_open(){
  if [ -n "$watch" ] && kill -0 "$watch" 2>/dev/null;then return;fi
  if [ -f "$edge_file" ] && [ ! -L "$edge_file" ];then
    set -- "$edge_file:w"
    cache=/data/user/0/com.android.vivo.tws.vivotws/cache
    if [ -d "$cache" ];then set -- "$@" "$cache:y";fi
    inotifyd "$ACTIVE/monitor.sh" "$@" </dev/null &
    watch=$!
  fi
}
# A manager-launched worker otherwise freezes when the manager goes idle.
if grep -q '^0::/apps/' /proc/$$/cgroup;then
 echo $$ > /sys/fs/cgroup/system/uid_0/cgroup.procs || log_msg "worker cgroup unavailable"
fi
echo $$ > "$ACTIVE/monitor.pid"
trap 'exit 0' TERM INT
trap 'if [ -n "$watch" ];then kill "$watch" 2>/dev/null;fi; if [ -n "$stream" ]; then kill "$stream" 2>/dev/null; fi; rm -f "$ACTIVE/monitor.pid" "$ACTIVE/stream.pid" "$ACTIVE/trace" "$ACTIVE/trace.1"' EXIT
seen="$ACTIVE/pids"
mkdir -p "$seen" "$ACTIVE/guard"
[ "${1:-}" = hot ] || rm -f "$seen/"*
umask 077
mkdir -p "$ACTIVE/links"
[ "${1:-}" = hot ] || rm -f "$ACTIVE/links/"*
charge_sync(){
 local dir addr value src now age data x readback ts newer od side f peer59 val59 ts59 l59 r59 lt59=0 rt59=0
 dir=/data/user_de/0/com.android.bluetooth/cache/vivotws-ksu
 [ -s "$dir/case-target" ] || return 0
 addr=$(cat "$dir/case-target")
 [ "${#addr}" = 17 ] || return 0
 value=-1
 now=$(date +%s)
 if grep -Eq "^path $(echo "$addr"|cut -c13-17|tr A-F a-f) .* ((LC3|A2DP) busy|pending idle)$" "$ACTIVE/timing.tmp";then
  ts=0; pair=""
  src=/data/user/0/com.android.vivo.tws.vivotws/shared_prefs/earbud_simple_info_sp.xml
  if [ -s "$src" ];then
   age=$((now-$(stat -c %Y "$src")))
   if [ "$age" -ge 0 ] && [ "$age" -lt 300 ];then
    data=$(grep -iF "name=\"$addr\"" "$src" |grep -oE '(left_battery|right_battery)&quot;:[0-9]+'|cut -d: -f2)
    if [ -n "$data" ];then
     ts=$((now-age))
     pair=$(grep -iF "name=\"$addr\"" "$src" |grep -oE '(left_battery|right_battery)&quot;:[0-9]+' |awk -F: 'BEGIN{l=r=255}/left_battery/{l=$2}/right_battery/{r=$2} END{print l,r}')
    fi
    for x in $data;do
     if [ "$x" -le 100 ] && { [ "$value" = -1 ] || [ "$x" -lt "$value" ]; };then value=$x;fi
    done
   fi
  fi
  for readback in /data/user*/0/com.oplus.wirelesssettings/cache/vivotws-ksu/charge.read;do
   [ -f "$readback" ] && [ ! -L "$readback" ] || continue
   newer=$(stat -c %Y "$readback")
   if [ "$newer" -gt "$ts" ] && [ "$newer" -le "$now" ] && [ $((now-newer)) -lt 150 ];then
    x=$(awk -v id="$addr" '$1==id && $2~/^[0-9]+$/ && $2<=100{print $2;exit}' "$readback")
    if [ -n "$x" ];then value=$x;ts=$newer;pair=$(awk 'NF==4 && $3~/^[0-9]+$/ && $4~/^[0-9]+$/{print $3,$4;exit}' "$readback");fi
   fi
  done
  # Prefer paired, recent vivo callbacks from the same device.
  od=/data/user/0/com.android.vivo.tws.vivotws/cache
  for side in leftBattery rightBattery ear;do
   f="$od/origin-$side"
   [ -f "$f" ] && [ ! -L "$f" ] || continue
   read -r peer59 val59 ts59 < "$f" || continue
   [ "$peer59" = "$addr" ] || continue
   case "$val59$ts59" in *[!0-9]*|"") continue;; esac
   [ "$ts59" -le "$now" ] && [ $((now-ts59)) -lt 90 ] || continue
   case "$side" in
    leftBattery) l59=$val59;lt59=$ts59;;
    rightBattery) r59=$val59;rt59=$ts59;;
    ear) if [ "$val59" -le 15 ] && [ $((val59 & 12)) -gt 0 ] && [ $((now-ts59)) -lt 10 ];then echo "worn $(echo "$addr"|cut -c13-17|tr A-F a-f) $ts59" >> "$ACTIVE/timing.tmp";fi;;
   esac
  done
  if [ "$lt59" -ge "$ts" ] && [ "$rt59" -ge "$ts" ] && [ "$lt59" -gt 0 ] && [ "$rt59" -gt 0 ] && [ "$l59" -le 100 ] && [ "$r59" -le 100 ] && [ $((lt59-rt59)) -le 5 ] && [ $((rt59-lt59)) -le 5 ];then
   ts=$lt59; [ "$rt59" -ge "$ts" ] || ts=$rt59
   pair="$l59 $r59"; value=$l59; [ "$r59" -ge "$value" ] || value=$r59
   echo "origin-charge $ts" >> "$ACTIVE/timing.tmp"
  fi
  # Keep the shared battery sample fresh before its 90s expiry.
  if [ "$addr" = A4:90:CE:1D:CD:AF ] && [ $((now-lt59)) -ge 55 ] && [ $((now-${last_shared84:-0})) -ge 45 ] &&
     grep -qx 'path cd:af BR LE LC3 busy' "$ACTIVE/timing.tmp" && grep -qx 'a2dp-connected cd:af' "$ACTIVE/timing.tmp";then
    last_shared84=$now
    (sleep 1;timeout 8 sh "$ACTIVE/diagnostics.sh" shared_read) </dev/null >/dev/null 2>&1 &
  fi
  if [ -n "$pair" ] && [ $((now-ts)) -lt 120 ];then echo "pair-charge $pair $ts" >> "$ACTIVE/timing.tmp";fi
  # Do not initiate classic ACL for telemetry or compete with vivo's own socket.
  peer59=$(echo "$addr"|cut -c13-17|tr A-F a-f)
  if [ "$addr" != A4:90:CE:1D:CD:AF ] && [ $((now-ts)) -gt 45 ] && grep -Eq "^path $peer59 BR (LE|-) (A2DP|LC3) busy$" "$ACTIVE/timing.tmp" &&
     grep -qx "a2dp-connected $peer59" "$ACTIVE/timing.tmp" && ! grep -qx "control $peer59" "$ACTIVE/timing.tmp";then
   echo charge-query >> "$ACTIVE/timing.tmp"
  fi
  if ! grep -q ' LC3 busy$' "$ACTIVE/timing.tmp";then value=-1;fi
  if [ "$value" != -1 ];then echo "charge $value $ts" >> "$ACTIVE/timing.tmp";fi
 fi
 [ "$value" != -1 ] || [ -n "$charge_last" ] || return 0
 [ "$charge_last" != "$value" ] || { [ "$value" != -1 ] && [ $((now-charge_time)) -ge 45 ]; } || return 0
 echo "$addr $value" > "$dir/charge.new" && chown bluetooth:bluetooth "$dir/charge.new" && restorecon "$dir/charge.new" >/dev/null 2>&1 && mv -f "$dir/charge.new" "$dir/le-charge" || return 0
 charge_time=$now;charge_last=$value
}
# Current OS route, not potentially stale vendor log lines. Use the existing
# stack dump; only the bounded matching observation is persisted separately.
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
adaptive_observe(){
 awk -v target="$adaptive_target" -v observed="$adaptive_raw" '
 # BEGIN_ADAPTIVE_OBSERVE
 function mac(v){return v~/^[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]:[a-f0-9][a-f0-9]$/}
 function peer(v){v=tolower(v);return v==target||v=="xx:xx:xx:xx:" substr(target,13,5)}
 BEGIN{target=tolower(target)}
 {print}
 /^ *State: +ON *$/ {on++}
 /^ *Bonded devices: [0-9]+ *$/ {bonded=1;next}
 /^ *Other devices: [0-9]+ *$/ {bonded=0;next}
 bonded&&peer(substr($1,1,17))&&substr($1,18,1)=="("&&/\[ACL BR\/EDR:/{
  device_rows++;if(/\[ACL BR\/EDR:Y LE:[YN]\]/)target_br++;next
 }
 /^ *Profile:/{bonded=0;a2=($2=="A2dpService");machine=0;next}
 a2&&/^  mActiveDevice: /{active_rows++;active=peer($2);next}
 a2&&/^  === A2dpStateMachine for /{machine=peer($4);if(machine)machines++;next}
 a2&&machine&&/^    mConnectionState: /{conn_rows++;conn=($2=="STATE_CONNECTED,"||$2=="STATE_CONNECTED");next}
 a2&&machine&&/^    mIsPlaying: /{play_rows++;play=($2=="true");next}
 a2&&machine&&/^    mCodecConfig:/{
  codec_rows++;c=$0;sub(/^.*codecName:/,"",c);sub(/,.*/,"",c);c=tolower(c);gsub(/[- _]/,"",c)
  hz=$0;sub(/^.*mSampleRate:[^(]*[(]/,"",hz);sub(/[)].*/,"",hz);next
 }
 /^ *mA2dpConnectedDeviceNum: [0-9]+ *$/{counts++;count=$NF}
 /^ *currentlyActiveGroupId: -?[0-9]+ *$/{le_groups++;if($NF>=0)le_active=1}
 /^    mActiveAudioOutDevice: /{le_outs++;if($2!="null")le_active=1}
 END{
  if(mac(target)&&on==1&&device_rows==1&&target_br==1&&active_rows==1&&active&&machines==1&&
     conn_rows==1&&conn&&play_rows==1&&play&&codec_rows==1&&c=="aptxadaptive"&&hz~/^(44100|48000|96000)$/&&
     counts==1&&count==1&&le_groups==1&&le_outs==1&&!le_active)print hz >observed
 }
 # END_ADAPTIVE_OBSERVE
 '
}
adaptive_observation_start(){
 adaptive_raw="$ACTIVE/.adaptive-observed.$$"
 : > "$adaptive_raw"
 adaptive_target=$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null)
 paired_adaptive_identity "$adaptive_target" || adaptive_target=""
 adaptive_bt=$(pidof com.android.bluetooth)
 case "$adaptive_bt" in ''|*[!0-9]*) adaptive_bt="";;esac
 adaptive_proc=""
 [ -z "$adaptive_bt" ] || adaptive_proc=$(awk '{print $22}' "/proc/$adaptive_bt/stat" 2>/dev/null)
}
adaptive_observation_commit(){
 local hz ts old bp proc freq gen born seen extra epoch
 ts=$(date +%s)
 hz=$(cat "$adaptive_raw" 2>/dev/null)
 rm -f "$adaptive_raw"
 case "$adaptive_proc" in ''|*[!0-9]*) hz="";;esac
 case "$hz" in 44100|48000|96000);;*) hz="";;esac
 if [ -n "$hz" ];then
  [ "$adaptive_target" = "$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null)" ] &&
  [ "$adaptive_bt" = "$(pidof com.android.bluetooth)" ] &&
  [ "$adaptive_proc" = "$(awk '{print $22}' "/proc/$adaptive_bt/stat" 2>/dev/null)" ] || hz=""
 fi
 if [ -z "$hz" ];then
  if [ "$(head -1 "$ACTIVE/adaptive.session" 2>/dev/null)" != inactive ];then
   printf 'inactive\n' > "$ACTIVE/.adaptive-session.$$" && mv -f "$ACTIVE/.adaptive-session.$$" "$ACTIVE/adaptive.session"
  fi
  return
 fi
 extra="invalid";seen=0;born=0;old="";bp="";proc="";freq="";gen=""
 if [ -s "$ACTIVE/adaptive.session" ] && [ ! -L "$ACTIVE/adaptive.session" ];then
  read -r old bp proc freq gen born seen extra < "$ACTIVE/adaptive.session"
 fi
 case "$seen:$born" in *[!0-9:]*|:*|*:) seen=0;;esac
 epoch="$adaptive_owner.$tick"
 if [ -z "$extra" ] && [ "$old" = "$adaptive_target" ] && [ "$bp" = "$adaptive_bt" ] &&
    [ "$proc" = "$adaptive_proc" ] && [ "$freq" = "$hz" ] &&
    [ "$seen" -le "$ts" ] && [ $((ts-seen)) -le 6 ] && [ "$born" -le "$seen" ];then
  case "$gen" in "$adaptive_owner".*) epoch="$gen";;*) born="$ts";;esac
 else born="$ts";fi
 printf '%s %s %s %s %s %s %s\n' "$adaptive_target" "$adaptive_bt" "$adaptive_proc" "$hz" "$epoch" "$born" "$ts" > "$ACTIVE/.adaptive-session.$$" &&
   mv -f "$ACTIVE/.adaptive-session.$$" "$ACTIVE/adaptive.session"
}
adaptive_owner="$$.$(awk '{print $22}' "/proc/$$/stat" 2>/dev/null)"
# A stopped Settings process cannot observe timing updates. Wake only for
# confirmed repeat timeouts on the selected LE sink. No volume writes here.
vcp_wake(){
 local label key op state stamp now pid owner
 read -r label key op state stamp < "$ACTIVE/vcp.flag" || return
 [ "$state" = stuck ] && [ "$key" = cd:af ] || return
 [ "$(cat "$edge_dir/case-target" 2>/dev/null)" = A4:90:CE:1D:CD:AF ] || return
 grep -qx "path cd:af BR LE LC3 busy" "$ACTIVE/timing.tmp" || return
 [ "$(grep -c '^path ' "$ACTIVE/timing.tmp")" = 1 ] || return
 pid=$(pidof com.android.bluetooth)
 [ -n "$pid" ] && [ "${op%%-*}" = "$pid" ] || return
 now=$(date +%s)
 [ "$stamp" -le "$now" ] && [ $((now-stamp)) -le 9 ] || return
 [ $((now-vcp_at)) -ge 15 ] || return
 if [ "$vcp_op" != "$op" ];then vcp_op=$op;vcp_count=0;fi
 [ "$vcp_count" -lt 2 ] || return
 owner=com.oplus.wirelesssettings
 if [ "$vcp_count" = 1 ] && pidof "$owner" >/dev/null;then return;fi
 vcp_count=$((vcp_count+1));vcp_at=$now
 (
  if ! pidof "$owner" >/dev/null;then
   timeout 4 content call --uri "content://$owner.androidx-startup/" --method getType >/dev/null 2>&1
  fi
  if pidof "$owner" >/dev/null;then
   timeout 2 am unfreeze "$owner" >/dev/null 2>&1
   log_msg "VCP observer wake $op"
  fi
 ) </dev/null &
}
vcp_at=0;vcp_count=0;vcp_op=
# Catch an earphone detail activity launched before the settings hook was ready.
check_detail(){
 local focus token
 focus=$(dumpsys window |grep 'mCurrentFocus=.*com.oplus.melody.ui.component.detail.DetailMainActivity')
 [ -n "$focus" ] || return
 [ "$(cat "$edge_dir/case-target")" = A4:90:CE:1D:CD:AF ] || return
 timeout 3 dumpsys activity -a com.oplus.melody/.ui.component.detail.DetailMainActivity |awk '
 /^  ACTIVITY /{detail=($2~/^com.oplus.melody.*DetailMainActivity$/)}
 detail&&/mArguments=.*device_mac_info=A4:90:CE:1D:CD:AF/{ok=1}
 END{exit !ok}' || return
 [ "$focus" = "$(dumpsys window |grep 'mCurrentFocus=.*com.oplus.melody.ui.component.detail.DetailMainActivity')" ] || return
 token=$(echo "$focus"|awk -F'[ {]+' '{for(i=1;i<=NF;i++)if($i~/^[0-9a-f]+$/)print $i}')
 [ -n "$token" ] && mkdir "$ACTIVE/detail.lock" 2>/dev/null || return
 if [ "$(cat "$ACTIVE/detail.last" 2>/dev/null)" != "$token" ];then
   echo "$token" >"$ACTIVE/detail.last"
   timeout 4 am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix cd:af --ez openPanel true >/dev/null
 fi
 rmdir "$ACTIVE/detail.lock"
}
rmdir "$ACTIVE/detail.lock" 2>/dev/null
tick=0
while [ -d "$ACTIVE" ]; do
  watch_open
  if grep -qx 'path cd:af BR LE LC3 busy' /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/timing 2>/dev/null && [ $(($(date +%s)-${last_thaw86:-0})) -ge 12 ];then
    vp=$(pidof com.android.vivo.tws.vivotws)
    if [ -n "$vp" ] && grep -q freezer_trap /proc/"$vp"/wchan 2>/dev/null;then
      last_thaw86=$(date +%s)
      (timeout 4 content call --uri content://com.android.vivo.tws.vivotws.androidx-startup/ --method getType) </dev/null >/dev/null 2>&1 &
    fi
  fi
  if [ -e /data/adb/modules/vivotws_ksu/disable ] || [ -e /data/adb/modules/vivotws_ksu/remove ]; then
    sh "$ACTIVE/caseguard.sh" off
    sh "$ACTIVE/lc3.sh" stock
    restore_r22
    log_msg "Module disabled or removed"
    force_hosts
    am force-stop --user 0 "$BRIDGE" >/dev/null 2>&1
    am force-stop --user 0 "$POPUP" >/dev/null 2>&1
    break
  fi
  if [ -z "$stream" ] || ! kill -0 "$stream" 2>/dev/null; then
    sh "$ACTIVE/diagnostics.sh" stream &
    stream=$!
    echo "$stream" > "$ACTIVE/stream.pid"
  fi
  if [ "$tick" = 0 ]; then enable_r22; fi
  if [ $((tick % 3)) = 0 ] && [ -e "$ACTIVE/enable-case" ]; then
    bp=$(pidof com.android.bluetooth)
    if [ -n "$bp" ] && [ "$bp" != "$(cat "$ACTIVE/case.try" 2>/dev/null)" ] && [ "$bp" != "$case_failed" ]; then
      if [ -n "$(awk -f "$ACTIVE/eligible.awk" /data/misc/bluedroid/bt_config.conf)" ];then
      (set -o pipefail; sh "$ACTIVE/caseguard.sh" start 2>&1 |cat) || { case_failed="$bp"; log_msg "case guard unavailable pid=$bp"; }
      fi
    fi
  fi
  for proc in com.oplus.melody com.oplus.melody:fg com.oplus.wirelesssettings; do
    guard="$ACTIVE/guard/$proc"
    [ ! -e "$guard.blocked" ] || continue
    for pid in $(pidof "$proc" 2>/dev/null); do
      case "$pid" in ''|*[!0-9]*) continue;; esac
      [ "$(tr '\000' '\n' < "/proc/$pid/cmdline" 2>/dev/null | head -n 1)" = "$proc" ] || continue
      generation="$(awk '{print $22}' "/proc/$pid/stat" 2>/dev/null)"
      [ -n "$generation" ] || continue
      marker="$seen/$pid.$generation"
      [ ! -e "$marker" ] || continue
      grep -q '/libart.so' "/proc/$pid/maps" 2>/dev/null || continue
      # No more than three process-load attempts per minute. Avoid a crash/restart loop.
      nowsec="$(date +%s)"
      last=0; attempts=0
      if [ -r "$guard" ]; then read last attempts < "$guard"; fi
      case "$last:$attempts" in *[!0-9:]*) last=0; attempts=0;; esac
      if [ $((nowsec - last)) -ge 60 ]; then last="$nowsec"; attempts=0; fi
      if [ "$attempts" -ge 3 ]; then
        touch "$guard.blocked"
        log_msg "ART load paused for $proc after repeated restarts. Module action resets protection."
        continue
      fi
      printf "%s %s\n" "$last" "$((attempts + 1))" > "$guard"
      # Android may reclaim cache files during normal use. Restore the module-owned
      # payload before injecting a newly started host, never inject with missing DEX.
      pkg="${proc%%:*}"
      stage_ok=1
      for base in "/data/user/0/$pkg" "/data/user_de/0/$pkg"; do
        [ -d "$base" ] || continue
        [ -r "$base/cache/vivotws-ksu/bootstrap.dex" ] &&
          [ -r "$base/cache/vivotws-ksu/bridge.apk" ] &&
          [ -r "$base/cache/vivotws-ksu/lib/libdexkit.so" ] || stage_ok=0
      done
      if [ "$stage_ok" = 0 ]; then
        stage_app "$pkg" || { log_msg "Payload staging failed for $pkg; skipping injection"; continue; }
      fi
      touch "$marker"
      "$ACTIVE/payload/injector" --pid "$pid" --libs "$ACTIVE/payload/libvivotws_ksu.so" --memfd --timeout 4000 >"$ACTIVE/inject-$pid.log" 2>&1
      rc=$?
      if { [ "$proc" = com.oplus.melody:fg ] || [ "$proc" = com.oplus.wirelesssettings ]; } && [ "$rc" = 0 ];then
        (sleep .45;check_detail) </dev/null >>"$ACTIVE/monitor.log" 2>&1 &
      fi
      echo "$rc $pid" > "$guard.result"
      log_msg "ART load request process=$proc pid=$pid rc=$rc"
    done
  done
  if [ $((tick % 2)) -eq 0 ]; then
    adaptive_observation_start
    dumpsys bluetooth_manager 2>>"$ACTIVE/monitor.log" | adaptive_observe | awk -v out="$ACTIVE/timing.tmp" -v activefile="$ACTIVE/active-le" -f "$ACTIVE/route.awk" -f "$ACTIVE/devices.awk" > "$ACTIVE/links.tmp"
    adaptive_observation_commit
    # A passive per-target phase from the already running stack dump. No
    # new polling, profile API, Settings wake or address in these logs.
    peer=$(cut -c13-17 /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null|tr A-F a-f)
    if echo "$peer"|grep -Eq '^[a-f0-9]{2}:[a-f0-9]{2}$';then
      phase=$(awk -v k="$peer" '
        $2==k&&$1=="acl-confirmed"{br=$3;le=$4;known++}
        $2==k&&$1=="le-profile"{profile=1}
        $2==k&&$1=="path"&&$6=="busy"{route=$5}
        $2==k&&$1=="live"{stream=1}
        END{
         if(known!=1)print "unverified";
         else if(br=="-"&&le=="-")print "no-acl";
         else if(route=="LC3"&&stream)print "le-stream";
         else if(route=="A2DP")print (profile?"classic-le-standby":"classic-no-le-profile");
         else if(profile)print "le-profile-idle";
         else print "acl-no-le-profile"
        }' "$ACTIVE/timing.tmp")
      if [ "$phase" != "$(head -1 "$ACTIVE/reconnect.stage" 2>/dev/null)" ];then
        printf '%s\n' "$phase" >"$ACTIVE/reconnect.stage.new" && mv -f "$ACTIVE/reconnect.stage.new" "$ACTIVE/reconnect.stage"
        log_msg "TWS reconnect phase=$phase"
      fi
    fi
    if [ -s "$ACTIVE/case.pid" ] && [ "$(cat "$ACTIVE/case.pid")" = "$(pidof com.android.bluetooth)" ] && [ -e "$ACTIVE/enable-case" ];then
      charge_sync
      echo "guard $(cut -c13-17 /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target)" >>"$ACTIVE/timing.tmp"
    fi
    if [ -s "$ACTIVE/vcp.last" ] && [ $(($(date +%s)-$(stat -c %Y "$ACTIVE/vcp.last"))) -le 10 ];then
      awk 'NR==FNR{key=$1;op=$2;state=$3;stamp=$4;next} $1=="mActiveAudioOutDevice:" && tolower(substr($2,length($2)-4))==key{print "vcp-timeout",key,op,state,stamp}' "$ACTIVE/vcp.last" "$ACTIVE/active-le" > "$ACTIVE/vcp.flag"
      if [ -s "$ACTIVE/vcp.flag" ];then
        read -r vcp_label vcp_key vcp_id vcp_state vcp_stamp < "$ACTIVE/vcp.flag"
        if echo "$vcp_stamp"|grep -Eq "^[0-9]{10}$" && [ $(($(date +%s)-vcp_stamp)) -le 9 ];then
          cat "$ACTIVE/vcp.flag" >> "$ACTIVE/timing.tmp"
          vcp_wake
        fi
      fi
    fi
    for b in /data/user/0 /data/user_de/0;do
      c=$b/com.oplus.wirelesssettings/cache/vivotws-ksu
      [ -d "$c" ] || continue
      if ! cmp -s "$ACTIVE/timing.tmp" "$c/timing" || [ $((tick % 8)) = 0 ];then
        cp "$ACTIVE/timing.tmp" "$c/timing.new" && chown "$(stat -c %u:%g "$c")" "$c/timing.new" && chmod 600 "$c/timing.new" && restorecon "$c/timing.new" >/dev/null 2>&1 && mv -f "$c/timing.new" "$c/timing"
      fi
    done
    while read -r key state stamp; do
      file="$ACTIVE/links/$key"
      now=$(date +%s)
      if [ "$state" = link ] && ! pidof "$BRIDGE" >/dev/null && [ $((tick % 4)) = 0 ];then start_bridge </dev/null;fi
      if [ "$state" = down ]; then
        if [ ! -f "$file.off" ];then echo "$now" > "$file.off"
        elif [ $((now-$(cat "$file.off"))) -ge 3 ];then rm -f "$file.card";fi
      elif [ -f "$file.off" ];then
        if [ $((now-$(cat "$file.off"))) -ge 4 ];then rm -f "$file.card";fi
        rm -f "$file.off"
      fi
      old=none; prev=""
      [ ! -r "$file" ] || read -r old prev < "$file"
      if [ "$state" != "$old" ] || { [ -n "$stamp" ] && [ "$stamp" != "$prev" ]; }; then
        printf '%s %s\n' "$state" "$stamp" > "$file"
        log_msg "TWS link state=$state previous=$old event=$stamp"
        # A route may disappear repeatedly while one transport stays up.
        if [ "$state" = up ] && [ "$old" != up ];then
          if [ -f "$file.card" ] || { [ -f "$file.edge" ] && [ $((now-$(stat -c %Y "$file.edge"))) -lt 12 ]; };then
            log_msg "popup suppressed device=$key session still connected"
            continue
          fi
          echo "$now" > "$file.card"
          if [ "$old" = none ] && [ "$tick" = 0 ];then continue;fi
          start_bridge </dev/null
          result="$(am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix "$key" --ez darkIcons "$(bar_icons)" </dev/null 2>&1)"
          log_msg "popup launch $result"
        fi
      fi
    done < "$ACTIVE/links.tmp"
  fi
  if [ $((tick % 5)) -eq 0 ]; then
    sh "$ACTIVE/diagnostics.sh" collect
  fi
  if [ $((tick % 10)) -eq 0 ]; then
    if grep -q ' LC3 busy$' "$ACTIVE/timing.tmp";then
      dumpsys media.audio_policy |awk '
       /-STRATEGY_SONIFICATION_RESPECTFUL /{kind="通知";next}
       /-STRATEGY_SONIFICATION /{kind="铃声及闹钟";next}
       /-STRATEGY_DTMF /{kind="拨号音";next}
       kind!="" && /Selected Device:/{le=($0~/BLE_HEADSET/);sp=($0~/OUT_SPEAKER/);print "info|"kind"策略|"(le?(sp?"耳机和扬声器":"耳机"):(sp?"扬声器":"其他设备"));kind=""}' > "$ACTIVE/sound.new"
      mv -f "$ACTIVE/sound.new" "$ACTIVE/sound.status"
    else rm -f "$ACTIVE/sound.status";fi
    pidof "$BRIDGE" >/dev/null 2>&1 || start_bridge
    for marker in "$seen/"*; do
      [ -f "$marker" ] || continue
      oldpid="${marker##*/}"; oldpid="${oldpid%%.*}"
      [ -d "/proc/$oldpid" ] || rm -f "$marker"
    done
  fi
  tick=$((tick + 1))
  sleep 1
done
rm -f "$ACTIVE/monitor.pid"
