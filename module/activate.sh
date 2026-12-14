#!/system/bin/sh
set -u
SOURCE="${1:?module source required}"
. "$SOURCE/common.sh"
[ "$(getprop ro.product.cpu.abi)" = arm64-v8a ] || exit 1
[ "$(getprop ro.build.version.sdk)" = 37 ] || exit 1
for pkg in $HOSTS; do pm path "$pkg" >/dev/null 2>&1 || log_msg "Missing optional host $pkg"; done
# Check the old worker's evidence before it rotates trace on shutdown.
if ! sh "$SOURCE/caseguard.sh" resume 2>/dev/null;then rm -f "$ACTIVE/case.pid";fi
stop_worker
rm -f "$ACTIVE/le-result"
# A deliberate install/action resets the per-process circuit breaker.
mkdir -p "$ACTIVE/guard" || exit 1
rm -f "$ACTIVE/guard/"*
mkdir -p "$ACTIVE/payload" || exit 1
chmod 700 "$ACTIVE" "$ACTIVE/payload"
for f in common.sh monitor.sh discover.sh discover.awk devices.awk eligible.awk pac.awk route.awk diagnostics.sh lc3.sh reconnect.sh caseguard.sh activate.sh cleanup.sh; do cp "$SOURCE/$f" "$ACTIVE/$f" || exit 1; chmod 700 "$ACTIVE/$f"; done
for f in bridge.apk popup.apk device.dcpkg bootstrap.dex injector libcaseguard.so libvivotws_ksu.so libdexkit.so initial.preferences_pb; do cp "$SOURCE/payload/$f" "$ACTIVE/payload/$f" || exit 1; done
chmod 700 "$ACTIVE/payload/injector"
chmod 600 "$ACTIVE/payload/"*.apk "$ACTIVE/payload/"*.dex "$ACTIVE/payload/"*.so "$ACTIVE/payload/"*.dcpkg "$ACTIVE/payload/"*.preferences_pb
STAGE="$(mktemp -d /data/local/tmp/vivotws-ksu.XXXXXX)" || exit 1
trap 'rm -f "$STAGE/bridge.apk" "$STAGE/popup.apk"; rmdir "$STAGE" 2>/dev/null' EXIT
chmod 755 "$STAGE"
cp "$ACTIVE/payload/bridge.apk" "$STAGE/bridge.apk" || exit 1
cp "$ACTIVE/payload/popup.apk" "$STAGE/popup.apk" || exit 1
chmod 644 "$STAGE/"*.apk
restorecon -RF "$STAGE" >/dev/null 2>&1
install_overwrite(){
  pkgname=$1
  src=$2
  shift 2
  log_msg "Reinstalling $pkgname"
  pm install -r "$@" --user 0 "$src" && return 0
  sleep 2
  pm install -r "$@" --user 0 "$src"
}
install_overwrite "$BRIDGE" "$STAGE/bridge.apk" -g || exit 1
install_overwrite "$POPUP" "$STAGE/popup.apk" || exit 1
if [ -r "$SOURCE/payload/origin.apk" ]; then
  cp "$SOURCE/payload/origin.apk" "$STAGE/origin.apk" || exit 1
  chmod 644 "$STAGE/origin.apk"
  restorecon "$STAGE/origin.apk" >/dev/null 2>&1
  if install_overwrite com.android.vivo.tws.vivotws "$STAGE/origin.apk"; then
    for perm in BLUETOOTH_SCAN BLUETOOTH_CONNECT; do
      pm grant --user 0 com.android.vivo.tws.vivotws android.permission.$perm
    done
  else
    log_msg "OriginOS companion install failed; check package signature"; exit 1
  fi
  rm -f "$STAGE/origin.apk"
fi
pm grant --user 0 "$POPUP" android.permission.BLUETOOTH_CONNECT >/dev/null 2>&1
am force-stop --user 0 "$BRIDGE" >/dev/null 2>&1
am force-stop --user 0 "$POPUP" >/dev/null 2>&1
force_hosts
seed_bridge || exit 1
for pkg in $HOSTS; do stage_app "$pkg" || exit 1; done
touch "$ACTIVE/disable-qualify"
[ -e "$ACTIVE/case-disabled" ] || touch "$ACTIVE/enable-case"
for c in /data/user*/0/com.oplus.wirelesssettings/cache/vivotws-ksu;do
 rm -f "$c/prepare-le" "$c"/pac-* "$c/lc3-connect"
done
# KernelSU keeps its old WebUI until reboot. Sync only packaged files, preserving logs.
LIVE=/data/adb/modules/vivotws_ksu
if [ "$SOURCE" = /data/adb/modules_update/vivotws_ksu ] && [ -d "$LIVE" ];then
 for f in "$SOURCE"/*.sh "$SOURCE"/*.awk "$SOURCE"/webroot/* "$SOURCE"/payload/*;do
  [ -f "$f" ] || continue
  rel=${f#"$SOURCE/"}
  case "$rel" in */*) mkdir -p "$LIVE/${rel%/*}" || exit 1;;esac
  cp -pf "$f" "$LIVE/$rel" || exit 1
 done
 cp -pf "$SOURCE/module.prop" "$LIVE/module.prop"
fi
start_bridge
nohup /system/bin/sh "$ACTIVE/monitor.sh" </dev/null >>"$ACTIVE/monitor.log" 2>&1 &
log_msg "Module service started; open Bluetooth settings to test the panel."
