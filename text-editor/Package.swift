// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "text-editor",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "text-editor", targets: ["EditorExample"])
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev")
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
        .product(name: "SwiftTUITestSupport", package: "swift-tui"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
