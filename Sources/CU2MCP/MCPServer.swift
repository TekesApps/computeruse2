import Foundation

/// 工具返回：文本 + 可选图片。
public struct ToolResult {
    public var text: String
    public var isError: Bool
    public var images: [(data: Data, mimeType: String)]

    public init(text: String, isError: Bool = false, images: [(data: Data, mimeType: String)] = []) {
        self.text = text
        self.isError = isError
        self.images = images
    }

    public static func error(_ text: String) -> ToolResult { ToolResult(text: text, isError: true) }
}

/// 一个 MCP 工具：名称、描述、JSON Schema 输入、处理函数。
public struct Tool {
    public let name: String
    public let description: String
    public let inputSchema: [String: Any]
    public let handler: ([String: Any]) throws -> ToolResult

    public init(name: String, description: String, inputSchema: [String: Any], handler: @escaping ([String: Any]) throws -> ToolResult) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.handler = handler
    }

    /// 便捷构造：只有对象属性与必填列表。
    public static func schema(_ properties: [String: Any], required: [String] = []) -> [String: Any] {
        var s: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { s["required"] = required }
        return s
    }
}

/// 极简 MCP 服务器：JSON-RPC 2.0，支持 initialize / ping / tools/list / tools/call。
/// 传输层无关：`handle(message:)` 输入一条已解析的 JSON 对象，返回要回复的对象（通知返回 nil）。
public final class MCPServer {
    public static let supportedProtocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    public let name: String
    public let version: String
    public let instructions: String?
    private var tools: [String: Tool] = [:]
    private var order: [String] = []
    public private(set) var initialized = false

    public init(name: String, version: String, instructions: String? = nil, tools: [Tool]) {
        self.name = name
        self.version = version
        self.instructions = instructions
        for t in tools { self.tools[t.name] = t; order.append(t.name) }
    }

    public func handle(message: [String: Any]) -> [String: Any]? {
        let id = message["id"]
        guard let method = message["method"] as? String else {
            // 没有 method 的消息是响应（我们不发请求，忽略）或非法
            if id != nil, message["result"] == nil, message["error"] == nil {
                return errorResponse(id: id, code: -32600, message: "Invalid Request")
            }
            return nil
        }
        let params = message["params"] as? [String: Any] ?? [:]
        let isNotification = id == nil

        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String
            let chosen = requested.flatMap { MCPServer.supportedProtocolVersions.contains($0) ? $0 : nil } ?? MCPServer.supportedProtocolVersions[0]
            var result: [String: Any] = [
                "protocolVersion": chosen,
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": name, "version": version],
            ]
            if let instructions { result["instructions"] = instructions }
            return response(id: id, result: result)

        case "notifications/initialized":
            initialized = true
            return nil

        case "ping":
            return response(id: id, result: [:])

        case "tools/list":
            let list: [[String: Any]] = order.compactMap { tools[$0] }.map {
                ["name": $0.name, "description": $0.description, "inputSchema": $0.inputSchema]
            }
            return response(id: id, result: ["tools": list])

        case "tools/call":
            guard let toolName = params["name"] as? String else {
                return errorResponse(id: id, code: -32602, message: "missing tool name")
            }
            guard let tool = tools[toolName] else {
                return errorResponse(id: id, code: -32602, message: "unknown tool: \(toolName)")
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            let result: ToolResult
            do { result = try tool.handler(args) } catch { result = .error(error.localizedDescription) }
            return response(id: id, result: encode(result))

        default:
            if isNotification { return nil }
            return errorResponse(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    private func encode(_ r: ToolResult) -> [String: Any] {
        var content: [[String: Any]] = [["type": "text", "text": r.text]]
        for img in r.images {
            content.append(["type": "image", "data": img.data.base64EncodedString(), "mimeType": img.mimeType])
        }
        return ["content": content, "isError": r.isError]
    }

    private func response(id: Any?, result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result]
    }

    private func errorResponse(id: Any?, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id ?? NSNull(), "error": ["code": code, "message": message]]
    }
}

/// stdio 传输：stdin 每行一条 JSON，stdout 每行一条回复。日志只走 stderr。
public enum StdioTransport {
    public static func run(_ server: MCPServer) {
        setvbuf(stdout, nil, _IOLBF, 0)
        let stdin = FileHandle.standardInput
        var buffer = Data()
        while true {
            let chunk = stdin.availableData
            if chunk.isEmpty { break }   // EOF：客户端退出
            buffer.append(chunk)
            while let nl = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                let line = buffer[buffer.startIndex..<nl]
                buffer.removeSubrange(buffer.startIndex...nl)
                guard !line.isEmpty else { continue }
                process(Data(line), server: server)
            }
        }
    }

    private static func process(_ data: Data, server: MCPServer) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else {
            write(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
            return
        }
        if let batch = obj as? [[String: Any]] {
            let replies = batch.compactMap { server.handle(message: $0) }
            if !replies.isEmpty { write(replies) }
        } else if let msg = obj as? [String: Any], let reply = server.handle(message: msg) {
            write(reply)
        }
    }

    private static func write(_ obj: Any) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return }
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([UInt8(ascii: "\n")]))
    }

    public static func log(_ s: String) {
        FileHandle.standardError.write(Data(("[cu2-mcp] " + s + "\n").utf8))
    }
}
