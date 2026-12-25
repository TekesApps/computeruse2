# 安装 CU2 MCP（给 Agent 的操作说明）

你是运行在这台 Mac 上的 Agent（Claude Code）。按顺序执行下面的命令，每步只做一件事。遇到失败停下来把输出告诉用户，不要自行改路径或跳过步骤。

## 0. 前提

- macOS 13+，已安装 Xcode Command Line Tools（`swift --version` 能输出版本）。
- 项目已克隆到本地（`<repo-dir>`，例如 `git clone https://github.com/TekesApps/computeruse2.git`）。不在的话先问用户，不要猜。
- 板子（Waveshare RP2040-Zero）此时**可以不插**；安装不依赖硬件。

## 1. 编译

```bash
cd <repo-dir> && swift build -c release --product cu2-mcp
```

成功标志：最后一行 `Build complete!`，并且 `<repo-dir>/.build/release/cu2-mcp` 存在。

## 2. 注册 MCP

```bash
claude mcp add -s user cu2 -- "$(pwd)/.build/release/cu2-mcp"
```

`-s user` 注册到用户级（写入 `~/.claude.json`），任何目录的 Claude Code 会话都能用；去掉它则只对当前项目生效。用户会看到一次权限弹窗，需要用户点允许。

验证注册：

```bash
claude mcp list
```

输出里应有一行 `cu2`。

## 3. 重启会话 —— 必须做

**MCP 工具列表在会话启动时加载。你在当前会话里注册完，是看不到 `cu2_*` 工具的，这不是安装失败。**

告诉用户："已注册 cu2 MCP，请开一个新会话（或重启 Claude Code），新会话里会出现 `cu2_status`、`cu2_type` 等工具。"然后停止，不要在本会话里继续尝试调用。

## 4. 新会话里验证（板子可以还没插）

调用 `cu2_status`。预期两种结果之一：

- 板子没插：返回"未找到 CU2 设备"。这是正常的，说明 MCP 已工作，只缺硬件。
- 板子已插且已刷固件：返回序列号、固件版本、`proto: 1`。

## 5. 首次刷写板子（仅裸板或提示固件过旧时）

1. 让用户**按住板子上的 BOOT 键**，把板子插到 Mac 上，然后松开。Finder 会弹出一个叫 `RPI-RP2` 的卷。
2. 调用 `cu2_flash`。它把内嵌的固件拷进去，板子会自动重启并消失 U 盘，几秒后重新枚举为串口 + 键鼠。
3. 再调 `cu2_status`，确认 `proto: 1` 和固件版本。

正常插入（不按 BOOT）的板子不会弹 Finder、没有任何窗口，这是对的。

工具一览：`cu2_status` `cu2_flash` `cu2_type` `cu2_paste_text` `cu2_key` `cu2_hotkey` `cu2_mouse_position` `cu2_mouse_move` `cu2_mouse_move_to`（曲线闭环定位） `cu2_click` `cu2_scroll` `cu2_release_all` `cu2_keyboard_assistant` `cu2_screenshot`。服务器的 `instructions` 里已写明使用约束，客户端会把它交给 Agent。

截图需要**屏幕录制**权限：系统设置 → 隐私与安全性 → 屏幕录制，给运行 MCP 的客户端（Claude Code 所在的终端 / Claude Desktop）打开。未授权时截图只有壁纸没有窗口。

## 6. 安全的第一次输入测试

先让用户打开一个**空白的 TextEdit 窗口**并把焦点放在里面，再调 `cu2_type` 输入 `hello`。截图确认文字出现在 TextEdit 里、没有重复或丢字。不要在聊天软件、终端或任何会产生真实副作用的窗口里测试。

## 手动安装（用户在 Claude Desktop 等没有 shell 的客户端时）

用户自己在终端跑第 1 步，然后把下面这段加进 `~/Library/Application Support/Claude/claude_desktop_config.json` 的 `mcpServers` 里，重启 Claude Desktop：

```json
"cu2": {
  "command": "/path/to/computeruse2/.build/release/cu2-mcp"
}
```

## 常见问题

| 现象 | 处理 |
|---|---|
| `swift build` 报错 | 确认 `swift --version` ≥ 6.0（Xcode 16+ 的 CLT），把完整输出给用户 |
| `claude mcp add` 后工具不出现 | 没重启会话，回第 3 步 |
| `cu2_status` 一直"未找到设备" | 检查数据线是否支持数据传输（纯充电线不行）；`cu2ctl list` 看串口里有没有 `[CU2]` 行；裸板需先第 5 步刷写 |
| `cu2_status` 报协议版本不匹配 | 固件太旧，走第 5 步重新刷写 |
| 输入卡住修饰键 / 鼠标按钮不松 | 调 `cu2_release_all`；拔板子也会释放 |

## 卸载

```bash
claude mcp remove -s user cu2
```
