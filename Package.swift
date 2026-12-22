// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "XBridge",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "XBridge", dependencies: ["Core"]),
        .testTarget(name: "CoreTests", dependencies: ["Core"], exclude: ["Posts"]),
    ],
    swiftLanguageModes: [.v5]
)
