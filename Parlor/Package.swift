// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Parlor",
    platforms: [.iOS("18.0"), .macOS(.v14)],
    products: [
        .library(name: "ParlorCore", targets: ["ParlorCore"]),
    ],
    targets: [
        .target(name: "ParlorCore"),
        .testTarget(name: "ParlorCoreTests", dependencies: ["ParlorCore"]),
    ]
)
