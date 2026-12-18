#!/system/bin/sh
SKIPUNZIP=0
ui_print "vivo TWS / iQOO - KernelSU test"
[ "$(getprop ro.product.cpu.abi)" = arm64-v8a ] || abort "arm64-v8a required"
[ "$(getprop ro.build.version.sdk)" = 37 ] || abort "Android 17 required"
# Install only. Never source this from boot or the module action.
confirm_down(){
  keys=$(/system/bin/getevent -pl | awk '/^add device /{dev=$NF;ok=0} /name:/{ok=($0~/gpio.keys|pmic.resin|qpnp|volume.keys|mtk.kpd|matrix.keypad|pwrkey|keypad/ && $0!~/[Jj]ack|[Vv]irtual|uinput/)} ok && /KEY_VOLUMEDOWN/ && dev~/^\/dev\/input\/event[0-9]+$/{print dev;exit}')
  [ -n "$keys" ] || return 1
  ui_print "⚠ 将清除手机所有蓝牙配对记录并重启蓝牙"
  ui_print "耳机、手表、车机等都将断开，需重新配对。此操作不可撤销。"
  ui_print "15 秒内按一次机身【音量减 −】确认刷入，否则自动退出。"
  /system/bin/sh -c '
    /system/bin/timeout 15 /system/bin/getevent -l "$1" > "$2" & reader=$!
    trap "kill $reader 2>/dev/null || true" EXIT
    while read -r type key value rest;do
      if [ "$type:$key:$value" = EV_KEY:KEY_VOLUMEDOWN:DOWN ];then exit 0;fi
    done < "$2"
    exit 1
  ' sh "$keys" "$workdir/events"
}
workdir=$(mktemp -d /data/local/tmp/vivotws-install.XXXXXX) || abort "无法创建安装临时目录"
clean_install(){ rm -f "$workdir/events" "$workdir/reset.dex"; rmdir "$workdir"; }
stop_install(){ clean_install; abort "$1"; }
/system/bin/mkfifo "$workdir/events" || stop_install "无法监听按键，已取消"
confirm_down || stop_install "未收到音量减确认，已取消刷入，未清除配对。"
ui_print "已确认，正在检查蓝牙和配对列表…"
cp "$MODPATH/pair-reset.dex" "$workdir/reset.dex" && chmod 444 "$workdir/reset.dex" || stop_install "配对工具不可用"
reset_tool(){ CLASSPATH="$workdir/reset.dex" /system/bin/timeout 25 /system/bin/app_process /system/bin PairReset "$1"; }
bt_on(){ cmd bluetooth_manager enable >/dev/null && cmd bluetooth_manager wait-for-state:STATE_ON >/dev/null; }
cmd bluetooth_manager wait-for-state:STATE_ON >/dev/null || bt_on || stop_install "蓝牙未就绪，停止刷入"
count=$(dumpsys bluetooth_manager | awk '/^  Bonded devices: [0-9]+$/{print $3;exit}')
[ -n "$count" ] && [ "$(reset_tool count)" = "paired=$count" ] || stop_install "无法核对配对列表，停止刷入"
ui_print "正在取消 $count 个设备的配对…"
reset_tool forget-confirmed || stop_install "取消配对未完成，部分设备可能需重新配对，停止刷入"
clean_install
rm -f "$MODPATH/pair-reset.dex"
ui_print "正在重启蓝牙…"
if ! cmd bluetooth_manager disable >/dev/null || ! cmd bluetooth_manager wait-for-state:STATE_OFF >/dev/null;then
  bt_on
  abort "配对已清除，蓝牙关闭失败，已尝试恢复开启"
fi
bt_on || abort "配对已清除，请手动开启蓝牙，刷入中止"
dumpsys bluetooth_manager | grep -q '^  Bonded devices: 0$' || abort "蓝牙已开启，未能确认配对数为零，刷入中止"
ui_print "蓝牙已重启，配对记录已清除。"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/payload/twsevents" 0 0 0700
set_perm "$MODPATH/payload/twsrate" 0 0 0700
set_perm "$MODPATH/payload/injector" 0 0 0700
for f in activate.sh monitor.sh common.sh cleanup.sh service.sh action.sh diagnostics.sh; do set_perm "$MODPATH/$f" 0 0 0755; done
ui_print "Activating current-session service; no reboot"
sh "$MODPATH/activate.sh" "$MODPATH" || abort "Activation failed"
[ -s /data/adb/vivotws_ksu/monitor.pid ] || sleep 2
kill -0 "$(cat /data/adb/vivotws_ksu/monitor.pid)" 2>/dev/null || abort "守护进程未启动，请检查日志"
ui_print "请进入系统蓝牙设置，重新配对你的设备。"
ui_print "模块已生效，无需重启手机。"
