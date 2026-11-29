// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PicPicker",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "PicPickerCore",
            targets: ["PicPickerCore"]
        ),
        .executable(
            name: "PicPicker",
            targets: ["PicPickerApp"]
        )
    ],
    targets: [
        .target(
            name: "PicPickerCore",
            path: "Sources/PicPickerCore",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "PicPickerApp",
            dependencies: ["PicPickerCore"],
            path: "Sources/PicPickerApp",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "PicPickerCoreTests",
            dependencies: ["PicPickerCore"],
            path: "Tests/PicPickerCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
