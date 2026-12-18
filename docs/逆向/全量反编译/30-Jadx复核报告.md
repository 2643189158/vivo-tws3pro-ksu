# 新 ROM 反编译 Java 源码核对报告

> 只读核对：未修改 jadx 输出、jar/dex/apk/apex 原文件；未刷机。
>
> **2026-12-16 更新**：本报告是旧版 jadx 原始输出（仍含 164+13 个文件的失败标记）的历史核验。新版最终源码见 `../02_bluetooth_stack/vivo_bt_final_sources`（9,490 Java，0 失败）、`javalib_service_final_sources`（692 Java，0 失败）、`javalib_framework_final_sources`（647 Java，0 失败）与 `../01_vivo_tws_app/app_final_sources`（20,353 Java，0 失败）；工具链 CFR 0.152 + Vineflower 1.11.1 + Procyon 0.6.0。

## 1. 计数与预期比对

| 目录 | 预期 .java | 实际 .java | 非空 | 0 字节 | 注释-only | 反编译告警* | 总字节 | 结论 |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| `service-bluetooth` | 479 | 479 | 466 | 0 | 0 | 13 | 1449009 | 数量一致 |
| `framework-bluetooth` | 249 | 249 | 249 | 0 | 0 | 0 | 3460890 | 数量一致 |
| `vivo_bt_sources` | 3970 | 3970 | 3806 | 0 | 0 | 164 | 32894074 | 数量一致 |

\* 反编译告警：文件内出现 jadx 失败标记（JADX ERROR / Code decompiled incorrectly 等）；这类文件仍保留类结构与大部分方法体，并非 0 字节空文件。

### 1.1 嵌套输出目录 / 非源码文件

- **service-bluetooth**：嵌套输出目录=['sources']；非 java 文件=0，扩展名分布={'.java': 479}
- **framework-bluetooth**：嵌套输出目录=['sources']；非 java 文件=0，扩展名分布={'.java': 249}
- **vivo_bt_sources**：嵌套输出目录=无；非 java 文件=0，扩展名分布={'.java': 3970}

### 1.2 顶层包结构（前两级，前 30）

- **service-bluetooth**：{'com.android': 459, 'android.bluetooth': 5, 'android.support': 2}
- **framework-bluetooth**：{'android.bluetooth': 196, 'com.android': 48, 'com.mediatek': 5}
- **vivo_bt_sources**：{'com.android': 1039, 'androidx.core': 403, 'com.originui': 386, 'kotlinx.coroutines': 254, 'androidx.room': 226, 'com.google': 170, 'com.vivo': 158, 'com.bbk': 135, 'androidx.collection': 129, 'androidx.datastore': 114, 'androidx.lifecycle': 76, 'androidx.tracing': 67, 'kotlin.jvm': 59, 'osmo.audio': 56, 'kotlin.collections': 51, 'androidx.recyclerview': 47, 'okio': 39, 'androidx.appcompat': 33, 'androidx.sqlite': 30, 'android.net': 25, 'androidx.media': 24, 'kotlin': 24, 'org.greenrobot': 24, 'com.app': 23, 'kotlin.coroutines': 22, 'android.support': 19, 'kotlin.text': 18, 'kotlin.sequences': 17, 'androidx.profileinstaller': 12, 'kotlin.ranges': 12}

### 1.3 抽样文件头部（每目录前 5 个）


#### service-bluetooth
- `sources\android\bluetooth\IAdapter.java`
  - `package android.bluetooth;`
  - ``
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
  - ``
  - `/* loaded from: 原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\service-bluetooth\classes.dex */`
- `sources\android\bluetooth\IBluetoothCallback.java`
  - `package android.bluetooth;`
  - ``
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
  - ``
  - `/* loaded from: 原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\service-bluetooth\classes.dex */`
- `sources\android\bluetooth\IBluetoothManager.java`
  - `package android.bluetooth;`
  - ``
  - `import android.bluetooth.IBluetoothManagerCallback;`
  - `import android.content.AttributionSource;`
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
- `sources\android\bluetooth\IBluetoothManagerCallback.java`
  - `package android.bluetooth;`
  - ``
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
  - ``
  - `/* loaded from: 原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\service-bluetooth\classes.dex */`
