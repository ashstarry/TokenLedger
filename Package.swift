// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TokenLedger",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "TokenLedger", targets: ["TokenLedger"])],
    targets: [
        .target(name: "TokenCore"),
        .executableTarget(name: "TokenLedger", dependencies: ["TokenCore"], resources: [.process("Resources")]),
        .testTarget(name: "TokenCoreTests", dependencies: ["TokenCore"])
    ]
)
