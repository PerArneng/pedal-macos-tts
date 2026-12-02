// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "PedalMacOSTTS",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PedalMacOSTTS", targets: ["PedalMacOSTTS"]),
    ],
    dependencies: [
        .package(url: "https://github.com/Neywa-Labs/mlx-audio-swift.git", branch: "main"),
    ],
    targets: [
        // Protocols and value models only. No behaviour.
        .target(name: "PedalMacOSTTSInterfaces"),
        // Pure logic plus thin edges (UserDefaults, Network, AVAudioEngine, FileManager, os.Logger).
        .target(name: "PedalMacOSTTSModules", dependencies: ["PedalMacOSTTSInterfaces"]),
        // The only target that imports MLX.
        .target(
            name: "PedalMacOSTTSKokoro",
            dependencies: [
                "PedalMacOSTTSInterfaces",
                .product(name: "MLXAudioTTS", package: "mlx-audio-swift"),
                .product(name: "MLXAudioCore", package: "mlx-audio-swift"),
            ]
        ),
        // The menu bar app and the composition root.
        .executableTarget(
            name: "PedalMacOSTTS",
            dependencies: ["PedalMacOSTTSInterfaces", "PedalMacOSTTSModules", "PedalMacOSTTSKokoro"]
        ),
        .testTarget(name: "PedalMacOSTTSTests", dependencies: ["PedalMacOSTTSInterfaces", "PedalMacOSTTSModules"]),
    ]
)
