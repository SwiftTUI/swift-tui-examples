import Foundation
import SwiftTUICLI

@main
struct InlineConfirm: App {
  var confirm: @MainActor @Sendable () -> Void = {}

  nonisolated init() {}

  var body: some Scene {
    WindowGroup(id: "confirmation") { Confirmation(confirm: confirm) }
      .terminalPlacement(.inline(rows: 3))
      .exitOnKeys([KeyPress(.escape), KeyPress(.character("c"), modifiers: .ctrl)])
  }

  static func main() async {
    var confirmed = false
    var app = Self()
    app.confirm = { confirmed = true }
    do {
      try await TerminalRunner.run(app, configuration: .default)
    } catch {
      FileHandle.standardError.write(Data("inline-confirm: \(error)\n".utf8))
      exit(2)
    }
    if confirmed { print("Confirmed") }
  }
}

private struct Confirmation: View {
  @Environment(\.requestTermination) private var quit
  let confirm: @MainActor @Sendable () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button("Continue?") {
        confirm()
        quit()
      }
      Text("Return to confirm · Esc to cancel").foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}
