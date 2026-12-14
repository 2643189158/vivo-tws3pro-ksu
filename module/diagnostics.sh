#!/system/bin/sh
umask 077
A=/data/adb/vivotws_ksu
M=/data/adb/modules/vivotws_ksu
[ -d "$M" ] || M=/data/adb/modules_update/vivotws_ksu
[ -d "$M" ] || exit 2
D="$M/logs"
S="$D/saved"
mkdir -p "$D" || exit 3
chmod 700 "$D"
now=$(date +%s)
hour=$((now/3600))
file="$D/$hour.log"
mask(){ sed -E 's/([0-9a-fA-F]{2}:){4}([0-9a-fA-F]{2}:[0-9a-fA-F]{2})/XX:XX:XX:XX:\2/g'; }
prune(){
 for f in "$D"/[0-9]*.log; do
  [ -f "$f" ] || continue
  n=$(basename "$f" .log)
  case "$n" in *[!0-9]*) continue;; esac
  if [ "$n" -le $((hour-12)) ] || [ "$n" -gt "$hour" ]; then rm -f "$f"; fi
 done
}
gatt(){
 cfg=/data/misc/bluedroid/bt_config.conf
 [ -r "$cfg" ] || return 0
 awk '/^\[/{addr=tolower($0);gsub(/[^a-f0-9]/,"",addr)}
  /^Name = / && tolower($0)~/^name = (vivo|iqoo)/ && length(addr)==12{print addr}' "$cfg" |
 while read -r addr; do
  f=/data/misc/bluetooth/gatt_cache_$addr
  [ -r "$f" ] || continue
  data=$(head -c 65536 "$f" |od -An -tx1 -v |tr -d ' \n')
  suffix=$(echo "$addr" |cut -c9-12)
  case "$data" in
   *0000185000001000800000805f9b34fb*0000184e00001000800000805f9b34fb*|*0000184e00001000800000805f9b34fb*0000185000001000800000805f9b34fb*)
    echo "ok|GATT · $suffix|已发现 PACS 和 ASCS"
    case "$data" in *0000184600001000800000805f9b34fb*) echo "ok|协调集 · $suffix|发现 CSIS";;
    *) if [ -s "$A/case.pid" ] && [ "$(cat "$A/case.pid")" = "$(pidof com.android.bluetooth)" ]; then echo "info|协调集 · $suffix|未发现 CSIS · 关盒保护已开启";else echo "warn|协调集 · $suffix|未发现 CSIS，断开有丢配对风险";fi;; esac;;
   *) echo "info|GATT · $suffix|无法确认 PACS 和 ASCS";;
  esac
 done
}
snap(){
 gatt
 echo "=== $(date '+%F %T') $(getprop ro.product.model) $(getprop ro.build.version.oplusrom) sdk=$(getprop ro.build.version.sdk) $(getprop ro.product.cpu.abi) ==="
 grep '^version=' "$M/module.prop"
 getprop | grep -iE '^\[(bluetooth.profile.(bap|csip|vcp)|[^]]*(leaudio|le_audio|aptxadaptive|bt.lea\.))'
 for pkg in com.oplus.wirelesssettings com.oplus.melody com.android.bluetooth com.android.vivo.tws.vivotws com.Fusion.Btremix; do
  echo "$pkg pid=$(pidof "$pkg") $(dumpsys package "$pkg" |grep versionName |head -1)"
 done
 dumpsys bluetooth_manager 2>&1 | grep -iE '^  State:|^Profile:|^  mActiveDevice:|Dual mode audio:|mA2dpConnectedDeviceNum:|mLeAudioConnectedDeviceNum:|ACL BR/EDR:.*(vivo|iqoo)|^    mCodecConfig:|Group \(gID\):|Current state: [A-Z_]+ \(0x|Configuration context type:|Stream config:|== CISes|true +sink +[0-9]|Device \[.*GETTING_READY|Group sink available contexts:|SDU Interval:|Presentation delay for playback|Current Codec ID:|currentlyActiveGroupId|^    mActiveAudioOutDevice|mActiveAudioInDevice|mGroupDescriptors|mDeviceDescriptors|^  Profile: (LeAudio|Csip)|LeAudioCodecConfig|^    mCodecStatus|^    mConnectionPolicy|^    mActiveDevice|^    mGroupId|permission denial|dump timeout' |cut -c1-800 |head -55
 for f in "$A"/guard/*.result "$A"/guard/*.blocked; do [ -f "$f" ] && echo "$f $(cat "$f")"; done
 echo "=== end ==="
}
collect(){
 last=$(cat "$A/log.cursor" 2>/dev/null)
 case "$last" in ''|*[!0-9]*) last=$((now-30));; esac
 if [ "$last" -gt "$now" ] || [ "$last" -lt $((now-300)) ]; then last=$((now-30)); fi
 {
 for src in "$A/trace"; do
  [ ! -s "$src" ] || awk -v end="$now" -v start="$last" '$1+0>=start && $1+0<end' "$src"
 done | awk '!/ Bluetooth: / || /vcp_controller.cc/' | tail -c 125000
 native=$(ls -t /data/misc/bluetooth/logs/bluetooth_*.log 2>/dev/null |head -1)
 if [ -f "$native" ]; then
  offset=0; old=""
  [ ! -s "$A/native.cursor" ] || read old offset < "$A/native.cursor"
  n=$(stat -c %s "$native")
  if [ "$native" != "$old" ] || [ "$offset" -gt "$n" ] || [ $((n-offset)) -gt 512000 ]; then offset=$((n-512000)); fi
  [ "$offset" -ge 0 ] || offset=0
  if [ "$n" -gt "$offset" ]; then
    tail -c +$((offset+1)) "$native" |head -c $((n-offset)) |grep -iE 'vcp_controller.cc.*(OperationMonitorTimeoutFired|SetVolume: group_id|StartQueueOperation: Current operation_id)|OplusLeAudioRemoteDevice|NegativeArraySizeException|btif_storage_migrate_services|btif_storage_load_bonded_leaudio|LE_AUDIO policy|ConnectionPolicy.*LE_AUDIO|Remote does not have LE_AUDIO|ACTION_UUID Intent: device|config: MEDIA|connectionReady: group_id|OnGattDisconnected: .*reason|SetConnectionState: .*GETTING_READY|ConfigureAses: .*activated ASE|SetTargetState: .*STREAMING|Chosen ASE Configuration|CIS established|CIS disconnected|CIS establishment|SetCigParameters|startStream|LE Audio device is in WhiteList|LeAudioStateMachine|LeAudioService.*(fail|error)|btif_dm.*(skip lea|lea uuid|btif_on_gatt_results|btif_dm_create_bond)|bta_gattc_display_cache_server: Service:.*uuid=000018(4e|46|50)|OplusLeAudioPhonePolicyExt|BR coexist not supported|OplusDualModeManagerImpl.*isSupportDualConnection|oplus_bta_dm_should_skip|removeBond without|aptx.*(bitrate|lossless)|[Aa]udio[Hh]al.*(fail|error)' |cut -c1-600 |tail -c 48000
    echo "$native $n" > "$A/native.cursor"
  fi
 fi
 for f in "$A"/inject-*.log; do
  [ -f "$f" ] || continue
  echo "=== $f ==="; tail -c 12000 "$f"; rm -f "$f"
 done
 if [ -s "$A/monitor.log" ]; then tail -c 16000 "$A/monitor.log"; : > "$A/monitor.log"; fi
 if [ ! -f "$A/log.snap" ] || [ $((now-$(stat -c %Y "$A/log.snap"))) -ge 300 ] || ! cmp -s "$A/links.tmp" "$A/log.snap"; then
   snap
   cp "$A/links.tmp" "$A/log.snap"
 fi
 } | mask > "$A/log.batch"
 # Require two distinct timestamps for the same operation in the live stack.
 bp=$(pidof com.android.bluetooth)
 if [ -n "$bp" ] && [ -s "$A/trace" ];then
  awk -v t="$now" -v pid="$bp" '
   $2==pid && $1+0>=t-12 && $1+0<=t+1 && /OperationMonitorTimeoutFired:/ {
    if(/Operation [0-9]+ is taking too long/){
     op=$0;sub(/^.*Operation /,"",op);sub(/ .*/,"",op);stamp=$1;tid=$3;next
    }
    if(op!="" && $3==tid && $1-stamp<0.5 && /:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f],/){
     sub(/,.*/,"");key=tolower(substr($0,length($0)-4));id=pid "-" op
     if(id!=last || key!=prior){first=stamp;prior=key;last=id}
     latest=stamp;op=""
    }
   }
   END{if(latest>=t-5)print prior,last,(latest-first>=2?"stuck":"wait"),int(latest)}' "$A/trace" > "$A/vcp.new"
  if [ -s "$A/vcp.new" ];then mv -f "$A/vcp.new" "$A/vcp.last";fi
 fi
 cat "$A/log.batch" >> "$file" || return 1
 if [ -f "$A/trace" ] && { [ "$(stat -c %s "$A/trace")" -gt 262144 ] || [ $((now-$(stat -c %Y "$A/trace"))) -gt 43190 ]; }; then
   : > "$A/trace"
 fi
 echo "$now" > "$A/log.cursor"
 if [ -f "$D/save" ]; then
   if [ "$(du -sk "$S" |cut -f1)" -ge 65536 ]; then
    rm -f "$D/save"; touch "$D/full"
   else
    cat "$A/log.batch" >> "$S/$hour.log" || { rm -f "$D/save"; touch "$D/full"; }
   fi
 fi
 rm -f "$A/log.batch"
 if [ "$(stat -c %s "$file")" -gt 1048576 ]; then tail -c 900000 "$file" > "$file.tmp" && mv "$file.tmp" "$file"; fi
 prune
}
status(){
 echo "info|系统|$(getprop ro.product.model) · $(getprop ro.build.version.oplusrom) · SDK $(getprop ro.build.version.sdk)"
 pid=$(cat "$A/monitor.pid" 2>/dev/null)
 if [ -e "$M/disable" ] || [ -e "$M/remove" ]; then echo 'bad|模块|已禁用或待卸载'
 elif [ -n "$pid" ] && grep -aq 'vivotws_ksu/monitor.sh' "/proc/$pid/cmdline" 2>/dev/null; then echo "ok|守护进程|运行中 · $pid"
 else echo 'bad|守护进程|未启动，请检查模块安装或执行模块操作'; fi
 if [ -f "$A/log.cursor" ] && [ -s "$A/stream.pid" ] && kill -0 "$(cat "$A/stream.pid")" 2>/dev/null && [ $((now-$(cat "$A/log.cursor"))) -lt 30 ]; then echo 'ok|日志采集|运行中'; else echo 'warn|日志采集|等待采样或采集已停止'; fi
 for pkg in com.oplus.wirelesssettings com.oplus.melody com.Fusion.Btremix com.android.vivo.tws.vivotws; do
  case "$pkg" in
   *wirelesssettings) label=蓝牙设置;; *melody) label=系统耳机服务;; *Btremix) label=协议桥;; *) label=原版组件;;
  esac
  guard="$A/guard/$pkg"
  proc=$(pidof "$pkg")
  if ! pm path "$pkg" >/dev/null 2>&1; then echo "bad|$label|缺少 $pkg"
  elif [ -e "$guard.blocked" ]; then echo "bad|$label|频繁重启，已暂停加载"
  elif [ -z "$proc" ]; then echo "info|$label|按需启动 · 当前未运行"
  elif [ "$pkg" = com.oplus.wirelesssettings ] || [ "$pkg" = com.oplus.melody ]; then
   if grep -qs "^0 $proc$" "$guard.result"; then echo "ok|$label|加载请求成功 · $proc"
   elif grep -qs " $proc$" "$guard.result"; then echo "bad|$label|加载失败，返回值 $(cut -d' ' -f1 "$guard.result")"
   elif grep -qs "libvivotws_ksu" "/proc/$proc/maps"; then echo "ok|$label|已加载运行库 · $proc"
   else echo "info|$label|进程 $proc，等待加载结果"; fi
  else echo "ok|$label|运行中 · $proc"; fi
 done
 bt=$(dumpsys bluetooth_manager 2>&1 |grep -iE '^  State:|^Profile:|^  mActiveDevice:|Dual mode audio:|mA2dpConnectedDeviceNum:|mLeAudioConnectedDeviceNum:|ACL BR/EDR:.*(vivo|iqoo)|^    mCodecConfig:|Group \(gID\):|Current state: [A-Z_]+ \(0x|Configuration context type:|Stream config:|== CISes|true +sink +[0-9]|Device \[.*GETTING_READY|Group sink available contexts:|SDU Interval:|Presentation delay for playback|Current Codec ID:|currentlyActiveGroupId|^    mActiveAudioOutDevice')
 if ! echo "$bt" |grep -q 'State: *ON'; then echo 'warn|蓝牙|已关闭或无法读取系统状态'
 elif echo "$bt" |awk -f "$M/devices.awk" |grep -q ' up'; then echo 'ok|耳机|已识别已连接的 vivo / iQOO 设备'
 elif echo "$bt"|awk -f "$M/devices.awk"|grep -q ' link';then echo 'warn|耳机|底层已连接，尚无媒体输出'
 else echo 'info|耳机|等待耳机连接'; fi
 awk '$1=="path"{print "info|链路 · "$2"| 底层 BR "($3=="BR"?"在线":"离线")" · LE "($4=="LE"?"在线":"离线")" · "($5=="pending"?"等待音频":$5)}' "$A/timing.tmp"
 if grep -q ' LC3 busy$' "$A/timing.tmp" && [ -s "$A/sound.status" ] && [ $((now-$(stat -c %Y "$A/sound.status"))) -lt 45 ];then cat "$A/sound.status";fi
 echo "$bt" |awk '/Dual mode audio:/{print "info|系统双模音频|"($NF=="true"?"开启":"关闭")}/mA2dpConnectedDeviceNum:/{a=$NF}/mLeAudioConnectedDeviceNum:/{l=$NF} END{if(length(a)&&length(l))print "info|系统音频连接数|A2DP "a" · LE Audio "l}'
 codec=$(echo "$bt" |sed -n 's/.*codecName:\([^,]*\).*/\1/p' |head -1)
 echo "$bt" |grep -Eq "^    mActiveAudioOutDevice: .*:[0-9a-fA-F]{2}$" && codec=""
 echo "$bt"|awk '/^Profile:/{a=($2=="A2dpService")} a&&/^  mActiveDevice: /&&$2!="null"{ok=1}END{exit !ok}' || codec=""
 [ -z "$codec" ] || echo "info|系统 A2DP|$codec"
 g=$(echo "$bt" |awk '/currentlyActiveGroupId:/{print $2;exit}')
 case "$g" in
 -1)
  if echo "$bt" |grep -q 'Device \[.*GETTING_READY'; then echo 'info|LE Audio|正在准备音频端点，尚未激活'
  elif echo "$bt" |grep -q 'mLeAudioConnectedDeviceNum: [1-9]';then echo 'warn|LE Audio|已连接但未激活，请在传输协议中恢复耳机输出'
  else echo 'info|LE Audio|没有活动音频组'; fi;;
 '') echo 'info|LE Audio|系统未提供音频组状态';;
 *)
  echo "$bt" |awk -v g="$g" '
   /Group \(gID\):/ {use=($0 ~ ("gID\\): " g ",") && /Active \(confirmed\)/);next}
   /SDU Interval:/ {if (interval && interval!=$3) mixed=1; interval=$3;ni++}
   !use {next}
   /Presentation delay for playback/ {delay=$(NF-1)}
   /Current state:/ {state=$3}
   /Stream config:/ {cfg=$0;sub(/^.*Stream config: /,"",cfg);gsub(/"/,"",cfg)}
   /Configuration context type:/ {ctx=$4}
   /true +sink +[0-9].*STREAMING.*CONNECTED.*CONFIGURED/ {if (n && oct!=$7) mixed=1; oct=$7;n++}
   END {
    label="系统 LE 组 " g
    if (tolower(cfg)~/lc3_48_/) codec="LC3 · 48 kHz"
    else if (tolower(cfg)~/lc3/) codec="LC3"
    else codec="编码未确认"
    if (state=="STREAMING" && n>0) print "ok|" label "|" codec " · " ctx " · 正在传输，" n " 个下行端点"
    else if (state=="CODEC_CONFIGURED") print "info|" label "|" codec " · 已配置，等待播放"
    else print "info|" label "|已激活，未确认下行传输 " state
    if(state=="STREAMING" && n>0 && ni==n && !mixed && interval>0 && oct>0 && tolower(cfg)~/^two-onechan-snkase-lc3_48_/){
     rate=oct*8000/interval
     printf "ok|下行码率|%g kbps × %d · 合计 %g kbps\n",rate,n,rate*n
     printf "info|SDU|%d 字节 · 间隔 %g ms\n",oct,interval/1000
    }
    if(state=="STREAMING" && delay>0)printf "info|呈现延迟|%g ms · 端到端延迟未测\n",delay/1000
    else print "info|呈现延迟|暂无实时值，播放后自动读取"
   }';;
 esac
 if [ -r "$A/trace" ]; then
   recent=$(grep -E 'OriginOS headset route ready|OriginOS route unavailable|adapter_load_failed' "$A/trace" |tail -1)
   case "$recent" in *unavailable*|*failed*) echo 'bad|系统入口|最近一次适配失败，请查看原始日志';; *ready*) echo 'ok|系统入口|最近一次路由初始化成功';; esac
 fi
 gatt
 sh "$A/discover.sh" status
 if [ -e "$A/enable-case" ] && [ -z "$(awk -v mode=list -f "$A/discover.awk" /data/misc/bluedroid/bt_config.conf)" ] && grep -qs 'removeBond without any uuid or csip uuid' "$A/trace" "$D"/[0-9]*.log; then
  echo 'warn|配对记录|系统近期执行过移除配对，未找到已配置的耳机，请先检查蓝牙配对列表'
 fi
 [ ! -e "$D/full" ] || echo 'bad|归档|写入失败或已达 64 MiB，请移走归档后再开启'
 if [ -e "$D/save" ]; then echo "save|1|$S"; else echo "save|0|$S"; fi
}
case "$1" in
 stream) exec logcat -b main -b system -v epoch -T 1  -s Bluetooth:W VivoTwsKsu:V TwsPanel:V TwsRoute:V OriginPair:V OriginLE:V VivoTwsLeTrial:V TwsLeCheck:V BtRemix:V LeAudioService:V BluetoothLeAudio:V BtGatt.GattService:W AdapterService:W A2dpService:W CsipSetCoordinatorService:W bt_bta_le_audio:V bt_btif:W bt_stack:W bt_gd_shim:W BluetoothManagerService:W BluetoothGatt:W AudioPolicyManager:W bt_bta_dm:W bt_btif_storage:W bt_bta_gattc:W BluetoothLeAudioCodecConfig:V OplusLeAudioRemoteDevice:V BluetoothStorageManager:W >> "$A/trace";;
 collect) collect;;
 status) status
  awk -v now="$now" '$1=="charge" && now>=$3 && now-$3<300{print "info|耳机电量同步|"$2"% · "now-$3" 秒前读取"}' "$A/timing.tmp"
  if grep -q '^vcp-timeout ' "$A/timing.tmp";then echo 'warn|LE 音量|控制队列超时，等待耳机状态确认'
  elif grep -q '^live ' "$A/timing.tmp";then echo 'info|LE 音量|近期未检测到控制队列超时';fi
  if [ -e "$A/enable-case" ];then echo 'choice|guard|case_on';else echo 'choice|guard|case_off';fi
  sh "$A/caseguard.sh" status || echo "info|关盒保护|蓝牙未启动"
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then sh "$A/lc3.sh" status
  else nsenter -t 1 -m -- /system/bin/sh "$A/lc3.sh" status || echo 'warn|LC3 配置|无法核实系统挂载'; fi;;
 prepare) nohup sh "$A/discover.sh" apply </dev/null >>"$A/monitor.log" 2>&1 & echo '请查看上次切换请求及实时音频组';;
 case_on) rm -f "$A/case-disabled"; touch "$A/enable-case"; sh "$A/caseguard.sh" start || { [ "$(cat "$A/case.pid" 2>/dev/null)" = "$(pidof com.android.bluetooth)" ] && [ -s "$A/case.pid" ] || { echo '当前系统或配对不符合条件' >&2;exit 1; }; }; echo '已请求关盒保护';;
 case_off) touch "$A/case-disabled"; rm -f "$A/enable-case"; sh "$A/caseguard.sh" off;echo '已停止关盒保护，请关开蓝牙后再重新启用';;
 reconnect) sh "$A/reconnect.sh";;
 high|normal|low)
  case "$1" in high) mode=155;;normal) mode=stock;;low) mode=75;;esac
  if [ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ]; then
    sh "$A/lc3.sh" "$mode" || exit 1
  else
    nsenter -t 1 -m -- /system/bin/sh "$A/lc3.sh" "$mode" || exit 1
  fi
  echo '配置已更新。关开蓝牙后重新连接，再播放音乐并刷新核实。';;
 logs) prune; { for f in "$D"/[0-9]*.log; do [ ! -f "$f" ] || tail -c 40000 "$f"; done; } |tail -c 40000;;
 save_on)
  mkdir -p "$S" || exit 4
  prune
  if [ ! -f "$D/save" ]; then
   [ "$(du -sk "$S" |cut -f1)" -lt 53000 ] || { echo '归档空间不足，请移走旧日志' >&2;exit 5; }
   touch "$D/save" || exit 6
   { snap |mask; for f in "$D"/[0-9]*.log; do [ ! -f "$f" ] || cat "$f"; done; } > "$S/start-$now.log" || { rm -f "$D/save";exit 7; }
   rm -f "$D/full"
  fi
  echo "已开启保存，位置 $S/";;
 save_off) rm -f "$D/save"; echo "已停止保存，已有文件保留在 $S/";;
 panel) k=$(dumpsys bluetooth_manager |awk -f "$M/devices.awk" |awk '$2=="up"{print $1}')
  echo "$k" |grep -Eq '^[0-9a-f]{2}:[0-9a-f]{2}$' && [ "${#k}" = 5 ] || { echo '请只连接一副可识别耳机' >&2; exit 2; }
  am start --user 0 -n com.android.vivo.tws.vivotws/local.rom.PairEntry --es suffix "$k" --ez openPanel true;;
 *) exit 1;;
esac
