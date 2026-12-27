// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ClickNoDrag",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "ClickNoDrag"),
        .testTarget(name: "ClickNoDragTests", dependencies: ["ClickNoDrag"]),
    ]
)
