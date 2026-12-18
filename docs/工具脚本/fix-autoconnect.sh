#!/system/bin/sh
conf=/data/misc/bluedroid/bt_config.conf
tmp=/data/local/tmp/btcfg.tmp
sed 's/^LeAudioAutoconnect = .*/LeAudioAutoconnect = 0/' "$conf" > "$tmp"
chown bluetooth:bluetooth "$tmp"
chmod 660 "$tmp"
restorecon "$tmp" >/dev/null 2>&1
mv -f "$tmp" "$conf"
grep -n LeAudioAutoconnect "$conf"