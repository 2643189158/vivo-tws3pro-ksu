#!/system/bin/sh
ACTIVE=/data/adb/vivotws_ksu
. "$ACTIVE/common.sh"
# A manager-launched worker otherwise freezes when the manager goes idle.
if grep -q '^0::/apps/' /proc/$$/cgroup;then
 echo $$ > /sys/fs/cgroup/system/uid_0/cgroup.procs || log_msg "worker cgroup unavailable"
fi
echo $$ > "$ACTIVE/monitor.pid"
trap 'exit 0' TERM INT
trap 'if [ -n "$stream" ]; then kill "$stream" 2>/dev/null; fi; rm -f "$ACTIVE/monitor.pid" "$ACTIVE/stream.pid" "$ACTIVE/trace" "$ACTIVE/trace.1"' EXIT
seen="$ACTIVE/pids"
mkdir -p "$seen" "$ACTIVE/guard"
[ "${1:-}" = hot ] || rm -f "$seen/"*
umask 077
mkdir -p "$ACTIVE/links"
rm -f "$ACTIVE/links/"*
charge_sync(){
 local dir addr value src now age data x readback ts newer
 dir=/data/user_de/0/com.android.bluetooth/cache/vivotws-ksu
 [ -s "$dir/case-target" ] || return 0
 addr=$(cat "$dir/case-target")
 [ "${#addr}" = 17 ] || return 0
 value=-1
 now=$(date +%s)
 if grep -q "^path $(echo "$addr"|cut -c13-17|tr A-F a-f) .* LC3 busy$" "$ACTIVE/timing.tmp";then
  ts=0
  src=/data/user/0/com.android.vivo.tws.vivotws/shared_prefs/earbud_simple_info_sp.xml
  if [ -s "$src" ];then
   age=$((now-$(stat -c %Y "$src")))
   if [ "$age" -ge 0 ] && [ "$age" -lt 300 ];then
    data=$(grep -iF "name=\"$addr\"" "$src" |grep -oE '(left_battery|right_battery)&quot;:[0-9]+'|cut -d: -f2)
    [ -z "$data" ] || ts=$((now-age))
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
    if [ -n "$x" ];then value=$x;ts=$newer;fi
   fi
  done
  if [ $((now-ts)) -gt 55 ] && { ! grep -q "^control $(echo "$addr"|cut -c13-17|tr A-F a-f)$" "$ACTIVE/timing.tmp" || [ $((now-ts)) -gt 300 ]; };then echo charge-query >> "$ACTIVE/timing.tmp";fi
  if [ "$value" != -1 ];then echo "charge $value $ts" >> "$ACTIVE/timing.tmp";fi
 fi
 [ "$value" != -1 ] || [ -n "$charge_last" ] || return 0
 [ "$charge_last" != "$value" ] || { [ "$value" != -1 ] && [ $((now-charge_time)) -ge 45 ]; } || return 0
 echo "$addr $value" > "$dir/charge.new" && chown bluetooth:bluetooth "$dir/charge.new" && restorecon "$dir/charge.new" >/dev/null 2>&1 && mv -f "$dir/charge.new" "$dir/le-charge" || return 0
 charge_time=$now;charge_last=$value
}
tick=0
while [ -d "$ACTIVE" ]; do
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
      echo "$rc $pid" > "$guard.result"
      log_msg "ART load request process=$proc pid=$pid rc=$rc"
    done
  done
  if [ $((tick % 2)) -eq 0 ]; then
    dumpsys bluetooth_manager 2>>"$ACTIVE/monitor.log" | awk -v out="$ACTIVE/timing.tmp" -v activefile="$ACTIVE/active-le" -f "$ACTIVE/route.awk" -f "$ACTIVE/devices.awk" > "$ACTIVE/links.tmp"
    if [ -s "$ACTIVE/case.pid" ] && [ "$(cat "$ACTIVE/case.pid")" = "$(pidof com.android.bluetooth)" ] && [ -e "$ACTIVE/enable-case" ];then
      charge_sync
      echo "guard $(cut -c13-17 /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target)" >>"$ACTIVE/timing.tmp"
    fi
    if [ -s "$ACTIVE/vcp.last" ] && [ $(($(date +%s)-$(stat -c %Y "$ACTIVE/vcp.last"))) -le 10 ];then
      awk 'NR==FNR{key=$1;op=$2;state=$3;stamp=$4;next} $1=="mActiveAudioOutDevice:" && tolower(substr($2,length($2)-4))==key{print "vcp-timeout",key,op,state,stamp}' "$ACTIVE/vcp.last" "$ACTIVE/active-le" > "$ACTIVE/vcp.flag"
      cat "$ACTIVE/vcp.flag" >> "$ACTIVE/timing.tmp"
    fi
    if grep -q '^idle-le ' "$ACTIVE/timing.tmp" && grep -q ' LC3 busy$' "$ACTIVE/timing.tmp" && [ ! -d "$ACTIVE/le-busy" ];then
      echo "sample $tick" >>"$ACTIVE/timing.tmp"
    fi
    for b in /data/user/0 /data/user_de/0;do
      c=$b/com.oplus.wirelesssettings/cache/vivotws-ksu
      [ -d "$c" ] || continue
      if ! cmp -s "$ACTIVE/timing.tmp" "$c/timing" || [ $((tick % 8)) = 0 ];then
        cp "$ACTIVE/timing.tmp" "$c/timing.new" && chown "$(stat -c %u:%g "$c")" "$c/timing.new" && chmod 600 "$c/timing.new" && restorecon "$c/timing.new" >/dev/null 2>&1 && mv -f "$c/timing.new" "$c/timing"
      fi
    done
    for d in /data/user_de/0 /data/user/0; do
      if [ -f "$d/com.oplus.wirelesssettings/cache/vivotws-ksu/prepare-le" ];then
        sh "$ACTIVE/discover.sh" request </dev/null &
        break
      fi
    done
    while read -r key state stamp; do
      file="$ACTIVE/links/$key"
      now=$(date +%s)
      host=com.oplus.wirelesssettings
      if [ "$state" != down ] && [ ! -e "$ACTIVE/guard/$host.blocked" ];then
        if ! pidof "$host" >/dev/null && [ $((now-${wake_at:-0})) -ge 30 ];then
          wake_at=$now
          timeout 4 content query --uri "content://$host/settings/non_indexables_key" </dev/null >/dev/null 2>&1 &
        fi
        if [ "$state" = link ] && [ -s "$ACTIVE/case.pid" ] && [ -e "$ACTIVE/enable-case" ] && [ ! -d "$ACTIVE/le-busy" ] && grep -q "^path $key .*pending idle$" "$ACTIVE/timing.tmp";then
          if [ $((now-${try_at:-0})) -ge 32 ] && [ "${tries:-0}" -lt 2 ];then
            try_at=$now;tries=$((${tries:-0}+1))
            sh "$ACTIVE/reconnect.sh" "" auto "$key" </dev/null 2>&1 |cat &
          fi
        fi
      fi
      if [ "$state" = up ];then tries=0;try_at=0;fi
      if [ "$state" = link ] && ! pidof "$BRIDGE" >/dev/null && [ $((tick % 4)) = 0 ];then start_bridge </dev/null;fi
      if [ "$state" = down ] && [ $((now-${try_at:-0})) -ge 90 ];then tries=0;fi
      [ "$state" != down ] || rm -f "$file.card"
      old=none; prev=""
      [ ! -r "$file" ] || read -r old prev < "$file"
      if [ "$state" != "$old" ] || { [ -n "$stamp" ] && [ "$stamp" != "$prev" ]; }; then
        printf '%s %s\n' "$state" "$stamp" > "$file"
        log_msg "ACL device=$key state=$state previous=$old event=$stamp"
        # A route may disappear repeatedly while one transport stays up.
        if [ "$state" = up ] && [ "$old" != up ];then
          if [ -f "$file.card" ];then
            log_msg "popup suppressed device=$key session still connected"
            continue
          fi
          echo "$now" > "$file.card"
          if [ "$old" = none ] && [ "$tick" = 0 ];then continue;fi
          start_bridge </dev/null
          result="$(am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix "$key" </dev/null 2>&1)"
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
