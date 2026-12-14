#!/system/bin/sh
# Android Binder rejects private log file descriptors. Pipe both streams first.
if [ "$1" != status ] && [ "$1" != internal ];then
 set -o pipefail
 sh "$0" internal "$@" 2>&1 | cat
 exit $?
fi
[ "$1" != internal ] || shift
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
notify(){ echo "$*" >le-result;log -t VivoTwsKsu "LE: $*"; }
fail(){ if [ "${dry:-0}" != 1 ];then notify "$*";fi;echo "$*" >&2;exit 1; }
case "$1" in
 status)
 list |while read -r addr type state;do
  k=$(echo "$addr"|cut -c13-17)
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
 if grep -Eq '^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$' active-le || grep -q '^live ' timing.tmp;then
  echo 'prepare|off|已使用 LE 音频输出，无需补齐服务'
 elif [ -d le-busy ];then echo 'prepare|off|切换中，请稍候'
 else echo 'prepare|on|确认后重启蓝牙';fi
 choices=$(awk -f eligible.awk "$cfg")
 if [ "${#choices}" != 17 ];then
   echo 'route|off|需要唯一已记录 ASCS 的耳机。缺少 ASCS 时，请先补齐 LC3 服务。'
 elif grep -Eq '^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$' active-le;then
   echo 'route|off|已有 LE 媒体输出，无需恢复。'
 else echo 'route|on|已记录 ASCS。可尝试恢复媒体输出或重新连接，不重启蓝牙。';fi
 if [ -s le-result ];then echo "info|上次切换请求|$(head -1 le-result)";fi
 exit 0;;
 request)
 for dir in $dirs;do
  r="$dir/prepare-le"
  [ -f "$r" ] && [ ! -L "$r" ] || continue
  id=$(head -c 18 "$r"|tr A-F a-f)
  age=$(($(date +%s)-$(stat -c %Y "$r")))
  rm -f "$r"
  [ "$age" -le 10 ] && [ "$age" -ge 0 ] && [ "${#id}" = 17 ] || exit 1
  exec sh "$A/discover.sh" apply "$id"
 done
 exit 0;;
 apply|check) ;;
 *) exit 2;;
esac
dry=0
[ "$1" != check ] || dry=1
addr=$(online) || { sleep .25; addr=$(online); } || fail '请只连接一副目标耳机'
[ "${#addr}" = 17 ] && echo "$addr"|grep -Eq '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' || fail '没有唯一已连接的目标耳机'
[ "$addr" = "${2:-$addr}" ] || fail '设备已切换，请重试'
p=$(probe "$addr")
echo "$p"|grep -Eq '^LC3( 1844)?( 1846)? 184e 1850$' || fail '尚未实读到 LC3，请先打开蓝牙设置'
list |grep -q "^$addr dual " || fail '缺少 LE 配对，请先完成耳机配对'
power=$(settings get global bluetooth_on) || fail '无法读取蓝牙状态'
[ "$power" = 1 ] || dumpsys bluetooth_manager |grep -Eq '^  State: +ON$' || fail '蓝牙未开启' 
[ "$(list|wc -l)" = 1 ] || fail '存在多副已配对耳机，暂不自动切换'
case "$p" in *1846*) ;; *)
 [ -e enable-case ] && sh caseguard.sh compatible || fail '缺少 CSIS 且无法启用关盒保护，保留当前协议';;
esac
if dumpsys audio | grep -Eq 'mMode=MODE_(IN_CALL|IN_COMMUNICATION)|mMode: MODE_(IN_CALL|IN_COMMUNICATION)';then fail '通话期间不能重启蓝牙';fi
if [ "$dry" = 0 ];then
 dumpsys bluetooth_manager |awk '/^    mActiveAudioOutDevice: null/{idle=1} /^    mActiveAudioOutDevice: .*:..$/{active=1} END{exit !(idle&&!active)}' || fail '已有 LE 输出或无法核实状态，已取消重启'
