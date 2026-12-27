// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "MouseApp",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MouseApp"),
        .testTarget(name: "MouseAppTests", dependencies: ["MouseApp"]),
    ]
)