- `sources\android\bluetooth\State$$.java`
  - `package android.bluetooth;`
  - ``
  - `/* loaded from: 原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\service-bluetooth\classes.dex */`
  - `public interface State$$ {`
  - `    static String toString(int i) {`
  - `        if (i == 10) {`
  - `            return "OFF";`
  - `        }`

#### framework-bluetooth
- `sources\android\bluetooth\Attributable.java`
  - `package android.bluetooth;`
  - ``
  - `import android.content.AttributionSource;`
  - `import java.util.List;`
  - ``
  - `/* loaded from: 原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\framework-bluetooth\classes.dex */`
  - `public interface Attributable {`
  - `    void setAttributionSource(AttributionSource attributionSource);`
- `sources\android\bluetooth\AudioInputControl.java`
  - `package android.bluetooth;`
  - ``
  - `import android.annotation.SystemApi;`
  - `import android.bluetooth.AudioInputControl;`
  - `import android.bluetooth.BluetoothUtils;`
  - `import android.bluetooth.IAudioInputCallback;`
  - `import android.content.AttributionSource;`
  - `import android.content.Context;`
- `sources\android\bluetooth\BluetoothA2dp.java`
  - `package android.bluetooth;`
  - ``
  - `import android.annotation.SystemApi;`
  - `import android.bluetooth.IBluetoothA2dp;`
  - `import android.content.AttributionSource;`
  - `import android.content.Context;`
  - `import android.os.IBinder;`
  - `import android.os.ParcelUuid;`
- `sources\android\bluetooth\BluetoothA2dpSink.java`
  - `package android.bluetooth;`
  - ``
  - `import android.annotation.SystemApi;`
  - `import android.bluetooth.IBluetoothA2dpSink;`
  - `import android.content.AttributionSource;`
  - `import android.content.Context;`
  - `import android.os.IBinder;`
  - `import android.os.RemoteException;`
- `sources\android\bluetooth\BluetoothActivityEnergyInfo.java`
  - `package android.bluetooth;`
  - ``
  - `import android.annotation.SystemApi;`
  - `import android.os.Parcel;`
  - `import android.os.Parcelable;`
  - `import java.lang.annotation.Retention;`
  - `import java.lang.annotation.RetentionPolicy;`
  - `import java.util.Collections;`

#### vivo_bt_sources
- `android\hardware\radio\sap\ISap.java`
  - `package android.hardware.radio.sap;`
  - ``
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
  - `import android.os.RemoteException;`
  - `import com.android.bluetooth.vivo.AccountSynchronizerBase;`
- `android\hardware\radio\sap\ISapCallback.java`
  - `package android.hardware.radio.sap;`
  - ``
  - `import android.os.Binder;`
  - `import android.os.IBinder;`
  - `import android.os.IInterface;`
  - `import android.os.Parcel;`
  - `import android.os.RemoteException;`
  - `import com.android.bluetooth.vivo.AccountSynchronizerBase;`
- `android\hidl\base\V1_0\DebugInfo.java`
  - `package android.hidl.base.V1_0;`
  - ``
  - `import android.os.HidlSupport;`
  - `import android.os.HwBlob;`
  - `import android.os.HwParcel;`
  - `import java.util.Objects;`
  - ``
  - `/* loaded from: classes.dex */`
- `android\net\DhcpResultsParcelable$$ExternalSyntheticBUOutline0.java`
  - `package android.net;`
  - ``
  - `import android.os.BadParcelableException;`
  - ``
  - `/* compiled from: R8$$SyntheticClass */`
  - `/* loaded from: classes.dex */`
  - `public final /* synthetic */ class DhcpResultsParcelable$$ExternalSyntheticBUOutline0 {`
  - `    public static /* synthetic */ void m() {`
