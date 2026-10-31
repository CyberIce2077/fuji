// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "fuji",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "fuji", path: "Sources")]
)
