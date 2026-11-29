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
            ]
        ),
        .executableTarget(
            name: "PicPickerApp",
            dependencies: ["PicPickerCore"],
            path: "Sources/PicPickerApp"
        ),
        .testTarget(
            name: "PicPickerCoreTests",
            dependencies: ["PicPickerCore"],
            path: "Tests/PicPickerCoreTests"
        )
    ]
)
