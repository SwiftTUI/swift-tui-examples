import Foundation
import Testing

@testable import HistorySearch

@Suite
struct HistoryTests {
  @Test func fileSelection() {
    var env = ["HOME": "/var/tmp/test", "SHELL": "/opt/bin/zsh"]
    #expect(History.defaultFile(environment: env).path == "/var/tmp/test/.zsh_history")
    env["SHELL"] = "/bin/bash"
    #expect(History.defaultFile(environment: env).path == "/var/tmp/test/.bash_history")
    env["HISTFILE"] = "/tmp/a history file"
    #expect(History.defaultFile(environment: env).path == "/tmp/a history file")
  }

  @Test func newestDistinctCommands() {
    let file = "#1760000001\ngit status\r\n\nls -a\n#1760000002\ngit status\n: 5:12;echo a;b"
    #expect(History.parse(Data(file.utf8)) == ["echo a;b", "git status", "ls -a"])
  }

  @Test func zshHistory() {
    var raw = Data(": 1798667738:0;echo café ".utf8)
    // Zsh's history writer escapes some UTF-8 continuation bytes.
    raw += [0xe4, 0xb8, 0x83, 0xb6, 0xe7, 0x83, 0xb5, 0x83, 0xac]
    raw += Data("\n: 12:0;echo one\\\ntwo\n: 13:0;ls\n".utf8)
    #expect(History.parse(raw) == ["ls", "echo café 世界"])
  }

  @Test func unsafeAndInvalidLines() {
    var raw = Data("safe\n\u{1b}]0;title\u{7}\necho \u{9b}2J\n  \n\n".utf8)
    raw += [0xff, 10, 0x83, 10]
    raw += Data("echo \u{202e}hidden\nnot\u{2028}one line\n".utf8)
    raw += Data(repeating: 65, count: 8193)
    #expect(History.parse(raw) == ["safe"])
    #expect(History.parse(Data()).isEmpty)
  }

  @Test func boundedFileReads() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let data = Data("long command\nsecond\nthird\n".utf8)
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    #expect(try History.read(url, byteLimit: 16) == ["third", "second"])
    #expect(try History.read(url, byteLimit: 13) == ["third", "second"])
    #expect(try Data(contentsOf: url) == data)
    try Data().write(to: url)
    #expect(try History.read(url).isEmpty)
    #expect(throws: (any Error).self) { try History.read(url.deletingLastPathComponent()) }
  }

  @Test func subsequenceAndRanking() {
    var search = Search(commands: ["go slow today", "git stash", "git status", "echo gst", "gst"])
    search.update("GsT")
    #expect(search.selected == "gst")
    #expect(
      search.matches.map { search.commands[$0] } == [
        "gst", "echo gst", "git stash", "git status", "go slow today",
      ])
    #expect(search.highlights(for: 1) == [0, 4, 5])
    search.update("tgs")
    #expect(search.selected == nil)
    search.update("")
    #expect(search.selected == "go slow today")
  }

  @Test func unicodeAndWindowing() {
    var search = Search(commands: ["echo Café", "cd 世界", "three", "four", "five"])
    search.move(-1)
    #expect(search.selection == 0)
    search.move(3)
    #expect(search.visible(rows: 3) == 2..<5)
    search.move(1)
    search.move(1)
    #expect(search.selected == "five")
    #expect(search.visible(rows: 1) == 4..<5)
    search.update("CÉ")
    #expect(search.selection == 0)
    #expect(search.selected == "echo Café")
    search.update("c界")
    #expect(search.selected == "cd 世界")
    search.update("missing")
    search.move(1)
    #expect(search.visible(rows: 3).isEmpty)
    #expect(search.selected == nil)
  }
}
