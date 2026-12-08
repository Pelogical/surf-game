// swift-tools-version:5.9
// The front end's state: which screen is up, what the player last picked, how rewards are shown, the Free Surf
// session totals and the shop's hold-to-buy. Foundation only, no graphics and no game rules, so it builds and tests on
// Linux (the surf-frontend workflow) as well as in the app. The app draws it (game/App/FrontEnd).
import PackageDescription

let package = Package(
    name: "SurfFrontEnd",
    products: [.library(name: "SurfFrontEnd", targets: ["SurfFrontEnd"])],
    targets: [
        .target(name: "SurfFrontEnd"),
        .testTarget(name: "SurfFrontEndTests", dependencies: ["SurfFrontEnd"]),
    ]
)
