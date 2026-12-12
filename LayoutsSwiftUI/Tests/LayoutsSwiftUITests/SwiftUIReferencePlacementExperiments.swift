#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiment 11 (plan item V14): the size that a `Table`
  // takes where its parent gives it no height or no width, and how a `List`
  // shares the space of a stack with its siblings.
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter SwiftUIReferenceExperiments -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  // The probe window is 400 points wide and 300 points high.

  private struct ProbeTable: View {
    let recorder: ProbeRecorder
    var count = 1000

    var body: some View {
      Table(ProbeItem.make(count)) {
        TableColumn("Row") { item in ProbeRow(item.id, recorder: recorder) }
      }
      .probeGeometry(into: recorder)
    }
  }

  private struct ProbePlacedList: View {
    let recorder: ProbeRecorder
    var count = 1000

    var body: some View {
      List(ProbeItem.make(count)) { item in ProbeRow(item.id, recorder: recorder) }
        .probeGeometry(into: recorder)
    }
  }

  extension SwiftUIReferenceExperiments {
    @MainActor
    @Suite("11. The size of a Table, and of a List beside siblings")
    struct CollectionPlacement {
      @Test("A Table fills the height that a VStack leaves")
      func tableInAStack() {
        let table = measureInstantiation("exp11", "VStack { header; table; footer }") { recorder in
          VStack(spacing: 0) {
            Text("Header").frame(height: 30)
            ProbeTable(recorder: recorder)
            Text("Footer").frame(height: 30)
          }
        }
        #expect(table.frame == CGRect(x: 0, y: 30, width: 400, height: 240))
        #expect(table.counts.distinctBodies <= 20)
      }

      @Test("A Table has no ideal size, whatever it holds")
      func tableWithNoHeight() {
        let fixed = measureInstantiation("exp11", "Table.fixedSize()") { recorder in
          ProbeTable(recorder: recorder).fixedSize()
        }
        #expect(fixed.frame?.size == .zero)
        let vertical = measureInstantiation("exp11", "Table.fixedSize(vertical)") { recorder in
          ProbeTable(recorder: recorder).fixedSize(horizontal: false, vertical: true)
        }
        let scrolled = measureInstantiation("exp11", "ScrollView { Table }") { recorder in
          ScrollView { ProbeTable(recorder: recorder) }
        }
        let scrolledShort = measureInstantiation("exp11", "ScrollView { Table of 5 }") {
          recorder in
          ScrollView { ProbeTable(recorder: recorder, count: 5) }
        }
        for measurement in [vertical, scrolled, scrolledShort] {
          #expect(measurement.frame?.size == CGSize(width: 400, height: 0))
          #expect(measurement.counts.bodies == 0)
        }
      }

      @Test("A List and a Table have no ideal width either")
      func collectionsWithNoWidth() {
        let list = measureInstantiation("exp11", "HStack { list.fixedSize(horizontal); Text }") {
          recorder in
          HStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 5)
              .fixedSize(horizontal: true, vertical: false)
            Text("After")
          }
        }
        let table = measureInstantiation("exp11", "HStack { table.fixedSize(horizontal); Text }") {
          recorder in
          HStack(spacing: 0) {
            ProbeTable(recorder: recorder, count: 5)
              .fixedSize(horizontal: true, vertical: false)
            Text("After")
          }
        }
        for measurement in [list, table] {
          #expect(measurement.frame?.size == CGSize(width: 0, height: 300))
          #expect(measurement.counts.bodies == 0)
        }
      }

      @Test("A List of three rows takes all the height that its siblings leave")
      func listInAVStack() {
        let text = measureInstantiation("exp11", "VStack { list of 3; Text }") { recorder in
          VStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 3)
            Text("Footer").frame(height: 30)
          }
        }
        #expect(text.frame?.height == 270)
        let spacer = measureInstantiation("exp11", "VStack { list of 3; Spacer }") { recorder in
          VStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 3)
            Spacer()
          }
        }
        // The spacer keeps its minimum length of 8 points.
        #expect(spacer.frame?.height == 292)
        let empty = measureInstantiation("exp11", "VStack { empty list; Text }") { recorder in
          VStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 0)
            Text("Footer").frame(height: 30)
          }
        }
        #expect(empty.frame?.height == 270)
      }

      @Test("A List shares a stack equally with a sibling that also fills")
      func listBesideAFillingSibling() {
        let color = measureInstantiation("exp11", "VStack { list of 3; Color }") { recorder in
          VStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 3)
            Color.red
          }
        }
        #expect(color.frame?.height == 150)
        let list = measureInstantiation("exp11", "VStack { list of 3; list of 1000 }") {
          recorder in
          VStack(spacing: 0) {
            ProbePlacedList(recorder: recorder, count: 3)
            List(0..<1000, id: \.self) { Text("\($0)") }
          }
        }
        #expect(list.frame?.height == 150)
      }

      @Test("The width of a List in an HStack follows the same rules")
      func listInAnHStack() {
        let text = measureInstantiation("exp11", "HStack { Text; list }") { recorder in
          HStack(spacing: 0) {
            Text("Side").frame(width: 100)
            ProbePlacedList(recorder: recorder)
          }
        }
        #expect(text.frame == CGRect(x: 100, y: 0, width: 300, height: 300))
        let list = measureInstantiation("exp11", "HStack { list; list }") { recorder in
          HStack(spacing: 0) {
            ProbePlacedList(recorder: recorder)
            List(0..<1000, id: \.self) { Text("\($0)") }
          }
        }
        #expect(list.frame?.width == 200)
        let fixed = measureInstantiation(
          "exp11", "HStack { list.frame(height:); Text }.fixedSize()"
        ) { recorder in
          HStack(spacing: 0) {
            ProbePlacedList(recorder: recorder).frame(height: 120)
            Text("Side")
          }
          .fixedSize()
        }
        #expect(fixed.frame?.size == CGSize(width: 0, height: 120))
      }

      @Test("In a ScrollView, a frame with a height or a minimum height is the List's window")
      func framedListInAScrollView() {
        let height = measureInstantiation("exp11", "ScrollView { list.frame(height: 120) }") {
          recorder in
          ScrollView { ProbePlacedList(recorder: recorder).frame(height: 120) }
        }
        let minimum = measureInstantiation("exp11", "ScrollView { list.frame(minHeight: 120) }") {
          recorder in
          ScrollView { ProbePlacedList(recorder: recorder).frame(minHeight: 120) }
        }
        for measurement in [height, minimum] {
          #expect(measurement.frame == CGRect(x: 0, y: 0, width: 400, height: 120))
          #expect(measurement.counts.distinctBodies <= 10)
        }
      }
    }
  }
#endif
