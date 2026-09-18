# Computer Use 2（CU2）

使用 RP2040-Zero 无排针版和 USB-C 数据线，在同一台 Mac 上实现：控制程序 → USB CDC 指令 → 开发板 → USB HID 键盘/鼠标输入。

本目录是 USB 方案的唯一项目根目录。交接入口：[docs/HANDOFF.md](docs/HANDOFF.md)。

## 当前可用（2026-09-18）

| 层 | 内容 | 验证状态 |
|---|---|---|
| `docs/cu2-protocol.md` | 换行分隔 JSON 指令/回执协议 v1 | 两端实现依此编写 |
| `firmware/cu2-rp2040/` | Pico SDK + TinyUSB 固件：CDC ACM + HID（键盘 RID1 / 鼠标 RID2），指令队列、重复 ID、取消/释放 | 协议/动作模块在 Mac 上 clang 单测通过；交叉编译通过（pico-sdk 2.1.1 + Arm GNU 15.3.rel1，UF2 77 KB）；**烧录与枚举未验证** |
| `Sources/HIDKeyboard` | 从蓝牙实验复制的 US 布局按键编码 | 3 个 XCTest 通过 |
| `Sources/CU2Protocol` | 指令模型/编码、回执解析、行帧、ID 生成 | 10 个 XCTest 通过 |
| `Sources/CU2Transport` | IOKit 串口发现（按 VID/PID/厂商/序列号）、POSIX 串口、同步请求/回执、超时不重试、高层会话 | 2 个 XCTest 通过；**未与真实板子通信** |
| `Sources/cu2ctl` | 显式键鼠测试 CLI：list / ping / type / key / hotkey / move / click / down / up / scroll / release / raw / demo-mouse | 无板子时 `list` 正常、`ping` 正确报"未找到" |
| `Sources/CU2MCP` + `Sources/cu2-mcp` | stdio MCP 服务器（手写 JSON-RPC，无外部依赖）；13 个 `cu2_*` 工具；内嵌 UF2 刷写；剪贴板粘贴；截图；光标读取与闭环定位（实验性） | 10 个 XCTest 通过；release 二进制经 stdio 走通 initialize / tools/list / status / screenshot；**未与真实板子联调** |

```sh
cd /Users/frankqin/dev/computeruse2
swift test                          # Swift 单测
sh scripts/test-firmware-host.sh    # 固件协议模块主机单测（clang + ASan/UBSan）
sh scripts/build-firmware.sh        # 需 cmake + arm-none-eabi-gcc（见脚本头部）；产出 outputs/cu2_rp2040.uf2
swift run cu2ctl list               # 列出串口并标出 CU2 板子
swift run cu2ctl --delay 3 type "hello"   # 3 秒内把焦点切到空白文本编辑器
swift build -c release --product cu2-mcp && claude mcp add cu2 -- $PWD/.build/release/cu2-mcp   # 见 docs/MCP-INSTALL.md
```

尚未做：真实硬件枚举与键鼠验证（HANDOFF §7 A/B/C）、cu2-mcp 与真实板子联调（含 `cu2_flash`、`cu2_mouse_move_to` 的比例调参）、AppKit 测试 GUI。

目录安排：Sources/ 为 Swift 源码，Tests/ 为测试，firmware/ 为板端工程，scripts/ 为构建/烧录脚本，docs/ 为协议和交接资料，outputs/ 为构建交付物，work/ 为临时文件。后两者按需创建。
