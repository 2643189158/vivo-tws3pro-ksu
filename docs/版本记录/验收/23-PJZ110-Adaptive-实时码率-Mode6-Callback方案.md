# PJZ110 aptX Adaptive 实时码率读取：libdiag mode 6 回调方案

> 日期：2026-12-17  
> 设备：PJZ110（一加 13），Android 17，KernelSU root  
> 场景：aptX Adaptive，44.1 kHz / 24 bit / STEREO，A2DP 硬件卸载开启，当前状态 L5 Lossless  
> 目的：绕过 `diag_mdlog` / qmdl 的 140 KiB 池缓冲，把手机侧码率读取延迟压到 0.1 秒量级

---

## 0. 最终结论

**不要再用 `diag_mdlog` 写 qmdl 再读文件；直接在手机侧进程内使用 libdiag 的 logging mode 6（callback 模式）接收 diag 日志帧。**

核心链路：

```text
ADSP aptX Adaptive 日志
  → libdiag read 线程 read(/dev/diag)
  → log_to_device(mode=6)
  → 进程内回调 cb(buf, len, arg)  // 不经过 mdlog pools，不落盘
  → 回调内直接解析 Packet-/HQ State-/Size-/Channels-/Interval-/Split-TX-
  → 计算 kbps，写入共享内存 / socket / 回调接口
```

实测效果：

| 方案 | 延迟/刷新 | 说明 |
|---|---:|---|
| `diag_mdlog` mode 2 + qmdl | 约 **0.55–0.70 秒/块** | 每 140 KiB 才写一次文件，`-t 0` 约 0.43–0.56 秒 |
| **libdiag mode 6 callback（peripheral=4）** | **典型约 40–55 ms/批，最坏约 0.10–0.11 秒；更新频率约 66.6 次/秒；首个回调约 2–4 ms** | 无池缓冲、无磁盘 I/O，推荐方案 |

注意：mode 6 已经把手机侧 libdiag 路径压到底；剩余约 40–100 ms 的批量间隔来自 ADSP/diag 底层按约 14–16 KB 成批上报，不是 mdlog 池造成的。手机侧无法保证每次严格 `<100 ms`，但已达到 **0.1 秒量级**，比 mdlog 快约 10 倍。

---

## 1. 为什么 `diag_mdlog` 慢

对 `/vendor/lib64/libdiag.so` 分析确认：

- `diag_mdlog` 使用 `logging_mode=2`，走 `diag_synchronize_and_append()` / `diag_sync_fill_pkt_buffer()`。
- 双缓冲池每池每客户端上限 `0x23000` = **143,360 字节（140 KiB）**。
- 只有待追加数据 `>= 0x23000 - fill` 时才切池并通知 `WriteToDisk` 线程；否则只累加，不写盘。
- 实测 qmdl 每块约 143.2–143.4 KB，块间隔 0.55–0.70 秒；`-t 0` 也只能到 0.43–0.56 秒。
- `flush_buffer` 是信号/退出清理接口，不是“刷新半满池”，不能用来做周期 flush。

因此只要继续走 mode 2 / `diag_mdlog`，就无法突破这个缓冲阈值。

---

## 2. 最终可行方案：mode 6 callback

### 2.1 调用顺序

```text
1. Diag_LSM_Init(0)                 // 实测返回 1，成功路径不要按 0=成功判断
2. diag_register_callback(cb, 0)    // 返回 0
3. diag_vote_md_real_time(0)        // 返回 0；可选，实测对延迟无明显影响，建议保留以贴近 diag_mdlog 默认
4. diag_set_peripheral_mask(4)      // 实测返回 4；只订阅 ADSP 相关 peripheral
5. diag_set_device_mask(0)          // 返回 0
6. diag_switch_logging_proc(&cfg)   // cfg 见 2.2，返回 0 成功
7. diag_set_masks(0, audio_cfg_path)// 返回 0；下发 108 字节二进制 audio.cfg
```

执行前确保：

