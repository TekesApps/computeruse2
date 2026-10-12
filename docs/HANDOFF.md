# Computer Use 2（CU2）USB 方案 Handoff

更新日期：2026-09-18

## 1. 目标与已确定的方向

使用 **微雪 Waveshare RP2040-Zero 无排针版**，配一根**支持数据传输的 USB-C 对 USB-C 线**，实现 Agent 通过 USB 控制同一台 Mac 的键盘与鼠标。

Agent 运行在目标 Mac 上：它观察屏幕、理解任务、决定动作；开发板只接收明确动作指令，转换成标准 USB HID 键盘/鼠标报告，并通过同一条 USB 连接发回 Mac。

这是本项目所称的 **Computer Use 2 / CU2**。当前优先跑通 USB 输入链路，Agent、中文流程和截图集成后续再细化。不要把历史讨论中的双机、蓝牙或中心协调服务作为本阶段必要组件。

## 2. 硬件

- Waveshare RP2040-Zero 无排针版 × 1。
- 支持数据传输的 USB-C 对 USB-C 线 × 1；仅充电线不可用。
- 一台目标 Mac，运行控制程序并连接上述开发板。

不需要焊排针，不需要额外按键电路、外接电源、第二台电脑或无线模块。普通 USB 转串口板不能替代这个可编程原生 USB 开发板。

官方页面：
- 国内商城：https://www.waveshare.net/shop/RP2040-Zero.htm
- 国际商城：https://www.waveshare.com/product/rp2040-zero.htm
- 开发资料：https://www.waveshare.com/wiki/RP2040-Zero

型号确认后按厂商文档选择对应板级配置；不要误用 RP2040-PiZero。本文不代表当前库存、价格或硬件已到货。

## 3. 架构

```text
同一台目标 Mac
┌────────────────────────────────────────────────────┐
│ Agent / CU2 控制程序                                 │
│   ├─ 截图：观察界面，确认焦点与结果                    │
│   ├─ 剪贴板 API：准备完整 Unicode 文本                 │
│   └─ USB CDC 串口：发送明确动作指令                    │
│                │                                    │
│                │ 同一根 USB 数据线                   │
│                ▼                                    │
│       RP2040-Zero 固件                               │
│       CDC 收指令 → 校验/排队 → USB HID 键鼠报告         │
│                │                                    │
│                ▼                                    │
│       macOS 输入系统 → 当前目标 App                   │
└────────────────────────────────────────────────────┘
```

固件将板子枚举为 USB 复合设备：CDC ACM 串口 + HID 键盘 + HID 鼠标。CDC 与 HID 是同一台 USB 设备的不同接口；不需要两根 USB 线，也不需要开发板充当 USB Host。

## 4. 新项目位置、复用范围与已取得证据

**USB 方案唯一项目根目录：`/Users/frankqin/dev/computeruse2`。**

本文是主交接文档，位于新项目的 `docs/HANDOFF.md`。以后 USB 方案全部源码、固件、协议、脚本、测试、文档和输出均放在新项目内，不再往旧蓝牙项目中添加 USB 功能。

### 已提取到新项目，可直接复用

| 文件 | 能复用什么 | 边界 |
|---|---|---|
| `Sources/HIDKeyboard/KeyboardReport.swift` | US 布局英文/数字/标点映射、Shift、8 字节报告、按下后释放 | 不含串口、USB 传输、CJK 或独立快捷键 API |
| 同文件的 `reportMap` | 键盘报告布局参考 | 声明 Report ID 1；USB 固件必须和自己的描述符及 TinyUSB API 对齐，不可直接当 USB 包发送 |
| `Tests/HIDKeyboardTests/KeyboardReportTests.swift` | 3 个编码回归测试 | 不证明设备枚举、USB 发送或 App 实际结果 |

采用独立复制而非符号链接：新项目不依赖旧目录，可单独 `swift test`。旧副本保留，避免破坏已验证的蓝牙实验。

### 可参考，但不能原样接入

