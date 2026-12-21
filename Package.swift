// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sonar86",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Sonar86",
            path: "Sources/Sonar86"
        )
    ]
)