- 没有存活的 `diag_mdlog` / `diag_socket_log` 占用 diag session；
- 蓝牙音乐正在播放（`dumpsys bluetooth_manager` 中 `mIsPlaying: true`），否则没有音频包日志；
- `audio.cfg` 必须是正确的 **108 字节二进制 HDLC mask 文件**（见第 7 节）。

### 2.2 `diag_switch_logging_proc` 结构体布局（24 字节）

必须显式按以下布局填，尤其是 `+0x14`：

| 偏移 | 类型 | 值 | 说明 |
|---:|---|---:|---|
| `+0x00` | int32 | `6` | logging mode = callback 模式 |
| `+0x04` | int32 | `4` | peripheral mask，只收 ADSP；可避免大量无关 25 字节帧 |
| `+0x08` | int32 | `0` | 保留/0 |
| `+0x0c` | int16 | `1` | 来自 diag_mdlog / diag_switch_logging 的固定字段 |
| `+0x0e` | uint8 | `0` | 固定 0 |
| `+0x0f` | uint8 | `0` | 对齐填充 |
| `+0x10` | int32 | `-22` (`0xffffffea`) | 固定字段 |
| `+0x14` | int32 | **`1`** | **关键：写 0 会返回 -22（EINVAL）** |

实测：

- 上述配置 `diag_switch_logging_proc(&cfg)` 返回 `0`，成功。
- 简化 API `diag_switch_logging(6, NULL)` 也能成功，但它使用的 peripheral mask 为 17，会额外收到大量约 4.9k 条/秒的 25 字节无关帧；不推荐。
- 只调用 `diag_register_callback(cb, 0)` 即可收到 ADSP 音频日志；`diag_has_remote_device()` 实测返回 mask=0，不需要额外调用 `diag_register_remote_callback()`。

### 2.3 回调数据格式与解析

回调签名（libdiag 实际调用约定）：

```c
void cb(uint8_t *buf, int len, void *arg);
```

每个音频包日志会作为一个完整的独立帧进入回调，内容是 ASCII 文本，例如：

```text
Packet- #17224
HQ State- STATE_ENCLEVEL_5_LOSSLESS
Size- 960
Channels- 2
Interval- 15.0
Split-TX- 1
```

解析规则：

- 先检查 `Split-TX- ` 字段值是否为 `1`；
- 检查 `Channels- ` 是否为 `2`；
- 解析 `HQ State- STATE_ENCLEVEL_<N>...`，N 为 1–5（`STATE_ENCLEVEL_` 后面的数字位置是匹配串起始偏移 +15）；
- 解析 `Size- `、`Interval- `（按 0.1 ms 精度保存）；
- 码率公式：

\[
\text{kbps} = \frac{\text{Size} \times \text{Channels} \times 8}{\text{Interval(ms)}}
\]

实操中用十分之一毫秒计算避免浮点：

\[
\text{kbps} = \frac{\text{Size} \times \text{Channels} \times 8 \times 10}{\text{IntervalTenths}}
\]

举例：`Size=960, Channels=2, Interval=15.0 ms` → `960*2*8/15 = 1024 kbps`。

状态机已有档位/过渡态（供上层解释）：

- `STATE_ENCLEVEL_1/2/3/4/5_HQ`
- `STATE_ENCLEVEL_5_LOSSLESS`
- `4_UP1/2/3`、`5_SETTLE1/2/3`、`5_DOWN1/2/3` 等过渡态
- 若接口做滑动窗口均值（200 ms / 500 ms / 1 s），在 L5→L4 或 L4→L3 切换瞬间会看到两档之间的过渡数值；稳定后回到档位固定值
- L3：760×2×8/36 ms = 337.8 kbps；L4：760×2×8/28 ms = 434.3 kbps；L5 Lossless：960×2×8/15 ms = 1024 kbps

### 2.4 C 核心原型代码

以下逻辑已在本机用 zig 交叉编译并在手机上实测通过（完整原型源码在 `%TEMP%\twsdiag_rt.c`，手机端二进制 `/data/local/tmp/twsdiag_rt`）：