- 旧 `main.swift` 的 AppKit 窗口、文字框、按钮、诊断日志布局可参考；它直接依赖 BluetoothKeyboard，需要在新项目重建或解耦后才能用于 USB。当前没有把它当作可运行的 USB UI 搬过来。
- 旧构建脚本可参考打包与签名方式，但应用名、可执行文件、bundle ID、路径需改为 CU2；蓝牙用途声明不能沿用为 USB 必需权限。
- 旧发送队列的节奏、按键释放和背压思路可参考；CDC 回执和 USB 完成回调需重新实现。

### 不迁移、不作为 USB 依赖

- `BluetoothKeyboard.swift`：CoreBluetooth、GATT 服务、广播、配对、订阅及 BLE 回调。
- 蓝牙专用 Info.plist 权限、旧 Agent Keyboard.app、旧蓝牙运行日志。
- 本阶段不需要第二台控制 Mac、蓝牙或中心协调服务。

### 待开发

RP2040 固件、CDC+HID 复合描述符、串口通信、命令/回执协议、快捷键与鼠标、USB 测试 GUI、Agent 接口及截图集成。

### 旧蓝牙工程与历史证据

旧蓝牙工程目录（仅历史参考）：
`/Users/frankqin/Documents/Codex/2026-09-16/you`

现有工程为 Swift Package，产品名 `AgentKeyboard`，原生窗口使用 AppKit，蓝牙使用 CoreBluetooth：

- `Package.swift`：Swift Package 配置。
- `Sources/HIDKeyboard/KeyboardReport.swift`：英文/数字/标点的 HID 报告编码与键盘描述符。
- `Sources/AgentKeyboard/BluetoothKeyboard.swift`：BLE HID 服务、发送队列与状态。
- `Sources/AgentKeyboard/main.swift`：原生测试窗口。
- `Tests/HIDKeyboardTests/KeyboardReportTests.swift`：键盘编码测试。
- `scripts/build-app.sh`：Release 构建、打包、ad-hoc 签名。
- `outputs/Agent Keyboard.app`：历史构建产物，继续使用前应重新核验。

2026-09-16 的历史证据：
- Swift Debug/Release 编译通过，3 个 XCTest 测试通过。
- BLE 广播改用短 UUID `1812` 后，用户明确反馈 **iPhone 收到了文字**。
- iPhone 显示的是 Mac 的名称，而非 `Agent Keyboard`。
- 只证明蓝牙键盘实际输入链路成功；没有证明 USB、鼠标、CJK 输入或完整 Agent 工作流可用。

USB 固件、USB 控制端与 Agent 工具接口尚未在本任务中实现。不要把蓝牙原型写成 USB 已完成。继续开发前先检查新项目当前文件、是否存在 Git 仓库及已有修改；旧蓝牙工程保留原位。

## 5. 开发技术与目录建议

板端：**C/C++ + Raspberry Pi Pico SDK + TinyUSB**。
Mac 端：**Swift**，在 computeruse2 新项目中增加 USB 通信与测试入口。

新项目中的目录安排（除已提取编码库外，其余为后续实现位置）：

```text
firmware/cu2-rp2040/       板级配置、USB 描述符、协议解析、动作执行
Sources/CU2Protocol/      消息模型与编码、错误类型
Sources/CU2Transport/     串口发现、连接、收发、超时与断线处理
docs/cu2-protocol.md      两端共同遵循的协议
```

优先从 TinyUSB 的 HID composite 示例起步，加入 CDC 接口。不要把含大容量存储等其他接口的示例原样作为最终设备配置。

参考：
- https://docs.tinyusb.org/en/latest/examples/device/hid_composite.html
- https://www.raspberrypi.com/documentation/pico-sdk/runtime.html

注意：使用自定义 TinyUSB device 配置时，CDC 应由同一套 USB 描述符与任务循环管理，避免与 SDK 默认 USB stdio 重复管理 USB 栈。锁定 SDK/TinyUSB 版本，记录可复现构建命令。

## 6. 最小指令协议（提案，实施时定稿）

