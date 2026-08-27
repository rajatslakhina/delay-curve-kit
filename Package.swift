// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "DelayCurveKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9)
    ],
    products: [
        .library(name: "DelayCurveKit", targets: ["DelayCurveKit"]),
        .library(name: "DelayCurveShape", targets: ["DelayCurveShape"]),
        .executable(name: "DelayCurveDemo", targets: ["DelayCurveDemo"])
    ],
    dependencies: [
        .package(url: "https://github.com/rajatslakhina/delay-shape-kit.git", from: "1.0.1")
    ],
    targets: [
        .target(
            name: "DelayCurveKit",
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .target(
            name: "DelayCurveShape",
            dependencies: [
                "DelayCurveKit",
                .product(name: "DelayShapeKit", package: "delay-shape-kit")
            ],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .executableTarget(
            name: "DelayCurveDemo",
            dependencies: [
                "DelayCurveKit",
                "DelayCurveShape",
                .product(name: "DelayShapeKit", package: "delay-shape-kit")
            ],
            swiftSettings: [.enableUpcomingFeature("StrictConcurrency")]
        ),
        .testTarget(
            name: "DelayCurveKitTests",
            dependencies: [
                "DelayCurveKit",
                "DelayCurveShape",
                .product(name: "DelayShapeKit", package: "delay-shape-kit")
            ]
        )
    ]
)
