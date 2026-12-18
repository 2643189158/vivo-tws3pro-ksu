$ErrorActionPreference='Stop'
$dump=adb shell dumpsys bluetooth_manager
if($LASTEXITCODE){throw "ADB unavailable"}
$codec=($dump | Select-String '^\s+mCodecConfig: \{codecName:' | Select-Object -First 1).Line
$group=($dump | Select-String 'currentlyActiveGroupId:' | Select-Object -First 1).Line
$outDevice=($dump | Select-String 'mActiveAudioOutDevice:' | Select-Object -First 1).Line
$active=($dump | Select-String 'vivo TWS 3 Pro <- ACTIVE' | Select-Object -First 1).Line
[pscustomobject]@{
    TwsActive=[bool]$active
    AdaptiveR22Flag=(adb shell getprop persist.vendor.qcom.bluetooth.aptxadaptiver2_2_support)
    Adaptive44100=[bool]($active -and $codec -match 'aptX-adaptive.*0x1\(44100\)')
    A2dp=$codec
    LeGroup=$group
    LeOutput=$outDevice
    Note='44.1 kHz indicates a candidate Lossless mode only. This does not measure live bitrate or bit accuracy.'
} | Format-List
