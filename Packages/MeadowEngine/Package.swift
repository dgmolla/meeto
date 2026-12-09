// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MeadowEngine",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "MeadowEngine", targets: ["MeadowEngine"])],
    targets: [
        .target(name: "MeadowEngine", resources: [.process("Resources"), .copy("Clips")]),
        .testTarget(name: "MeadowEngineTests", dependencies: ["MeadowEngine"]),
    ]
)
