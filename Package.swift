// swift-tools-version:6.0
import PackageDescription

let swiftUIFlags: [SwiftSetting] = [
    .unsafeFlags(["-Xfrontend", "-disable-round-trip-debug-types"])
]

let package = Package(
    name: "Saylo",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "saylo-cli", targets: ["SayloCLI"]),
        .executable(name: "Saylo", targets: ["SayloApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.7")
    ],
    targets: [
        .target(
            name: "SayloCore",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio")
            ],
            path: "Sources/SayloCore"
        ),
        .target(
            name: "DesignSystem",
            path: "Sources/SayloApp/Design",
            swiftSettings: swiftUIFlags
        ),
        .executableTarget(
            name: "SayloApp",
            dependencies: ["SayloCore", "DesignSystem"],
            path: "Sources/SayloApp",
            exclude: ["Design"],
            resources: [
                .copy("Resources")
            ],
            swiftSettings: swiftUIFlags + [
                .swiftLanguageMode(.v5),
                .unsafeFlags(["-swift-version", "5"])
            ]
        ),
        .executableTarget(
            name: "SayloCLI",
            dependencies: ["SayloCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .unsafeFlags(["-swift-version", "5"])
            ]
        ),
        .testTarget(name: "SayloCoreTests", dependencies: ["SayloCore"]),
    ]
)
