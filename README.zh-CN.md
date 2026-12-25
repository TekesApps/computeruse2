# Computer Use 2（CU2）

[English](README.md) | 简体中文

[![CI](https://github.com/TekesApps/computeruse2/actions/workflows/ci.yml/badge.svg)](https://github.com/TekesApps/computeruse2/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-lightgrey.svg)](Package.swift)

**Computer Use 2（CU2）** 是一套面向 macOS 的硬件级 USB HID 键鼠桥接方案：只需一块 **Waveshare RP2040-Zero** 开发板、一根支持数据传输的 USB-C 线，以及本仓库提供的 Swift CLI 与 stdio MCP 服务器（`cu2-mcp`）。

开发板在 macOS 上枚举为标准 USB 复合设备（**CDC ACM 串口 + HID 键盘 + HID 鼠标**），所有按键和指针操作都以真实物理 USB HID 输入发送——**无需辅助功能（Accessibility）或输入监控权限**。

> Computer Use 2 是 TekesApps 的独立开源项目，与 Anthropic、Apple、Raspberry Pi 或 Waveshare 无隶属或背书关系。
>
> 如果你需要基于辅助功能与 ScreenCaptureKit 的纯软件 macOS MCP 服务器，请参见 [TekesApps/TekesComputerUse](https://github.com/TekesApps/TekesComputerUse)。

## 架构

```text
同一台目标 Mac
┌──────────────────────────────────────────────────────────┐
│ Agent / MCP 宿主（如 Claude Code / Claude Desktop）       │
│   └─ cu2-mcp（stdio JSON-RPC）或 cu2ctl（CLI）            │
│        ├─ 截图：观察焦点与结果（需屏幕录制权限）             │
│        ├─ 剪贴板 API：发送任意 Unicode / 中文 / emoji       │
│        └─ USB CDC 串口：换行分隔 JSON 协议 v1              │
│                     │                                    │
│                     │ 同一根 USB-C 数据线                 │
│                     ▼                                    │
│           Waveshare RP2040-Zero（固件 v0.2.0）            │
│           CDC 指令解析 → 排队 → 标准 USB HID 报告          │
│                     │                                    │
│                     ▼                                    │
│           macOS HID 子系统 → 当前目标 App                 │
└──────────────────────────────────────────────────────────┘
```

## 环境要求

- **硬件**：
  - [Waveshare RP2040-Zero](https://www.waveshare.net/shop/RP2040-Zero.htm) 无排针版 × 1（请勿误用 RP2040-PiZero）
  - **支持数据传输**的 USB-C 对 USB-C 线 × 1（仅充电线不可用）
- **软件**：
  - macOS 13 或更高版本
  - Xcode Command Line Tools（Swift 6.0+，`swift --version`）

## 快速开始

### 1. 编译 `cu2-mcp`（及可选的 `cu2ctl`）

```sh
git clone https://github.com/TekesApps/computeruse2.git
cd computeruse2
swift build -c release --product cu2-mcp
swift build -c release --product cu2ctl   # 可选 CLI 测试工具
```

### 2. 注册到 MCP 客户端

**Claude Code CLI：**

```sh
claude mcp add -s user cu2 -- "$(pwd)/.build/release/cu2-mcp"
```

**Claude Desktop**（`~/Library/Application Support/Claude/claude_desktop_config.json`）：

```json
{
  "mcpServers": {
    "cu2": {
      "command": "/absolute/path/to/computeruse2/.build/release/cu2-mcp"
    }
  }
}
```

> **注册后必须重启会话或客户端。** MCP 工具列表在会话启动时加载；在新会话中调用 `cu2_status` 即可确认已加载成功。

### 3. 烧录 RP2040-Zero 固件

仅在裸板首次使用或升级固件时需要：

1. 按住板子上的 **BOOT** 键再插入 USB（或插着线时按住 BOOT 点一下 RESET 后松开），Finder 会挂载 `RPI-RP2` 卷。
2. 调用 `cu2_flash` MCP 工具（自动写入内嵌 `cu2_rp2040.uf2`、等待重启重枚举并 `ping` 校验），**或者**手动将 [v0.2.0 Release](https://github.com/TekesApps/computeruse2/releases/tag/v0.2.0) / `Sources/CU2MCP/Resources/cu2_rp2040.uf2` 复制到 `/Volumes/RPI-RP2`。

刷好固件后直接插入即可，不会弹出 Finder 卷或任何界面——这是正常现象。

## MCP 工具（14 个）

`cu2-mcp` 为零外部依赖的 stdio JSON-RPC 2.0 服务器，共暴露 14 个工具：

| 工具 | 说明 |
|---|---|
| `cu2_status` | 查看串口路径、USB 身份、固件/协议版本、`ready` 事件及键盘设置助理状态 |
| `cu2_flash` | 将内嵌 `cu2_rp2040.uf2` 刷入 `/Volumes/RPI-RP2`，等待重枚举并 `ping` 校验 |
| `cu2_type` | 通过 USB 键盘输入 ASCII 文本（US 布局），自动切换 ABC/US 输入源并在完成后恢复，支持 `chars_per_second` 节奏 |
| `cu2_paste_text` | 通过 `NSPasteboard` + `Command+V` 输入任意 Unicode（中文、emoji），支持 `chars_per_second` 分段输入 |
| `cu2_key` | 按下并释放单个按键（可选修饰键，`GUI` = Command，`ALT` = Option） |
| `cu2_hotkey` | 发送组合键，例如 `GUI+V`、`GUI+SHIFT+Z` |
| `cu2_mouse_position` | 读取当前光标屏幕坐标（左上原点，单位为点） |
| `cu2_mouse_move` | 相对移动（`-4096…4096`，固件默认每报告 `step=4` 单位） |
| `cu2_mouse_move_to` | 沿三次贝塞尔曲线（含缓动、抖动、屏外检测与闭环修正）移到屏幕坐标 `(x, y)`，`straight: true` 可走直线 |
| `cu2_click` | 在当前光标处点击 `left`/`right`/`middle`（1–3 次） |
| `cu2_scroll` | 垂直/水平滚轮滚动（`dy` 正=向上） |
| `cu2_release_all` | 释放所有按键与鼠标按钮，并清空固件指令队列 |
| `cu2_keyboard_assistant` | 仅在 macOS「键盘设置助理」运行时发送 `Z`、`/`、`Enter` 完成 ANSI 识别，否则不发任何按键 |
| `cu2_screenshot` | 调用 `screencapture` 截取主屏（默认缩放到宽 `1440`），返回 PNG 与坐标换算系数 |

**环境变量：**

- `CU2_SERIAL=<序列号>`：多块板子同时接入时指定目标设备。
- `CU2_UF2=/path/to/cu2_rp2040.uf2`：覆盖 `cu2_flash` 使用的内嵌固件路径。

## `cu2ctl` 命令行工具

不通过 MCP 宿主直接测试硬件：

```sh
swift run cu2ctl list                      # 列出串口并标出 CU2 板子
swift run cu2ctl ping                      # 连接并打印固件/协议信息
swift run cu2ctl --delay 3 type "hello"    # 等待 3 秒切到空白 TextEdit 输入
swift run cu2ctl hotkey GUI+V              # 发送 Command+V
swift run cu2ctl demo-mouse                # 移动画正方形并返回原位
swift run cu2ctl release                   # 释放所有键鼠并清空队列
```

## 权限、安全边界与注意事项

| 能力 | 需要的 macOS 权限 | 说明 |
|---|---|---|
| 键盘与鼠标输入（经 RP2040） | **无** | 标准 USB HID 设备，无需辅助功能或输入监控权限 |
| 读取光标位置（`CGEvent`） | 无 | |
| 切换输入法（TIS API） | 无 | `cu2_type` 自动切 ABC/US，完成后恢复 |
| 写入剪贴板（`cu2_paste_text`） | 无 | 会**覆盖**用户当前剪贴板 |
| 截图（`cu2_screenshot`） | **屏幕录制** | 在系统设置中授权给启动 `cu2-mcp` 的宿主 App（终端 / Claude Desktop 等） |

重要提醒：

- **`completed` 不等于 App 已执行。** 它只表示所有 HID 报告（含释放报告）已交给 USB 端点并完成传输；结果务必通过截图确认。
- **串口独占（`TIOCEXCL`）。** 同一时刻只能有一个进程打开板子；MCP 会话在首次调用工具后会持续持有串口。遇到 `Resource busy` 可用 `pgrep -fl cu2-mcp` 排查。
- **键盘设置助理（`bCountryCode = 33`）。** 固件 v0.2.0 已声明 US ANSI 布局；在“从未见过本板”的全新 Mac 上首插是否不再弹窗仍待验证。
- **超时不盲目重试。** 点击/回车超时或结果不明确时，先截图确认状态，不要重复发送。
- **使用边界。** CU2 仅面向你在自有设备上的授权自动化工作流，**不用于**绕过 CAPTCHA 或反机器人验证。详见 [SECURITY.md](SECURITY.md)。

## 从源码构建固件

内嵌固件 `Sources/CU2MCP/Resources/cu2_rp2040.uf2` 对应固件 `v0.2.0`（`proto: 1`）：

- **SHA-256**：`062d6f06b1ad76e8313ff79c0a131346ef02f8a5560178d7c54e00d1a696bb87`
- **构建依赖**：Raspberry Pi Pico SDK `2.1.1`（TinyUSB `86ad6e5`）+ Arm GNU Toolchain `15.3.rel1`

```sh
sh scripts/test-firmware-host.sh    # 主机单测（clang/cc + ASan/UBSan，无需交叉编译器）
sh scripts/build-firmware.sh        # 交叉编译 UF2（需 cmake + arm-none-eabi-gcc，输出到 outputs/cu2_rp2040.uf2）
```

> **USB VID/PID 说明**：固件使用 `0xCAFE:0x4005`（TinyUSB 未注册的开发/原型 VID/PID）。如需商业量产或对外分发硬件，请自行申请并更换为已注册的 VID/PID。详见 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。

## 验证状态（固件 `v0.2.0`）

| 层级 | 状态 |
|---|---|
| Swift 单测（`swift test`） | 31 个 XCTest 全部通过（HID 编码、协议、设备发现、MCP 服务器、鼠标路径） |
| 固件主机单测（`scripts/test-firmware-host.sh`） | 通过（`-Wall -Wextra -Werror` + ASan/UBSan） |
| 固件交叉编译（`scripts/build-firmware.sh`） | 通过（Pico SDK `2.1.1`，UF2 77,824 字节） |
| 真机枚举与 `ping` | 已在 Waveshare RP2040-Zero 验证（`fw=0.2.0`，`proto=1`，已收到 `ready` 事件） |
| `cu2_flash` 端到端刷写 | 已验证（写入 `RPI-RP2` → 自动重启 → 重枚举 → `ping`） |
| 键盘 / 剪贴板 / 输入法切换 | 已在空白 TextEdit 验证（ASCII、连续重复字符、修饰键、中文 + emoji 粘贴、ABC 自动切换） |
| 鼠标 / 取消 / 断线保护 | 已验证（曲线与直线 `move_to`、`step=4`、`release_all` 取消、DTR 撤销自动释放、不重放） |
| 全新 Mac「键盘设置助理」验证 | 待在未见过本板的另一台 Mac 上验证 |

完整开发与真机验证记录见 [docs/HANDOFF.md](docs/HANDOFF.md)。

## 目录结构与文档

- `Sources/HIDKeyboard/` — US 布局 HID 键盘报告编码
- `Sources/CU2Protocol/` — 协议 v1 常量、指令编码、回执与事件解析
- `Sources/CU2Transport/` — IOKit USB 发现、独占 POSIX 串口、会话与输入法切换
- `Sources/CU2MCP/` + `Sources/cu2-mcp/` — 零外部依赖 stdio MCP 服务器与 14 个 `cu2_*` 工具（内嵌 `cu2_rp2040.uf2`）
- `Sources/cu2ctl/` — 直接测试硬件的 CLI 工具
- `firmware/cu2-rp2040/` — RP2040-Zero C 固件（Pico SDK + TinyUSB）与主机单测
- `Tests/` — XCTest 测试套件（`HIDKeyboardTests`、`CU2ProtocolTests`、`CU2MCPTests`）
- `scripts/` — `test-firmware-host.sh` 与 `build-firmware.sh`

专题文档：
- [docs/cu2-protocol.md](docs/cu2-protocol.md) — 串口 JSON 协议 v1 规范
- [docs/MCP-INSTALL.md](docs/MCP-INSTALL.md) — 面向 Agent 的 MCP 安装步骤
- [docs/AGENT-PROMPT.md](docs/AGENT-PROMPT.md) — 配置、权限说明与 Agent 操作 Prompt
- [docs/HANDOFF.md](docs/HANDOFF.md) — 架构演进与真机验证记录

## 参与贡献与安全

- [CONTRIBUTING.md](CONTRIBUTING.md)
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- [SECURITY.md](SECURITY.md)
- [CHANGELOG.md](CHANGELOG.md)

## 开源许可

MIT License — 详见 [LICENSE](LICENSE)。

Raspberry Pi Pico SDK、TinyUSB 与 Arm GNU Toolchain 运行时库的第三方声明及完整许可文本见 [NOTICE](NOTICE) 与 [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md)。
