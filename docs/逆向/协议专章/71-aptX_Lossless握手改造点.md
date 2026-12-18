# 03 · aptX Lossless（BR/EDR / A2DP）握手与改造点

## 1. 实测基线（一加 13 + TWS 3 Pro）

```
codecName          aptX-adaptive
mCodecType         16
mCodecPriority     5001
mSampleRate        0x1  (44100)
mBitsPerSample     0x2  (24)
mChannelMode       0x2  (STEREO)
mCodecSpecific3    8192       = 0x2000     = 仅 bit13
mCodecSpecific4    167772160  = 0x0A000000 = 仅 bit25、bit27
```

耳机侧 `mCodecsSelectableCapabilities`：

```
aptX-adaptive  type16 prio5001  44100 | 48000 | 96000   24bit STEREO
AptX           type2  prio3001  44100 | 48000           16bit STEREO
AAC            type1  prio2001  44100                   16bit STEREO (specific1=133)
SBC            type0  prio1001  44100                   16bit MONO|STEREO
```

手机本地能力还有 LHDC V5(19) / LHDC V3(18) / LDAC(4) / AptX-HD(3) / AptX TWSP(17)，但耳机不声明，协商不会选。

## 2. 位语义（三源对照，只认取值不造名）

| 源 | 结果 |
|---|---|
| APK dex | `A2dpCodecConfig` 只做整对象比较 `sameCodecSpecificParameters`，全 dex 无 `buildCodecSpecific3/4`、无位映射常量 → Java 层原值透传 |
| native `libbluetooth_jni.so` | `.rodata` 仅 `CodecSpecific3` @0xd8bb3、`CodecSpecific4` @0x6bf13 两个 toString 标签；BR/EDR aptX Adaptive 构造在 `bta_av_co_aptx_ad_support` @0x629e7c；全文件无 `0x2000` / `0x0A000000` 掩码立即数 → 位定义在 Qualcomm aptX vendor 库 |
| 实测 `dumpsys` | 生效配置即 `specific3=0x2000`、`specific4=0x0A000000` |

结论：**specific3 bit13 与 specific4 bit25、bit27 是置位能力位**；命名不在已提供镜像内（dex/jni/固件三处 0 命中），故本包只按位操作，不引用外部规范名。

## 3. 为什么现在没进 Lossless 分支（判决树）

1. **当前链路确实是 aptX-adaptive（type16）**，说明 AVDTP `SET_CFG` 已选到 vendor codec，且手机把 `0x2000` / `0x0A000000` 带进了 Codec Specific 字段。
2. **采样率停在 44100**（`mSampleRate=0x1`），而耳机能力声明 48000/96000 也在列——ColorOS 的 `A2DP` 选档取的是"最高优先级可选"里按 `mSampleRate` 降序的默认，没被升到 48k。aptX Lossless 的承载档位是 48k/24bit 起（44.1k 下走的是 aptX Adaptive 的固定/低延迟/高音质自适应档），所以**第一步是把 sample rate 推到 48000**，再看 specific 位是否还带 bit13/25/27。
3. 其次才是 **vendor header 的 specific 位**：ColorOS 有 `a2dp_skip_discover_after_set_config`、`a2dp_source_metadata_changed` 两个 flag 处于开启——前者跳过 SET_CFG 后的 discover，后者在 metadata 变化时发 `SET_CFG` 重协商。Lossless 需要一条"带 specific3/4 的新 SET_CFG"再次下发给耳机；若 ColorOS 缓存了旧的 `mCodecSpecific3/4`（整对象比较相同 → 认为无需重发），就会一直停在 44.1k。
4. 另有一个环境事实：`dumpsys` 里 `A2dpOffloadEnabled: true`，aptX-adaptive 走 offload 编码路径，codec specific 由 `bta_av_co_aptx_ad_support` 在 vendor 侧拼字；`bta_av_vendor` 侧没有 lossless 位命名，需靠"改 specific 字段 + 触发重协商"来验证。

## 4. 改造点（代码见 `AptxLosslessHook.java`）

| # | 位置 | 动作 | 验证 |
|---|---|---|---|
| A | `A2dpCodecConfig` 的 `mSampleRate` 选择（或 `selectCodec` 结果） | 把 aptX-adaptive 的 sample rate 首选改为 48000（保持 24bit/STEREO） | `dumpsys bluetooth_manager` 里 `mSampleRate` 变 0x2 |
| B | `a2dp_source_metadata_changed` / `SET_CFG` 发送前 | 重新构造 Codec Specific 字节：保留 `specific3=0x2000`、`specific4=0x0A000000`，把 sample rate 字段写 48000 | 抓 AVDTP `SET_CFG` 原文（见 `05_tools`）确认 |
| C | `sameCodecSpecificParameters` 比较 | 强制返回 false，让栈重新 `SET_CFG` 而不是复用在跑配置 | 重连后 AVDTP 信令出现一轮新 SET_CFG/OPEN/START |
| D | 播放态探针 | 读 `mCodecSpecific3/4` + `mSampleRate`，若已 48000 且 24bit 则记 `lossless=on:48k-24bit` | 落 `vivo_cap_profile.json` |

## 5. 验证口径（不夸大）

- "Lossless 生效"的唯一本地证据是：`mSampleRate=0x2(48000)` + `mBitsPerSample=0x2(24)` + `mCodecSpecific3/4` 仍带原位置位，且 `dumpsys` 的 `mCodecConfig` 稳定不回落到 44.1k；同时 AVDTP 信令中 `SET_CFG` 的特定字节与耳机返回的 `SET_CFG` 响应配对成功。
- 若 48k 下 specific3/4 的位被 vendor 库自动改写为其它值（如出现 bit12/bit14 等新位），说明该位是速率态相关的（48k 档才拉高），把它记进 `vivo_cap_profile.json` 的 `phone.aptx_adaptive_r2_1` / `lossless_over_le` 字段即可，不猜名字。
- 固件侧：3Pro 的 QCC517x 容器里 aptX Adaptive 解码器是 vendor 段内黑盒，六版固件在字符串级均无 `lossless` 字样，所以耳机端只能靠空口行为确认（SET_CFG 被接受且媒体流 START）。