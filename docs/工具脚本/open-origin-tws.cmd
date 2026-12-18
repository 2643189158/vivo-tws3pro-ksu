@echo off
adb shell am start -W -a com.vivo.tws.advanced_settings_activity -p com.android.vivo.tws.vivotws --ez fromSkill true --es device_address A4:90:CE:1D:CD:AF
if errorlevel 1 pause
