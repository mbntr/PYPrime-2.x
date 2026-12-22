// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PYPrimeApp",
    platforms: [.macOS(.v13)],
    dependencies: [
        // MIT-licensed; reads live per-cluster CPU frequency from the private
        // IOReport framework (same source powermetrics uses) without sudo.
        // Bundled into the app at build time — nothing for the user to install.
        .package(url: "https://github.com/GoodOlClint/swift-soc-metrics.git", from: "0.4.0"),
    ],
    targets: [
        .target(
            name: "PYPrimeCore",
            dependencies: [],
            path: "src/PYPrimeCore",
            sources: ["PYPrimeCalcGen.c", "PYPrimeSizes.c"],
            publicHeadersPath: "include",
            // No -arch flag: SwiftPM passes the slice architecture itself,
            // so this target builds for arm64 and x86_64 alike.
            cSettings: [
                .unsafeFlags(["-O3"])
            ]
        ),
        .executableTarget(
            name: "PYPrimeApp",
            dependencies: [
                "PYPrimeCore",
                .product(name: "SoCMetrics", package: "swift-soc-metrics"),
            ],
            path: "src/PYPrimeApp/Sources/PYPrimeApp"
        ),
    ]
)
