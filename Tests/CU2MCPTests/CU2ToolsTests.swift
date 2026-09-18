import XCTest
import CU2Transport
@testable import CU2MCP

final class CU2ToolsTests: XCTestCase {
    func testToolNamesMatchHandoffSection9() {
        let names = CU2Tools().tools.map(\.name)
        for expected in ["cu2_status", "cu2_flash", "cu2_type", "cu2_paste_text", "cu2_key", "cu2_hotkey",
                         "cu2_mouse_move", "cu2_click", "cu2_scroll", "cu2_release_all", "cu2_screenshot"] {
            XCTAssertTrue(names.contains(expected), expected)
        }
        XCTAssertEqual(Set(names).count, names.count, "工具名重复")
    }

    func testEveryToolHasObjectSchemaAndSerializableDescription() throws {
        for t in CU2Tools().tools {
            XCTAssertEqual(t.inputSchema["type"] as? String, "object", t.name)
            XCTAssertFalse(t.description.isEmpty, t.name)
            XCTAssertTrue(JSONSerialization.isValidJSONObject(t.inputSchema), t.name)
        }
    }

    func testEmbeddedFirmwareIsAvailable() throws {
        let url = try XCTUnwrap(CU2Tools.embeddedUF2URL())
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 10_000)
        // UF2 块魔数
        XCTAssertEqual(data.prefix(4), Data([0x55, 0x46, 0x32, 0x0A]))
        XCTAssertEqual(data.count % 512, 0)
    }

    func testHardwareToolsFailCleanlyWithoutBoard() throws {
        // 无板子时应返回 isError 的说明，而不是崩溃或挂起。插着板子时跳过，避免单测向真实设备发指令。
        try XCTSkipIf(!DeviceDiscovery.cu2Devices().isEmpty, "检测到 CU2 板子，跳过无硬件路径测试")
        let server = MCPServer(name: "t", version: "0", tools: CU2Tools().tools)
        for name in ["cu2_status", "cu2_release_all"] {
            let r = server.handle(message: ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": name]])!
            let result = r["result"] as! [String: Any]
            let text = (result["content"] as! [[String: Any]])[0]["text"] as! String
            XCTAssertTrue(text.contains("未找到 CU2") || result["isError"] as? Bool == true, "\(name): \(text)")
        }
        let flash = server.handle(message: ["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "cu2_flash"]])!
        if !FileManager.default.fileExists(atPath: CU2Tools.bootVolume) {
            XCTAssertEqual(((flash["result"] as! [String: Any])["isError"] as? Bool), true)
        }
    }

    func testArgumentValidation() {
        let server = MCPServer(name: "t", version: "0", tools: CU2Tools().tools)
        func call(_ name: String, _ args: [String: Any]) -> String {
            let r = server.handle(message: ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": name, "arguments": args]])!
            return ((r["result"] as! [String: Any])["content"] as! [[String: Any]])[0]["text"] as! String
        }
        XCTAssertTrue(call("cu2_key", ["key": "HYPERKEY"]).contains("未知键名"))
        XCTAssertTrue(call("cu2_hotkey", ["combo": "V"]).contains("至少一个修饰键"))
        XCTAssertTrue(call("cu2_type", ["text": ""]).contains("不能为空"))
        XCTAssertTrue(call("cu2_paste_text", [:]).contains("不能为空"))
    }
}
