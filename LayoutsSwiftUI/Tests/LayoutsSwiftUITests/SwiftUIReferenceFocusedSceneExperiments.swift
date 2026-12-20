#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // STUI-1837. The hosted readers record selection in each window, independently
  // of menu-bar command availability. Measured on macOS 27.2.1 (26B131).
  extension FocusedValues {
    @Entry fileprivate var referenceDocument: String?
    @Entry fileprivate var referenceDuplicate: String?
    @Entry fileprivate var referenceOwner: String?
  }

  @MainActor
  private final class FocusSceneProbeLog {
    var reads: [String: String] = [:]
    var focus: ((Int?) -> Void)?
    var present: ((Bool) -> Void)?
    var focused: Int?
  }

  private struct FocusSceneReader: View {
    let log: FocusSceneProbeLog
    let site: String
    @FocusedValue(\.referenceDocument) private var document
    @FocusedValue(\.referenceDuplicate) private var duplicate
    @FocusedValue(\.referenceOwner) private var owner

    var body: some View {
      let line = [document, duplicate, owner].map { $0 ?? "-" }.joined(separator: "/")
      log.reads[site] = line
      return Text(line)
    }
  }

  private struct FocusSceneProbe: View {
    let log: FocusSceneProbeLog
    @FocusState private var focused: Int?
    @State private var showing = false

    var body: some View {
      VStack {
        FocusSceneReader(log: log, site: "presenter")
        TextField("First", text: .constant(""))
          .focused($focused, equals: 1)
          .focusedValue(\.referenceDocument, "first")
          .focusedSceneValue(\.referenceDuplicate, "A")
        TextField("Second", text: .constant(""))
          .focused($focused, equals: 2)
          .focusedValue(\.referenceDocument, "second")
          .focusedSceneValue(\.referenceDuplicate, "B")
        TextField("Third", text: .constant(""))
          .focused($focused, equals: 3)
        Text("Scene publisher")
          .focusedSceneValue(\.referenceDocument, "scene")
          .focusedSceneValue(\.referenceOwner, "owner")
      }
      .onAppear {
        log.focus = { focused = $0 }
        log.present = { showing = $0 }
      }
      .onChange(of: focused, initial: true) { _, current in log.focused = current }
      .sheet(isPresented: $showing) {
        FocusSceneReader(log: log, site: "sheet")
          .focusedSceneValue(\.referenceDocument, "modal")
          .frame(width: 250, height: 120)
      }
    }
  }

  extension SwiftUIReferenceExperiments {
    @Test("Scene values and focused values under AppKit hosting")
    func focusedSceneValueSelection() throws {
      let log = FocusSceneProbeLog()
      let probe = ProbeWindow(size: CGSize(width: 430, height: 220)) {
        FocusSceneProbe(log: log)
      }
      defer { probe.close() }
      try #require(probe.activateAndMakeKey())
      try #require(probe.waitUntil { log.focus != nil })
      let selections: [(Int?, String)] = [
        (1, "first"), (2, "second"), (3, "scene"), (nil, "scene"), (1, "first"),
      ]
      for (value, expected) in selections {
        log.focus?(value)
        try #require(probe.waitUntil { log.focused == value })
        let reads = probe.settle { log.reads }
        #expect(reads["presenter"] == "\(expected)/A/owner")
        ReferenceExperiments.report(
          "focusedSceneValue", "focus=\(String(describing: value)) \(reads)")
      }
      log.present?(true)
      try #require(
        probe.waitUntil { probe.window.attachedSheet != nil && log.reads["sheet"] != nil })
      let reads = probe.settle { log.reads }
      ReferenceExperiments.report("focusedSceneValue", "presented \(reads)")
      #expect(reads["presenter"] == "first/A/owner")
      #expect(reads["sheet"] == "modal/-/-")
      log.present?(false)
      try #require(probe.waitUntil { probe.window.attachedSheet == nil })
      let restored = probe.settle { log.reads["presenter"] }
      #expect(restored == "first/A/owner")
      ReferenceExperiments.report("focusedSceneValue", "dismissed \(restored ?? "-")")
    }
  }
#endif
