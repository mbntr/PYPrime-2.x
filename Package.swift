// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PYPrimeApp",
    platforms: [.macOS(.v13)],
    dependencies: [
        // MIT-licensed; reads live per-cluster CPU frequency from the private
        // IOReport framework (same source powermetrics uses) without sudo.
        // Bundled into the app at build time — nothing for the user to install.
        // Vendored (Vendor/swift-soc-metrics) with one patch: its DVFS table
        // loader trusted `acc-clusters` byte 0, which is wrong on the M5
        // (E tier never matched a table) — the vendored copy scans all
        // voltage-statesN-sram keys instead.
        .package(path: "Vendor/swift-soc-metrics"),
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
