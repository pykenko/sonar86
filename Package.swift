// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sonar86",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Sonar86",
            path: "Sources/Sonar86"
        ),
        // Optional extension, started by Sonar86 when enabled in Settings
        .executableTarget(
            name: "Sonar86Discord",
            path: "Extensions/DiscordPresence"
        ),
    ]
)
