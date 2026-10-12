# Computer Use 2（CU2）

使用 RP2040-Zero 无排针版和 USB-C 数据线，在同一台 Mac 上实现：控制程序 → USB CDC 指令 → 开发板 → USB HID 键盘/鼠标输入。

本目录是 USB 方案的唯一项目根目录。交接入口：[docs/HANDOFF.md](docs/HANDOFF.md)。给其他 Agent 的配置、权限与操作 Prompt：[docs/AGENT-PROMPT.md](docs/AGENT-PROMPT.md)。

## 当前可用（2026-09-18，固件 0.2.0，真机已验证）

| 层 | 内容 | 验证状态 |
|---|---|---|
| `docs/cu2-protocol.md` | 换行分隔 JSON 指令/回执协议 v1 | 两端实现依此编写 |
| `firmware/cu2-rp2040/` | Pico SDK + TinyUSB 固件 **v0.2.0**：CDC ACM + HID（键盘 RID1 / 鼠标 RID2），指令队列、重复 ID、取消/释放、`bCountryCode=33`、`mouse_move` 每报告 ≤4 单位（可选 `step`） | 协议/动作模块 clang 单测通过；交叉编译通过（pico-sdk 2.1.1 + Arm GNU 15.3.rel1，UF2 77 KB）；**真机烧录、枚举、ping 通过（fw 0.2.0）** |
| `Sources/HIDKeyboard` | 从蓝牙实验复制的 US 布局按键编码 | 3 个 XCTest 通过 |
| `Sources/CU2Protocol` | 指令模型/编码、回执解析、行帧、ID 生成、逐字节奏 | XCTest 通过 |
| `Sources/CU2Transport` | IOKit 串口发现（按 VID/PID/厂商/序列号）、POSIX 串口（TIOCEXCL 独占）、同步请求/回执、超时不重试、`type` 前自动切 ABC 输入源、ready 事件 | XCTest 通过；**真机通信通过** |
| `Sources/cu2ctl` | 显式键鼠测试 CLI：list / ping / type / key / hotkey / move / click / down / up / scroll / release / raw / demo-mouse | 真机键盘/鼠标/快捷键均验证 |
| `Sources/CU2MCP` + `Sources/cu2-mcp` | stdio MCP 服务器（手写 JSON-RPC，无外部依赖）；14 个 `cu2_*` 工具（含 `cu2_flash`、`cu2_keyboard_assistant`）；内嵌 UF2 刷写；剪贴板粘贴；截图；光标读取与闭环定位 | 真机走通：`cu2_flash` 刷写、`cu2_status`（ready 已收到）、键鼠、闭环定位、微信端到端 |

全套 25 个 XCTest 通过（插板时 1 个无硬件路径测试自动跳过）。真机验证详情见 [docs/HANDOFF.md](docs/HANDOFF.md) §10。

```sh
cd /Users/frankqin/dev/computeruse2
swift test                          # Swift 单测
sh scripts/test-firmware-host.sh    # 固件协议模块主机单测（clang + ASan/UBSan）
sh scripts/build-firmware.sh        # 需 cmake + arm-none-eabi-gcc（见脚本头部）；产出 outputs/cu2_rp2040.uf2
swift run cu2ctl list               # 列出串口并标出 CU2 板子
swift run cu2ctl --delay 3 type "hello"   # 3 秒内把焦点切到空白文本编辑器
swift build -c release --product cu2-mcp && claude mcp add -s user cu2 -- $PWD/.build/release/cu2-mcp   # 见 docs/MCP-INSTALL.md
```

烧录固件：按住板子 BOOT 键插入 USB（出现 RPI-RP2 卷）后调用 `cu2_flash`，或手动把 `outputs/cu2_rp2040.uf2` 拷入该卷。已刷过的板子以后直接插即可，无需再进 BOOT 模式。

唯一剩余待办：换一台未见过本板的 Mac，确认 `bCountryCode=33` 后不再弹「键盘设置助理」。AppKit 测试 GUI 视需要再定。

目录安排：Sources/ 为 Swift 源码，Tests/ 为测试，firmware/ 为板端工程，scripts/ 为构建/烧录脚本，docs/ 为协议和交接资料，outputs/ 为构建交付物，work/ 为临时文件。后两者按需创建。