第一版可以采用换行分隔的 UTF-8 JSON，每条指令有唯一 ID 和协议版本。设置消息长度、队列长度和动作持续时间上限，正确处理串口分包/合包与非法输入。

```json
{"v":1,"id":"1","op":"ping"}
{"v":1,"id":"2","op":"key","key":"ENTER"}
{"v":1,"id":"3","op":"hotkey","modifiers":["GUI"],"key":"V"}
{"v":1,"id":"4","op":"mouse_move","dx":20,"dy":-10}
{"v":1,"id":"5","op":"mouse_click","button":"left"}
{"v":1,"id":"6","op":"mouse_scroll","dy":-1}
{"v":1,"id":"7","op":"release_all"}
```

`GUI` 对应 Mac 的 Command 键。回执必须带相同 ID，并区分：
- `accepted`：指令已校验并入队。
- `completed`：动作序列及释放报告已完成 USB 传输；具体完成判定需在协议中定义。
- `error`：含可处理的错误码。

`completed` **不表示 App 已执行成功，更不表示消息已发送成功**。上层需单独观察结果。

基本要求：
- 快捷键、单键和点击都完整执行按下/松开。
- 一次只执行一个动作序列，避免修饰键与其他命令交错。
- 不因重连自动重放动作；超时后结果不明确的点击/回车不得盲目重试。
- 本次连接中记录近期命令 ID，避免相同 ID 被重复执行；重启后的保证边界写清楚。
- 异常或取消时清队列并释放按键、鼠标按钮；启动后默认空闲，不自动打字。
- 串口断开、USB 挂起和复位后的清理需实测；不要仅依赖桌面程序正常退出。
- 鼠标第一版采用相对位移，位移数值不能直接当作屏幕像素。大位移需拆分到报告允许范围。
- 明确 HID Report ID 在 TinyUSB API 与负载中的位置，不能直接照搬 BLE 发送封装。

## 7. 最小开发顺序与验收

### A. 枚举与通信

构建可烧录 UF2。按住 BOOT 接入 Mac，按厂商说明进入下载模式，在 Finder 复制 UF2；正常重启后枚举 CDC 与 HID。

验收：Mac 能识别接口；控制程序发现板子并通过 `ping` 收到带协议/固件版本的回执。设备发现按稳定身份选择，不能只选第一个 `/dev/cu.*`。只连接已确认属于 CU2 的板子。

### B. 键盘

在空白文本编辑器中验证英文、连续重复字符、大小写、Enter 换行、Command+V。

验收：实际文本符合预期，没有重复字符、漏字或卡住的修饰键；断线重连不会重放输入。

### C. 鼠标

增加上下左右移动、左键点击和滚轮的显式测试入口。

验收：实际指针按预期移动，可以点中无害测试控件并滚动；释放与取消正常。先不实现绝对坐标自动定位。

### D. 文本流程与 Agent 集成

USB 基本链路通过后再集成。目标 Mac 通过 `NSPasteboard` 写入中文，再通过 USB 板子发送 Command+V。截图确认输入框和文本后，才执行目标 App 对应的发送动作。

Enter 是否发送取决于 App 设置；部分 App 使用 Command+Enter 或其他组合，不应硬编码为通用发送。

最终验收需将“单元测试通过”“固件构建通过”“设备枚举”“真实键鼠输入”“App 结果确认”分别记录；无板子时只能完成软件与构建层验证。

## 8. 中文与权限边界

标准键盘报告传递按键，具体字符受目标端输入法和布局影响；不要直接把任意 CJK 字符转换成普通 HID 字符串发送。

一种后续集成方式：

```swift
let pasteboard = NSPasteboard.general
pasteboard.clearContents()
let success = pasteboard.setString(text, forType: .string)
```

写剪贴板成功后发送 Command+V；不需要模拟 Command+C。若复制的是 App 中已选中的现有文字，Command+C 本身也可由 USB 板子执行。

