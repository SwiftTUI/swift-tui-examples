import SwiftTUI

@main
struct EditorExample: App {
  init() {}

  var body: some Scene {
    WindowGroup("Field Notes") {
      NotesView()
    }
  }
}

struct NotesView: View {
  @Environment(\.requestTermination) private var quit
  @State private var notes = """
    Low tide at sunrise
    A heron waited among the reeds. Across the inlet, a second heron stood on the old jetty.
    Try Find with “heron”, or check the spelling of teh.
    """
  @State private var selection: TextEditorSelection? = .caret(at: 0)
  @State private var classic = false

  var body: some View {
    TextEditorReader { actions in
      VStack(alignment: .leading, spacing: 1) {
        Text("Field Notes").bold().accessibilityRole(.heading(level: 1))
        TextEditor(text: $notes, selection: $selection)
          .textEditorStyle(.plain)
          .textEditingKeymap(classic ? .classic : .automatic)
          .accessibilityLabel("Field notes")
          .accessibilityHint("Tab reaches Edit, Find, Undo and Spelling")
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        HStack(spacing: 1) {
          Button("Edit") { actions.perform(.editMenu) }
          Button("Find") { actions.perform(.find) }
          Button("Undo") { actions.perform(.undo) }
          Button("Spelling") { actions.perform(.checkSpelling) }
          Toggle("Classic Ctrl+A", isOn: $classic).toggleStyle(.checkbox)
          Button("Quit") { _ = quit() }
        }
        ShortcutHelp(actions: actions)
        Text(selectionSummary).accessibilityRole(.status)
      }
      .padding(1)
    }
  }

  private var selectionSummary: String {
    guard let selection else { return "At document end" }
    if selection.range.isEmpty { return "Caret at \(selection.head)" }
    return "\(selection.range.count) selected · Head at \(selection.head)"
  }
}

/// Query the active editor after it has registered in this reader. The
/// shortcuts can change with the keyboard convention and available actions.
private struct ShortcutHelp: View {
  let actions: TextEditorActions

  var body: some View {
    let commands: [TextEditingCommand] = [.editMenu, .find, .undo, .redo]
    let hints = commands.compactMap { command -> String? in
      guard let shortcut = actions.shortcuts(for: command).first else { return nil }
      return "\(command.displayName) \(shortcut)"
    }
    Text(hints.isEmpty ? "Tab to Edit for all commands" : hints.joined(separator: "   "))
      .foregroundStyle(.muted)
  }
}
