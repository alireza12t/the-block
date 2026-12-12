// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AuctionKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "AuctionKit", targets: ["AuctionKit"])
    ],
    targets: [
        .target(
            name: "AuctionKit",
            resources: [.process("Resources/vehicles.json")]
        ),
        .testTarget(name: "AuctionKitTests", dependencies: ["AuctionKit"])
    ],
    swiftLanguageModes: [.v6]
)