Agent 在目标 Mac 上截图需相应屏幕录制权限；若未来使用辅助功能 API 读取界面，也需对应权限。USB 输入链路不等于自动获得截图或界面读取权限。

## 9. 分发架构与 MCP 安装流程（2026-09-18 决定，§7 D 阶段实现）

### 9.1 两个分发物，一个交付物

板子只承载固件，Mac 上的 `cu2-mcp` 是纯软件；两者只靠串口协议（`ping` 回执中的 `proto` / `fw`）耦合，不靠分发耦合。最终交付物只有一个：**cu2-mcp（内嵌 UF2 + README）**，板子是通用配件，可买裸板。

| | 板子固件 | cu2-mcp（Mac 可执行文件 / .app） |
|---|---|---|
| 内容 | 协议解析、HID 报告 | 串口发现、协议编码、剪贴板粘贴、截图、光标定位、MCP 工具、刷写助手 |
| 更新频率 | 极低，协议稳定后基本不动 | 高：工具、工作流、Agent 侧改进 |
| 分发 | 内嵌在 cu2-mcp 里，按需刷写 | GitHub release / brew / 源码 `swift build -c release` |
| 兼容性 | `ping` 回 `proto`、`fw` | 启动时 `ping`，`proto` 不符则拒绝，`fw` 比内嵌旧则提示刷写 |
| 权限 | 无（USB HID 输入零权限，这是用板子而非 CGEvent 的意义） | 截图需屏幕录制权限；读光标位置不需要 |

### 9.2 板子插入后的实际行为

- **正常插入**：枚举为 CDC 串口 + HID 键鼠，无磁盘、Finder 不弹窗、无任何 UI。用户看不到东西是正确的。
- **按住 BOOT 插入**：U 盘模式，出现 `RPI-RP2` 卷，Finder 打开。仅用于刷写。
- cu2-mcp 提供 `flash` 工具/子命令：检测 `/Volumes/RPI-RP2` → 拷入内嵌 UF2 → 等待重新枚举 → `ping` 确认版本。

### 9.3 MCP 启动与连接

cu2-mcp 是 stdio MCP 服务器，由客户端（Claude Code / Claude Desktop）按配置在启动时拉起，**不需要用户手动启动，也不需要监听 USB 插入事件**。服务器在第一次调用工具时才发现并打开板子；板子不在时工具返回"未找到 CU2 设备"，进程不退出。

### 9.4 安装流程（README 的内容）

安装 = 注册一次 MCP。两条路径：

**A. 让 Agent 自己装（Claude Code）**：用户把 README 贴给 Agent 或 Agent 在项目里读到，Agent 执行：

```sh
cd ~/dev/computeruse2 && swift build -c release --product cu2-mcp
claude mcp add cu2 -- ~/dev/computeruse2/.build/release/cu2-mcp
```

用户在权限弹窗允许一次。**MCP 列表在会话启动时加载，注册后必须重启会话/客户端，当前会话里看不到新工具**——README 必须写明，否则 Agent 会误判安装失败。

**B. 手动装（Claude Desktop 等无 shell 的客户端）**：用户把同样的命令路径写进 `claude_desktop_config.json` 后重启。

README 只写可执行的命令和路径，不写原理。注册完成后 README 使命结束；之后 Agent 靠工具描述工作，不需要每次贴。

### 9.5 Agent 使用时的分工

MCP 只给"手"，Agent 还需要"眼睛"和"定位"：

- **观察**：cu2-mcp 自带 `screenshot`（需屏幕录制权限），或复用客户端已有的 computer-use MCP 截图，CU2 只管输入。
- **定位**：当前鼠标是相对位移，Agent 从截图得到的坐标不能直接用。§7 D 实现时二选一：用 `CGEvent` 读当前光标位置算差值（无需权限），或推到角落归零后按比例移动。
- **中文**：`paste_text` 工具 = `NSPasteboard` 写入 + `hotkey GUI+V`，Agent 不自己拼。
- **工作流约束**（截图先确认焦点、发送键不硬编码 Enter、超时不重试点击）放在工具描述或 skill / CLAUDE.md 里，不放 README。

