#!/system/bin/sh
# Retain passive ASCS/PACS evidence only. Older callers cannot write or restart.
if [ "${1:-}" != status ];then printf '%s\n' '补齐服务入口已移除' >&2;exit 64;fi
set -eu
umask 077
A=/data/adb/vivotws_ksu
cd "$A"
cfg=/data/misc/bluedroid/bt_config.conf
dirs="/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu /data/user/0/com.oplus.wirelesssettings/cache/vivotws-ksu"
list(){ awk -v mode=list -f discover.awk "$cfg"; }
online(){
 for line in "$(awk '$2=="up"{print $1}' links.tmp)";do
  [ "${#line}" = 5 ] || return 1
  list |awk -v key="$line" 'substr($1,13)==key{print $1}'
 done
}
probe(){
 key=$(echo "$1"|tr -d :|tr a-f A-F)
 for dir in $dirs;do
  f="$dir/pac-$key"
  [ -f "$f" ] && [ ! -L "$f" ] || continue
  [ "$(stat -c %Y "$f")" -ge "$(stat -c %Y monitor.pid)" ] || continue
  head -c 80 "$f";return
 done
}
case "$1" in
 status)
 list |while read -r addr type state;do
  k=$(echo "$addr"|cut -c13-17)
  live="/data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/live-uuids"
  btpid=$(pidof com.android.bluetooth || true)
  if [ -n "$btpid" ] && [ -f "$live" ] && [ ! -L "$live" ] &&
     [ "$(( $(date +%s) - $(stat -c %Y "$live") ))" -lt 40 ] &&
     [ "$(head -c 50 "$live" 2>/dev/null)" = "$btpid $(echo "$addr"|tr a-f A-F)" ] &&
     grep -q "^acl-confirmed $k .* LE$" "/data/user_de/0/com.oplus.wirelesssettings/cache/vivotws-ksu/timing" && [ -e "$A/enable-case" ];then
    echo "ok|服务 · $k|本次连接已实读并由系统确认 ASCS 和 PACS"
    continue
  fi
  case "$state" in ready) echo "ok|服务 · $k|系统已记录 ASCS 和 PACS";;partial) echo "warn|服务 · $k|只记录了 ASCS，缺少 PACS";;*) echo "warn|服务 · $k|系统未记录 ASCS";;esac
  grep -q "^$k up " links.tmp || continue
  p=$(probe "$addr")
  case "$p" in
   LC3*) echo "ok|耳机实读 · $k|支持 LC3 下行 · $p";;
   no-*) echo "info|耳机实读 · $k|未确认 LC3 下行 · $p";;
   '') echo "info|耳机实读 · $k|等待探测，请打开系统蓝牙设置";;
   *) echo "warn|耳机实读 · $k|探测未完成 · $p";;
  esac
  [ "$type" = dual ] || echo "warn|配对 · $k|尚未建立 LE 加密配对"
 done
 # Historical recovery reports intentionally not returned or modified.
 exit 0;;
 *) exit 64;;
esac