- `android\net\DhcpResultsParcelable.java`
  - `package android.net;`
  - ``
  - `import android.os.BadParcelableException;`
  - `import android.os.Parcel;`
  - `import android.os.Parcelable;`
  - `import java.util.Objects;`
  - `import java.util.StringJoiner;`
  - ``

### 1.4 反编译告警明细

- **service-bluetooth**：告警文件 13；文件标记分布={'Code decompiled incorrectly': 13}；标记出现次数={'Code decompiled incorrectly': 13}
  - 文件（前 20）：['sources\\com\\android\\server\\VivoBluetoothPermissionDialog.java', 'sources\\com\\android\\server\\bluetooth\\BluetoothAdapterState$waitForState$3.java', 'sources\\com\\android\\server\\bluetooth\\BluetoothAdapterState.java', 'sources\\com\\android\\server\\bluetooth\\BluetoothSupervisorLegacy.java', 'sources\\com\\android\\server\\bluetooth\\ServerBinder.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlin\\text\\Regex.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\CancelledContinuation.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\TimeoutKt.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\UndispatchedCoroutine.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\flow\\FlowKt__ReduceKt.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\flow\\SharedFlowImpl.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\internal\\LockFreeLinkedListNode.java', 'sources\\com\\android\\server\\bluetooth\\jarjar\\kotlinx\\coroutines\\internal\\ThreadSafeHeap.java']
- **framework-bluetooth**：告警文件 0；文件标记分布={}；标记出现次数={}
- **vivo_bt_sources**：告警文件 164；文件标记分布={'Code decompiled incorrectly': 162, 'JADX ERROR': 2}；标记出现次数={'Code decompiled incorrectly': 179, 'JADX ERROR': 2}
  - 文件（前 20）：['android\\support\\v4\\media\\MediaDescriptionCompat.java', 'androidx\\collection\\Entries$iterator$1.java', 'androidx\\collection\\Keys$iterator$1.java', 'androidx\\collection\\LruCache.java', 'androidx\\collection\\MutableEntries$iterator$1.java', 'androidx\\collection\\MutableEntries.java', 'androidx\\collection\\MutableKeys$iterator$1$iterator$1.java', 'androidx\\collection\\MutableKeys.java', 'androidx\\collection\\MutableOrderedScatterSet.java', 'androidx\\collection\\MutableSetWrapper$iterator$1$iterator$1.java', 'androidx\\collection\\MutableValues$iterator$1$iterator$1.java', 'androidx\\collection\\SetWrapper$iterator$1.java', 'androidx\\collection\\Values$iterator$1.java', 'androidx\\core\\app\\AppLocalesStorageHelper.java', 'androidx\\core\\app\\PictureInPictureParamsCompat.java', 'androidx\\core\\content\\ContextKt.java', 'androidx\\core\\content\\res\\GradientColorInflaterCompat.java', 'androidx\\core\\content\\res\\ResourcesCompat.java', 'androidx\\core\\graphics\\PathParser.java', 'androidx\\core\\graphics\\TypefaceCompat.java']

## 2. 来源核对（dex / jar / apk / apex）

### 2.1 新 ROM 提取产物

