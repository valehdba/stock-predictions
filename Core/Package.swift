// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StockCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "StockCore", targets: ["StockCore"])],
    targets: [
        .target(name: "StockCore"),
        // Self-check runner (XCTest is unavailable without full Xcode): `swift run verify`
        .executableTarget(name: "verify", dependencies: ["StockCore"]),
        // Offline weight tuning with a train/test split: `swift run -c release tune`
        .executableTarget(name: "tune", dependencies: ["StockCore"]),
    ]
)
