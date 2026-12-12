#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiments 9 and 10 (plan item V13): the selection value
  // of a row whose tag is not the outermost modifier of the row view, of a row
  // whose element makes two rows, and of a row in a `Section`; and how many
  // rows a `List` of sections instantiates.
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter SwiftUIReferenceExperiments -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.

  private let fiveItems = ProbeItem.make(5)

  /// More rows than the probe window shows, and far fewer than the content has.
  private let lazyRowLimit = 20

  /// A row view that applies the tag in its body.
  private struct BodyTaggedRow: View {
    let id: Int
    var body: some View { Text("Row \(id)").tag(id + 100) }
  }

  /// A row view whose body makes two views with no tag.
  private struct TwoViewRow: View {
    let id: Int
    var body: some View {
      Text("Row \(id) a")
      Text("Row \(id) b")
    }
  }

  private struct ProbeTree: Identifiable {
    let id: Int
    var children: [ProbeTree]?
  }

  private let forest = [
    ProbeTree(id: 1, children: nil), ProbeTree(id: 2, children: nil),
    ProbeTree(id: 3, children: nil),
  ]

  extension SwiftUIReferenceExperiments {
    /// Experiment 9.
    @MainActor
    @Suite("9. Where SwiftUI finds a row's tag")
    struct TagPlacement {
      private func outcome(
        _ label: String, initial: Int? = nil, driver: SelectionDriver = .click, row: Int = 2,
        @ViewBuilder rows: @escaping (ProbeItem) -> some View
      ) -> SelectionOutcome<Int?> {
        measureSelection(label, initial: initial, driver: driver, clickedRow: row) { selection in
          List(selection: selection) { ForEach(fiveItems) { rows($0) } }
        }
      }

      @Test("The innermost tag of the selection's type is the row's tag")
      func innermostTag() {
        // Observed on macOS 27.2.1: 102 in each case. Modifiers, a `Group` and
        // the body of the row view do not hide a tag.
        let two = outcome("tag(id + 100).tag(id + 200)") {
          Text("Row \($0.id)").tag($0.id + 100).tag($0.id + 200)
        }
        #expect(two.writes == [102])
        let textOutside = outcome("tag(id + 100).tag(String)") {
          Text("Row \($0.id)").tag($0.id + 100).tag("tag-\($0.id)")
        }
        #expect(textOutside.writes == [102])
        let textInside = outcome("tag(String).tag(id + 100)") {
          Text("Row \($0.id)").tag("tag-\($0.id)").tag($0.id + 100)
        }
        #expect(textInside.writes == [102])
        let padded = outcome("tag(id + 100).padding()") {
          Text("Row \($0.id)").tag($0.id + 100).padding(2)
        }
        #expect(padded.writes == [102])
        let inBody = outcome("a row view that tags in its body") { BodyTaggedRow(id: $0.id) }
        #expect(inBody.writes == [102])
        let group = outcome("Group { Text }.tag(id + 100)") { item in
          Group { Text("Row \(item.id)") }.tag(item.id + 100)
        }
        #expect(group.writes == [102])
      }

      @Test("A tag on a view inside a container is not the row's tag")
      func tagInsideAContainer() {
        // Observed on macOS 27.2.1: the element's ID in each case.
        let stack = outcome("HStack { Text.tag(id + 100) }") { item in
          HStack { Text("Row \(item.id)").tag(item.id + 100) }
        }
        #expect(stack.writes == [2])
        let twoInStack = outcome("HStack { a.tag; b.tag }") { item in
          HStack {
            Text("Row").tag(item.id + 100)
            Text("\(item.id)").tag(item.id + 200)
          }
        }
        #expect(twoInStack.writes == [2])
        let overlay = outcome("overlay with a tag") { item in
          Text("Row \(item.id)").overlay { Color.clear.tag(item.id + 100) }
        }
        #expect(overlay.writes == [2])
      }

      @Test("Rows of an outline")
      func outlineRows() {
        let untagged = measureSelection(
          "OutlineGroup, no tag", initial: Int?.none, driver: .click, clickedRow: 1
        ) { selection in
          List(selection: selection) {
            OutlineGroup(forest, children: \.children) { Text("Node \($0.id)") }
          }
        }
        let tagged = measureSelection(
          "OutlineGroup, tag(id + 100)", initial: Int?.none, driver: .click, clickedRow: 1
        ) { selection in
          List(selection: selection) {
            OutlineGroup(forest, children: \.children) { Text("Node \($0.id)").tag($0.id + 100) }
          }
        }
        let data = measureSelection(
          "List(data, children:), tag(id + 100)", initial: Int?.none, driver: .click, clickedRow: 1
        ) { selection in
          List(forest, children: \.children, selection: selection) {
            Text("Node \($0.id)").tag($0.id + 100)
          }
        }
        // Observed on macOS 27.2.1: the ID of an untagged node, else its tag.
        #expect(untagged.writes == [2])
        #expect(tagged.writes == [102])
        #expect(data.writes == [102])
      }

      @Test("A static row whose tag is inside a container")
      func staticContainer() {
        let outcome = measureSelection(
          "static HStack { Text.tag(7) }", initial: Int?.none, driver: .click, clickedRow: 1
        ) { selection in
          List(selection: selection) {
            Text("Static 0").tag(5)
            HStack { Text("Static 1").tag(7) }
          }
        }
        // Observed on macOS 27.2.1: no write. There is no element ID to use.
        #expect(outcome.writes.isEmpty)
        #expect(outcome.selectedRows.isEmpty)
      }
    }

    /// Experiment 10.
    @MainActor
    @Suite("10. Two rows for one element, and rows in sections")
    struct ElementRows {
      @Test("Two untagged rows of one element have its ID and are selected together")
      func twoUntaggedRows() {
        let direct = measureSelection(
          "ForEach { a; b }, no tag", initial: Int?.none, driver: .click, clickedRow: 3
        ) { selection in
          List(selection: selection) { ForEach(fiveItems) { untaggedRows(of: $0) } }
        }
        let rowView = measureSelection(
          "ForEach { TwoViewRow }, no tag", initial: Int?.none, driver: .click, clickedRow: 3
        ) { selection in
          List(selection: selection) { ForEach(fiveItems) { TwoViewRow(id: $0.id) } }
        }
        for outcome in [direct, rowView] {
          // Observed on macOS 27.2.1: one write, and both rows are selected.
          #expect(outcome.writes == [1])
          #expect(outcome.selectedRows == [2, 3])
        }
      }

      @Test("Two tagged rows of one element are two values")
      func twoTaggedRows() {
        let both = measureSelection(
          "ForEach { a.tag; b.tag }", initial: Int?.none, driver: .click, clickedRow: 3
        ) { selection in
          List(selection: selection) {
            ForEach(fiveItems) { item in
              Text("Row \(item.id) a").tag(item.id + 100)
              Text("Row \(item.id) b").tag(item.id + 200)
            }
          }
        }
        // Observed on macOS 27.2.1.
        #expect(both.writes == [201])
        #expect(both.selectedRows == [3])
        let one = measureSelection(
          "ForEach { a.tag; b }", initial: Int?.none, driver: .click, clickedRow: 3
        ) { selection in
          List(selection: selection) {
            ForEach(fiveItems) { item in
              Text("Row \(item.id) a").tag(item.id + 100)
              Text("Row \(item.id) b")
            }
          }
        }
        // Observed on macOS 27.2.1: the untagged row has the element's ID.
        #expect(one.writes == [1])
        #expect(one.selectedRows == [3])
      }

      @Test("Down Arrow stops at each row, and rows with one value are selected together")
      func downArrowOverTwoRows() {
        func downArrow(from initial: Int?) -> SelectionOutcome<Int?> {
          measureSelection(
            "ForEach { a; b }, no tag, from \(String(describing: initial))", initial: initial,
            driver: .downArrow
          ) { selection in
            List(selection: selection) { ForEach(fiveItems) { untaggedRows(of: $0) } }
          }
        }
        // Observed on macOS 27.2.1: the key goes from the first row of the
        // element to the second one and writes the same ID again.
        let fromNothing = downArrow(from: nil)
        #expect(fromNothing.writes == [0])
        #expect(fromNothing.selectedRows == [0, 1])
        let fromZero = downArrow(from: 0)
        #expect(fromZero.writes == [0])
        #expect(fromZero.selectedRows == [1])
        let fromOne = downArrow(from: 1)
        #expect(fromOne.writes == [1])
        #expect(fromOne.selectedRows == [3])

        // Static rows with the tags 1, 1 and 2.
        func equalTags(_ name: String, initial: Int?, driver: SelectionDriver) -> SelectionOutcome<
          Int?
        > {
          measureSelection(name, initial: initial, driver: driver, clickedRow: 1) { selection in
            List(selection: selection) {
              Text("a").tag(1)
              Text("b").tag(1)
              Text("c").tag(2)
            }
          }
        }
        // Observed on macOS 27.2.1.
        let down = equalTags("equal tags, Down from 1", initial: 1, driver: .downArrow)
        #expect(down.writes == [1])
        #expect(down.selectedRows == [1])
        let click = equalTags("equal tags", initial: nil, driver: .click)
        #expect(click.writes == [1])
        #expect(click.selectedRows == [0, 1])
      }

      @ViewBuilder
      private func untaggedRows(of item: ProbeItem) -> some View {
        Text("Row \(item.id) a")
        Text("Row \(item.id) b")
      }

      @Test("Rows in sections: the selection value of an untagged row")
      func sections() {
        let outcome = measureSelection(
          "Section { ForEach }, no tag", initial: Int?.none, driver: .click, clickedRow: 2
        ) { selection in
          List(selection: selection) {
            Section("Header") { ForEach(fiveItems) { item in Text("Row \(item.id)") } }
          }
        }
        // Observed on macOS 27.2.1: the header is row 0 of the table.
        #expect(outcome.writes == [1])
        #expect(outcome.selectedRows == [2])
        #expect(outcome.tableRows == 6)
      }

      @Test("Sections are lazy")
      func sectionsAreLazy() {
        let one = measureInstantiation("exp10", "one Section of 1000") { recorder in
          List {
            Section("Header") {
              ForEach(0..<1000, id: \.self) { ProbeRow($0, recorder: recorder) }
            }
          }
        }
        let two = measureInstantiation("exp10", "two Sections of 500") { recorder in
          List {
            Section("A") { ForEach(0..<500, id: \.self) { ProbeRow($0, recorder: recorder) } }
            Section("B") { ForEach(500..<1000, id: \.self) { ProbeRow($0, recorder: recorder) } }
          }
        }
        let hundred = measureInstantiation("exp10", "ForEach of 100 Sections of 10") { recorder in
          List {
            ForEach(0..<100, id: \.self) { section in
              Section {
                ForEach(0..<10, id: \.self) { ProbeRow(section * 10 + $0, recorder: recorder) }
              } header: {
                let _ = recorder.wrapperBodies.append(section)
                Text("Section \(section)")
              }
            }
          }
        }
        // Observed on macOS 27.2.1: 10 or 11 of 1,000 bodies run.
        for measurement in [one, two, hundred] {
          #expect(measurement.counts.distinctBodies <= lazyRowLimit)
          #expect(measurement.counts.appears <= lazyRowLimit)
        }
        // Each element of the `ForEach` of sections resolves, and so each
        // header view is made.
        #expect(hundred.distinctWrapperBodies == 100)
      }

      @Test("A varying row in a Section, and a ForEach in a ForEach, call each closure")
      func varyingRowsInASection() {
        let varying = measureInstantiation("exp10", "Section with a varying row") { recorder in
          List {
            Section("A") {
              ForEach(0..<1000, id: \.self) { index in
                if index.isMultiple(of: 2) { ProbeRow(index, recorder: recorder) }
              }
            }
          }
        }
        // Observed on macOS 27.2.1: each of the 500 row views is made, and 11
        // bodies run.
        #expect(varying.counts.distinctInits == 500)
        #expect(varying.counts.distinctBodies <= lazyRowLimit)

        let nested = measureInstantiation("exp10", "nested ForEach 100 x 10") { recorder in
          List {
            ForEach(0..<100, id: \.self) { outer in
              ForEach(0..<10, id: \.self) { ProbeRow(outer * 10 + $0, recorder: recorder) }
            }
          }
        }
        // Observed on macOS 27.2.1: each of the 1,000 row views is made, and 10
        // bodies run.
        #expect(nested.counts.distinctInits == 1000)
        #expect(nested.counts.distinctBodies <= lazyRowLimit)
      }

      @Test("A modifier on a ForEach applies to each row and keeps it lazy")
      func modifiedForEach() {
        let padded = measureInstantiation("exp10", "ForEach.padding()") { recorder in
          List {
            ForEach(0..<1000, id: \.self) { ProbeRow($0, recorder: recorder) }.padding(2)
          }
        }
        // Observed on macOS 27.2.1: 13 of 1,000 bodies run.
        #expect(padded.counts.distinctBodies <= lazyRowLimit)
        #expect(padded.tableRows == 1000)
      }
    }
  }
#endif
