import Foundation

/// 固件回执。
public struct Response: Equatable, Sendable {
    public enum Status: String, Sendable { case accepted, completed, error }

    public let id: String?
    public let status: Status
    public let code: String?
    public let message: String?
    /// ping 回执附带的 proto/fw/board/serial 等字段（字符串化）。
    public let info: [String: String]

    public var isTerminal: Bool { status != .accepted }
}

/// 固件主动事件（如 `ready`）。
public struct Event: Equatable, Sendable {
    public let name: String
    public let info: [String: String]
}

public enum Message: Equatable, Sendable {
    case response(Response)
    case event(Event)
}

public enum MessageError: LocalizedError, Equatable {
    case notJSONObject
    case badVersion
    case missingStatus
    case unknownStatus(String)

    public var errorDescription: String? {
        switch self {
        case .notJSONObject: return "回执不是 JSON 对象"
        case .badVersion: return "回执协议版本不为 \(CU2Protocol.version)"
        case .missingStatus: return "回执既无 status 也无 event"
        case .unknownStatus(let s): return "未知 status：\(s)"
        }
    }
}

extension Message {
    /// 解析一行（不含换行）。
    public static func parse(line: String) throws -> Message {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? [String: Any] else { throw MessageError.notJSONObject }
        guard let v = dict["v"] as? Int, v == CU2Protocol.version else { throw MessageError.badVersion }

        func str(_ any: Any?) -> String? {
            switch any {
            case let s as String: return s
            case let n as NSNumber: return n.stringValue
            case let b as Bool: return b ? "true" : "false"
            default: return nil
            }
        }
        let reserved: Set<String> = ["v", "id", "status", "code", "message", "event"]
        var info: [String: String] = [:]
        for (k, val) in dict where !reserved.contains(k) { if let s = str(val) { info[k] = s } }

        if let event = dict["event"] as? String {
            return .event(Event(name: event, info: info))
        }
        guard let statusRaw = dict["status"] as? String else { throw MessageError.missingStatus }
        guard let status = Response.Status(rawValue: statusRaw) else { throw MessageError.unknownStatus(statusRaw) }
        let id: String? = dict["id"] is NSNull ? nil : str(dict["id"])
        return .response(Response(id: id, status: status,
                                  code: dict["code"] as? String, message: dict["message"] as? String, info: info))
    }
}

/// 把字节流切成行（`\n` 分隔，忽略 `\r`），超长行丢弃。
public struct LineFramer {
    private var buffer = Data()
    private var overflow = false
    public private(set) var droppedLines = 0

    public init() {}

    public mutating func push(_ data: Data) -> [String] {
        var lines: [String] = []
        for byte in data {
            if byte == UInt8(ascii: "\n") {
                if overflow {
                    overflow = false
                    droppedLines += 1
                } else if !buffer.isEmpty {
                    lines.append(String(decoding: buffer, as: UTF8.self))
                }
                buffer.removeAll(keepingCapacity: true)
                continue
            }
            if byte == UInt8(ascii: "\r") || overflow { continue }
            if buffer.count + 1 >= CU2Protocol.lineMax {
                overflow = true
                buffer.removeAll(keepingCapacity: true)
                continue
            }
            buffer.append(byte)
        }
        return lines
    }
}

/// 单次会话内唯一 ID：随机前缀 + 递增计数，避免重连后与固件重复 ID 记录冲突。
public struct CommandIDGenerator {
    private let prefix: String
    private var counter = 0

    public init() {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        prefix = String((0..<4).map { _ in alphabet.randomElement()! })
    }

    public mutating func next() -> String {
        counter += 1
        return "\(prefix)-\(counter)"
    }
}
