// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JoyBridge",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
    ],
    targets: [
        .target(name: "JoyConKit"),
        .executableTarget(
            name: "JoyBridge",
            dependencies: ["JoyConKit", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "JoyBridgeTests", dependencies: ["JoyBridge", "JoyConKit"]),
    ],
    swiftLanguageModes: [.v5]
)
