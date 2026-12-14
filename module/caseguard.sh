#!/system/bin/sh
set -eu
umask 077
A=/data/adb/vivotws_ksu
cd "$A"
cfg=/data/misc/bluedroid/bt_config.conf
pkg=com.android.bluetooth
dirs="/data/user_de/0/$pkg/cache/vivotws-ksu /data/user/0/$pkg/cache/vivotws-ksu"
if [ "$1" = off ]; then
 for b in /data/user/0 /data/user_de/0;do rm -f "$b/com.oplus.wirelesssettings/cache/vivotws-ksu/case-auto";done
 for c in $dirs; do rm -f "$c/case-ready" "$c/case-session" "$c/case-target" "$c/bootstrap.dex"; rmdir "$c" 2>/dev/null || true;done
 rm -f case.pid
 exit
fi
if [ "$1" = compatible ] || [ "$1" = start ];then
 [ "$(getprop ro.build.version.sdk)" = 37 ] || exit 3
 apk=$(pm path "$pkg"|head -1|cut -d: -f2)
 jar=/system_ext/framework/oplus_bluetooth_common_ext.jar
 [ -r "$apk" ] && [ -r "$jar" ] || exit 3
 if [ "$1" = compatible ] || [ "$(cat case.try 2>/dev/null || true)" != "$(pidof "$pkg")" ];then
  unzip -p "$jar" 'classes*.dex' |strings |awk '/Lcom\/oplus\/bluetooth\/leaudio\/OplusLeAudioRemoteDevice;/{c=1}/oplusTriggerRemoveBondWithNotUuid/{m=1} END{exit !(c&&m)}' || exit 3
  unzip -p "$apk" 'classes*.dex' |strings |grep -q 'oplusTriggerRemoveBondWithNotUuid' || exit 3
 fi
 [ "$1" != compatible ] || exit 0
fi
pid=$(pidof "$pkg") || exit 1
session="$pid:$(awk '{print $22}' /proc/$pid/stat):$(cat /proc/sys/kernel/random/boot_id)"
confirm(){
 [ "$(pidof "$pkg")" = "$pid" ] && [ -e enable-case ] || return 1
 [ "$(awk -f eligible.awk "$cfg")" = "$addr" ] || return 1
 echo "$session:$addr" >case.confirmed
 echo "$pid" >case.pid
 log -t VivoTwsKsu "case guard confirmed pid=$pid"
}
if [ "$1" = resume ];then
 [ -e enable-case ] && [ "$(cat case.try 2>/dev/null)" = "$pid" ] || exit 1
 addr=$(awk -f eligible.awk "$cfg")
 [ "${#addr}" = 17 ] || exit 1
 for c in $dirs;do [ "$(cat "$c/case-target" 2>/dev/null)" = "$addr" ] || exit 1;done
 if [ "$(cat case.confirmed 2>/dev/null || true)" != "$session:$addr" ];then
  born=$(awk -v now="$(date +%s)" -v ticks="$(awk '{print $22}' /proc/$pid/stat)" '{print int(now-$1+ticks/100)}' /proc/uptime)
  awk -v p="$pid" -v t="$born" '$1>=t && $2==p && $5=="VivoTwsKsu:" && /TWS case guard: keep existing pairing on LE disconnect/{ok=1} END{exit !ok}' trace || exit 1
 fi
 confirm
 exit 0
fi
if [ "$1" = start ] && [ "$(cat case.pid 2>/dev/null || true)" = "$pid" ] && [ -s /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target ];then exit 0;fi
if [ "$1" = status ]; then
 if [ -s case.pid ] && [ "$(cat case.pid)" = "$pid" ];then
  echo 'ok|关盒保护|已加载 · 仅处理目标耳机的 LE 断开'
  if pidof com.oplus.wirelesssettings >/dev/null && [ -s /data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/case-auto ];then
   echo 'info|开盖回连|蓝牙设置进程运行中 · 等待耳机连接信号'
  else echo 'info|开盖回连|检测到耳机链路后自动唤起监听';fi
 else echo 'info|关盒保护|本次蓝牙进程未启用';fi
 exit 0
fi
[ "$1" = start ] || exit 2
addr=$(awk -f "$A/eligible.awk" "$cfg")
[ "${#addr}" = 17 ] && echo "$addr"|grep -Eq '^([0-9A-F]{2}:){5}[0-9A-F]{2}$' || exit 4
for b in /data/user/0 /data/user_de/0; do
 c=$b/com.oplus.wirelesssettings/cache/vivotws-ksu
 [ -d "$c" ] || continue
 echo "$addr" > "$c/case-auto"
 chown "$(stat -c %u:%g "$c")" "$c/case-auto"
 chmod 600 "$c/case-auto"
 restorecon "$c/case-auto" >/dev/null 2>&1
done
[ "$(cat case.try 2>/dev/null || true)" != "$pid" ] || exit 5
for c in $dirs;do
 [ -d "${c%/*}" ] || continue
 mkdir -p "$c"
 cp payload/bootstrap.dex "$c/bootstrap.dex.tmp"
 chmod 444 "$c/bootstrap.dex.tmp"
 mv -f "$c/bootstrap.dex.tmp" "$c/bootstrap.dex"
 rm -f "$c/case-ready" "$c/case-session"
 echo "$session" > "$c/case-session"
 chown bluetooth:bluetooth "$c/case-session"
 echo "$addr" > "$c/case-target"
 chown bluetooth:bluetooth "$c" "$c/case-target" "$c/bootstrap.dex"
 chmod 700 "$c";chmod 600 "$c/case-target"
 restorecon -RF "$c" >/dev/null 2>&1
done
rm -f case.pid case.confirmed
echo "$pid" > case.try
payload/injector --pid "$pid" --libs "$A/payload/libcaseguard.so" --memfd --timeout 4000 >case-load.log 2>&1 || exit 6
for i in $(seq 1 40);do
 for c in $dirs;do
  if [ -f "$c/case-ready" ] && [ ! -L "$c/case-ready" ] && [ "$(head -c 150 "$c/case-ready")" = "$session:$addr" ];then confirm;exit 0;fi
 done
 sleep .25
done
exit 7
