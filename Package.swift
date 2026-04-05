// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ChargerWatcher",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ChargerWatcher",
            path: "Sources/ChargerWatcher"
        )
    ]
)