### 9.6 计划的 MCP 工具面

`cu2_status`（设备、固件、协议版本）、`cu2_flash`、`cu2_type`、`cu2_paste_text`、`cu2_key`、`cu2_hotkey`、`cu2_mouse_move`、`cu2_click`、`cu2_scroll`、`cu2_release_all`、`cu2_screenshot`（可选）。每个工具描述里写清 `completed` 不等于 App 已执行。

## 10. 2026-09-18 开发进度

已实现（代码层，无硬件证据）：

- `docs/cu2-protocol.md`：协议 v1 定稿（帧格式、指令、回执、错误码、执行语义、超时策略）。
- `firmware/cu2-rp2040/`：`main.c`（主循环/队列/取消/TinyUSB 回调）、`usb_descriptors.c`（CDC+HID 复合，VID `0xCAFE` PID `0x4005`，序列号 = Flash 唯一 ID）、`tusb_config.h`、`cu2_protocol.c`（JSON 解析/回执/行缓冲/重复 ID）、`cu2_keys.c`（键名表）、`cu2_actions.c`（指令 → HID 报告步骤与时序）、`host-test/test_protocol.c`。HID 采用单接口双 Report ID（TinyUSB hid_composite 方式），Report ID 由 `tud_hid_*_report()` 第一个参数传入，不放在负载里。
- `Sources/CU2Protocol`、`Sources/CU2Transport`、`Sources/cu2ctl`：见 README 表格。
- `scripts/test-firmware-host.sh`、`scripts/build-firmware.sh`（Pico SDK 锁定 `2.1.1`，自动 clone 到 `work/pico-sdk`；同时把 UF2 复制到 `Sources/CU2MCP/Resources/` 供 cu2-mcp 内嵌）。
- `Sources/CU2MCP`（`MCPServer.swift` 手写 JSON-RPC/stdio，`CU2Tools.swift` 工具集）+ `Sources/cu2-mcp`：按 §9.6 实现 13 个工具，多出 `cu2_mouse_position`、`cu2_mouse_move_to`（§9.5 定位方案选了"读 CGEvent 光标位置算差值"的闭环版，比例逐轮估计，未经硬件调参）。`cu2_flash` 从资源包读 UF2 → 写 `/Volumes/RPI-RP2` → 等卷消失 → 等 CDC 枚举 → ping。截图走 `screencapture` + CoreGraphics 缩放，回文本里给出图片坐标到屏幕坐标的换算系数。安装流程见 `docs/MCP-INSTALL.md`。

验证记录：
- Swift Debug 编译通过，25 个 XCTest 通过（含 MCP 服务器协议测试、无板子时工具干净报错、内嵌 UF2 魔数校验）。
- `cu2-mcp` release 二进制经 stdio 走通 initialize → tools/list → cu2_status（正确报未找到）→ cu2_mouse_position → cu2_screenshot（800 px 缩放，116 KB）。
- **cu2 MCP 已在本机 Claude Code 注册**（2026-09-18，用户级：`claude mcp add -s user cu2 -- ~/dev/computeruse2/.build/release/cu2-mcp`，写入 `~/.claude.json`），`claude mcp list` 显示 `✔ Connected`。注意二进制路径指向 `.build/release/`，改代码后需重新 `swift build -c release --product cu2-mcp`，MCP 进程在下次会话启动时才会用新二进制。新会话中调 `cu2_status` 可验证工具已加载。
- **新会话验证通过**（2026-09-18）：在 `~` 目录用 `claude -p "调用 cu2_status…" --allowedTools mcp__cu2__cu2_status` 起全新会话，工具被加载并返回"未找到 CU2 板子 / 串口列表：/dev/cu.Bluetooth-Incoming-Port, /dev/cu.debug-console"。证明用户级注册对任意目录生效、MCP 进程可被拉起、串口枚举工作；只差硬件。工具在 Claude Code 内的名字是 `mcp__cu2__cu2_*`。
- 固件协议/动作模块主机单测通过（clang `-Wall -Wextra -Werror` + ASan/UBSan）。
- 固件交叉编译通过：pico-sdk `2.1.1`（TinyUSB 子模块 `86ad6e5`）+ Arm GNU Toolchain 15.3.rel1（brew cask 需 sudo，改为 `pkgutil --expand-full` 解包到 `~/dev/toolchains/`），产物 `outputs/cu2_rp2040.uf2`，自有源码零警告。
### 2026-09-18 下午：硬件到货，真机验证

