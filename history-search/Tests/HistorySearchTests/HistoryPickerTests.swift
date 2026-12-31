@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import HistorySearch

@MainActor
@Suite
struct HistoryPickerTests {
  @Test func searchAndSelect() throws {
    var picked: String?
    let harness = try RunLoopTestHarness(size: .init(width: 68, height: 5)) {
      HistoryPicker(commands: ["git status", "swift test", "git stash", "ls"]) { picked = $0 }
    }
    defer { harness.shutdown() }
    try harness.paste("gst")
    #expect(harness.lines.contains { $0.contains("git status") })
    #expect(!harness.lines.contains { $0.contains("swift test") })
    try harness.press(.init(.arrowDown))
    try harness.press(.init(.return))
    #expect(picked == "git stash")
  }
}

extension HistoryPickerTests {
  @Test func selectionSurvivesResizeAndResetsOnEdit() throws {
    var picked: String?
    let harness = try RunLoopTestHarness(size: .init(width: 70, height: 8)) {
      HistoryPicker(commands: History.demo) { picked = $0 }
    }
    defer { harness.shutdown() }
    for _ in 0..<8 { try harness.press(.init(.arrowDown)) }
    try harness.resize(to: .init(width: 26, height: 2))
    #expect(harness.lines.contains { $0.contains("git diff --stat") })
    try harness.press(.init(.arrowUp))
    #expect(harness.lines.contains { $0.contains("ls -la") })
    try harness.resize(to: .init(width: 70, height: 8))
    try harness.paste("spkr")
    #expect(harness.lines.contains { $0.contains("swift package resolve") })
    try harness.press(.init(.return))
    #expect(picked == "swift package resolve")
  }

  @Test func noMatchOrInvisibleSelectionCannotSubmit() throws {
    var picked: String?
    let harness = try RunLoopTestHarness(size: .init(width: 40, height: 1)) {
      HistoryPicker(commands: ["ls"]) { picked = $0 }
    }
    defer { harness.shutdown() }
    try harness.press(.init(.return))
    #expect(picked == nil)
    try harness.resize(to: .init(width: 40, height: 4))
    try harness.paste("zzz")
    try harness.press(.init(.arrowDown))
    try harness.press(.init(.return))
    #expect(harness.lines.contains { $0.contains("No matches") })
    #expect(picked == nil)
  }

  @Test func compactHeaderAndWideChoiceSurviveCollapse() throws {
    let prefix = String(repeating: "find", count: 12)
    let wide = prefix + " 界 e\u{301} 👩‍💻"
    var picked: String?
    let harness = try RunLoopTestHarness(size: .init(width: 80, height: 8)) {
      HistoryPicker(commands: [prefix + " first", wide]) { picked = $0 }
    }
    defer { harness.shutdown() }
    try harness.paste(prefix)
    try harness.press(.init(.arrowDown))
    for width in stride(from: 80, through: 40, by: -4) {
      try harness.resize(to: .init(width: width, height: 8))
      let header = try #require(harness.lines.first)
      #expect(header.contains("2/2") && header.contains("Enter") && header.contains("Esc"))
      #expect(header.dropFirst(32).allSatisfy { $0 == " " })
    }
    for (width, height) in [(40, 1), (2, 8)] {
      try harness.resize(to: .init(width: width, height: height))
      try harness.press(.init(.return))
      #expect(picked == nil)
    }
    for width in stride(from: 40, through: 80, by: 4) {
      try harness.resize(to: .init(width: width, height: 8))
    }
    #expect(harness.lines.contains { $0.contains("2/2") })
    #expect(harness.lines.contains { $0.contains("界") })
    try harness.press(.init(.return))
    #expect(picked == wide)
  }
}
