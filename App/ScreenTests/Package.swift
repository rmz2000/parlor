// swift-tools-version: 6.0
import PackageDescription

// Tests that need a real screen laid out on iOS. The app's own source files
// are linked into Sources/, so these run against the shipping views without
// adding a test target to the Xcode project. To run them, from this folder:
//
//   xcodebuild test -scheme ScreenTests-Package -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
let package = Package(
    name: "ScreenTests",
    platforms: [.iOS("18.0")],
    dependencies: [.package(path: "../../Parlor")],
    targets: [
        .target(
            name: "BlackjackScreen",
            dependencies: [.product(name: "ParlorCore", package: "Parlor")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "BlackjackScreenTests",
            dependencies: ["BlackjackScreen"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