| 文件 | 大小(bytes) | sha256 前16 | dex 数 | 模型类数 | 头 class_defs | Adler32 | 备注 |
|---|---:|---|---:|---:|---:|---:|---|
| `原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\service-bluetooth\classes.dex` | 514240 | `3cfeac62807097f4` | 1 | 692 | 692 | True |  |
| `原始取证\vivo_port_research\romfix\iqoo13_javalib_dex\framework-bluetooth\classes.dex` | 1452028 | `12b58b76ae3a1a13` | 1 | None | 1170 | True | DEX 模型解析失败: ValueError: 6 is not a valid HiddenApiClassDataItem.DomapiApiFlag |
| `原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\javalib\service-bluetooth.jar` | 585066 | `f22c8bb4dea99242` | 1 | 692 | 692 | True |  |
| `原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\javalib\framework-bluetooth.jar` | 1453886 | `794d30780f6e4804` | 1 | None | 1170 | True |  |
| `原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk` | 14042879 | `a0acfa495347d120` | 2 | 9490 | 9490 | True |  |
| `原始取证\vivo_port_research\romfix\vivox200u_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk` | 14042879 | `a0acfa495347d120` | 2 | 9490 | 9490 | True |  |
| `原始取证\vivo_port_research\romfix\vivox200u_bt_ext4\javalib\service-bluetooth.jar` | 585066 | `f22c8bb4dea99242` | 1 | 692 | 692 | True |  |
| `原始取证\vivo_port_research\romfix\vivox200u_bt_ext4\javalib\framework-bluetooth.jar` | 1453886 | `794d30780f6e4804` | 1 | None | 1170 | True |  |
| `原始取证\vivo_port_research\romfix\iqoo13_bt_fixed.apex` | 34729984 | `82b366bd5fa9956c` | 0 | None | None | None |  |
| `原始取证\vivo_port_research\romfix\iqoo13_com.android.bt.apex` | 34729984 | `7926b902afed1327` | 0 | None | None | None | apex 解析失败: BadZipFile: File is not a zip file |
| `原始取证\vivo_port_research\romfix\vivox200u_bt_fixed.apex` | 34729984 | `a6ca46f3382cfd37` | 0 | None | None | None |  |

### 2.2 旧 raw 对照产物

| 文件 | 大小(bytes) | sha256 前16 | dex 数 | 模型类数 | 头 class_defs | Adler32 | 备注 |
|---|---:|---|---:|---:|---:|---:|---|
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\framework-bluetooth.jar` | 1453886 | `65fb81d6613ac2c2` | 1 | None | None | None | jar 解析失败: BadZipFile: Bad CRC-32 for file 'classes.dex' |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\service-bluetooth.jar` | 585066 | `ee76a8a20c3cf4e4` | 1 | None | None | None | jar 解析失败: BadZipFile: Bad CRC-32 for file 'classes.dex' |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\Bluetooth.apk` | 14042879 | `901bb1eb61337207` | 2 | None | None | None | apk 解析失败: ValueError: Wrong Adler32 checksum for DEX file! |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\Bluetooth_intact.apk` | 14042879 | `901bb1eb61337207` | 2 | None | None | None | apk 解析失败: ValueError: Wrong Adler32 checksum for DEX file! |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\com.android.bt.apex` | 34729984 | `e5f64f0c80e867bf` | 0 | None | None | None | apex 解析失败: BadZipFile: File is not a zip file |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\dex\classes.dex` | 10067596 | `32dbab8904a565ab` | 1 | None | 7367 | True | DEX 模型解析失败: error: unpack requires a buffer of 1 bytes |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\dex\classes2.dex` | 2465036 | `4077773f57b6d6ac` | 1 | None | 2123 | True | DEX 模型解析失败: error: unpack requires a buffer of 2 bytes |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\dex_intact\classes.dex` | 10067596 | `b61091b218d67806` | 1 | None | 7367 | False | DEX 模型解析失败: ValueError: Wrong Adler32 checksum for DEX file! |
| `原始取证\vivo_full_reverse\02_bluetooth_stack\raw\dex_intact\classes2.dex` | 2465036 | `ee58b1b42c52ad61` | 1 | None | 2123 | False | DEX 模型解析失败: ValueError: Wrong Adler32 checksum for DEX file! |

### 2.3 新旧 jar sha256 比对

| jar | 旧 sha256 | 新 sha256 | 字节一致 | 内嵌 dex sha | 提取 dex sha | 内嵌=提取 |
|---|---|---|---|---|---|---|
| `service-bluetooth.jar` | `ee76a8a20c3cf4e4` | `f22c8bb4dea99242` | False | `3cfeac62807097f4` | `3cfeac62807097f4` | True |
| `framework-bluetooth.jar` | `65fb81d6613ac2c2` | `794d30780f6e4804` | False | `12b58b76ae3a1a13` | `12b58b76ae3a1a13` | True |

### 2.4 蓝牙 APK 新旧比对

