import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import TerminalWorkspace

@MainActor
struct TerminalWorkspacePaletteStyleTests {
  @Test("Ctrl+K opens the workspace palette even when there are no terminal panes")
  func sceneShortcut() throws {
    // Capture the requested tab without mounting a real child shell.
    let proposal = WorkspaceProposal()
    let harness = try RunLoopTestHarness(
      size: .init(width: 80, height: 28),
      keyCommands: { _ in TerminalWorkspaceCommands() }
    ) {
      TerminalWorkspaceView(
        workspace: Binding(get: { .init(tabs: []) }, set: { proposal.workspace = $0 }))
    }
    defer { harness.shutdown() }
    #expect(harness.lines.joined().contains("No workspace tabs"))
    try harness.press(.init(.character("k"), modifiers: .ctrl))
    #expect(harness.lines.joined().contains("Workspace commands"))
    #expect(harness.lines.joined().contains("Split pane right"))
    try harness.press(.init(.escape))
    #expect(!harness.lines.joined().contains("Workspace commands"))

    try harness.press(.init(.character("k"), modifiers: .ctrl))
    try harness.paste("new shell tab")
    #expect(harness.lines.joined().contains("New shell tab"))
    #expect(!harness.lines.joined().contains("Split pane right"))
    try harness.press(.init(.tab))
    try harness.press(.init(.return))
    #expect(proposal.workspace.tabs.map(\.title) == ["tab-1"])
    #expect(!harness.lines.joined().contains("Workspace commands"))
  }

  @Test("workspace palette keeps its header, filter, descriptions, and cancel affordance")
  func composition() {
    let snapshot = ViewTestRenderer().render(
      Text("Base")
        .paletteCommand(name: "Split pane right", description: "Alt+V", action: {})
        .paletteCommand(name: "Close focused pane", isEnabled: false, action: {})
        .paletteSheet("Workspace commands", isPresented: .constant(true))
        .paletteStyle(TerminalWorkspacePaletteStyle()),
      context: .init(identity: Identity(components: ["WorkspacePalette"])),
      proposal: .init(width: 72, height: 24))
    let text = snapshot.rasterSurface.lines.joined(separator: "\n")
    #expect(text.contains("Workspace commands"))
    #expect(text.contains("Enter to run"))
    #expect(text.contains("Filter commands"))
    #expect(text.contains("Split pane right"))
    #expect(text.contains("Alt+V"))
    #expect(text.contains("Close focused pane"))
    #expect(text.contains("Cancel"))
    #expect(!text.contains("×"))
  }

  @Test("workspace palette retains its empty result message")
  func emptyCommands() {
    let snapshot = ViewTestRenderer().render(
      Text("Base")
        .paletteSheet("Workspace commands", isPresented: .constant(true))
        .paletteStyle(TerminalWorkspacePaletteStyle()),
      context: .init(identity: Identity(components: ["WorkspacePalette"])),
      proposal: .init(width: 72, height: 24))
    #expect(snapshot.rasterSurface.lines.joined().contains("No matches"))
  }
}

@MainActor
private final class WorkspaceProposal {
  var workspace = TerminalWorkspaceState(tabs: [])
}
