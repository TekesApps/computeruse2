// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ComputerUse2",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "HIDKeyboard", targets: ["HIDKeyboard"]),
        .library(name: "CU2Protocol", targets: ["CU2Protocol"]),
        .library(name: "CU2Transport", targets: ["CU2Transport"]),
        .executable(name: "cu2ctl", targets: ["cu2ctl"]),
        .library(name: "CU2MCP", targets: ["CU2MCP"]),
        .executable(name: "cu2-mcp", targets: ["cu2-mcp"]),
    ],
    targets: [
        .target(name: "HIDKeyboard"),
        .target(name: "CU2Protocol", dependencies: ["HIDKeyboard"]),
        .target(name: "CU2Transport", dependencies: ["CU2Protocol"]),
        .executableTarget(name: "cu2ctl", dependencies: ["CU2Protocol", "CU2Transport"]),
        .target(name: "CU2MCP", dependencies: ["CU2Protocol", "CU2Transport"], resources: [.copy("Resources/cu2_rp2040.uf2")]),
        .executableTarget(name: "cu2-mcp", dependencies: ["CU2MCP"]),
        .testTarget(name: "HIDKeyboardTests", dependencies: ["HIDKeyboard"]),
        .testTarget(name: "CU2ProtocolTests", dependencies: ["CU2Protocol", "CU2Transport"]),
        .testTarget(name: "CU2MCPTests", dependencies: ["CU2MCP"]),
    ],
    swiftLanguageModes: [.v5]
)
