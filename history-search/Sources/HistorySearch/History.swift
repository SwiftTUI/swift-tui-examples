import Foundation

enum History {
  static let demo = [
    "git status --short", "swift test --filter SearchTests", "git switch main",
    "git log --oneline -12", "swift build -c release", "cd ~/Developer",
    "git stash list", "ls -la", "git diff --stat", "swift package resolve",
  ]

  static func defaultFile(environment: [String: String]) -> URL {
    if let path = environment["HISTFILE"], !path.isEmpty {
      return URL(fileURLWithPath: path)
    }
    let home = environment["HOME"] ?? NSHomeDirectory()
    let zsh = environment["SHELL"]?.hasSuffix("/zsh") == true
    return URL(fileURLWithPath: home).appendingPathComponent(zsh ? ".zsh_history" : ".bash_history")
  }

  // Bound startup work even when a shell has kept years of history.
  static func read(_ url: URL, byteLimit: Int = 4 * 1024 * 1024) throws -> [String] {
    let url = url.resolvingSymlinksInPath()
    guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
      throw CocoaError(.fileReadUnknown)
    }
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    let size = try file.seekToEnd()
    // Include the previous newline when the limit lands on a record boundary.
    let count = min(size, UInt64(byteLimit) + 1)
    try file.seek(toOffset: size - count)
    let bytes = try file.read(upToCount: Int(count)) ?? Data()
    return parse(bytes, truncated: size > UInt64(byteLimit))
  }

  static func parse(_ data: Data, truncated: Bool = false) -> [String] {
    var commands: [String] = []
    let timestamp = /#[0-9]+/
    let extended = /^: [0-9]+:[0-9]+;/
    var continuation = truncated
    for var line in data.split(separator: 10, omittingEmptySubsequences: false) {
      if line.last == 13 { line = line.dropLast() }
      // Zsh quotes an embedded newline with a backslash. Skip all its fragments.
      let continued = continuation
      continuation = line.last == 92
      guard !continued, !continuation, !line.isEmpty, line.count <= 8192 else { continue }
      guard var command = decode(line) else { continue }
      if command.first == "#", command.wholeMatch(of: timestamp) != nil { continue }
      if command.hasPrefix(": "), let prefix = command.prefixMatch(of: extended) {
        command.removeSubrange(prefix.range)
      }
      // Never replay terminal control sequences or bidirectional overrides.
      guard !command.allSatisfy(\.isWhitespace),
        !command.unicodeScalars.contains(where: {
          let category = $0.properties.generalCategory
          return $0.properties.isBidiControl || category == .control
            || category == .lineSeparator || category == .paragraphSeparator
        })
      else { continue }
      commands.append(command)
    }
    var seen = Set<String>()
    return commands.reversed().filter { seen.insert($0).inserted }
  }

  // Zsh stores some UTF-8 continuation bytes as Meta (0x83) followed by the
  // original byte XOR 0x20. Plain UTF-8 needs no conversion, even in a custom file.
  private static func decode(_ line: Data) -> String? {
    if let text = String(data: line, encoding: .utf8) { return text }
    var bytes: [UInt8] = []
    var iterator = line.makeIterator()
    while let byte = iterator.next() {
      if byte == 0x83 {
        guard let next = iterator.next() else { return nil }
        bytes.append(next ^ 0x20)
      } else {
        bytes.append(byte)
      }
    }
    return String(bytes: bytes, encoding: .utf8)
  }
}
