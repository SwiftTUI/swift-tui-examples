import Foundation
import Testing

@Suite("public dependency contract")
struct ManifestContractTests {
  @Test("committed resolution contains released remote pins")
  func resolvedDependencies() throws {
    let packageRoot = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    guard !isDisposableCoordinationOverlay(packageRoot) else { return }
    let semanticGate = packageRoot.appendingPathComponent(
      "Scripts/check_manifest_contract.py"
    )
    #expect(
      FileManager.default.fileExists(atPath: semanticGate.path),
      "The focused gate must validate `swift package dump-package` outside `swift test`."
    )
    try validateResolvedDependencies(at: packageRoot)
  }

  private func isDisposableCoordinationOverlay(_ packageRoot: URL) -> Bool {
    if ProcessInfo.processInfo.environment["SWIFTTUI_CHECKOUT"] != nil {
      return true
    }
    return packageRoot.deletingLastPathComponent().lastPathComponent
      .hasPrefix("mrkdwn-overlay.")
  }

  private func validateResolvedDependencies(at packageRoot: URL) throws {
    let lockURL = packageRoot.appendingPathComponent("Package.resolved")
    let data = try Data(contentsOf: lockURL)
    let root = try #require(
      try JSONSerialization.jsonObject(with: data) as? [String: Any]
    )
    #expect(root["version"] as? Int == 3)
    let pins = try #require(root["pins"] as? [[String: Any]])

    // Read the versions from the manifest, but check each provider URL
    // independently so a change in ownership cannot silently pass.
    let manifest = try String(
      contentsOf: packageRoot.appendingPathComponent("Package.swift"), encoding: .utf8
    )
    let expected = [
      "swift-markdown": "https://github.com/swiftlang/swift-markdown.git",
      "swift-tui": "https://github.com/SwiftTUI/swift-tui.git",
      "swift-tui-core": "https://github.com/SwiftTUI/swift-tui-core.git",
    ]
    let exactPins = exactRequirements(in: manifest)
    let markdown = try #require(
      manifest.firstMatch(
        of:
          /\.package\(\s*url:\s*"https:\/\/github\.com\/swiftlang\/swift-markdown\.git"\s*,\s*\.upToNextMinor\(from:\s*"([^"]+)"\)\s*\)/
      )
    )
    let identities = Set(pins.compactMap { $0["identity"] as? String })
    #expect(Set(expected.keys).isSubset(of: identities))
    for pin in pins {
      let identity = try #require(pin["identity"] as? String)
      #expect(pin["kind"] as? String == "remoteSourceControl")
      let state = try #require(pin["state"] as? [String: Any])
      #expect(state["version"] as? String != nil)
      #expect(state["branch"] == nil)
      #expect(state["revision"] as? String != nil)
      if let url = expected[identity] {
        #expect(pin["location"] as? String == url)
        let version =
          identity == "swift-markdown" ? String(markdown.1) : try #require(exactPins[url])
        #expect(state["version"] as? String == version)
      }
    }
  }

  @Test("exact alpha requirements exclude ranges and branches")
  func alphaRequirements() {
    let manifest = """
      .package(url: "core", exact: "1.0.0-alpha.2")
      .package(url: "other", from: "1.0.0-alpha.2")
      .package(url: "development", branch: "main")
      """
    #expect(exactRequirements(in: manifest) == ["core": "1.0.0-alpha.2"])
  }

  private func exactRequirements(in manifest: String) -> [String: String] {
    let declaration = /\.package\(\s*url:\s*"([^"]+)"\s*,\s*exact:\s*"([^"]+)"\s*\)/
    return Dictionary(
      manifest.matches(of: declaration).map { (String($0.1), String($0.2)) },
      uniquingKeysWith: { first, _ in first }
    )
  }
}
