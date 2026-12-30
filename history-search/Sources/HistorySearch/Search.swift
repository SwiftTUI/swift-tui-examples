/// Keep the history index in recency order. Recompute the ranking only on edits.
struct Search {
  let commands: [String]
  private let folded: [String]
  private(set) var query = ""
  private(set) var matches: [Int]
  private(set) var selection = 0

  init(commands: [String]) {
    self.commands = commands
    folded = commands.map { $0.lowercased() }
    matches = Array(commands.indices)
  }

  var selected: String? {
    matches.isEmpty ? nil : commands[matches[selection]]
  }

  mutating func update(_ text: String) {
    query = text
    selection = 0
    let needle = Array(text.lowercased())
    guard !needle.isEmpty else {
      matches = Array(commands.indices)
      return
    }
    // Swift's stable sort keeps the newest command first for equal scores.
    matches = folded.indices.compactMap { index in
      Self.score(folded[index], needle: needle).map { (index, $0) }
    }.sorted { $0.1 > $1.1 }.map(\.0)
  }

  // Match in order. Reward adjacent letters, word starts and command prefixes.
  private static func score(
    _ command: String, needle: [Character], hit: (Int) -> Void = { _ in }
  ) -> Int? {
    guard !needle.isEmpty else { return 0 }
    var score = 0
    var matched = 0
    var previous = -2
    var preceding: Character = " "
    for (offset, character) in command.enumerated() {
      if character == needle[matched] {
        if offset == 0 { score += 12 }
        if preceding.isWhitespace || "/-_.:".contains(preceding) { score += 8 }
        if offset == previous + 1 { score += 24 }
        if matched > 0 { score -= min(offset - previous - 1, 10) }
        hit(offset)
        previous = offset
        matched += 1
        if matched == needle.count { return score }
      }
      preceding = character
    }
    return nil
  }

  // Collect character positions only for the handful of visible rows.
  func highlights(for index: Int) -> Set<Int> {
    var offsets: Set<Int> = []
    _ = Self.score(folded[index], needle: Array(query.lowercased())) { offsets.insert($0) }
    return offsets
  }

  mutating func move(_ distance: Int) {
    selection = max(0, min(matches.count - 1, selection + distance))
  }

  func visible(rows: Int) -> Range<Int> {
    let count = min(matches.count, max(0, rows))
    let start = max(0, min(selection - count / 2, matches.count - count))
    return start..<(start + count)
  }
}
