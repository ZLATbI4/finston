// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FinstonCore",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "FinstonCore", targets: ["FinstonCore"])],
    targets: [
        .systemLibrary(name: "CZlib"),
        .target(name: "FinstonCore", dependencies: ["CZlib"]),
        .testTarget(name: "FinstonCoreTests", dependencies: ["FinstonCore"], resources: [.copy("Fixtures")])
    ]
)
