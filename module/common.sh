#!/system/bin/sh
BRIDGE=com.Fusion.Btremix
POPUP=local.vivo.connection
HOSTS="com.oplus.melody com.oplus.wirelesssettings"
ACTIVE=/data/adb/vivotws_ksu

log_msg() { log -t VivoTwsKsu "$*"; printf '%s\n' "$*"; }

r22_key=persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support
enable_r22() {
  [ "$(getprop ro.product.model)" = PJZ110 ] || return 0
  [ ! -f "$ACTIVE/disable-r22" ] || return 0
  [ -z "$(getprop "$r22_key")" ] || return 0
  [ -x /data/adb/ksu/bin/resetprop ] || return 0
  if /data/adb/ksu/bin/resetprop -n "$r22_key" true; then
    cat /proc/sys/kernel/random/boot_id > "$ACTIVE/r22-owned"
    log_msg "aptX Adaptive R2.2 available for new negotiations"
  fi
}
restore_r22() {
  [ -f "$ACTIVE/r22-owned" ] || return 0
  if [ "$(cat "$ACTIVE/r22-owned")" = "$(cat /proc/sys/kernel/random/boot_id)" ] && [ "$(getprop "$r22_key")" = true ]; then
    /data/adb/ksu/bin/resetprop -n -d "$r22_key" || return 1
  fi
  rm -f "$ACTIVE/r22-owned"
}
force_hosts() {
  for pkg in $HOSTS; do am force-stop --user 0 "$pkg" >/dev/null 2>&1; done
}

stop_worker() {
  if [ -r "$ACTIVE/monitor.pid" ]; then
    pid="$(cat "$ACTIVE/monitor.pid")"
    case "$pid" in ''|*[!0-9]*) ;; *)
      if [ -r "/proc/$pid/cmdline" ] && tr '\000' ' ' < "/proc/$pid/cmdline" | grep -q '/vivotws_ksu/monitor.sh'; then
        kill "$pid" 2>/dev/null
        for attempt in 1 2 3; do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
      fi ;;
    esac
    rm -f "$ACTIVE/monitor.pid"
  fi
}

stage_app() {
  pkg="$1"
  for base in "/data/user/0/$pkg" "/data/user_de/0/$pkg"; do
  [ -d "$base" ] || continue
  owner="$(stat -c %u:%g "$base")" || return 1
  cache="$base/cache/vivotws-ksu"
  mkdir -p "$cache/lib" || return 1
  for name in bootstrap.dex bridge.apk; do
    tmp="$cache/$name.tmp"
    cp "$ACTIVE/payload/$name" "$tmp" || return 1
    chmod 444 "$tmp" || return 1
    chown "$owner" "$tmp" || return 1
    mv -f "$tmp" "$cache/$name" || return 1
  done
  cp "$ACTIVE/payload/libdexkit.so" "$cache/lib/libdexkit.so.tmp" || return 1
  chmod 500 "$cache/lib/libdexkit.so.tmp" || return 1
  chown "$owner" "$cache/lib/libdexkit.so.tmp" || return 1
  mv -f "$cache/lib/libdexkit.so.tmp" "$cache/lib/libdexkit.so" || return 1
  chown -R "$owner" "$cache" || return 1
  chmod 700 "$cache" "$cache/lib"
  chmod 444 "$cache/bootstrap.dex" "$cache/bridge.apk"
  chmod 500 "$cache/lib/libdexkit.so"
  restorecon -RF "$cache" >/dev/null 2>&1
  done
}

seed_bridge() {
  base="/data/user/0/$BRIDGE"
  [ -d "$base" ] || return 1
  owner="$(stat -c %u:%g "$base")" || return 1
  mkdir -p "$base/files/device-packages" "$base/files/datastore" || return 1
  dest="$base/files/device-packages/vendor.vivo.tws3pro.dcpkg"
  cp "$ACTIVE/payload/device.dcpkg" "$dest.tmp" && chown "$owner" "$dest.tmp" && chmod 600 "$dest.tmp" && mv -f "$dest.tmp" "$dest" || return 1
  settings="$base/files/datastore/device_center_settings.preferences_pb"
  if [ ! -f "$settings" ]; then cp "$ACTIVE/payload/initial.preferences_pb" "$settings" || return 1; fi
  chown "$owner" "$base/files" "$base/files/device-packages" "$base/files/datastore" "$settings"
  chmod 700 "$base/files" "$base/files/device-packages" "$base/files/datastore"
  chmod 600 "$settings"
  restorecon -RF "$base/files/device-packages" "$base/files/datastore" >/dev/null 2>&1
  pm grant "$BRIDGE" android.permission.BLUETOOTH_CONNECT >/dev/null 2>&1
  pm grant "$BRIDGE" android.permission.BLUETOOTH_SCAN >/dev/null 2>&1
  pm grant "$BRIDGE" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
  cmd deviceidle whitelist +"$BRIDGE" >/dev/null 2>&1
  cmd appops set "$BRIDGE" RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1
}

start_bridge() {
  am broadcast --user 0 --include-stopped-packages -a com.Fusion.Btremix.melody.HOST_ANCHORS -n "$BRIDGE/.melody.bridge.MelodyHostAnchorsReceiver" >/dev/null 2>&1
}
