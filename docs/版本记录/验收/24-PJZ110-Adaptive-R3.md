# 一加 13 · aptX Adaptive R3 码率直读核查

测试对象为 PJZ110_17.0.1.202(CN01) 与 vivo TWS 3 Pro。系统处于硬件卸载模式，编码编号 16，44.1 kHz，24 位，立体声。

## 实机证据

|采样|DSP 状态|无损帧|直接上报 kbps|
|---|---|---|---|
|首次|STATE_ENCLEVEL_4|0/71|无|
|第二次|STATE_ENCLEVEL_5_LOSSLESS|134/134|无|
|复核|STATE_ENCLEVEL_5_LOSSLESS|134/134|无|

复核时收到 19 条质量反馈，全部为 5。268 条编码包记录给出的是包长和净载荷字节数。无损标志仅说明手机端编码状态。未验证耳机端解码或音源无损。

## 回读接口

- libaptXAdaptiveEnc3.so 的 aptX3Encode_GetCurrentParameters 在 0x526c 读取实例的 0x34、0x30、0x2c，对应创建参数的 0、4、2 字段。0x30 在创建时与 48001 作阈值比较，符合采样率特征。aptX3Encode_SetBitRate 在 0x52c8 更新的是偏移 4，读取函数没有访问这个偏移。设定值也不能证明实际吞吐。
- aptx_adaptive_enc_module.so.1 中的 aptx_adaptive3_enc_get_param 在 0x10df0 仅接受 0x10001001，路径对应 get_param_module_enable。其他参数走 Unsupported param id。未找到向手机导出实时 bps 的参数。
- libar-pal.so 的 getPayloadEncoderBitrate 构造含调用者传入值的参数块，不能用作当前值回读。
- 实机系统蓝牙诊断未见 Adaptive 实时码率，原厂资料的 LE_LOSSLESS_BITRATE 面向 LE，不能作为经典 A2DP Adaptive 的依据。

## 结论

当前已核实的接口只能直接报告档位与无损状态。原有 WebUI 的载荷速率仍为采样换算值。若发现可返回实际 bps 的新接口，必须同一播放会话下对照档位变化、暂停和恢复，排除目标值与静态配置。未替换系统组件或修改手机模块。

## 核对用 SHA-256

- libaptXAdaptiveEnc3.so  042BF954B9A458AFB9E792788B91FD000FD62C9B4B1B443E672DFCB675799AF8
- aptx_adaptive_enc_module.so.1  05EC096C94CA717FD390C6BD8A37DD5F695F83C3F26E7E9F132C81B4F9F8ECC3
