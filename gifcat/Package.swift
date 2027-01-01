// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "gifcat",
  platforms: [
    .macOS(.v15),
    .iOS(.v18),
  ],
  products: [
    .executable(
      name: "gifcat",
      targets: ["GifCatApp"]
    ),
    .library(
      name: "GifCat",
      targets: ["GifCat"]
    ),
  ],
  dependencies: [
    .package(url: "https://github.com/SwiftTUI/swift-tui.git", exact: "1.0.0-alpha.12"),
    .package(url: "https://github.com/SwiftTUI/swift-tui-core.git", exact: "1.0.0-alpha.13"),
  ],
  targets: [
    .target(
      name: "GifCat",
      dependencies: [
        .product(name: "SwiftTUIAnimatedImage", package: "swift-tui-core"),
        .product(name: "SwiftTUI", package: "swift-tui"),
      ]
    ),
    .executableTarget(
      name: "GifCatApp",
      dependencies: [
        "GifCat",
        .product(name: "SwiftTUI", package: "swift-tui"),
      ]
    ),
    .testTarget(
      name: "GifCatTests",
      dependencies: [
        "GifCat",
        .product(name: "SwiftTUIAnimatedImage", package: "swift-tui-core"),
        .product(name: "SwiftTUI", package: "swift-tui"),
        .product(name: "SwiftTUITestSupport", package: "swift-tui-core"),
      ]
    ),
  ]
)
