# ColorOS(OPlus) 蓝牙扩展层 Java 静态分析报告（LE Audio / BR/EDR 双链路）

- **分析对象**：`oplus_bluetooth_common_ext.jar`（2.8 MB，内含 `classes.dex`，共 1186 个类，其中蓝牙相关 666 个）
- **分析方式**：只读静态分析。无 JDK，使用 Python + androguard 4.1.4 反汇编为 smali；未修改手机、未修改任何输入文件。
- **交叉样本**：`Bluetooth.apk`（本次未反编译，见未解疑点）、`bt_config.conf.txt`、`bt_remote_dev_info.conf.txt`。
- **证据标注约定**：
  - **【直接证据】**：smali 中可直接读到的类/字段/方法/判断条件。
  - **【推断】**：基于代码行为与命名的合理推断，本 jar 内无直接语句支撑。
  - **【未证实】**：在本 jar 中未找到对应代码，需到 native 栈 / Bluetooth.apk / framework 进一步核实。

> 说明：本报告所有类名、方法名、字段名均来自 dex 反汇编原文；推断处已显式标注。寄存器偏移（如 `000000c8`）为方法内 smali 指令偏移。

---

## ① 类清单表

### 1.1 核心包 `com.oplus.bluetooth.leaudio`（LE Audio 扩展同族类）

| 类名（dex 内部名） | 一句话职责 | 证据 |
|---|---|---|
| `Lcom/oplus/bluetooth/leaudio/OplusLeAudioRemoteDevice;` | 单例。维护 CSIP 成员→groupId 映射；处理设备 UUID 变更、BR/EDR 连接态判断、CSIP 信息缓存/清除、LEA↔BR 切换方向标记、广播收发 | 【直接证据】字段/方法签名 |
| `Lcom/oplus/bluetooth/leaudio/OplusLeAudioServiceExt;` | 单例。封装 LE Audio 服务侧：两耳塞连接同步（FIRST_EAR/BINAURAL_SYNC）、LEA→BR 切换通知、LEA 连接策略允许/禁止、LEA UUID 判定 | 【直接证据】 |
| `Lcom/oplus/bluetooth/leaudio/OplusLeAudioUtils;` | 单例。LEA 设备判定、双模音频开关缓存、CSIP 组成员配对任务管理、按策略禁用 LEA/BR 配置文件、LEA→BR 通知 | 【直接证据】 |
| `Lcom/oplus/bluetooth/leaudio/OplusLeAudioPhonePolicyExt;` | 通话/音频策略侧：LEA 允许/禁止场景下的 HFP/A2DP 策略放行或禁用、设备接入流程、主耳塞查找、组成员遍历 | 【直接证据】 |
| `…/OplusLeAudioRemoteDevice$1;`、`…$ExternalSyntheticLambda0;` | 广播接收器内部类 / R8 合成 lambda | 【直接证据】 |
| `…/OplusLeAudioServiceExt$1;`、`…$ExternalSyntheticLambda0;` | Handler 消息 / lambda 内部类 | 【直接证据】 |
| `…/OplusLeAudioUtils$CsipSetMemberPairTask;` | CSIP 组成员配对异步任务 | 【直接证据】 |
| `…/OplusLeAudioUtils$$ExternalSyntheticLambda0/1/2;` | 上述任务的 R8 合成 lambda | 【直接证据】 |

### 1.2 核心包 `com.oplus.bluetooth.btservice`（双模仲裁 / 活动设备 / 设备属性）