板子为 Waveshare RP2040-Zero（`INFO_UF2.TXT`: UF2 Bootloader v3.0, Board-ID RPI-RP2），USB-C 数据线可用。

- **§7 A 通过**：按住 BOOT 插入 → `cp outputs/cu2_rp2040.uf2 /Volumes/RPI-RP2/` → 卷 1 秒内消失 → 约 5 秒后枚举 `/dev/cu.usbmodem101`，`CAFE:4005`，厂商 `CU2`，序列号 `E66554A14BA16223`；`cu2ctl ping` 回 `accepted` + `completed{proto:1,fw:0.1.0,board:waveshare_rp2040_zero}`；`ioreg` 可见 IOHIDDevice "CU2 RP2040-Zero HID Bridge"。macOS 弹出 Keyboard Setup Assistant，用板子发 `Z`、`SLASH` 完成识别为 ANSI——这是第一次确认 HID 按键被系统接收。
- **§7 B 通过**：TextEdit 空文件，`cu2ctl type` 三行（大小写/数字/全部 ASCII 标点/连续 `bbb`）+ `key ENTER` + `hotkey GUI+S`，读回文件逐字正确。两个发现：(1) 用户输入法是简体拼音时 `aaa`→`啊啊啊`、`and`→`爱你的`、空格被选词吃掉——**`type` 前必须切到 ABC 布局**，已在 `CU2Transport/InputSource.swift` 用 TIS API 实现（`typeText` 默认切 ABC、打完恢复，无需权限）；(2) TextEdit 自动首字母大写把 `hello`→`Hello`，App 会改写输入，截图核对不可省。中文 + emoji 走 `pbcopy`（需 `LANG=en_US.UTF-8`，否则乱码）+ `hotkey GUI+V` 逐字正确。
- **§7 C 通过（相对移动/点击/滚轮）**：`cu2_mouse_move` 前后读 CGEvent 光标坐标验证方向与叠加正确，滚轮回执正常。**发现指针加速问题**：固件按 127 单位/报告、8 ms 发送，等效速度触发 macOS 最大加速，实测单条 `dx=100` 走 1268 点；逐级测量 1→0、2→1、4→4、8→11、16→42、32→167、64→688 点。临时方案：`CU2Session.moveMouseSmooth` 每条指令 ≤4 单位，`cu2_mouse_move_to` 闭环改用它后 4–6 轮即可到 ±1 点。**固件待改**：`mouse_move` 拆分步长从 127 改为 ≤4（或加 `step` 参数），需重刷。未测：`release_all` 取消中途动作、断线重连不重放。
- **§7 D 通过（真实 App 端到端）**：微信。(1) 用户告知对方后，`cu2_paste_text` + `cu2_key ENTER` 向朋友发送一条中文消息，截图确认气泡出现；(2) **全自主流程**：`cu2_mouse_move_to` 定位侧栏"文件传输助手" → 截图核对光标（`screencapture -C` 含光标）→ `cu2_click` → 截图确认切换 → 定位输入框 → 点击 → `cu2_paste_text`（含 emoji）→ `cu2_key ENTER` → 截图确认 14:08 消息出现。微信中 Enter 即发送（用户确认，其他 App 不可假设）。
- 小问题：`SerialPort` 打开后 `tcflush` 把固件的 `ready` 事件冲掉了，不影响功能，待改为打开后读取并记录。
### 2026-09-18 15:30：固件 0.2.0 重刷

