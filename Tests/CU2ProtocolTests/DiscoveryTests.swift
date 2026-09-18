import XCTest
@testable import CU2Transport

final class DiscoveryTests: XCTestCase {
    func testCU2IdentityMatching() {
        let good = SerialDevice(path: "/dev/cu.usbmodem1", vendorID: 0xCAFE, productID: 0x4005, manufacturer: "CU2", product: "CU2 RP2040-Zero HID Bridge", serialNumber: "E6")
        XCTAssertTrue(good.looksLikeCU2)
        let pico = SerialDevice(path: "/dev/cu.usbmodem2", vendorID: 0x2E8A, productID: 0x000A, manufacturer: "Raspberry Pi", product: "Pico", serialNumber: "X")
        XCTAssertFalse(pico.looksLikeCU2)
        let bt = SerialDevice(path: "/dev/cu.Bluetooth-Incoming-Port", vendorID: nil, productID: nil, manufacturer: nil, product: nil, serialNumber: nil)
        XCTAssertFalse(bt.looksLikeCU2)
    }

    func testEnumerationDoesNotCrash() {
        // 无板子时应为空列表而非报错；只验证不崩溃与过滤正确。
        let all = DeviceDiscovery.allSerialDevices()
        XCTAssertTrue(DeviceDiscovery.cu2Devices().allSatisfy(\.looksLikeCU2))
        XCTAssertTrue(all.allSatisfy { $0.path.hasPrefix("/dev/cu.") })
    }
}
