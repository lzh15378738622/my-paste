// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "myPaste",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .target(
            name: "myPasteCore",
            path: "Sources/myPasteCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "myPaste",
            dependencies: ["myPasteCore"],
            path: "Sources/myPaste",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // 自包含测试运行器:本机 CLT 无 XCTest / Swift Testing 运行不可用,
        // 用它跑存储层单元测试:swift run myPasteTestRunner
        .executableTarget(
            name: "myPasteTestRunner",
            dependencies: ["myPasteCore"],
            path: "Sources/myPasteTestRunner",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "myPasteTests",
            dependencies: ["myPasteCore"],
            path: "Tests/myPasteTests",
            swiftSettings: [
                // CLT(无 Xcode)环境:SPM 只传 -I 找不到 Testing.framework,补 -F;
                // 且本机 CLT 的 _Testing_Foundation overlay 缺 swiftmodule,需禁用
                // cross-import overlays。装了 Xcode 的机器上这些选项无副作用。
                .unsafeFlags(
                    [
                        "-F", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                        "-disable-cross-import-overlays",
                    ],
                    .when(platforms: [.macOS])
                )
            ],
            linkerSettings: [
                .unsafeFlags(
                    [
                        "-Xlinker", "-F", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                        "-Xlinker", "-framework", "-Xlinker", "Testing",
                        "-Xlinker", "-rpath", "-Xlinker", "/Library/Developer/CommandLineTools/Library/Developer/Frameworks",
                    ],
                    .when(platforms: [.macOS])
                )
            ]
        )
    ]
)
