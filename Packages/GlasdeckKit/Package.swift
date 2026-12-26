// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GlasdeckKit",
    platforms: [.macOS(.v26)],
    products: [.library(name: "GlasdeckKit", targets: ["GlasdeckKit"])],
    targets: [
        .target(name: "GlasdeckKit"),
        .testTarget(name: "GlasdeckKitTests", dependencies: ["GlasdeckKit"]),
    ]
)
