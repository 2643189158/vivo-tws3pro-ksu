#!/system/bin/sh
set -eu
cd /data/adb/vivotws_ksu
. ./common.sh
cfg=/data/misc/bluedroid/bt_config.conf
addr=$(awk -f "$ACTIVE/eligible.awk" "$cfg")
[ "${#addr}" = 17 ] && echo "$addr"|grep -Eq '^([0-9A-F]{2}:){5}[0-9A-F]{2}$' || { echo '请确认只有一副已配置 LE 的 vivo 或 iQOO 耳机' >&2;exit 3; }
if [ "${2:-}" = auto ];then
 [ "$(echo "$addr"|cut -c13-17|tr A-F a-f)" = "$3" ] || exit 3
 [ "$(awk '$2!="down"{n++}END{print n+0}' links.tmp)" = 1 ] || exit 3
fi
[ -z "${1:-}" ] || [ "$addr" = "$(echo "$1" |tr a-f A-F)" ] || exit 3
if dumpsys bluetooth_manager 2>/dev/null |grep -Eq '^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$'; then echo '已有 LE 输出，保留当前连接';exit 0;fi
if [ "$(cat case.pid 2>/dev/null || true)" != "$(pidof com.android.bluetooth)" ] || [ ! -s case.pid ] || [ "$(cat /data/user_de/0/com.android.bluetooth/cache/vivotws-ksu/case-target 2>/dev/null || true)" != "$addr" ];then
 awk -v id="$addr" '/^\[/{ok=(toupper($0)=="[" id "]")} ok && /^Service(Le)? = .*00001846-/{cs=1}END{exit !cs}' "$cfg" || { echo '缺少协调集服务，请先启用关盒保护' >&2;exit 5; }
fi
pkg=com.oplus.wirelesssettings
[ ! -e "guard/$pkg.blocked" ] || exit 4
# The existing settings process owns the audio panel binder. Keep it alive.
if ! pidof "$pkg" >/dev/null;then stage_app "$pkg";fi
timeout 4 content query --uri "content://$pkg/settings/non_indexables_key" >/dev/null 2>&1 || true
dir=
for base in /data/user_de/0 /data/user/0;do
 c=$base/$pkg/cache/vivotws-ksu
 [ -d "$c" ] || continue
 [ "${2:-}" = auto ] || rm -f "$c/lc3-connect"
 [ -f "$c/pac-$(echo "$addr"|tr -d :)" ] && dir=$c
done
[ -n "$dir" ] || dir=/data/user_de/0/$pkg/cache/vivotws-ksu
[ -d "$dir" ] || exit 6
f=$dir/lc3-connect
tmp=$(mktemp "$dir/req.XXXXXX")
trap 'rm -f "$tmp" "$f"' EXIT
if [ "${2:-}" = auto ];then
 [ ! -e "$f" ] && [ ! -d le-busy ] || exit 7
 echo "auto:$addr" > "$tmp"
else echo "$addr" > "$tmp";fi
chown "$(stat -c %u:%g "$dir")" "$tmp"
chmod 600 "$tmp"
restorecon "$tmp" >/dev/null 2>&1
mv -f "$tmp" "$f"
for n in $(seq 1 48);do
 if [ ! -e "$f" ];then echo '后台已接收 LE 重连请求，等待系统协商';exit 0;fi
 sleep .25
done
echo '后台未接收请求，请打开一次蓝牙设置后重试' >&2
exit 6
