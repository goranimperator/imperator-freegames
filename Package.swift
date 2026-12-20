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
            // The Xcode 27 template settings: everything is @MainActor unless it says
            // otherwise, the two features behind approachable concurrency, and imports
            // each file has to name itself. What runs off the main actor says so with
            // `nonisolated` or `@concurrent`: the notification callbacks and what they
            // call, the glyph's drawing handler, and the login item read.
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ]
        )
    ]
)
