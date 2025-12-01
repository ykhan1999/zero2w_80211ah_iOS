// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "extend",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // An xtool project should contain exactly one library product,
        // representing the main app.
        .library(
            name: "extend",
            targets: ["extend"]
        ),
    ],
    targets: [
        .target(
            name: "extend"
        ),
    ]
)
