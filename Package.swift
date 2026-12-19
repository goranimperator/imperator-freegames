// swift-tools-version:6.4
import PackageDescription

let package = Package(
    name: "ImperatorFreeGames",
    // macOS 27.3, as for every Imperator app. The SDK stamp that decides which
    // generation of AppKit controls gets drawn is applied by the Makefile
    // through -Xlinker -platform_version, not here.
    platforms: [.macOS("27.3")],
    targets: [
        .executableTarget(
            name: "ImperatorFreeGames",
            path: "Sources/ImperatorFreeGames",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