改动：(1) `mouse_move` 每报告拆分步长 127 → 默认 4，新增可选 `step` 参数 1–127；(2) HID 描述符 `bCountryCode` 0 → 33（US），手写展开 `TUD_HID_DESCRIPTOR`；(3) Mac 端 `SerialPort` 打开时只 `TCOFLUSH`，不再冲掉 `ready` 事件，`CU2Session.readyEvent` 记录之；(4) cu2-mcp 新增 `cu2_keyboard_assistant`（仅在 `com.apple.KeyboardSetupAssistant` 运行时发 Z、/、Enter），`cu2_mouse_move_to` 在 fw ≥ 0.2.0 时直接发单条 `mouse_move`。

验证：
- **`cu2_flash` 首次真机验证通过**：用户按住 BOOT + 点 RESET 进入 RPI-RP2 → 工具写入 → 卷消失 → 重枚举 → ping 回 `fw=0.2.0`，全程无需人工干预、无需再按 RESET。
- 鼠标：单条 `dx=100` → 81 点，`dy=-300` → 245 点（比例 ≈ 0.8，此前 12.7×）。
- `ioreg` 读到 IOHIDDevice `CountryCode = 33`，本机未再弹键盘设置助理。**"未见过本板的 Mac 第一次插不弹助理"仍待在另一台机器验证**（本机已记住该键盘，且 macOS 26 的记录位置不在 `com.apple.keyboardtype`）。
- **`ready` 事件已验证收到**：结束占用串口的旧 cu2-mcp 进程后，`claude -p` 新会话 `cu2_status` 返回 `ready 事件：已收到`（fw 0.2.0）。
- 注意：同一时刻只能有一个控制端打开串口；MCP 服务器一旦连上板子会一直持有，此时 `cu2ctl` 报 Resource busy 是预期行为。实测曾同时存在两个 cu2-mcp 进程（多个 Claude Code 会话各拉一个），后连的会报"连接失败 Resource busy"——排查"找到板子但连不上"时先 `pgrep -fl cu2-mcp`。
### 2026-09-18 15:40：release_all 取消与断线重连实测（fw 0.2.0，直接控制串口）

测试目标为空白 TextEdit，用 `work/serial.py`（原始串口）+ `work/btn`（CGEvent 读系统按钮状态）验证。

- **release_all 中途取消**：发 64 键 `type`，100 ms 后发 `release_all` → `type` 回 `error cancelled`，实际只打进 5 个字母（`abcde`）即停，队列被清、动作中断。
- **release_all 松开按住的鼠标键**：`mouse_down left` 后 CGEvent 读到 `left_down=true` → `release_all` → `left_down=false`。
- **断线不重放**：发 64 键 `type`，150 ms 后直接关串口（DTR 撤销）→ 等 1.5 s → 重开，只收到一条 `ready`，无任何残余输入，文件字母数未增加。
- **断线自动释放按键**：`mouse_down left`（`left_down=true`）后不 release 直接关串口 → CGEvent 变 `left_down=false`，固件在 DTR 撤销时自动发了释放报告。

结论：异常/断线场景固件均能干净收尾（清队列、释放键鼠、不重放），符合协议 §5。至此 §7 A–D 及所有列出的边界项均已在真机验证；剩余唯一待办是换一台未见过本板的 Mac 确认 `bCountryCode=33` 后不弹键盘设置助理。

下一步：烧录（可直接用 `cu2_flash`）→ `cu2ctl ping` / `cu2_status` → §7 B/C → 用 cu2-mcp 在空白 TextEdit 做 `cu2_paste_text` 中文验证。

## 11. 下一位开发者接手指令

在 `/Users/frankqin/dev/computeruse2` 实现 CU2 的 RP2040-Zero USB 原型；旧蓝牙原型保留原位，新 USB 项目不依赖它。先完成可复现固件构建、CDC+HID 复合设备、Swift 串口工具和显式键鼠测试入口。硬件到手后按 A→B→C 验证；暂不扩展中心服务、双机协调或完整 Agent 自动发送工作流。

