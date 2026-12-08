// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SurfCore",
    // Matches the app (project.yml deploymentTarget iOS 16). Without it SwiftPM assumes iOS 12 and the device build
    // rejects async/await. Ignored on Linux.
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "SurfCore", targets: ["SurfCore"])],
    targets: [
        .target(name: "SurfCore"),
        .testTarget(name: "SurfCoreTests", dependencies: ["SurfCore"]),
    ]
)
