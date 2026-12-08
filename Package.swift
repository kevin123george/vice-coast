// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ViceCoast",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ViceCoast", targets: ["ViceCoast"])
    ],
    targets: [
        .executableTarget(
            name: "ViceCoast",
            path: "Sources/ViceCoast",
            resources: [
                .copy("Resources/bamberg-map-data.json"),
                .copy("Resources/bamberg-terrain.json")
            ]
        )
    ]
)
