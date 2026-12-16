// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "preview-readiness",
  platforms: [.macOS(.v15)],
  products: [
    .executable(
      name: "preview-readiness-terminal",
      targets: ["PreviewReadinessTerminal"]
    )
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", branch: "1.0.0-dev")
  ],
  targets: [
    .executableTarget(
      name: "PreviewReadinessTerminal",
      dependencies: [
        .product(name: "SwiftTUIRuntime", package: "swift-tui"),
        .product(name: "SwiftTUICLI", package: "swift-tui"),
      ]
    ),
    .testTarget(
      name: "PreviewReadinessJourneyTests",
      dependencies: [
        .product(name: "SwiftTUIRuntime", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
