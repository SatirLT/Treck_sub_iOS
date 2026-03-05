// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TreckSubscriptions",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "TreckSubscriptions",
            targets: ["TreckSubscriptions"]
        )
    ],
    dependencies: [],
    targets: [
        .target(
            name: "TreckSubscriptions",
            dependencies: [],
            path: "Sources/TreckSubscriptions",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "TreckSubscriptionsTests",
            dependencies: ["TreckSubscriptions"],
            path: "Tests/TreckSubscriptionsTests"
        )
    ]
)
