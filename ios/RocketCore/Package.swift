// swift-tools-version:5.10
import PackageDescription

// RocketCore: everything in Rocket that is plain logic (no screens).
// It builds and tests on Linux too, so it can be checked without a Mac.
let package = Package(
    name: "RocketCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "RocketCore", targets: ["RocketCore"])],
    targets: [
        .target(name: "RocketCore"),
        .testTarget(name: "RocketCoreTests", dependencies: ["RocketCore"]),
    ]
)
