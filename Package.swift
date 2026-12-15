// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Kiko",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Kiko",
            resources: [.copy("Sprites")]
        )
    ]
)
