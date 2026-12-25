# Computer Use 2 项目约定

- USB 方案唯一项目根目录是本目录。新增源码、固件、协议、脚本、测试、文档与构建产物均放在本目录内。
- 阅读 docs/HANDOFF.md 后继续开发。旧 AgentKeyboard 蓝牙工程仅作历史参考，不作为构建或运行依赖，不在其中继续实现 USB。
- 当前已实现并真机验证固件 v0.2.0、协议 v1、串口传输、`cu2ctl` 与 `cu2-mcp`（14 个工具）；AppKit 测试 GUI 仍待按需实现，新 Mac `bCountryCode=33` 键盘设置助理行为待验证。
- 区分编译/单测、USB 枚举、实际输入与 App 结果验证。没有硬件证据不得声称 USB 工作流完成。
- 保留无关修改；不自动向真实聊天发送测试消息。
- 激活 App（微信等）只能用 CU2 鼠标点击窗口或 Dock 图标；不用 AppleScript/Apple Events 激活或操作界面，前台状态用截图/OCR 或 `lsappinfo` 确认。
