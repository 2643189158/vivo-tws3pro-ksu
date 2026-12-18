# vivo 配套 App：VIPC 总线命令 / GAIA 命令 / 数据库特性列（字符串取证摘录）

来源：`vivoTwsApp.apk`（com.android.vivo.tws.vivotws 9.2.41.6，4 个 dex，87 MB）。
以下条目均来自 dex 字符串表与反编译方法常量，行级位置见 `decomp/` 下对应 dump。

## 1. VIPC databus（com.vivo.tws）
- schema：`settings_feature`、`information_feature`、`config_feature`
- 读取类命令：`get_settings`、`get_config_by_name`、`get_dual_connection_enable`、`get_dual_connection_devices`、`get_hq_current_codec`、`get_hq_codec_index`、`get_audio_play_state`、`get_latest_temperature`、`get_spatial_audio`
- 写入类命令：
  - 双连接：`set_dual_connection_enable`、`set_dual_connection_device_change`、`delete_dual_connection_device`、`remove_dual_connection_device`
  - 编码：`set_hq_codec_index`
  - 低延迟游戏：`set_low_latency_gaming`
  - 其他：`set_wear_monitor`、`set_anc_mode`、`set_noise_mode`、`set_audio_effect`、`set_spatial_audio`、`set_quick_voice_switch`、`set_volume_auto_adapt_switch`、`set_temperature_reminder`、`set_listening_mode`、`set_auto_play` 等
- 回调/变更广播（耳包→UI）：`low_latency_gaming_changed`、`audio_effect_changed`、`monitor_changed`、`noise_control_changed`、`dual_connection`、`listening_mode_changed`、`earbud_status_changed`、`ear_state_changed`

## 2. 数据库特性列（Room：tws_config_features / tws_earphone_features）
- 连接/编码相关列：`dual_connection`、`hifi`、`ldac`、`lhdc`、`wifi_audio`、`low_latency_gaming`、`super_audio`、`volume_auto_adapt`、`self_speech_recognition`、`talkback_recognition`、`hearing_protection`、`temperature`、`recording_mode`、`jovi_voice`、`quick_voice_switch`
- 默认值：`tws_config_features.low_latency_gaming` 默认 0；`tws_earphone_features` 中 `low_latency_gaming/hifi/ldac/lhdc/super_audio/hearing_protection/temperature` 默认 -1；迁移语句 `ALTER TABLE ... ADD COLUMN low_latency_gaming INTEGER NOT NULL DEFAULT 0 / -1`。

## 3. GAIA / RFCOMM（耳机私有协议）
- 连接：RFCOMM UUID 服务发现；`reconnectToAnotherRfcommIfNeed`；QTI gaiaclient 核心 `com.qualcomm.qti.gaiaclient.core.*`。
- 双连接 GAIA 命令：`COMMAND_GET_DUAL_CONNECTION_ENABLE`、`COMMAND_SET_DUAL_CONNECTION_ENABLE`、`COMMAND_SET_DUAL_CONNECTION_DEVICES_STATE`、`COMMAND_REPORT_DUAL_CONNECTION_DEVICE_CONNECT_RESULT`、`GAIA_DUAL_LINK_REJECT`。
- 编码/音质：`setCodecIndexToEarbud`、`setPhoneLHDC`（setParameters `setLhdcV5Codec`）、`fetchHqCodecConfig/fetchHqCodecIndex/fetchHqCurrentCodec`。

## 4. 只读能力查询（vendor 参数，非仲裁）
- 手机侧：`BluetoothAdapter.getParameters("getLeAudioEnabled")`，等于 `"true"` 判为支持 LE Audio。
- 设备侧：`BluetoothDevice.getParameters("isAdvAudioDevice")`，等于 `"true"` 判为 AdvAudio(LEA) 设备。

## 5. 外部 IPC / 广播
- AIDL：`com.android.vivo.tws.vivotws.IVivoTws`；调用方需权限 `com.vivo.tws.permission.SETTINGS_EARBUD`（`VivoTwsStub.n()Z` 校验 uid）。
- 录音广播：`vivo.intent.action.SEND_RECORD_STATE`、`vivo.intent.action.QUICK_RECORD_ACTION_BUTTON`；录音包 `com.android.bbksoundrecorder` / `.broadcastreceiver.QuickLaunchReceiver`。
- 语音唤醒服务：`com.vivo.voicewakeup.services.BluetoothWakeupService`。
- 游戏外设查询：`content://com.vivo.gamecube.provider`，`query_device_support_peripherals`（GamePeripheralQuery）。
- 内部广播：`com.vivo.tws.CONNECT_WATCH`、`com.vivo.action.TWS_BATTERY_LEVEL_CHANGED`、`vivo.intent.action.BT_LISTEN_AUDIO_BROADCAST`。