开始时确认：板子是否到货、是否为 RP2040-Zero、数据线是否支持传输、当前工程修改情况。不要默认硬件已连接，不要在真实聊天中自动发送测试消息。测试优先使用文本编辑器和无害本地界面。

### 2026-10-12：曲线鼠标路径真机验证

`cu2_mouse_move_to` 改为沿三次贝塞尔路点移动（`MousePath`，缓动 + 中间点抖动，终点精确），`straight:true` 可退回直线。用后台每 10 ms 采样 CGEvent 光标位置量化轨迹：

- (200,200)→(1300,800)：直线模式偏离直线最大 3.7 点；曲线模式 17–90 点（每次随机），落点均在 ±3 内。
- **修复两个真机才暴露的问题**：(1) 闭环每轮对 x、y 分别钳到 ±400 会扭曲方向——直线模式第一段斜走 45°、偏离 185 点；改为按比例统一缩放。(2) 目标在屏幕外时光标被系统钳在边缘、闭环徒劳失败（本次只接了 1512×982 的笔记本屏，旧坐标 (1600,900) 越界）；现在先按 `NSScreen` 换算的左上原点范围检查，越界立即报错并给出屏幕范围。
- 注意：显示器配置会变（外接 2560×1440 ↔ 笔记本 1512×982），坐标必须来自最新截图。
- 曲线的定位是 hover 可靠性与移动真实度，不针对任何机器人检测；遇到人机验证应交给用户。

### 2026-10-12 15:30：二次插板核对；当前助手会话无串口/屏幕权限（未做真机输入）

用户报告"设备已插好，用微信复测"。本次只完成枚举层核对，**没有执行任何真机输入与截图**：

**枚举层正常（与固件 0.2.0 预期一致）**
- `ioreg -p IOUSB`：`CU2 RP2040-Zero HID Bridge`，`idVendor = 51966 (0xCAFE)`、`idProduct = 16389 (0x4005)`、序列号 `E66554A14BA16223`、`bDeviceClass = 239`、`kUSBCurrentConfiguration = 1`。
- CDC：接口 `CU2 Control Port`（`bInterfaceClass/SubClass = 2/2`），`UsbExclusiveOwner = AppleUSBACMControl` → macOS 已认领，说明 `/dev/cu.*` 节点已生成（沙箱内无法确认具体名字）。
- HID：键盘 `IOHIDDevice`（`PrimaryUsage = 6`、`CountryCode = 33`、`MaxInputReportSize = 9`、ReportID 1）与鼠标 event service（ReportID 2、`RelativePointer`、`HIDPointerButtonCount = 5`）均已匹配且 active。
- 注意：CDC 被系统驱动认领 ≠ 串口空闲；是否有 cu2-mcp 正独占无法在本会话判断（见下）。

**本会话（Tekes 内核工具，workspace 沙箱）实测无法到达设备与屏幕**
- `open("/dev/cu.usbmodem101")` → `EPERM`；`/dev` 仅放开 `null`/`zero`/`urandom`，`readdir /dev` 被拒。
- `screencapture` → `could not create image from display`；`NSScreen.screens` 为空；`CGEvent` 光标恒 `(0,0)`（编译好的 `work/sampler`、`work/screens` 即可复现）。
- Apple Events 到其他 App 失败（`-10827` / `-1728`，无法连接 Finder/System Events）；`~`、`/Volumes` 不可读；`ps` 只能看到自身一个进程。
- 结论：**无串口、无窗口服务器、无进程枚举 → 既不能发送 HID 输入，也不能截图核对**。本次微信端到端测试未执行，未产生真机输入证据；不要把"枚举正常"当作"微信流程通过"。

**下一步**：真机测试需在有设备/屏幕权限的会话里做（Claude Code + cu2 MCP，见 §9 与 `docs/MCP-INSTALL.md`；或用户终端直接 `cu2ctl`）。软件层无需重建：`.build/release/cu2-mcp`（15:17:26）晚于所有源文件，MCP 注册路径指向它。
