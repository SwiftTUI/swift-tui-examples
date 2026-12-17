import SwiftTUI

@main
struct ComposerExample: App {
  init() {}

  var body: some Scene {
    WindowGroup("Local Composer") {
      ComposerView()
    }
  }
}

struct ComposerView: View {
  @Environment(\.requestTermination) private var quit
  @State private var draft = ""
  @State private var selection: TextEditorSelection?
  @State private var sent: [String] = []
  @State private var recalled: Int?
  @State private var unfinished: String?
  @State private var status = "Send a message here, then press Up to recall it."

  var body: some View {
    TextEditorReader { actions in
      VStack(alignment: .leading, spacing: 1) {
        Text("Local Composer").bold().accessibilityRole(.heading(level: 1))
        Text("Return sends · Shift+Return inserts a line when available")
        TextEditor(text: $draft, selection: $selection)
          .textEditorStyle(DraftStyle())
          .textEditingKeymap(
            .automatic
              .binding(.return, to: .submit)
              .binding(.return, modifiers: .command, to: .submit)
              .binding(.return, modifiers: .ctrl, to: .submit)
              .binding(.return, modifiers: .shift, to: .insertNewline)
          )
          .onSubmit(send)
          .onTextEditorBoundary(recall)
          .accessibilityLabel("Message")
          .accessibilityHint("Tab to Insert Newline if Shift and Return arrive as Return")
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        HStack(spacing: 1) {
          Button("Edit") { actions.perform(.editMenu) }
          Button("Insert Newline") { actions.perform(.insertNewline) }
          Button("Send") { actions.perform(.submit) }.buttonStyle(.borderedProminent)
          Button("Quit") { _ = quit() }
        }
        Text(status).accessibilityRole(.status)
      }
      .padding(1)
    }
  }

  // Delivery stays in this process. A real app can enqueue the draft here.
  private func send() {
    guard !draft.isEmpty else {
      status = "Type a message before sending."
      return
    }
    sent.append(draft)
    status = "Sent locally · Message \(sent.count) · \(draft.count) characters"
    draft = ""
    selection = .caret(at: 0)
    recalled = nil
    unfinished = nil
  }

  // The editor decides whether the caret is at a displayed row boundary.
  // Keep the unsent draft only while browsing the local message history.
  private func recall(_ boundary: TextEditorBoundary) -> KeyPressResult {
    switch boundary {
    case .upAtFirstRow:
      let index = recalled ?? sent.count
      guard index > 0 else { return .ignored }
      if recalled == nil { unfinished = draft }
      recalled = index - 1
      draft = sent[index - 1]
      status = "Recalled message \(index) of \(sent.count)"
    case .downAtLastRow:
      guard let index = recalled else { return .ignored }
      if index + 1 < sent.count {
        recalled = index + 1
        draft = sent[index + 1]
        status = "Recalled message \(index + 2) of \(sent.count)"
      } else {
        recalled = nil
        draft = unfinished ?? ""
        unfinished = nil
        status = "Restored the unsent draft"
      }
    }
    selection = .caret(at: draft.count)
    return .handled
  }
}

/// Surround the editor's protected slot so it keeps its caret, scrolling,
/// focused commands and accessibility semantics.
private struct DraftStyle: TextEditorStyle, Equatable {
  func makeBody(configuration: TextEditorStyleConfiguration) -> some View {
    let emphasized = configuration.isFocused && configuration.showsFocusEffect
    let ink = configuration.styleEnvironment.theme.color(for: emphasized ? .tint : .muted)
    configuration.editorContent
      .padding(.init(horizontal: 1))
      .border(ink, placement: .outset)
  }
}