```c
#include <stdint.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

extern int Diag_LSM_Init(void *);
extern void Diag_LSM_DeInit(void);
extern int diag_register_callback(void *cb, void *arg);
extern int diag_vote_md_real_time(int vote);
extern int diag_set_peripheral_mask(int mask);
extern int diag_set_device_mask(int mask);
extern int diag_switch_logging_proc(void *cfg);
extern int diag_set_masks(int proc, const char *path);

typedef struct {
    int32_t state;       // ENCLEVEL 1..5
    int32_t kbps;
    int32_t size;
    int32_t channels;
    int32_t interval_tenth;
    int32_t packet_no;
    uint64_t ts_us;
} RateInfo;

static volatile RateInfo g_latest;

static int findp(const uint8_t *b, int n, const char *s) {
    int sl = (int)strlen(s);
    for (int i = 0; i + sl <= n; i++)
        if (!memcmp(b + i, s, (size_t)sl)) return i;
    return -1;
}

static int numafter(const uint8_t *b, int n, const char *key) {
    int p = findp(b, n, key);
    if (p < 0) return -1;
    p += (int)strlen(key);
    int v = 0;
    while (p < n && b[p] >= '0' && b[p] <= '9') {
        v = v * 10 + (b[p] - '0');
        p++;
    }
    return v;
}

static int tenthsafter(const uint8_t *b, int n, const char *key) {
    int p = findp(b, n, key);
    if (p < 0) return -1;
    p += (int)strlen(key);
    int v = 0;
    while (p < n && b[p] >= '0' && b[p] <= '9') {
        v = v * 10 + (b[p] - '0');
        p++;
    }
    if (p + 1 < n && b[p] == '.' && b[p + 1] >= '0' && b[p + 1] <= '9')
        v = v * 10 + (b[p + 1] - '0');
    return v;
}

static uint64_t now_us(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000ULL + (uint64_t)ts.tv_nsec / 1000ULL;
}

static void rate_cb(uint8_t *buf, int len, void *arg) {
    (void)arg;
    if (findp(buf, len, "Split-TX-") < 0) return;
    if (numafter(buf, len, "Split-TX- ") != 1) return;

    int ch = numafter(buf, len, "Channels- ");
    int sz = numafter(buf, len, "Size- ");
    int it = tenthsafter(buf, len, "Interval- ");
    if (ch != 2 || sz <= 0 || it <= 0) return;

    int state = 0;
    int p = findp(buf, len, "STATE_ENCLEVEL_");
    if (p >= 0 && p + 15 < len && buf[p + 15] >= '1' && buf[p + 15] <= '5')
        state = buf[p + 15] - '0';

    RateInfo r;
    r.state = state;
    r.size = sz;
    r.channels = ch;
    r.interval_tenth = it;
    r.kbps = (sz * ch * 8 * 10) / it;
    r.packet_no = numafter(buf, len, "Packet- #");
    r.ts_us = now_us();

    // 生产实现：这里写入共享内存 / 无锁环形队列 / 原子变量，不要在回调里写文件或阻塞
    g_latest = r;
}

int rate_init(const char *audio_cfg_path) {
    if (Diag_LSM_Init(0) < 0) return -1;
    if (diag_register_callback((void *)rate_cb, 0) != 0) return -2;
    diag_vote_md_real_time(0);
    diag_set_peripheral_mask(4);
    diag_set_device_mask(0);

    struct {
        int32_t mode;
        int32_t periph;
        int32_t pad8;
        int16_t f0c;
        uint8_t f0e;
        uint8_t pad_f;
        int32_t f10;
        int32_t f14;
    } __attribute__((packed)) cfg;

    memset(&cfg, 0, sizeof(cfg));
    cfg.mode = 6;
    cfg.periph = 4;
    cfg.f0c = 1;
    cfg.f10 = -22;
    cfg.f14 = 1;

    if (diag_switch_logging_proc(&cfg) != 0) return -3;
    if (diag_set_masks(0, audio_cfg_path) != 0) return -4;
    return 0;
}
```

