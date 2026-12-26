// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CallDeck",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CallDeckMenuBar", targets: ["CallDeckMenuBar"]),
        .executable(name: "CallDeckWatcher", targets: ["CallDeckWatcher"]),
        .executable(name: "CallDeckAudio", targets: ["CallDeckAudio"]),
    ],
    targets: [
        .executableTarget(
            name: "CallDeckMenuBar",
            path: "Sources/CallDeckMenuBar"
        ),
        .executableTarget(
            name: "CallDeckWatcher",
            path: "Sources/CallDeckWatcher"
        ),
        .executableTarget(
            name: "CallDeckAudio",
            path: "Sources/CallDeckAudio"
        ),
    ]
)
