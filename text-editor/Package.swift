// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "text-editor",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "text-editor", targets: ["EditorExample"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.10"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.11"),
  ],
  targets: [
    .executableTarget(
      name: "EditorExample",
      dependencies: [.product(name: "SwiftTUI", package: "swift-tui")]
    ),
    .testTarget(
      name: "EditorExampleTests",
      dependencies: [
        "EditorExample",
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
