// swift-tools-version: 6.2
import PackageDescription

// StillsCore is pure Swift + Foundation so it builds and tests on Linux as well as Apple
// platforms. Every other module uses Apple-only frameworks (AVFoundation, Vision, Speech,
// FoundationModels, SwiftData, SwiftUI, PhotoKit) and is only declared when the manifest is
// evaluated on an Apple host.

let core: Target = .target(
    name: "StillsCore",
    path: "Sources/StillsCore",
    swiftSettings: [.swiftLanguageMode(.v6)]
)

let coreTests: Target = .testTarget(
    name: "StillsCoreTests",
    dependencies: ["StillsCore"],
    path: "Tests/StillsCoreTests",
    resources: [.copy("Fixtures")],
    swiftSettings: [.swiftLanguageMode(.v6)]
)

var targets: [Target] = [core, coreTests]
var products: [Product] = [
    .library(name: "StillsCore", targets: ["StillsCore"])
]

#if canImport(Darwin)
// Apple-only modules. Swift 5 language mode keeps strict-concurrency diagnostics as warnings
// for code that talks to older Objective-C frameworks (AVFoundation, PhotoKit).
let appleSettings: [SwiftSetting] = [.swiftLanguageMode(.v5)]

targets += [
    .target(
        name: "StillsMedia",
        dependencies: ["StillsCore"],
        path: "Sources/StillsMedia",
        swiftSettings: appleSettings
    ),
    .target(
        name: "StillsAI",
        dependencies: ["StillsCore"],
        path: "Sources/StillsAI",
        swiftSettings: appleSettings
    ),
    .target(
        name: "StillsData",
        dependencies: ["StillsCore"],
        path: "Sources/StillsData",
        swiftSettings: appleSettings
    ),
    .target(
        name: "StillsImport",
        dependencies: ["StillsCore", "StillsMedia", "StillsAI", "StillsData"],
        path: "Sources/StillsImport",
        swiftSettings: appleSettings
    ),
    .target(
        name: "StillsUI",
        dependencies: ["StillsCore", "StillsData", "StillsImport"],
        path: "Sources/StillsUI",
        swiftSettings: appleSettings
    ),
]
products += [
    .library(name: "StillsMedia", targets: ["StillsMedia"]),
    .library(name: "StillsAI", targets: ["StillsAI"]),
    .library(name: "StillsData", targets: ["StillsData"]),
    .library(name: "StillsImport", targets: ["StillsImport"]),
    .library(name: "StillsUI", targets: ["StillsUI"]),
]
#endif

let package = Package(
    name: "StillsKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: products,
    targets: targets
)
