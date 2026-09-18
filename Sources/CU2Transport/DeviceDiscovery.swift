import Foundation
import IOKit
import IOKit.serial
import IOKit.usb

/// 一个候选串口及其所属 USB 设备身份。
public struct SerialDevice: Equatable, Sendable, CustomStringConvertible {
    public let path: String          // /dev/cu.usbmodem…
    public let vendorID: Int?
    public let productID: Int?
    public let manufacturer: String?
    public let product: String?
    public let serialNumber: String?

    /// 是否符合 CU2 固件的 USB 身份（VID/PID/厂商字符串）。最终确认仍需 ping。
    public var looksLikeCU2: Bool {
        vendorID == DeviceDiscovery.cu2VendorID && productID == DeviceDiscovery.cu2ProductID && manufacturer == "CU2"
    }

    public var description: String {
        let vid = vendorID.map { String(format: "%04X", $0) } ?? "----"
        let pid = productID.map { String(format: "%04X", $0) } ?? "----"
        return "\(path)  \(vid):\(pid)  \(manufacturer ?? "?") / \(product ?? "?")  serial=\(serialNumber ?? "?")"
    }
}

public enum DeviceDiscovery {
    public static let cu2VendorID = 0xCAFE
    public static let cu2ProductID = 0x4005

    /// 枚举所有 IOSerialBSDClient，并向上查找 USB 设备属性。
    public static func allSerialDevices() -> [SerialDevice] {
        guard let matching = IOServiceMatching(kIOSerialBSDServiceValue) as NSMutableDictionary? else { return [] }
        matching[kIOSerialBSDTypeKey] = kIOSerialBSDAllTypes

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var result: [SerialDevice] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let path = property(service, kIOCalloutDeviceKey, recursive: false) as? String else { continue }
            let vid = property(service, kUSBVendorID, recursive: true) as? Int
            let pid = property(service, kUSBProductID, recursive: true) as? Int
            let manufacturer = property(service, kUSBVendorString, recursive: true) as? String
            let product = property(service, kUSBProductString, recursive: true) as? String
            let serial = property(service, kUSBSerialNumberString, recursive: true) as? String
            result.append(SerialDevice(path: path, vendorID: vid, productID: pid,
                                       manufacturer: manufacturer, product: product, serialNumber: serial))
        }
        return result.sorted { $0.path < $1.path }
    }

    /// 仅返回身份匹配 CU2 的设备。
    public static func cu2Devices() -> [SerialDevice] {
        allSerialDevices().filter(\.looksLikeCU2)
    }

    private static func property(_ service: io_object_t, _ key: String, recursive: Bool) -> Any? {
        let options: IOOptionBits = recursive ? IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents) : 0
        guard let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, options) else {
            return nil
        }
        return value
    }
}
