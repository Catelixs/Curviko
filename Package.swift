// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Curviko",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Curviko", path: "Sources/Curviko")]
)
