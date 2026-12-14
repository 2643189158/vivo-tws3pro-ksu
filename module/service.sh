#!/system/bin/sh
MODDIR=${0%/*}
while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 3; done
until [ "$(getprop sys.user.0.ce_available)" = true ] || [ -d /data/user/0/com.android.settings ]; do sleep 3; done
[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || exit 0
sh "$MODDIR/activate.sh" "$MODDIR"
