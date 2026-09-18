// cu2-mcp：CU2 USB 键鼠桥的 stdio MCP 服务器。日志只写 stderr。
import CU2MCP
import Foundation

let instructions = """
CU2 通过一块 USB 板子向这台 Mac 发送真实的键盘/鼠标输入。使用约束：
1. 每次输入前先 cu2_screenshot 确认焦点在目标窗口；输入后再截图确认结果。completed 只表示 USB 报告已发出。
2. 中文或任意 Unicode 用 cu2_paste_text；cu2_type 只支持 ASCII。
3. 发送消息的快捷键因 App 而异（Enter / Command+Enter / 其他），先确认再按，不要默认 Enter。
4. 点击前用 cu2_mouse_move_to 定位并截图核对光标位置。
5. 超时或结果不明确时不要重发点击/Enter，先截图判断。状态异常先 cu2_release_all。
6. 只在用户明确要求的窗口内操作；测试用空白 TextEdit，不要在真实聊天中发送测试消息。
"""

let serial = ProcessInfo.processInfo.environment["CU2_SERIAL"]
let tools = CU2Tools(preferredSerial: serial, log: { StdioTransport.log($0) })
let server = MCPServer(name: "cu2-mcp", version: CU2Tools.version, instructions: instructions, tools: tools.tools)
StdioTransport.log("started (pid \(ProcessInfo.processInfo.processIdentifier))")
StdioTransport.run(server)
