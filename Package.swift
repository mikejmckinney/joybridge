// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JoyBridge",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "JoyConKit"),
        .executableTarget(name: "JoyBridge", dependencies: ["JoyConKit"]),
        .testTarget(name: "JoyBridgeTests", dependencies: ["JoyBridge", "JoyConKit"]),
    ],
    swiftLanguageModes: [.v5]
)
