// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChyrenCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "ChyrenCore", targets: ["ChyrenCore"])],
    targets: [
        .target(name: "ChyrenCore", path: "Sources/ChyrenCore"),
        .testTarget(name: "ChyrenCoreTests", dependencies: ["ChyrenCore"], path: "Tests/ChyrenCoreTests")
    ]
)
