import SwiftTUI
import Testing

@testable import GalleryDemoViews

// Keep the shell small even as the registry grows. A deeply wrapped tuple of
// nineteen tabs previously exhausted the main-thread stack on Presentation Lab.
@MainActor
@Suite
struct GalleryShellDepthTests {
  @Test(
    "the shell renders every tab at the app's real depth",
    arguments: GalleryView.GalleryTab.allCases
  )
  func shellRendersEveryTab(tab: GalleryView.GalleryTab) {
    let size = CellSize(width: 120, height: 60)
    var env = EnvironmentValues()
    env.terminalSize = size
    let artifacts = DefaultRenderer().render(
      GalleryView(initialTab: tab),
      context: .init(
        identity: Identity(components: [.named("GalleryShellDepth")]),
        environmentValues: env
      ),
      proposal: .init(width: size.width, height: size.height)
    )
    // The strip overflows at this width, so a tab's title is not always
    // visible; the toolbar item is, and the point of the test is that the
    // render completed at all.
    let surface = artifacts.rasterSurface.lines.joined(separator: "\n")
    #expect(surface.contains("⌃K Palette"), "the shell did not render for \(tab)")
  }
}