> 说明：原型为了在无 NDK 环境下用 `zig cc -target aarch64-linux-musl -nostdlib` 编译，使用了自定义 `_start` 和手工 libc 声明；正式 Android 模块用 NDK / CMake 正常编译即可，不需要 `_start`。如果要直接跑原型，运行时必须设置：
> ```sh
> LD_LIBRARY_PATH=/system/lib64:/vendor/lib64
> ```
> `/system/lib64` 必须在 `/vendor/lib64` 前面，否则 `/system/lib64/liblog.so` 会因加载旧版 `/vendor/lib64/libc++.so` 而缺少符号。

---

## 3. 实测数据

### 3.1 mode 6 callback（peripheral=4，推荐配置）

4 秒连续测试：

- 回调次数：**12,105 次**
- 解析出有效音频包块：**265 个**（约 **66.6 个/秒**，与 15 ms 音频包周期一致）
- 相邻音频包块平均间隔：**15.07 ms**
- 音频包块最大间隔：**104.9 ms**
- 首个音频包块解析完成时间：**21.4 ms**（不同运行约 21–57 ms）
- 首个回调到达时间：约 **2.4–4.1 ms**
- 最后一次解析结果：`state=5`（`STATE_ENCLEVEL_5_LOSSLESS`），**1024 kbps**
- 回调侧数据率：约 300 KB/s（peripheral=4 时已去掉 25 字节无关帧）

补充：不加显式 peripheral=4、使用 `diag_switch_logging(6, NULL)` 时：

- 数据率约 400–430 KB/s
- 每秒多出约 4,900 条 25 字节无关帧
- 最大包间隔可到约 110 ms
- 功能可用，但不如 peripheral=4 干净

### 3.2 与 mdlog 对比

| 指标 | `diag_mdlog` mode 2 | mode 6 callback periph=4 |
|---|---:|---:|
| 输出路径 | qmdl 文件 | 进程内回调 |
| 缓冲阈值 | 140 KiB 双缓冲池 | 无 mdlog 池 |
| 数据可见延迟 | 0.55–0.70 s/块 | 典型约 40–55 ms/批；最坏约 0.10–0.11 s |
| 首个数据 | 首文件约 0.15–0.3 s（且不完整） | 回调 2–4 ms；首个完整包块约 21–57 ms |
| 码率更新率 | 按块，约 1–2 次/秒 | 约 66.6 次/秒（每个 15 ms 音频包） |
| 是否写盘 | 是 | 否 |

**结论：平均约 50 ms、最坏约 0.10–0.11 秒，已到 0.1 秒量级。**

---

## 4. 已尝试的优化与结论

| 尝试 | 结果 | 结论 |
|---|---|---|
| `diag_vote_md_real_time(0)` 或 `(1)` | 均返回 0，批次延迟基本不变 | 可选调用，不是瓶颈 |
| `diag_configure_peripheral_buffering_tx_mode(2, 0, 0xf, 0x55)`（switch 后调用） | 返回 1（成功），延迟无改善 | streaming mode 本来就是当前默认行为 |
| 同上，mode=1（threshold） | 最大包间隔反而到约 145 ms | 不要用 threshold mode |
| `diag_peripheral_buffering_drain_immediate` 每 5 ms 调用 | 回调/音频包数量下降，间隔反而变差 | 不要用，干扰正常日志上报 |
| peripheral=4 vs 17 | periph=4 去掉大量无关 25 字节帧，约 300 KB/s；延迟相当或略干净 | **推荐 peripheral=4** |
| `diag_socket_log`（mode 5） | mdlog 存活时切 mode 5 返回 -22；kill mdlog 后能建连但收不到数据 | 已放弃，mode 6 更直接 |

---

## 5. 给 GPT 的实现建议

如果要把它做成一个正式接口/模块，推荐架构：

1. **独立 root 进程或 KSU 模块内 daemon**：
   - 负责 `Diag_LSM_Init`、注册回调、切换 mode 6、下发 `audio.cfg`；
   - 进程启动后不要重复 `Diag_LSM_Init`，退出时调用 `Diag_LSM_DeInit()`；
   - 避免与 `diag_mdlog` / `diag_socket_log` 同时运行。