| 类名（dex 内部名） | 一句话职责 | 证据 |
|---|---|---|
| `Lcom/oplus/bluetooth/btservice/OplusDualModeManagerImpl;` | **双模（dual connection）仲裁核心**：按设备缓存/偏好/低延迟应用/省电状态判定是否需要双连接；按 transport 记录 ACL 状态与 HCI 原因；LEA 连接/断开/偏好变更处理；组断开；BR 回切判断 | 【直接证据】 |
| `…/OplusDualModeManagerImpl$AclState;` | 单条 ACL 链路状态封装：`state` + `hciReason`，按 transport 区分 BR/EDR 与 LE | 【直接证据】 |
| `…/OplusDualModeManagerImpl$LeAudioCallbackImpl;` | 注册到 LE Audio 服务的连接/组回调实现 | 【直接证据】 |
| `…/OplusDualModeManagerImpl$PreferenceChangeCallbackImpl;` | 双模偏好变更回调 | 【直接证据】 |
| `…/OplusDualModeHelper;` | 低延迟应用白名单管理（国内/海外两份内置清单 + 配置 `dualmode_a2dp_lowlatency` 增删），包安装/卸载监听 | 【直接证据】 |
| `…/OplusDualModeHelper$DualModeHelperCallback;`、`…$1;` | 回调接口与接收器内部类 | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusDualConnectionPreferenceManager;` | 按设备地址哈希读写双模连接偏好（Settings/Provider 观察器），缓存 `mPreferenceCache` | 【直接证据】 |
| `…/OplusDualConnectionPreferenceManager$PreferenceChangeCallback;`、`…$1;` | 偏好回调与内部类 | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusActiveDeviceManagerExtImpl;` | 活动设备侧仲裁：LEA 活动设备变更、双模 BR 活动设备兜底定时任务、多设备占用/释放、同家族设备判断、按模式禁用对侧配置文件 | 【直接证据】 |
| `…/OplusActiveDeviceManagerExtImpl$OplusActiveDeviceManagerHandler;`、`…$AudioModeChangedListener;`、`…$1;`、`…$ExternalSyntheticLambda0..6;` | Handler / 监听 / lambda 内部类 | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusAdapterServiceExtImpl;` | AdapterService 扩展：LEA 设备判定、LEA 共存模式查询、BR/EDR 与 LEA 配置文件禁用入口等 | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusRemoteDevicesExtImpl;` | 设备属性扩展：UUID/名称/CLASS/厂商/产品 ID 等属性变更回调，**即 UUID 处理异常的上游调用方** | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusPhonePolicyExtImpl;` | 电话策略扩展（Handler 内部类 `$BluetoothPhonePolicyExtHandler`） | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusBondStateMachineExtImpl;` | 绑定状态机扩展（内部类 `$1`） | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusRemoteDeviceRecord;` / `$DeviceRecord;` | 设备记录缓存 | 【直接证据】 |
| `Lcom/oplus/bluetooth/btservice/OplusBluetoothMigration;`、`OplusBluetoothSocketManagerExtImpl;`、`OplusBluetoothTextUtils;`、`OplusAdapterPropertiesExtImpl;` | 迁移、Socket、文本工具、属性扩展，与双链路仲裁无直接关系 | 【直接证据】 |

### 1.3 周边特性类（`com.oplus.bluetooth.feature.*`，非仲裁核心）

- `feature/lowlatency/LEAudioLowLatencyCodec`：LE Audio 低延迟编解码标记类。
- `feature/gatt/GattAutoConnectManager`（+ `AutoConnectClient`/`AutoConnectHandler`/`AutoConnectScanCallback`）：GATT 自动连接管理，与 LEA 组自动连接策略不同层。
- 其余 `feature/atext|avsync|binauralrecord|btcmanager|btguard|btguide|btsar|cbp|common|dck|dcs|gatt|leadv|lescan|lowlatency|nativechannel|ophone|powersaving|satellitecoex|smartaudio|wearcheck` 下的 Handler/Manager 均为各场景消息处理，未发现双链路共存/仲裁逻辑。
- 契约接口集中在 `com.oplus.bluetooth.common.interfaces`（`IOplusDualModeManager`、`IOplusLeAudioRemoteDevice`、`IOplusLeAudioServiceExt`、`IOplusLeAudioPhonePolicyExt`、`IOplusLeAudioUtils`、`IOplusAdapterServiceExt` 等），实现类即上表。

---

## ② 关键方法逐个说明（附 smali 摘录）

### 2.1 专项：UUID 数组长度 < 4 抛 `NegativeArraySizeException`

#### 2.1.1 异常位置（类 / 方法 / 偏移）

**类**：`Lcom/oplus/bluetooth/leaudio/OplusLeAudioRemoteDevice;`
**方法签名**：`handleOplusDevicePropertyChangedUuids([Landroid/os/ParcelUuid; Landroid/bluetooth/BluetoothDevice;)[Landroid/os/ParcelUuid;`

全 dex 扫描：657 条 `new-array` 指令中，**仅此一处**数组容量由“`array-length` 后接减常量 `add-int/lit8 … -4`”计算得到，是本 jar 内唯一可能产生负长度数组分配的候选点。【直接证据：全量指令扫描】

触发指令（方法内偏移）：

```smali
# OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids
000000ae: sget-object   v1, Landroid/bluetooth/BluetoothUuid;->LE_AUDIO
000000b2: invoke-static v11, v1, Lcom/android/bluetooth/Util;->arrayContains(...)Z
000000b8: move-result   v1
000000ba: if-eqz        v1, +047h        # 不含 LE_AUDIO 则跳过本段
000000be: if-nez       v2, +045h       # v2 = 白名单匹配结果，未匹配则跳过
000000c2: array-length   v1, v11         # v11 = 入参 UUID 数组
000000c4: add-int/lit8  v1, v1, -4      # 容量 = 入参长度 - 4
000000c8: new-array     v1, v1, [Landroid/os/ParcelUuid;   # ← 长度 <0 时在此抛 NASE
```

#### 2.1.2 触发条件（【直接证据】）

进入该 `new-array` 块必须同时满足：

1. 入参 UUID 数组 **包含** `BluetoothUuid.LE_AUDIO`（`Util.arrayContains(v11, LE_AUDIO)`）；
2. 设备在互操作数据库白名单 `OplusLeAudioWhiteList` 中匹配成功（`IOplusBluetoothNativeChannel.interopDatabaseMatch("OplusLeAudioWhiteList", device)`，寄存器 v2）；
3. 入参数组长度 `len < 4`：`len - 4 < 0`，`new-array` 分配负长度数组 → **`NegativeArraySizeException`**。

被剔除/不复制的 4 个 UUID（循环内逐个 `equals` 判断，命中即跳过）：

```smali
000000da: sget-object v7, BluetoothUuid;->LE_AUDIO
000000ea: sget-object v7, BluetoothUuid;->BATTERY
000000fa: sget-object v7, BluetoothUuid;->COORDINATED_SET
0000010a: sget-object v7, BluetoothUuid;->VOLUME_CONTROL
```

即代码**假定**入参里恰好带有这 4 个 LEA 相关 UUID，因此按 `len - 4` 分配剩余容量；当入参只带 1~3 个 UUID（含 LE_AUDIO）时假设不成立。

补充边界（【直接证据】+【推断】）：
- `len == 4` 且 4 个全被剔除：容量 0、计数 0，方法末尾 `if-nez v3 → return 0`（返回 `null`），不抛异常。
- `len > 4` 但被剔除 UUID 不足 4 个：容量可能小于实际复制计数，后续 `aput-object` 有 **`ArrayIndexOutOfBoundsException`** 风险（本 jar 未实测触发条件）。
- 方法开头另有早返回：`IOplusAdapterServiceExt.isLeAudioDevice(address)` 为真时直接原样返回入参数组（`00000028: return-object v11`），不进入剔除逻辑。

#### 2.1.3 调用方与 try-catch 兜底

**直接调用方**：`Lcom/oplus/bluetooth/btservice/OplusRemoteDevicesExtImpl;`
方法：`oplusHandleDevicePropertyChangedCallback(I Ljava/lang/Object; Landroid/bluetooth/BluetoothDevice; [B [B I)Z`

```smali
# OplusRemoteDevicesExtImpl.oplusHandleDevicePropertyChangedCallback
0000005e: invoke-static v4, Utils;->byteArrayToUuid([B)[Landroid/os/ParcelUuid;
00000066: invoke-interface v11, v12,
             IOplusLeAudioRemoteDevice;->handleOplusDevicePropertyChangedUuids(
             [Landroid/os/ParcelUuid; Landroid/bluetooth/BluetoothDevice;)[Landroid/os/ParcelUuid;
```

- 属性类型 **3** 与 **28** 都会走到该调用（`0000003c: const/16 v9, 28`；`00000042: const/4 v10, 3` 分支）。【直接证据】
- **调用方没有吞异常的 catch**：方法内只有 `monitor-enter`/`monitor-exit` 配套的 `move-exception … throw v0`（`00000934` 起），异常原样向上抛出。【直接证据】
- 被调方法 `handleOplusDevicePropertyChangedUuids` 自身也**没有任何异常处理器**（反汇编中无 EXCEPTION HANDLERS 段）。【直接证据】

#### 2.1.4 异常后果与真机栈印证（【直接证据】+【推断】）

在调用方流程中，调用发生在把 UUID 写回 `DeviceProperties`（`setUuidsBrEdr` / `setUuidsLe`）与广播 `deviceUuidsUpdated` **之前**：

- 异常一旦抛出，本次 UUID 变更被整体中止：设备属性里的 BR/EDR、LE UUID 均不会刷新，后续 UUID 变更广播也不会发出；【直接证据：调用点位置在写回之前】
- 本 jar 内**不存在**“抛异常后回落 BR/EDR 判定”的兜底分支；设备类型/服务 UUID 判定结果停留在上一次缓存值。【直接证据：无对应代码】
- 异常沿调用链向上传播，真机栈日志（`bluetooth_20261213_*.log`）记录如下，与上述 smali 定位完全一致：【直接证据：栈帧类名/方法名】

```
java.lang.NegativeArraySizeException: -1
  at com.oplus.bluetooth.leaudio.OplusLeAudioRemoteDevice
      .handleOplusDevicePropertyChangedUuids(OplusLeAudioRemoteDevice.java:336)
  at com.oplus.bluetooth.btservice.OplusRemoteDevicesExtImpl
      .oplusHandleDevicePropertyChangedCallback(OplusRemoteDevicesExtImpl.java:870)
  at com.android.bluetooth.btservice.RemoteDevices
      .devicePropertyChangedCallback(...:100)
```

- 入参为该设备 3 个 LE 侧 UUID（1844/184e/1850），`len=3 → len-4=-1`，与 `new-array` 负长度分配吻合；异常发生在开机/加载已绑定设备属性阶段。【直接证据：栈 + 配置样本】
- 异常在 `RemoteDevices.devicePropertyChangedCallback` 之外是否被 AOSP 层 catch、是否上报 metrics，属于本 jar 之外，**【未证实】**。
- 对题述现象（vivo TWS 3 Pro，LEA 连上后 A2DP/HEADSET 立即 DISCONNECTING）：该 NASE 只影响 UUID 属性刷新，**不直接断开 BR/EDR 链路**；BR 配置文件被禁用走的是 2.3 节的策略路径。【推断】

---

### 2.2 双模 / DUAL 设备判定相关方法

#### 2.2.1 `OplusDualModeManagerImpl.isSupportDualConnection(BluetoothDevice)Z`（对外判定入口）

【直接证据】先查本机缓存/共享偏好；缓存未命中再遍历 CSIP 组内成员逐个查 `isSupportDualConnectionInternal`，命中则回填 `mDualModeSupportCache`。

```smali
00000020: invoke-direct v8, v9, ->isSupportDualConnectionInternal(BluetoothDevice)Z
00000026: move-result v2
0000002a: if-eqz v2, +003h
0000002e: return v3                      # 内部判定为真 → 真
# 否则遍历 getGroupDevices(device)，组内任一成员 internal 为真即真并回填缓存
```

#### 2.2.2 `OplusDualModeManagerImpl.isSupportDualConnectionInternal(BluetoothDevice)Z`

【直接证据】读取共享偏好键（`DUAL_MODE_SUPPORT_SHARED_PREFERENCES`，日志名 `isLeaCoexistenceSupport`），**该层不做 UUID 推断**；是否“共存支持”由 `notifyDualModeSupport`/`notifyDualModeSupportInternal` 写入缓存与偏好。

```smali
# 读取 mDualModeSupportPrefs 中该设备键值，返回布尔；设备 null 直接返回 false
```

#### 2.2.3 `OplusDualModeManagerImpl.notifyDualModeSupportInternal(BluetoothDevice, Z)V`

【直接证据】把“是否支持双模”写入 `mDualModeSupportCache` 与持久化偏好；供 `isSupportDualConnection*` 使用。即“DUAL”标记是**运行期缓存 + 持久化偏好**，不是每次扫描实时从 UUID 推导。

#### 2.2.4 `OplusDualModeManagerImpl.onRemoteUuidsUpdated(BluetoothDevice)V`

【直接证据】UUID 刷新后触发双模支持状态更新；日志字符串：`onRemoteUuidsUpdated: dual connection not needed, drop pending`。

#### 2.2.5 `OplusLeAudioUtils.isLeaDevice([Landroid/os/ParcelUuid; I)Z`

【直接证据】按设备类型码判定 LEA 能力：

```smali
00000004: if-eq  v3, 2, +007h   # type==2 → 真
00000006: if-ne  v3, 3, +013h   # type!=3 → 落到 return 1
# type==3(UNKNOWN)：还需 UUID 同时含 LE_AUDIO 与 HAS(Hearing Access Service)
```

> 注意：类型码 2/3 对应 Android `BluetoothDevice.DEVICE_TYPE_*` 常量；`type==0/1` 直接返回 1 的语义在本 jar 内无进一步注释，**【未证实】**其完整含义。

#### 2.2.6 BR/EDR 侧能力判断：`OplusLeAudioRemoteDevice.isBrEdrConnectedOrConnecting(BluetoothDevice)Z`

【直接证据】依次查 A2DP 连接态（2=已连 / 1=连接中）、HFP 连接态；再退到 `BluetoothDevice.isConnected()` 且 `getType()` 为 1 或 3。

#### 2.2.7 设备类型 3 + LEA UUID + HFP + A2DP 的异常分支：`OplusLeAudioRemoteDevice.oplusTriggerRemoveBondWithNotUuid(...)`

【直接证据】日志字符串 `dual mode device with abnormal BR SDP, removeBond for whole group`：当 `getType()==3` 且 UUID 同时含 LE_AUDIO、HFP、A2DP_SINK 时，按整组触发 removeBond。该方法内数组长度只做读取、无 `len - N` 分配，**不抛 NASE**。

---

### 2.3 双链路共存 / 仲裁相关方法（类名 + 方法 + 判断条件）

#### 2.3.1 是否需要“双连接”：`OplusDualModeManagerImpl.isDualConnectionNeeded(BluetoothDevice)Z`

【直接证据】返回真的条件（全部满足）：

1. 双模特性开关 `mIsDualModeFeatureEnabled` 为真；
2. 当前非省电模式（`mIsPowerSaveMode` 为假；日志 `power save mode, return false`）；
3. 找到主耳塞（`findMasterEarbud` 非空）；
4. **`needConnectionBoth`**：HFP 连接策略 == 100 且 A2DP 连接策略 == 100（即 BR 侧配置文件策略保持允许）；
5. 满足下列之一：
   - `isSupportDualConnection(device)` 为真 **且** `getDualConnectionPreference(device)` 为真；
   - `mDualModeHelper.hasLowLatencyPackage()` 为真（当前前台为白名单内低延迟游戏/应用）。

日志片段：`isDualConnectionNeeded: needConnectionBoth=`、`isSupportDualConnection=`、`getDualConnectionPreference=`。

> 解读：**双连接 = BR/EDR 侧 HFP/A2DP 策略不关闭，同时再连 LEA**；这是“两条 ACL 共存”在策略层的直接依据。【直接证据 + 推断】

#### 2.3.2 双模偏好：`OplusDualModeManagerImpl.getDualConnectionPreference(BluetoothDevice)Z`

【直接证据】特性开关关 / 设备 null → 假；否则取主耳塞在 `OplusDualConnectionPreferenceManager` 中的偏好（默认 true）。

#### 2.3.3 ACL 双链路状态记录：`onAclStateChangeCallback(BluetoothDevice, I, I, I)V`

【直接证据】按 transport 分别记录链路状态，存入 `mAclStateMap`，键为 `aclStateKey(device, transport)`：

```smali
# AclState(state, hciReason) 放入 mAclStateMap
# transport==1 且 newState==1(已连接) 时，清理 smartAudioReady / pending echo 标记
```

- 链路键 transport 取值：`shouldSwitchToBrWhenLeDisconnected` 中用 `aclStateKey(device, 2)` 查 **BR/EDR** 链路；结合 Android 传输常量，1=LE、2=BR/EDR。【直接证据：键值 2 用于 BR 查询；常量映射为推断】
- 状态/原因：`AclState` 保存 `state` 与 `hciReason`；`HCI_ERROR_REMOTE_USER_TERMINATED_CONNECTION` 常量在使用处比对为原因码 19（0x13）。【直接证据：使用处比对；常量表内联未展开】

#### 2.3.4 LEA 已连、是否保留：`handleLeAudioConnected(BluetoothDevice)V`

【直接证据】

```smali
00000004: mIsDualModeFeatureEnabled 为假 → return（特性关闭不动作）
0000000e: isSupportDualConnection(device)
00000016: if-nez v0, +003h / 0000001a: return-void   # 支持双模 → 保留 LEA
0000001c: isDualConnectionNeeded(device)
          为真 → 日志 "dual mode needed, keep LEA connected"，return
          为假 → 日志 "dual mode supported but not needed, disconnect LEA"，
                 断开 LEA 组：getGroupStatus() 流媒体中则挂起
                 （mPendingLeaDisconnectForPreference），空闲时 disconnectLeaGroupForPreference
```

即：**支持双模 → LEA 保留**；不支持双模时再按 `isDualConnectionNeeded` 决定——需要则保留，不需要则断开 LEA 组（流媒体中延迟到空闲再断）。

#### 2.3.5 LEA 侧断开后是否回切 BR：`shouldSwitchToBrWhenLeDisconnected(BluetoothDevice)Z`

【直接证据】默认真；以下情况返回假（不回切 BR）：

- 耳塞多设备连接占用中（`isFallbackBlockedByEarbudsMultiConnOccupied`）；
- 查 BR/EDR 链路（transport 2）：`state==0(断开)` 且 `hciReason==19`；再遍历组内成员，同条件亦然。

```smali
# BR 链路已断开且原因为 19 → 不切回 BR；否则维持默认（可切回 BR）
```

#### 2.3.6 BR 已连时再补连 LEA：`connectLeaWhenPrimaryAlreadyConnected(BluetoothDevice)V`

【直接证据】BR 主链路已连的前提下，按 CSIP 组取成员；对已连接、`getType()==3` 的成员，若 VC 策略允许则 `VolumeControlService.connect`，LEA(BAP) 策略允许则 `LeAudioService.connect`，并 `enableLeaBroadcast`。**此方法即“BR ACL 保留、再建 LE ACL”的直接代码路径。**

#### 2.3.7 偏好变更：`handlePreferenceChanged(List<BluetoothDevice>)V`

【直接证据】

- 偏好**打开**：支持双模且 LEA 未连 → `setLeAudioGroupEnabled(true)` + `oplusProcessDeviceConnected`；无 LEA UUID 则先 `discoverLeaServiceIfNeeded` 并挂起待连。
- 偏好**关闭**：`disconnectLeaGroupForPreference`（先禁用组策略，再遍历 `getGroupDevices` 逐个 `LeAudioService.disconnect`）。

#### 2.3.8 组断开：`disconnectLeaGroupForPreference(BluetoothDevice, LeAudioService)V`

【直接证据】日志 `disconnectLeaGroupForPreference: disable LEA autoconnect for group`；先 `setLeAudioGroupEnabled(group, false)`，再对组内每个设备 `disconnect`。

#### 2.3.9 活动设备侧仲裁：`OplusActiveDeviceManagerExtImpl`

| 方法 | 判断条件与动作（【直接证据】） |
|---|---|
| `oplusHandleLeAudioActiveDeviceChanged(BluetoothDevice)Z` | LEA 活动设备变更：有线设备已连 → 移除 LEA 活动设备；否则找 BR 对端 `findBrDevice()`，**非双模** → `disableBrEdrProfiles`；本设备非双模 → `oplusDisableProfiles("BREDR", device)`；最后按 `shouldSwitchToBrWhenLeDisconnected` 决定是否移除 LEA 活动设备。 |
| `handleDualModeBrSetActiveTimeout(BluetoothDevice)V` | 双模 BR 活动设备兜底定时任务：LEA 已连 → 跳过；BR(A2DP/HFP) 未连 → 跳过；已有活动设备 → 跳过；否则把该设备设为 HFP/A2DP 活动设备（BR 回切到活动设备）。 |
| `sendDualModeBrConnectedSetActiveMessage` / `removeDualModeBrConnectedSetActiveMessage` | 上述兜底任务的消息收发与取消。 |
| `isSameDualModeFamily(BluetoothDevice, BluetoothDevice)Z` | 同对象，或一方 `findBrDevice()` 等于另一方，即视为同双模家族。 |
| `trySetLeAudioActiveDeviceWhenDualModeNeeded(IoPlusBluetoothWearCheck, String)Z` | 双连接需要时尝试把 LEA 设为活动设备。 |
| `disableLeAudioProfiles(BluetoothDevice)` | 按组禁用 LEA 相关配置文件（CSIP/VC/BAS 等）。 |
| `oplusHandleA2dpActiveDeviceChanged` / `oplusHandleHfpActiveDeviceChanged` / `oplusHandleLeaConnected` | A2DP/HFP/LEA 活动设备变更入口；日志含 `dual mode not support, disable lea profiles`、`dual mode needed, keep LEA connected` 等分支。 |

#### 2.3.10 策略层关闭对侧配置文件：`OplusLeAudioPhonePolicyExt`

【直接证据】

- `handleLeAudioAllowedScenario(device, coexistence Z)`：
  - `coexistence==false`（非共存/非双模）→ **HFP(profile 1)、A2DP(profile 2) 策略置 0（禁止）**；
  - `coexistence==true` → 原本允许的 HFP/A2DP 策略恢复 100。
- `handleLeAudioForbiddenScenario(device, coexistence Z)`：双模为真时，把 LEA 族配置文件（22/23/25/30）策略对组成员放行。
- `oplusProcessDeviceConnected(device, state)`：接入时按双模支持/需要决定 LEA 策略；日志 `is dual mode support, and dual connection needed`。

> 题述“LE Audio 连上后 A2DP/HEADSET 立即 DISCONNECTING”与本路径一致：**非共存设备在 LEA 允许场景下被禁用 HFP/A2DP 策略**；若是双模共存设备，BR 策略会被保留。【直接证据：策略代码；与现场现象的对应为推断】

#### 2.3.11 配置文件级禁用入口：`OplusLeAudioUtils.oplusDisableProfiles(String, BluetoothDevice)V`

【直接证据】参数 `profileGroup` 取 `"LEA"` 或 `"BREDR"`：双模音频开关 `mDualModeEnabled` 为真时，按组调用 `IOplusAdapterServiceExt.disableLeAudioProfiles` / `disableBrEdrProfiles`。

#### 2.3.12 LEA→BR 通知（非双模兜底）：`OplusLeAudioServiceExt.notifyLeaChangeToBr(BluetoothDevice)V` / `OplusLeAudioUtils.oplusNotifyLeaChangeToBr(...)`

【直接证据】

- `notifyLeaChangeToBr`：`isSupportDualConnection` 为真 → 直接返回（双模共存不切）；非双模时对组内 LEA 已连设备走 GATT 厂商 AT 命令，并广播 `oplus.bluetooth.device.action.LEA_SWITCH_BR`（常量 `OPLUS_ACTION_SEND_SWITCH_BR` / `LEA_SYCN_SWITCH_BR`）。
- 广播目标包名见字符串 `com.oplus.melody`。

#### 2.3.13 双模音频总开关：`OplusLeAudioUtils.getDualModeEnabled()Z`

【直接证据】读取缓存 `mDualModeEnabled`，持久化键 `persist.bluetooth.enable_dual_mode_audio`（字符串常量 `ENABLE_DUAL_MODE_AUDIO`）。

#### 2.3.14 其它相关持久化 / 配置键（本 jar 内字符串）

【直接证据：字符串存在于 dex】

- `persist.bluetooth.dualconnection.supported`
- `persist.sys.oplus.dual_connection_preference_enabled`
- `oplus_lea_dual_connection_preference` / `oplus_lea_dual_connection_preference_`（按设备地址哈希）
- `dualmode_a2dp_lowlatency`（低延迟白名单配置项，add_list/delete_list）
- 日志/能力名：`isSupportDualConnection`、`isDualConnectionNeeded`、`isDualModeConnectingOrConnected`、`isDualModeDeviceAndLeaActive`、`getLEACoexistMode`、`isLeaCoexistenceSupport`。

---

### 2.4 组 / CSIP / 句柄 / 自动连接字段的记录与使用

#### 2.4.1 Java 侧 CSIP 组记录

【直接证据】

- `OplusLeAudioRemoteDevice.mCsipMemberToGroupId : Map`：CSIP 成员地址 → groupId 缓存；构造方法初始化为 `HashMap`。
- 组内成员/组号统一通过 framework 服务查询：`LeAudioService.getGroupId(device)`、`getGroupDevices(device)`、`getGroupDevices(groupId)`；CSIP 侧 `CsipSetCoordinatorService.getGroupId(device, ParcelUuid)`、`getGroupDevicesOrdered(groupId)`。
- CSIP 广播 extras 键（字符串）：`android.bluetooth.device.csip_device`、`csip_mode`、`csip_origin_device`、`csip_role`；角色常量 `CSIP_ROLE_MASTER`、`CSIP_ROLE_SLAVE`、`CSIP_ROLE_STATUS`、`CSIP_STATUS_MODE`、`CSIP_GROUP_DEVICE`、`CSIP_GROUP_ORIGIN_DEVICE`。
- 缓存时机：`oplusSavedCsipInfoWhenFirstBond` / `oplusSetLeAudioDeviceCsipInfo` / `oplusSetLeAudioDeviceCsipInfoBasedByCache`；解绑清理：`oplusClearCsipInfoWhenRemoveBond`。

#### 2.4.2 `ServiceLe` / `LeAudioAutoconnect` / LE Audio handles / `DeviceGroup` 落盘字段

对照 `bt_config.conf.txt`（【直接证据：文件内容】）：

| 配置键（样本中） | 含义 | 本 jar Java 侧是否读写 |
|---|---|---|
| `ServiceLe = 00001844-… 0000184e-… 00001850-…` | LE 侧服务 UUID 列表 | **未证实**：本 jar 字符串表无 `ServiceLe` 键；读写方不在本 jar |
| `LeAudioAutoconnect = 0` | LEA 自动连接开关 | **未证实**：Java 侧仅有 LEA 组策略 `setLeAudioGroupEnabled` 与 `GattAutoConnectManager`；该配置键的读写在 native 栈 / Bluetooth.apk |
| `DeviceGroupBin = 100101fb…` | CSIP 组二进制信息 | **未证实**：Java 侧只持有内存 Map 与 framework `getGroupId`，未见该二进制键 |
| `LeAudioHandlesBin = 00810082…` | LEA 句柄（CIS/通道句柄）二进制 | **未证实**：dex 字符串虽出现 `getConnectionHandle`/`getHandle` 方法名，但在本次反汇编的仲裁类内未调用；句柄落盘不在本 jar |
| `DumoGroupAddress = … 2 0 … 2 0` | 双模组对端地址记录（原文拼写 `Dumo`） | **未证实**：Java 侧用 `findBrDevice()`/组设备列表，未见该键 |

> 结论：上述落盘字段属于**蓝牙 native 协议栈持久化**，本 Java 扩展层只在内存中维护 CSIP 成员→groupId 映射与 LEA 组策略；键值的读取/写入方需到 `bluetoothd`/栈库或 `Bluetooth.apk` 核实。【推断 + 未证实】

---

## ③ 双链路机制结论

1. **共存判定是“缓存 + 偏好”驱动，不是实时 UUID 推导**。
   设备是否 DUAL/共存支持，由 `notifyDualModeSupportInternal` 写入共享偏好与 `mDualModeSupportCache`，`isSupportDualConnection` 读取；UUID 变更后经 `onRemoteUuidsUpdated` 刷新。Java 层没有“扫描到 BR UUID + LE UUID 就判 DUAL”的实时逻辑。【直接证据】

2. **双连接（两条 ACL 共存）成立的策略条件**：双模特性开、非省电、主耳塞存在、HFP/A2DP 策略保持 100，且（双模偏好开 或 低延迟白名单应用在前台）。此时 BR/EDR 链路不拆，`connectLeaWhenPrimaryAlreadyConnected` 再补连 LEA。【直接证据】

3. **非共存设备走“LEA 上位、BR 下位”的单链路仲裁**：
   - LEA 允许场景 → HFP/A2DP 策略置 0（`handleLeAudioAllowedScenario`）；活动设备侧再 `disableBrEdrProfiles` / `oplusDisableProfiles("BREDR")`；
   - LEA 断开后按 `shouldSwitchToBrWhenLeDisconnected` 决定是否把 BR 设回活动设备；
   - 非双模设备 LEA→BR 切换走厂商 AT + 广播 `LEA_SWITCH_BR`。【直接证据】

4. **双模设备的 BR/LEA 活动设备可并存**：BR 策略保留，LEA 按需连接；活动设备选择由 `OplusActiveDeviceManagerExtImpl` 仲裁（LEA 活动优先、多设备占用时阻塞 BR 回切、超时兜底 BR 活动）。【直接证据】

5. **题述现场（vivo TWS 3 Pro：`[DUAL]`、`[ACL BR/EDR:Y LE:Y]`，LEA 连上后 A2DP/HEADSET DISCONNECTING）在本 jar 内的对应解释**：
   - 若设备被判定为**支持双模**，BR 配置文件策略应被保留（2.3.10 / 2.3.4）；
   - 现场出现 A2DP/HEADSET 断开，说明实际走到了**非共存分支**（BR 策略被禁），即 `isSupportDualConnection` 为假或 `isDualConnectionNeeded` 为假；
   - 可能原因：共存支持偏好未写入/未命中、低延迟条件不满足、UUID/白名单未匹配、或省电/占用状态阻断。**具体哪一条触发，需结合 logcat 中 `isSupportDualConnection=`、`isDualConnectionNeeded=`、`handleLeAudioConnected:` 等日志进一步定位**；本 jar 静态分析无法单点定因。【推断】

6. **NASE 风险点**：`OplusLeAudioRemoteDevice.handleOplusDevicePropertyChangedUuids` 在“含 LE_AUDIO + 白名单命中 + UUID 数 < 4”时抛 `NegativeArraySizeException`，调用方与被调方均无 catch；后果是本次 UUID 刷新中止，不直接断开链路。【直接证据】

---

## ④ 证据强度与未解疑点

### 4.1 证据强度汇总

| 结论 | 强度 | 依据 |
|---|---|---|
| 双模仲裁核心类为 `OplusDualModeManagerImpl` / `OplusActiveDeviceManagerExtImpl` / `OplusLeAudioPhonePolicyExt` | **强** | 类内方法、字段、判断条件均有 smali 直接支撑 |
| 双连接需保留 HFP/A2DP 策略 100 并再连 LEA | **强** | `isDualConnectionNeeded`、`connectLeaWhenPrimaryAlreadyConnected` 直接证据 |
| 非共存设备 LEA 上位时禁用 HFP/A2DP | **强** | `handleLeAudioAllowedScenario`、`oplusHandleLeAudioActiveDeviceChanged` 直接证据 |
| NASE 触发位置 / 条件 / 无兜底 | **强** | 指令偏移、分支条件、异常处理器缺失均已核实 |
| `ServiceLe`/`LeAudioAutoconnect`/`DeviceGroupBin`/`LeAudioHandlesBin` 由 native 栈读写 | **弱（推断）** | 本 jar 无对应键；读写方未在本次范围内 |
| `isLeaDevice` 中 type 0/1 返回真的语义 | **弱（未证实）** | 代码无注释，需对照 framework `BluetoothDevice` 常量与现场日志 |
| 现场 A2DP/HFP 断开的具体触发分支 | **中** | 策略路径明确，但实际命中哪一分支需运行期日志 |
| transport 1=LE、2=BR/EDR 的常量映射 | **中** | 键值 2 用于 BR 查询为直接证据；常量号映射为 Android 通用约定推断 |

### 4.2 未解疑点（需后续在其它文件/层核实）

1. **`Bluetooth.apk` 未反编译**：`ServiceLe`、`LeAudioAutoconnect`、`DeviceGroupBin`、`LeAudioHandlesBin`、`DumoGroupAddress` 的读写方可能在 APK 或 native 栈库中，需解包 APK / 查 `bluetooth.default` 等栈库。
2. **`OplusLeAdapterService`**：`OplusAdapterServiceExtImpl.isLeAudioDevice` 委托给 `OplusLeAdapterService.isLeAudioDevice(String)`，该类不在本 jar，判定细节未核实。
3. **`getConnectionHandle` / `getHandle`**：字符串存在但仲裁类内未调用；句柄来源（framework LEA 服务还是 GATT）未证实。
4. **NASE 外层捕获**：栈帧已证实异常传播到 `RemoteDevices.devicePropertyChangedCallback:100`；AOSP 层在该回调内是否 catch、是否上报 metrics，本 jar 不可见。
5. **设备类型码 3（UNKNOWN/DUAL）**：`isLeaDevice` 与 `oplusTriggerRemoveBondWithNotUuid` 都以 `getType()==3` 为关键条件；该机型现场 `DevType = 3`（见 `bt_config.conf.txt`），dumpsys 标记为 `[DUAL]`。Android 原生常量 3=UNKNOWN、2=DUAL；ColorOS 下类型码语义是否被改写，需对照 framework 与日志确认。
6. **LEA 组自动连接**：Java 侧 `setLeAudioGroupEnabled` 与 `GattAutoConnectManager` 的关系、`LeAudioAutoconnect` 持久化键如何回写组策略，跨层链路未打通。
7. **省电/多设备占用阻断**：`mIsPowerSaveMode`、`mEarbudsMultiConnStatusMap` 的置位来源（广播/回调）在本 jar 内只看到消费侧，写入侧需到对应 Callback/Handler 核实。

### 4.3 复现分析所用产物

- 反汇编中间产物（smali、签名清单、字符串/异常扫描脚本）保留在 agent 工作区 `work/out/`，未放入交付目录；本次分析在本目录仅新增本报告 `findings_java_ext.md`，输入 jar/apk/conf 均未改动。

---

## 附录 A `OplusLeAudioRemoteDevice` 字段与方法签名全量清单

类：`Lcom/oplus/bluetooth/leaudio/OplusLeAudioRemoteDevice;`，实现 `IOplusLeAudioRemoteDevice`，父类 `java.lang.Object`。

### A.1 字段

| 字段 | 类型 | 说明 |
|---|---|---|
| `TAG` | String | 日志标签 |
| `CSIP_GROUP_DEVICE` | String | CSIP 广播 extras 键 |
| `CSIP_GROUP_ORIGIN_DEVICE` | String | CSIP 广播 extras 键 |
| `CSIP_ROLE_MASTER` | int | CSIP 角色：主 |
| `CSIP_ROLE_SLAVE` | int | CSIP 角色：从 |
| `CSIP_ROLE_STATUS` | String | CSIP 角色状态 extras 键 |
| `CSIP_STATUS_MODE` | String | CSIP 模式 extras 键 |
| `FAKE_HFP_BRDCAST` | String | HFP 广播相关常量 |
| `OPLUS_ACTION_CHANGE_LEA_CONN_STATE` | String | LEA 连接状态广播动作 |
| `OPLUS_ACTION_CHANGE_LEA_MODE` | String | LEA 模式变更广播动作 |
| `OPLUS_ACTION_GET_LEA_MODE_INFO` | String | 查询 LEA 模式广播动作 |
| `OPLUS_ACTION_PUT_LEA_MODE_INFO` | String | 写入 LEA 模式广播动作 |
| `sInstance` | `OplusLeAudioRemoteDevice` | 单例实例（静态） |
| `mAdapterService` | `AdapterService` | 适配服务引用 |
| `mContext` | Context | 上下文 |
| `mCsipMemberToGroupId` | `Map` | CSIP 成员地址 → groupId 缓存 |
| `mIsBrToLea` | boolean | BR→LEA 切换方向标记 |
| `mIsLeaToBr` | boolean | LEA→BR 切换方向标记 |
| `mReceiver` | `BroadcastReceiver` | 广播接收器 |

### A.2 构造方法与方法签名

| 方法签名 | 职责 |
|---|---|
| `<init>(Landroid/content/Context;)V` | 构造方法；初始化 CSIP Map、接收器等 |
| `getInstance(Landroid/content/Context;)Lcom/oplus/bluetooth/leaudio/OplusLeAudioRemoteDevice;` | 获取单例 |
| `isBrEdrConnectedOrConnecting(Landroid/bluetooth/BluetoothDevice;)Z` | BR/EDR 是否已连或连接中 |
| `handleOplusDevicePropertyChangedUuids([Landroid/os/ParcelUuid; Landroid/bluetooth/BluetoothDevice;)[Landroid/os/ParcelUuid;` | UUID 变更处理（NASE 风险点，见 2.1） |
| `haveConnectedLeaDevice(Landroid/bluetooth/BluetoothDevice;)Z` | 是否存在已连接 LEA 设备 |
| `onA2dpConnectionStateChanged(Landroid/content/Intent;)V` | A2DP 连接状态变更回调 |
| `onLeAudioChangLeaConnectionState(Landroid/content/Intent;)V` | LEA 连接状态变更广播回调 |
| `onLeAudioChangeLeaMode(Landroid/content/Intent;)V` | LEA 模式变更广播回调 |
| `onLeAudioConnectionStateChanged(Landroid/content/Intent;)V` | LEA 连接状态广播回调 |
| `onLeAudioGetLeaMode(Landroid/content/Intent;)V` | LEA 模式查询广播回调 |
| `oplusSetLeAudioDeviceCsipInfo(Landroid/content/Intent; Landroid/bluetooth/BluetoothDevice;)V` | 写入 CSIP 信息 |
| `oplusSetLeAudioDeviceCsipInfoBasedByCache(Landroid/content/Intent; Landroid/bluetooth/BluetoothDevice;)V` | 基于缓存写入 CSIP 信息 |
| `oplusSavedCsipInfoWhenFirstBond(Landroid/bluetooth/BluetoothDevice; I)V` | 首次绑定时缓存 CSIP 信息 |
| `oplusClearCsipInfoWhenRemoveBond(Landroid/bluetooth/BluetoothDevice;)V` | 解绑时清理 CSIP 信息 |
| `oplusSendUuidIntent(Landroid/bluetooth/BluetoothDevice; [Landroid/os/ParcelUuid;)V` | 发送 UUID 变更广播 |
| `handleOplusDevicePropertyChangedUuids` 配套 lambda：`lambda$oplusSendUuidIntent$0(BluetoothDevice, Intent)V`、`$r8$lambda$...(OplusLeAudioRemoteDevice, BluetoothDevice, Intent)V` | 广播投递 lambda |
| `addOplusLeaBroadcastFilter()V` | 注册广播过滤器 |
| `oplusHandleLeaBroadcastIntent(Landroid/content/Intent; Landroid/bluetooth/BluetoothDevice; I I)V` | 处理 LEA 广播 Intent |
| `oplusNoNeedSendBroadCastForVoip(I I Landroid/bluetooth/BluetoothDevice;)Z` | VoIP 场景是否免发广播 |
| `oplusShouldNotifySetMemberAvailable(Landroid/bluetooth/BluetoothDevice; I)Z` | 是否通知组内成员可用 |
| `oplusTriggerRemoveBondWithNotUuid(Landroid/bluetooth/BluetoothDevice; I I)V` | 异常 BR SDP 触发整组解绑 |
