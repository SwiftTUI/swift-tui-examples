import SwiftTUICLI

struct HistoryPicker: View {
  @Environment(\.terminalSize) private var size
  @Environment(\.requestTermination) private var quit
  @State private var search: Search
  let choose: @MainActor @Sendable (String) -> Void

  init(commands: [String], choose: @escaping @MainActor @Sendable (String) -> Void) {
    _search = State(initialValue: Search(commands: commands))
    self.choose = choose
  }

  var body: some View {
    let header = size.height >= 3
    let rows = size.height - (header ? 2 : 1)
    VStack(alignment: .leading, spacing: 0) {
      if header {
        HStack(spacing: 1) {
          Text("History").bold()
          Text("\(search.matches.isEmpty ? 0 : search.selection + 1)/\(search.matches.count)")
            .foregroundStyle(.cyan)
          Spacer()
          if size.width >= 53 {
            Text("↑↓ move   Enter select   Esc cancel").foregroundStyle(.secondary)
          }
        }
        .frame(height: 1)
      }
      HStack(spacing: 1) {
        Text("/").foregroundStyle(.cyan)
        TextField(
          "Search commands", text: Binding(get: { search.query }, set: { search.update($0) })
        )
        .textFieldStyle(.plain)
        .accessibilityLabel("Search shell history")
        .onSubmit {
          guard rows > 0, let command = search.selected else { return }
          choose(command)
          quit()
        }
      }
      .frame(height: 1)
      if rows > 0 {
        if search.matches.isEmpty {
          Text(search.commands.isEmpty ? "No saved commands" : "No matches")
            .foregroundStyle(.secondary)
        } else {
          ForEach(Array(search.visible(rows: rows)), id: \.self) { index in
            let selected = index == search.selection
            HStack(spacing: 1) {
              Text(selected ? "›" : " ").foregroundStyle(.cyan)
              label(for: search.matches[index]).bold(selected).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 1)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .onKeyPress(.arrowUp) { _ in
      search.move(-1)
      return .handled
    }
    .onKeyPress(.arrowDown) { _ in
      search.move(1)
      return .handled
    }
  }

  private func label(for index: Int) -> Text {
    let command = search.commands[index]
    guard !search.query.isEmpty else { return Text(verbatim: command) }
    let hits = search.highlights(for: index)
    var content = Text.StringInterpolation(
      literalCapacity: command.utf8.count, interpolationCount: hits.count)
    for (offset, character) in command.enumerated() {
      if hits.contains(offset) {
        content.appendInterpolation(
          Text(verbatim: String(character)).foregroundStyle(.cyan).underline())
      } else {
        content.appendLiteral(String(character))
      }
    }
    return Text(Text.RichContent(stringInterpolation: content))
  }
}
