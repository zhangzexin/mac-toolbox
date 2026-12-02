// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacToolbox",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MacToolbox", targets: ["MacToolbox"])],
    targets: [
        .target(name: "ToolboxCore"),
        .executableTarget(name: "MacToolbox", dependencies: ["ToolboxCore"]),
        .executableTarget(name: "CoreChecks", dependencies: ["ToolboxCore"], path: "Tests/ToolboxCoreTests")
    ],
    swiftLanguageModes: [.v6]
)
