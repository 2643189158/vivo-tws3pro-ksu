#!/system/bin/sh
. "${0%/*}/common.sh"
stop_worker
sh "$ACTIVE/caseguard.sh" off
sh "$ACTIVE/lc3.sh" stock
restore_r22
force_hosts
am force-stop --user 0 "$BRIDGE" >/dev/null 2>&1
am force-stop --user 0 "$POPUP" >/dev/null 2>&1
for pkg in $HOSTS; do
  for base in /data/user/0 /data/user_de/0; do
  cache="$base/$pkg/cache/vivotws-ksu"
  rm -f "$cache/prepare-le" "$cache"/pac-* "$cache/timing" "$cache/timing.new" "$cache/case-auto" "$cache/lc3-connect" "$cache/bootstrap.dex" "$cache/bridge.apk" "$cache/lib/libdexkit.so"
  rmdir "$cache/lib" "$cache" 2>/dev/null
  done
done
cmd deviceidle whitelist -"$BRIDGE" >/dev/null 2>&1
pm uninstall --user 0 "$BRIDGE" >/dev/null 2>&1
pm uninstall --user 0 "$POPUP" >/dev/null 2>&1
[ "$ACTIVE" = /data/adb/vivotws_ksu ] && rm -rf "$ACTIVE"
log_msg "vivo TWS integration stopped and cleaned"
