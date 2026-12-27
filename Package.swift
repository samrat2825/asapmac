// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacPad",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1"),
        .package(url: "https://github.com/TelemetryDeck/SwiftSDK", from: "2.9.0"),
    ],
    targets: [
        .executableTarget(name: "MacPad",
                          dependencies: [.product(name: "Sparkle", package: "Sparkle"), .product(name: "TelemetryDeck", package: "SwiftSDK")],
                          path: "Sources/MacPad",
                          // Where bundle.sh puts Sparkle.framework inside the app.
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "MacPadTests", dependencies: ["MacPad"], path: "Tests/MacPadTests"),
    ]
)