2. **共享内存 / 无锁结构暴露最新值**：
   - 结构至少包含：`state`、`kbps`、`size`、`channels`、`interval_tenth`、`packet_no`、`timestamp_us`、`valid`；
   - 回调只做解析和写入，**绝不能在回调里写文件、打日志、阻塞**；
   - 写入时可用双缓冲/序号（seqlock）或原子发布，读取方零等待读取。

3. **外部读取接口**：
   - 小 OSP/daemon 可通过 Unix socket / Binder / 文件节点 / 共享内存给上层 UI、自动化脚本读取；
   - 读取本身是微秒级，不需要再加轮询文件逻辑。

4. **生命周期与保护**：
   - 音频未播放时没有新日志，接口应保留最后一次有效值并标记 stale（例如超过 300 ms 无新包标记无数据）；
   - 检测 `mIsPlaying` 变化或蓝牙断开时，可保持 diag 会话或按需重新下发 mask；
   - 出错时检查 `diag_switch_logging_proc` 返回值，`-22` 优先排查 `+0x14` 是否为 1；
   - 不要使用 160 字符版 `audio.cfg`，必须用 108 字节版。

5. **性能边界**：
   - 手机侧已经绕开 mdlog 池，无法从 libdiag 再削减 ADSP 批量上报的 40–100 ms 批次；
   - 如果产品要求严格每次 `<100 ms`，需要 ADSP 侧调整日志 flush/批量大小，属于固件/DSP 层，当前手机侧接口不再有优化空间。

---

## 6. 复现材料

- 本地完整原型源码：`%TEMP%\twsdiag_rt.c`
- 原型二进制：`/data/local/tmp/twsdiag_rt`
- 手机侧测试 mask 文件：`/data/local/tmp/twsopt/audio.cfg`（108 字节）
- 静态分析脚本：`%TEMP%\diag_analysis.py`
- libdiag：`/vendor/lib64/libdiag.so`
- 现有项目脚本：`outputs/PJZ110-ADSP.py`、`outputs/PJZ110-Adaptive-R3.md`

正确的 108 字节 `audio.cfg` base64：

```text
fV0ENCFLIQAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAHwAAAB8AAAAfAAAAlTB+
```

真机运行原型：

```sh
adb push twsdiag_rt /data/local/tmp/twsdiag_rt
adb shell su -c 'chmod 755 /data/local/tmp/twsdiag_rt; \
  LD_LIBRARY_PATH=/system/lib64:/vendor/lib64 \
  /data/local/tmp/twsdiag_rt /data/local/tmp/twsopt/audio.cfg 4000'
```

测试结束后确认无残留进程：

```sh
adb shell su -c 'pidof diag_mdlog; pidof diag_socket_log; pidof twsdiag_rt'
```

---

## 7. 可直接给 GPT 的任务摘要

> 目标：在 PJZ110（一加 13，Android 17，root）上实现 aptX Adaptive 实时码率读取接口。  
> 不要使用 `diag_mdlog`/qmdl。请在 root 进程内链接 `/vendor/lib64/libdiag.so`，调用 `Diag_LSM_Init(0)` → `diag_register_callback(cb,0)` → `diag_vote_md_real_time(0)` → `diag_set_peripheral_mask(4)` → `diag_set_device_mask(0)` → `diag_switch_logging_proc`（24 字节结构：`mode=6, periph=4, +0x0c int16=1, +0x10 int32=-22, +0x14 int32=1`）→ `diag_set_masks(0, audio_cfg路径)`。回调中解析 `Layout`（实际文本字段：`Packet- #`、`HQ State- STATE_ENCLEVEL_x...`、`Size-`、`Channels-`、`Interval-`、`Split-TX- 1`），按 `kbps = Size*Channels*8/Interval_ms` 计算，将最新状态写入共享内存/无锁结构供外部读取。实测平均约 50 ms、最坏约 0.10–0.11 秒更新，约 66.6 次/秒；回调内不要阻塞或写盘。`audio.cfg` 用 108 字节版本（见上）。