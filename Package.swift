// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WaoAo",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "WaoAo",
            path: "Sources/WaoAo"
        )
    ]
)