fi
mkdir le-busy 2>/dev/null || fail '切换中，请稍候'
tmp="$cfg.vivotws"
[ "$dry" = 0 ] || tmp=le-busy/test
scan=$(settings get global ble_scan_always_enabled || echo unknown)
restore(){
 if [ "$scan" = 1 ];then settings put global ble_scan_always_enabled 1 || true;fi
 cmd bluetooth_manager enable >/dev/null
}
cleanup(){
 rm -f "$tmp"
 if [ "$off" = 1 ];then restore || true;fi
 rm -f le-busy/base le-busy/source
 rmdir le-busy
}
off=0
trap cleanup EXIT
trap 'exit 1' INT TERM
prepare(){
 cp "$cfg" le-busy/source
 chmod 600 le-busy/source
 awk -v mode=list -f discover.awk le-busy/source |grep -q "^$addr dual " || fail '配对已变化，停止写入'
awk -v mode=merge -v id="$addr" -v extra="$p" -f discover.awk le-busy/source > "$tmp" || fail '设备记录重复，放弃修改'
awk -v mode=list -f discover.awk "$tmp" |grep -q "^$addr dual ready$" || fail '服务校验失败'
grep -v '^ServiceLe = ' le-busy/source >le-busy/base
grep -v '^ServiceLe = ' "$tmp"|cmp -s - le-busy/base || fail '配置校验失败'
rm -f le-busy/base
[ "$dry" = 0 ] || return 0
chown "$(stat -c %u:%g "$cfg")" "$tmp"
chmod "$(stat -c %a "$cfg")" "$tmp"
restorecon "$tmp"
}
prepare
if [ "$dry" = 1 ];then echo "preflight OK: $p";exit 0;fi
notify '服务已预校验，正在备份和重启蓝牙'
cp le-busy/source le-preflight
chmod 600 le-preflight
off=1
if [ "$scan" = 1 ];then settings put global ble_scan_always_enabled 0; sleep 1;fi
cmp -s "$cfg" le-busy/source || prepare
cmd bluetooth_manager disable >/dev/null
cmd bluetooth_manager wait-for-state:STATE_OFF >/dev/null || fail '蓝牙未完全关闭，已取消'
for i in $(seq 1 60);do pidof com.android.bluetooth >/dev/null || break;sleep .05;done
pidof com.android.bluetooth >/dev/null && fail '蓝牙进程仍在运行，放弃修改'
if ! cmp -s "$cfg" le-busy/source;then
 log -t VivoTwsKsu 'LE: config changed on shutdown; rebuilding'
 prepare
fi
mv -f le-busy/source le-before
cmp -s "$cfg" le-before || fail '系统已修改配置，取消'
pidof com.android.bluetooth >/dev/null && fail '蓝牙已重新启动，取消'
mv -f "$tmp" "$cfg"
restorecon "$cfg"
restore
off=0
notify '服务已合并，等待蓝牙就绪'
for i in $(seq 1 35);do
 if pidof com.android.bluetooth >/dev/null && [ "$(settings get global bluetooth_on)" = 1 ]; then
  case "$p" in *1846*) break;; *)
   [ "$(cat case.pid 2>/dev/null || true)" = "$(pidof com.android.bluetooth)" ] && break;;
  esac
 fi
 sleep 1
done
sh reconnect.sh "$addr" || fail '服务已合并，LE 连接请求失败，请检查保护状态'
notify '已请求 LC3，等待目标耳机成为 LE 媒体输出'
key=$(echo "$addr"|cut -c13-17|tr a-f A-F)
for i in $(seq 1 35);do
 if grep -Eq "^    mActiveAudioOutDevice: .*:$key$" active-le;then
  notify '目标耳机已成为 LE 媒体输出，播放时可查看实际码率';exit 0
 fi
 sleep 1
done
fail '未确认目标耳机 LE 输出，请检查音频组和连接策略，无需重复补服务' 
