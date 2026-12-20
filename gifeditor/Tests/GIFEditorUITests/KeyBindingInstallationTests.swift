import Foundation
import GIFEditorCore
import SwiftTUI
@_spi(Testing) import SwiftTUIRuntime
@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import GIFEditorUI

extension SwiftTUIRuntime.RunLoop where State == Int {
  /// Direct run-loop tests use the same declaration as the app's window.
  func runEditor() async throws -> RunLoopResult<Int> {
    installKeyCommands { GIFEditorCommands() }
    return try await run()
  }
}

/// Compare the shortcuts installed for the mounted editor with its catalog.
/// This catches missing declarations and chords owned by the wrong action.
@MainActor
@Suite("GIF editor keybinding installation", .serialized)
struct KeyBindingInstallationTests {
  /// The chords the catalog says are registered as `KeyCommand`s.
  private static var declaredChordCommandChords: Set<EditorKeyChord> {
    var chords: Set<EditorKeyChord> = []
    for entry in KeyBindingCatalog.entries where entry.dispatch == .keyCommand {
      chords.formUnion(entry.chords)
    }
    return chords
  }

  private static var declaredChordCommands: Set<EditorCommand> {
    Set(
      KeyBindingCatalog.entries
        .filter { $0.dispatch == .keyCommand }
        .map(\.command)
    )
  }

  @Test("the editor installs exactly the chords the catalog declares")
  func editorInstallsExactlyTheDeclaredChords() throws {
    InstalledKeyCommands.reset()
    try renderEditor()

    let installed = InstalledKeyCommands.chords
    let declared = Self.declaredChordCommandChords

    let missing = declared.subtracting(installed).map(\.display).sorted()
    #expect(
      missing.isEmpty,
      "the catalog declares \(missing.joined(separator: ", ")) but no binding site installs it"
    )

    // The reverse can only happen by installing a command under a chord
    // it does not own, which `KeyCommand.init(_:chord:action:)` traps on — so this
    // is a belt-and-braces check that the trap has not been loosened.
    let unexpected = installed.subtracting(declared).map(\.display).sorted()
    #expect(
      unexpected.isEmpty,
      "installed but not declared: \(unexpected.joined(separator: ", "))"
    )

    #expect(InstalledKeyCommands.commands == Self.declaredChordCommands)
  }

  /// Guards the guard. If the recorder silently stopped recording — the
  /// one way the check above could pass vacuously — the counts would
  /// both be zero and everything would look fine.
  @Test("the installation recorder actually sees the editor's bindings")
  func recorderIsNotVacuous() throws {
    InstalledKeyCommands.reset()
    #expect(InstalledKeyCommands.chords.isEmpty)
    try renderEditor()
    #expect(InstalledKeyCommands.chords.count > 30)
  }

  /// Renders the editor into a throwaway state directory.
  ///
  /// The directory matters even for a one-shot render: `EditingSession`
  /// reads the recents list at construction, and a test that read the
  /// developer's real `~/.config/halfcell/` would be reading whatever
  /// they last opened.
  private func renderEditor() throws {
    let directory = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("halfcell-keybindings-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }

    let harness = try RunLoopTestHarness(
      size: .init(width: 80, height: 24),
      keyCommands: { _ in GIFEditorCommands() }
    ) {
      EditorView(
        document: GIFDocument.blank(size: .init(width: 8, height: 8)),
        stateDirectory: directory
      )
    }
    harness.shutdown()
  }
}
