@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import EditorExample

@MainActor
@Suite
struct NotesViewTests {
  @Test("Tab reaches Edit and its filter acts on the focused notes")
  func editButton() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 78, height: 18)) { NotesView() }
    defer { harness.shutdown() }
    #expect(harness.lines.contains { $0.contains("Field Notes") })
    #expect(harness.lines.contains { $0.contains("Tab to Edit for all commands") })
    try harness.press(.init(.tab))
    try harness.press(.init(.return))
    try harness.paste("Select All")
    #expect(harness.lines.contains { $0.contains("Select All") && $0.contains("1/1") })
    try harness.press(.init(.return))
    #expect(harness.lines.contains { $0.contains("selected") })
    try harness.paste("A new observation")
    #expect(harness.lines.contains { $0.contains("A new observation") })
    #expect(!harness.lines.contains { $0.contains("heron") })
    try harness.press(.init(.character("z"), modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("heron") })
  }

  @Test(
    "Copying a row from Edit works with and without a trip through the toolbar",
    arguments: [true, false])
  func copyRow(usingToolbar: Bool) throws {
    let harness = try RunLoopTestHarness(size: .init(width: 78, height: 18)) { NotesView() }
    defer { harness.shutdown() }
    func choose(_ command: String) throws {
      if usingToolbar {
        try harness.press(.init(.tab))
        try harness.press(.init(.return))
      } else {
        try harness.press(.init(.character("g"), modifiers: .ctrl))
      }
      try harness.paste(command)
      try harness.press(.init(.return))
    }
    try harness.press(.init(.character("a"), modifiers: .ctrl))
    try choose("Start Selection")
    try harness.press(.init(.character("e"), modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("19 selected") })
    try choose("Copy Within App")
    if !usingToolbar { try choose("Finish Selection") }
    try choose("Document End")
    try choose("Paste Within App")
    #expect(harness.lines.contains { $0.contains("teh.Low tide at sunrise") })
  }

  @Test("Find selects a match and typed text replaces the match")
  func findButton() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 55, height: 18)) { NotesView() }
    defer { harness.shutdown() }
    try harness.press(.init(.tab))
    try harness.press(.init(.tab))
    try harness.press(.init(.return))
    try harness.paste("heron")
    try harness.press(.init(.return))
    #expect(harness.lines.contains { $0.contains("5 selected") })
    try harness.paste("crane")
    #expect(harness.lines.contains { $0.contains("A crane waited") })
    try harness.resize(to: .init(width: 41, height: 20))
    #expect(harness.lines.contains { $0.contains("A crane waited") })
  }

  @Test("The Classic toggle restores Ctrl+A without changing terminal reporting")
  func classicToggle() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 78, height: 18)) { NotesView() }
    defer { harness.shutdown() }
    try harness.press(.init(.character("e"), modifiers: .ctrl))
    try harness.press(.init(.character("a"), modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("Caret at 0") })
    for _ in 0..<5 { try harness.press(.init(.tab)) }
    try harness.press(.init(.return))
    for _ in 0..<2 { try harness.press(.init(.tab)) }
    try harness.press(.init(.character("a"), modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("selected · Head") })
    try harness.paste("Replaced the document")
    #expect(harness.lines.contains { $0.contains("Replaced the document") })
    #expect(!harness.lines.contains { $0.contains("heron") })
  }
}
