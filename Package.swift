// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "FormatForgeCore",
    platforms: [.macOS(.v14)],
    products: [.library(name: "FormatForgeCore", targets: ["FormatForgeCore"])],
    targets: [
        .target(name: "FormatForgeCore", path: "FormatForge/Core"),
        .testTarget(name: "FormatForgeCoreTests", dependencies: ["FormatForgeCore"], path: "Tests/FormatForgeCoreTests")
    ]
)
