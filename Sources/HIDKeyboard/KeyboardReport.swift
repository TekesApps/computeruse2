import Foundation

public enum KeyboardReport {
    public static let released = Data(repeating: 0, count: 8)
    // Report ID 1 is declared by this descriptor. encode() returns the 8-byte
    // report body WITHOUT its ID. USB firmware must supply the ID according to
    // its TinyUSB API and descriptors; this is not a USB transport implementation.
    public static let reportMap = Data([
        0x05,0x01, 0x09,0x06, 0xA1,0x01, 0x85,0x01,
        0x05,0x07, 0x19,0xE0, 0x29,0xE7, 0x15,0x00, 0x25,0x01,
        0x75,0x01, 0x95,0x08, 0x81,0x02,
        0x75,0x08, 0x95,0x01, 0x81,0x01,
        0x05,0x08, 0x19,0x01, 0x29,0x05, 0x75,0x01, 0x95,0x05, 0x91,0x02,
        0x75,0x03, 0x95,0x01, 0x91,0x01,
        0x05,0x07, 0x19,0x00, 0x29,0x65, 0x15,0x00, 0x25,0x65,
        0x75,0x08, 0x95,0x06, 0x81,0x00, 0xC0
    ])

    public enum EncodingError: LocalizedError {
        case unsupported(Character)
        public var errorDescription: String? {
            switch self { case .unsupported(let c): return "暂不支持字符：\(c)。请使用英文、数字、空格或英文标点。" }
        }
    }

    public static func encode(_ text: String) throws -> [Data] {
        try text.map { character in
            let scalars = String(character).unicodeScalars
            guard scalars.count == 1, let scalar = scalars.first else { throw EncodingError.unsupported(character) }
            let n = scalar.value
            var key: UInt8
            var shift: UInt8 = 0
            switch n {
            case 97...122: key = UInt8(n - 97 + 4)
            case 65...90: key = UInt8(n - 65 + 4); shift = 2
            case 49...57: key = UInt8(n - 49 + 30)
            case 48: key = 39
            case 32: key = 44
            default:
                let plain = Array("-=[]\\;\'`,./")
                let shifted = Array("_+{}|:\"~<>?")
                let codes: [UInt8] = [45,46,47,48,49,51,52,53,54,55,56]
                if let i = plain.firstIndex(of: character) { key = codes[i] }
                else if let i = shifted.firstIndex(of: character) { key = codes[i]; shift = 2 }
                else if let i = Array("!@#$%^&*()").firstIndex(of: character) { key = UInt8(30 + i); shift = 2 }
                else { throw EncodingError.unsupported(character) }
            }
            return Data([shift, 0, key, 0, 0, 0, 0, 0])
        }.flatMap { [$0, released] }
    }
}
