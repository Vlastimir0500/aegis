// swift-tools-version: 6.0
// This package exists to test and benchmark the portable engine on any platform.
// It is NOT the app: the app is AEGIS.xcodeproj, which compiles AEGIS/Core directly.
import PackageDescription

let package = Package(
    name: "AEGISCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "AEGISCore", targets: ["AEGISCore"])],
    targets: [
        .target(name: "AEGISCore", path: "AEGIS/Core"),
        .executableTarget(
            name: "aegis-bench",
            dependencies: ["AEGISCore"],
            path: "Benchmarks/aegis-bench"
        ),
        .testTarget(
            name: "AEGISCoreTests",
            dependencies: ["AEGISCore"],
            path: "Tests/AEGISCoreTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
