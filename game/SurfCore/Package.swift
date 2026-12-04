// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SurfCore",
    products: [.library(name: "SurfCore", targets: ["SurfCore"])],
    targets: [
        .target(name: "SurfCore"),
        .testTarget(name: "SurfCoreTests", dependencies: ["SurfCore"]),
    ]
)
