// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Switchy",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SwitchyMenuBar", targets: ["SwitchyMenuBar"]),
        .executable(name: "SwitchyWatcher", targets: ["SwitchyWatcher"]),
        .executable(name: "SwitchyAudio", targets: ["SwitchyAudio"]),
    ],
    targets: [
        .executableTarget(
            name: "SwitchyMenuBar",
            path: "Sources/SwitchyMenuBar"
        ),
        .target(
            name: "SwitchyWatcherCore",
            path: "Sources/SwitchyWatcherCore"
        ),
        .executableTarget(
            name: "SwitchyWatcher",
            dependencies: ["SwitchyWatcherCore"],
            path: "Sources/SwitchyWatcher"
        ),
        .executableTarget(
            name: "SwitchyAudio",
            path: "Sources/SwitchyAudio"
        ),
        .testTarget(
            name: "SwitchyMenuBarTests",
            dependencies: ["SwitchyMenuBar"],
            path: "Tests/SwitchyMenuBarTests"
        ),
        .testTarget(
            name: "SwitchyWatcherTests",
            dependencies: ["SwitchyWatcherCore"],
            path: "Tests/SwitchyWatcherTests"
        ),
    ]
)
