import XCTest
@testable import CU2MCP

final class MCPServerTests: XCTestCase {
    private func makeServer() -> MCPServer {
        let echo = Tool(name: "echo", description: "回显", inputSchema: Tool.schema(["text": ["type": "string"]], required: ["text"])) { args in
            guard let t = args["text"] as? String else { return .error("缺少 text") }
            return ToolResult(text: "echo: \(t)")
        }
        let boom = Tool(name: "boom", description: "抛错", inputSchema: Tool.schema([:])) { _ in throw ToolError("炸了") }
        return MCPServer(name: "test", version: "0.0.1", instructions: "说明", tools: [echo, boom])
    }

    func testInitializeNegotiatesVersion() {
        let s = makeServer()
        let r = s.handle(message: ["jsonrpc": "2.0", "id": 1, "method": "initialize", "params": ["protocolVersion": "2024-11-05"]])!
        let result = r["result"] as! [String: Any]
        XCTAssertEqual(result["protocolVersion"] as? String, "2024-11-05")
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["name"] as? String, "test")
        XCTAssertEqual(result["instructions"] as? String, "说明")
        XCTAssertNotNil((result["capabilities"] as? [String: Any])?["tools"])

        let r2 = s.handle(message: ["jsonrpc": "2.0", "id": 2, "method": "initialize", "params": ["protocolVersion": "1999-01-01"]])!
        XCTAssertEqual(((r2["result"] as! [String: Any])["protocolVersion"] as? String), MCPServer.supportedProtocolVersions[0])

        XCTAssertNil(s.handle(message: ["jsonrpc": "2.0", "method": "notifications/initialized"]))
        XCTAssertTrue(s.initialized)
    }

    func testToolsListAndCall() {
        let s = makeServer()
        let list = s.handle(message: ["jsonrpc": "2.0", "id": 3, "method": "tools/list"])!
        let tools = (list["result"] as! [String: Any])["tools"] as! [[String: Any]]
        XCTAssertEqual(tools.map { $0["name"] as! String }, ["echo", "boom"])
        XCTAssertEqual((tools[0]["inputSchema"] as! [String: Any])["required"] as? [String], ["text"])

        let call = s.handle(message: ["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "echo", "arguments": ["text": "hi"]]])!
        let result = call["result"] as! [String: Any]
        XCTAssertEqual(result["isError"] as? Bool, false)
        let content = result["content"] as! [[String: Any]]
        XCTAssertEqual(content[0]["text"] as? String, "echo: hi")
        XCTAssertEqual(call["id"] as? Int, 4)
    }

    func testToolErrorsBecomeIsErrorResults() {
        let s = makeServer()
        let thrown = s.handle(message: ["jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": ["name": "boom"]])!
        let r = thrown["result"] as! [String: Any]
        XCTAssertEqual(r["isError"] as? Bool, true)
        XCTAssertEqual(((r["content"] as! [[String: Any]])[0]["text"] as? String), "炸了")

        let missing = s.handle(message: ["jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": ["name": "echo"]])!
        XCTAssertEqual(((missing["result"] as! [String: Any])["isError"] as? Bool), true)
    }

    func testProtocolErrors() {
        let s = makeServer()
        let unknownTool = s.handle(message: ["jsonrpc": "2.0", "id": 7, "method": "tools/call", "params": ["name": "nope"]])!
        XCTAssertEqual(((unknownTool["error"] as! [String: Any])["code"] as? Int), -32602)
        let unknownMethod = s.handle(message: ["jsonrpc": "2.0", "id": 8, "method": "resources/list"])!
        XCTAssertEqual(((unknownMethod["error"] as! [String: Any])["code"] as? Int), -32601)
        XCTAssertNil(s.handle(message: ["jsonrpc": "2.0", "method": "notifications/cancelled"]))
        let ping = s.handle(message: ["jsonrpc": "2.0", "id": 9, "method": "ping"])!
        XCTAssertNotNil(ping["result"])
    }

    func testImageContentIsBase64() {
        let tool = Tool(name: "img", description: "", inputSchema: Tool.schema([:])) { _ in
            ToolResult(text: "pic", images: [(Data([1, 2, 3]), "image/png")])
        }
        let s = MCPServer(name: "t", version: "0", tools: [tool])
        let r = s.handle(message: ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": "img"]])!
        let content = (r["result"] as! [String: Any])["content"] as! [[String: Any]]
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[1]["type"] as? String, "image")
        XCTAssertEqual(content[1]["data"] as? String, Data([1, 2, 3]).base64EncodedString())
        XCTAssertEqual(content[1]["mimeType"] as? String, "image/png")
    }
}
