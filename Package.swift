// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BrowserSelector",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SelectorCore"),
        .executableTarget(name: "BrowserSelector", dependencies: ["SelectorCore"]),
        .testTarget(name: "SelectorCoreTests", dependencies: ["SelectorCore"],
                    resources: [.copy("i18n")]),
        .testTarget(name: "BrowserSelectorTests", dependencies: ["BrowserSelector"])
    ]
)
