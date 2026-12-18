# ELF native 组件清单（apex / system_ext）

| 文件 | 大小(B) | ELF | SONAME | DT_NEEDED | dynsym 数 |
|---|---:|---|---|---|---:|
| `lib64_com.qualcomm.qti.bluetooth_audio@1.0.so` | 241208 | 64 EM_AARCH64 | `None` |  | 0 |
| `lib64_libaudiohalvendorextn.so` | 57632 | 64 EM_AARCH64 | `libaudiohalvendorextn.so` | `av-audio-types-aidl-ndk.so`, `libbinder_ndk.so`, `libbase.so`, `qti-audio-types-aidl-V1-ndk.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so` | 93 |
| `lib64_libfm-hci.so` | 52984 | 64 EM_AARCH64 | `libfm-hci.so` | `libcutils.so`, `libbase.so`, `libhidlbase.so`, `liblog.so`, `libutils.so`, `libbinder_ndk.so`, `libbinder.so`, `android.hardware.bluetooth.audio-V3-ndk.so`, `vendor.qti.hardware.fm-V1-ndk.so`, `vendor.qti.hardware.fm@1.0.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so` | 112 |
| `libVivoWifiAudioSdk.so` | 93352 | 64 EM_AARCH64 | `libVivoWifiAudioSdk.so` | `libutils.so`, `libcutils.so`, `libbinder_ndk.so`, `libbase.so`, `liblog.so`, `libfmq.so`, `libhidlbase.so`, `libspeexresampler.so`, `libxplayservice.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so` | 246 |
| `lib_com.qualcomm.qti.bluetooth_audio@1.0.so` | 167704 | 32 EM_ARM | `com.qualcomm.qti.bluetooth_audio@1.0.so` | `libhidlbase.so`, `liblog.so`, `libutils.so`, `libcutils.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so` | 343 |
| `lib_libaudiohalvendorextn.so` | 35128 | 32 EM_ARM | `None` |  | 0 |
| `lib_libfm-hci.so` | 31396 | 32 EM_ARM | `None` |  | 0 |
| `libapu.so` | 51704 | 64 EM_AARCH64 | `libapu.so` | `libm.so`, `libdl.so`, `libc.so` | 75 |
| `libaudioprocess.so` | 808952 | 64 EM_AARCH64 | `libaudioprocess.so` | `libapu.so`, `libopus_osmo.so`, `liblog.so`, `libc.so`, `libm.so`, `libdl.so` | 2206 |
| `libbluetooth_jni.so` | 15394816 | 64 EM_AARCH64 | `libbluetooth_jni.so` | `libcutils.so`, `libbase.so`, `libhidlbase.so`, `libutils.so`, `vendor.qti.hardware.btconfigstore@1.0.so`, `vendor.qti.hardware.btconfigstore@2.0.so`, `libaaudio.so`, `libbinder_ndk.so`, `libcrypto.so`, `liblog.so`, `libnativehelper.so`, `libstatssocket.so`, `libvndksupport.so`, `vendor.qti.hardware.bluetooth.audio-V1-ndk.so`, `libc.so`, `libm.so`, `libdl.so` | 431 |
| `liblc3.so` | 162112 | 64 EM_AARCH64 | `liblc3.so` | `liblog.so`, `libandroid.so`, `libm.so`, `libdl.so`, `libc.so` | 102 |
| `liblhdcv5.so` | 168328 | 64 EM_AARCH64 | `liblhdcv5.so` | `liblog.so`, `libc.so`, `libm.so`, `libstdc++.so`, `libdl.so` | 188 |
| `liblhdcv5BT_enc.so` | 31024 | 64 EM_AARCH64 | `liblhdcv5BT_enc.so` | `libcutils.so`, `liblog.so`, `liblhdcv5.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so` | 42 |
| `libopus_osmo.so` | 526952 | 64 EM_AARCH64 | `g��~7窩�l&�D7+����F���_7��L˄����I��Ѳھ�94����m` | `�,z'd�/f��}8�}�V�B'jX`, `X`, `}�V�B'jX` | 1860 |