- 旧 APK：`原始取证\vivo_full_reverse\02_bluetooth_stack\raw\Bluetooth.apk` sha256=`901bb1eb61337207` dex=2 类=None；备注：apk 解析失败: ValueError: Wrong Adler32 checksum for DEX file!
- 新 APK：`原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk` sha256=`a0acfa495347d120` dex=2 类=9490 头class_defs=9490；备注：
- 字节一致：False

### 2.5 APK 内 dex 明细（新 ROM）

- `原始取证\vivo_port_research\romfix\iqoo13_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk`
  - dex#0 blob=10067596B 模型类数=7367 头class_defs=7367 Adler32=True
  - dex#1 blob=2465036B 模型类数=2123 头class_defs=2123 Adler32=True
- `原始取证\vivo_port_research\romfix\vivox200u_bt_ext4\app\Bluetooth@CP2A.260605.016\Bluetooth.apk`
  - dex#0 blob=10067596B 模型类数=7367 头class_defs=7367 Adler32=True
  - dex#1 blob=2465036B 模型类数=2123 头class_defs=2123 Adler32=True

### 2.6 Java 产物 ← 来源映射

| jadx 输出目录 | 来源 dex / jar / apk | dex 数 | 类数 / 头 class_defs | 备注 |
|---|---|---:|---:|---|
| `service-bluetooth/` (479) | `javalib/service-bluetooth.jar` → `iqoo13_javalib_dex/service-bluetooth/classes.dex` | 1 | 692 / 692 | jar 内嵌 dex 与提取 dex 字节一致 |
| `framework-bluetooth/` (249) | `javalib/framework-bluetooth.jar` → `iqoo13_javalib_dex/framework-bluetooth/classes.dex` | 1 | 1170（头 class_defs；androguard 模型枚举兼容限制） | 同上 |
| `vivo_bt_sources/` (3970) | APEX payload 内 `app/Bluetooth@CP2A.260605.016/Bluetooth.apk`（2 dex：classes.dex 7367 + classes2.dex 2123） | 2 | 9490 / 9490 | 包结构 com.android / androidx.core / com.originui / com.vivo / osmo.audio 等与 APK dex 一致 |

### 2.7 APEX 容器核对

- `原始取证\vivo_port_research\romfix\iqoo13_bt_fixed.apex`：有效 zip=True，条目=['apex_payload.img', 'assets/NOTICE.html.gz', 'resources.arsc', 'AndroidManifest.xml', 'apex_build_info.pb', 'apex_manifest.pb', 'apex_pubkey', 'META-INF/SIG-vSigner.txt']，payload ext4 magic=53ef，备注=
- `原始取证\vivo_port_research\romfix\iqoo13_com.android.bt.apex`：有效 zip=False，条目=[]，payload ext4 magic=None，备注=apex 解析失败: BadZipFile: File is not a zip file
- `原始取证\vivo_port_research\romfix\vivox200u_bt_fixed.apex`：有效 zip=True，条目=['apex_payload.img', 'assets/NOTICE.html.gz', 'resources.arsc', 'AndroidManifest.xml', 'apex_build_info.pb', 'apex_manifest.pb', 'apex_pubkey', 'META-INF/SIG-vSigner.txt']，payload ext4 magic=53ef，备注=

## 3. 结论

- 三项目录计数与预期 479 / 249 / 3970 的逐一比对见 §1 表；三项均为“数量一致”。
- 旧 README 称“javalib 两个 jar dex 校验损坏、jadx 无输出”：旧 jar 内嵌 dex 报 CRC-32 / checksum 错误，jadx 日志为 “Load failed! No classes for decompile”；新 ROM 重新提取的 dex 可被 androguard/jadx 正常解析，并产出 479 / 249 个 Java 文件，旧结论在新 ROM 产物上已不成立。
- 旧 README 称“vivo APEX dex 损坏无法反编译出方法体”：3970 个 Java 来源于 APEX payload 内的蓝牙 APK（2 个 dex、9490 个 dex 类 / 头 class_defs 见 §2.5），新提取 APK 可被 jadx 完整反编译出方法体级源码；旧“损坏”结论源于旧镜像提取/还原误差，重新提取修复后已可完整反编译。