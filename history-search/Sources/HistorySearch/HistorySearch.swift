import Foundation
import SwiftTUICLI

@main
struct HistorySearch: App {
  var commands: [String] = []
  var choose: @MainActor @Sendable (String) -> Void = { _ in }

  nonisolated init() {}

  var body: some Scene {
    WindowGroup("Shell history", id: "history") {
      HistoryPicker(commands: commands, choose: choose)
    }
    .terminalPlacement(.bottom(rows: 8))
    .exitOnKeys([KeyPress(.escape), KeyPress(.character("c"), modifiers: .ctrl)])
  }

  private static let usage = """
    Usage: history-search [--demo | --file PATH] [--widget]
      Search saved Zsh or Bash history. Set HISTFILE to override the default path.
      --demo     Use sample commands without reading shell history.
      --widget   Draw on the terminal connected to stderr. Return the choice on stdout.
      Up/Down move, Enter selects, Escape or Ctrl-C cancels. No command is executed.
    """

  static func main() async {
    var args = Array(CommandLine.arguments.dropFirst())
    if args == ["--help"] || args == ["-h"] {
      print(usage)
      return
    }
    let widget = args.contains("--widget")
    if let index = args.firstIndex(of: "--widget") { args.remove(at: index) }
    var app = Self()
    if args == ["--demo"] {
      app.commands = History.demo
    } else {
      let url: URL
      if args.isEmpty {
        url = History.defaultFile(environment: ProcessInfo.processInfo.environment)
      } else if args.count == 2, args[0] == "--file" {
        url = URL(fileURLWithPath: args[1])
      } else {
        fail(usage)
      }
      do {
        app.commands = try History.read(url)
      } catch {
        fail("Cannot read history at \(url.path). Try --file PATH or --demo.")
      }
    }

    // Shell command substitution captures stdout. Keep the saved pipe separate
    // from the TTY used for every frame, including terminal restoration.
    let output: FileHandle
    if widget {
      let pipe = dup(STDOUT_FILENO)
      guard pipe >= 0, isatty(STDERR_FILENO) == 1, dup2(STDERR_FILENO, STDOUT_FILENO) >= 0
      else { fail("--widget needs an interactive terminal on stderr.") }
      output = FileHandle(fileDescriptor: pipe, closeOnDealloc: true)
    } else {
      output = .standardOutput
    }

    var selection: String?
    app.choose = { selection = $0 }
    do {
      try await TerminalRunner.run(app, configuration: .default)
      if let selection {
        try output.write(contentsOf: Data((selection + "\n").utf8))
      } else if widget {
        exit(1)
      }
    } catch {
      fail(String(describing: error))
    }
  }

  private static func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("history-search: " + message + "\n").utf8))
    exit(2)
  }
}
