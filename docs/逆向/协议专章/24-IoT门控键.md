# iot_device_list_json.conf 关键门控摘录（X200U 与 iQOO13 字节一致）

来源：`system_ext/etc/bluetooth/iot_device_list_json.conf`（55893 B，sha1 e10784716912463a578dd58ad2c6b79c2a17f2c7）。
说明：JSON 文件尾部未闭合（解析器报 line 3707，缺收尾括号），严格 `json.load` 失败；以下键值经逐行读取核对，尾部之后的清单不可见。

## 1. LE Audio 总开关与路径偏好
- `LeAudioConnectEnable`：`ConfigInfo="2"`；注释语义 `0=关闭 LEA，1=常态 BR，2=常态 LEA`。本固件默认 2（偏好 LEA）。
- `LeAudioConnectBlackList`：`vivo Headphones`、`iQOO Headphones`、`DPD2534`（设备名硬编码黑名单）。
- `LeAudioLLEnable`：`1`（LEA 低延时总开关）。
- `LeAudioLLGameBlackList`：`com.netease.l22`（应用黑名单，LEA 低延时游戏模式排除）。

## 2. 平台 / 项目（PD）门控
- `LeAudioConnectEnablePlatform`（高通）：8450, 8475, 8550, 8650, 8635, 7550。
- `LeAudioRecordingPlatform`：8550, 8635, 8650, 8450, 8475, 8750, 8845, 7550, 7635, 8735, 7750, 8850, 8975。
- `LeAudioRecordingProduct`：PD2303, PD2338, PD2307, PD2329, PD2403, PD2337, PD2366, PD2425。
- `LeAudioLosslessPlatform`：（空）。
- `LeAudioLosslessProduct`：（空）。
- `LeAudioFullFeatureDevices`：`WF-1000XM6`（外销全功能 LE Audio 设备名白名单）。

## 3. 场景路由（BR / LE 选择，按场景自动）
- `KtvUseA2dpMode`：`1`（KTV 优先 A2DP，否则 LEA）。
- `LeAudioKtvUseHeadsetMic`：`1`（LEA 下使用耳机麦录音）。
- `WifiDisableEnterLeaGameModeApkList`：`com.tencent.tmgp.sgame`（Wi-Fi 差时不进入 LEA 游戏模式的应用）。
- `WifiDisableEnterLeaGameModeDeviceList`：`vivo TWS A3|20309`、`iQOO TWS 1i|20309`、`vivo TWS 3i|20309`、`vivo TWS 3i 长续航|20309`（设备名|固件版本条件）。
- `BtLowLatencyApkNameBlackList`：音乐/听书/视频/直播/聊天/地图类应用包名清单（低延时模式排除）。

## 4. 编码门控
- `QssLosslessEnable`：`1`（aptX Lossless / QSS 总开关）。
- `QssLosslessSupportedPlatform`：8450, 8475, 8550, 8650, 8635, 7550, 8750, 8845, 8735, 7635, 7750, 8850, 8975。
- `QssLosslessSupportedProduct`（外销认证项目码）：PD2337F, PD2408F, PD2436F, PD2453F, PD2505F, PD2527F, PD2536F, PD2547F, PD2606F, PD2620F, PD2620LF, PD2626F, PD2628F, DPD2540F。
- `QSS96kSampleRateEnable`：`0`（96k 采样率关闭）。
- `QSS44_1kSampleRateEnable`：`1`（44.1k 采样率开启）。
- `QSS96kSampleRateWhiteList/BlackList`、`QSS44_1kSampleRateWhiteList/BlackList`：按设备名/OUI 名单。
- `AptxLLEnable`：`0`；`AptxLLGameModeIn`：`0`；`AptxLLDeviceWhiteList`：（空）；`AptxLLDeviceBlackList`：`2C:4D:79 FlipBuds Pro`。
- `LhdcSupportedPlatformList` / `LhdcSupportedProduct`：LHDC 平台与项目名单。
- `LdacDisableProduct`：PD2341F_EX；`LdactoAptxCodecDevice`：70:26:05 WH-1000XM2 / WI-1000X（切编码静音规避）。
- `LdacHighBitrateRules`：`1`（990k 统一转 ABR）。

## 5. BR 双连接 / 双音频（A2DP 多流）
- `MultiA2dpPlatformList`：8350, 8450, 8475, 8550, 8650, 8635, 7550, 8250, 8750, 8845, 8735, 7750, 8850, 8975, MTK6995, MTK6993。
- `MultiA2dpPDList`：PD2220, PD2243, PD2227, PD2217, PD2218, PD2254, PD2256, PD2270, PD2266, PD2304, PD2234, PD2283, PD2301, DPD2305, DPD2305E, PD2307, PD2312, PD2338, PD2303, PD2323, PD2517。
- `SendAudioStreamTypeSwitch`：`1`（双连接发送音频类型总开关）。
- `SendAudioStreamTypeMuteCheck`：`1`（双连接抢播放静音检测）。
- interop 侧全局默认：`multA2dpFeature=false`；`UserCodecSelected=false`；`aac_is_whitelist=false`；`AutoAACToSBC=true`。

## 6. 设备识别（TWS vs 车载 / 手表 / 耳机形态）
- `car_brand_json.conf`：车载英文名清单，避免把 TWS 误判为车机。
- `iot` 内 `nonCarKitDeviceName`、`isEarphone`、`WatchDeviceList`、`HfpDeviceNotSupportScoList`、`WithoutHfpVirtualCallBlackList` 等：按设备名/OUI 做设备类别兜底识别。
- 耳机形态：`InEarHeadsetModelIDList` / `SemiInEarHeadsetModelIDList`（interop 内），按耳机厂商产品 Model ID 区分入耳/半入耳。
