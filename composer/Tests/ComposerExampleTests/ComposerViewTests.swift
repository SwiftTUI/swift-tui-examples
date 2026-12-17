@_spi(Testing) import SwiftTUITestSupport
import Testing

@testable import ComposerExample

@MainActor
@Suite
struct ComposerViewTests {
  @Test("Send and draft recall preserve a newer unfinished message")
  func chordAndRecall() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 72, height: 16)) { ComposerView() }
    defer { harness.shutdown() }
    try harness.paste("First message")
    try harness.press(.init(.return, modifiers: .command))
    #expect(harness.lines.contains { $0.contains("Sent locally · Message 1") })
    try harness.paste("Unsent draft")
    try harness.press(.init(.arrowUp))
    #expect(harness.lines.contains { $0.contains("First message") })
    #expect(harness.lines.contains { $0.contains("Recalled message 1") })
    try harness.press(.init(.arrowDown))
    #expect(harness.lines.contains { $0.contains("Unsent draft") })
    #expect(!harness.lines.contains { $0.contains("First message") })
    try harness.press(.init(.return))
    #expect(harness.lines.contains { $0.contains("Sent locally · Message 2") })
  }

  @Test("Insert Newline and Send remain reachable using only Tab and Return")
  func accessibleToolbar() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 72, height: 16)) { ComposerView() }
    defer { harness.shutdown() }
    try harness.paste("alpha")
    try harness.press(.init(.tab))  // Edit
    try harness.press(.init(.tab))  // Insert Newline
    try harness.press(.init(.return))
    try harness.paste("beta")
    let first = try #require(harness.lines.firstIndex { $0.contains("alpha") })
    let second = try #require(harness.lines.firstIndex { $0.contains("beta") })
    #expect(second == first + 1)
    for _ in 0..<3 { try harness.press(.init(.tab)) }
    try harness.press(.init(.return))
    #expect(harness.lines.contains { $0.contains("Sent locally · Message 1 · 10 characters") })
  }

  @Test("Paste and Shift-Return insert line breaks without submitting")
  func literalNewlines() throws {
    let harness = try RunLoopTestHarness(size: .init(width: 72, height: 16)) { ComposerView() }
    defer { harness.shutdown() }
    try harness.paste("one\ntwo")
    try harness.press(.init(.return, modifiers: .shift))
    try harness.paste("three")
    #expect(!harness.lines.contains { $0.contains("Sent locally") })
    try harness.press(.init(.return, modifiers: .ctrl))
    #expect(harness.lines.contains { $0.contains("Sent locally · Message 1 · 13 characters") })
  }
}
