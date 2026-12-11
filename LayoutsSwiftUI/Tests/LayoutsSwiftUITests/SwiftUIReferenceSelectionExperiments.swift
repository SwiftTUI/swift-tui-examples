#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiment 4 (plan item V13): under `List(selection:)`,
  // which value does SwiftUI write to the selection binding when a row has an
  // explicit `.tag(_:)` that differs from the element's ID?
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter TagAgainstID -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  //
  // Each list has five elements with the IDs 0...4. Where rows are tagged, the
  // tag of element `n` is `n + 100` (or the string "tag-n").
  //
  // How the selection is driven (`SelectionDriver`):
  // - click: the test process becomes the active application and the window
  //   becomes key; then a left mouse-down and mouse-up at the center of the row
  //   with index 2 are sent through `NSApplication.sendEvent(_:)`. (A click on
  //   a row in a window of an inactive application selected nothing.)
  // - Down Arrow: the test process becomes the active application, the window
  //   becomes key, the list's table view becomes first responder, and one Down
  //   Arrow key-down and key-up are sent through `NSApplication.sendEvent(_:)`.
  //   With nothing selected, that selects the first row that can be selected.
  // - none: the test only sets the selection in code and reads which table row
  //   is shown as selected.

  /// Records every value SwiftUI writes to a selection binding.
  @MainActor
  final class SelectionLog<Value: Hashable> {
    var writes: [Value] = []
  }

  /// Owns the selection in `@State` and hands the list a binding that logs each
  /// write before it stores it.
  struct SelectionHost<Value: Hashable, Content: View>: View {
    let log: SelectionLog<Value>
    let content: (Binding<Value>) -> Content
    @State private var selection: Value

    init(
      initial: Value,
      log: SelectionLog<Value>,
      @ViewBuilder content: @escaping (Binding<Value>) -> Content
    ) {
      self.log = log
      self.content = content
      self.selection = initial
    }

    var body: some View {
      content(
        Binding(
          get: { selection },
          set: { newValue in
            log.writes.append(newValue)
            selection = newValue
          }
        )
      )
    }
  }

  enum SelectionDriver: String, CaseIterable {
    case click
    case downArrow = "Down Arrow"
    case none

    /// The drivers that send input.
    static let inputDrivers = [SelectionDriver.click, .downArrow]
  }

  struct SelectionOutcome<Value: Hashable> {
    /// Every value SwiftUI wrote to the binding, in order.
    var writes: [Value]
    /// Row indexes that the backing `NSTableView` shows as selected.
    var selectedRows: [Int]
    var tableRows: Int
  }

  @MainActor
  func measureSelection<Value: Hashable>(
    _ label: String,
    initial: Value,
    driver: SelectionDriver,
    clickedRow: Int = 2,
    @ViewBuilder content: @escaping (Binding<Value>) -> some View
  ) -> SelectionOutcome<Value> {
    let log = SelectionLog<Value>()
    let probe = ProbeWindow(size: CGSize(width: 300, height: 260)) {
      SelectionHost(initial: initial, log: log, content: content)
    }
    defer { probe.close() }
    probe.settle { probe.descendants(of: NSTableView.self).first?.numberOfRows ?? -1 }
    guard let table = probe.descendants(of: NSTableView.self).first else {
      ReferenceExperiments.report("exp4", "\(label): no NSTableView found")
      return SelectionOutcome(writes: [], selectedRows: [], tableRows: -1)
    }
    switch driver {
    case .click:
      probe.activateAndMakeKey()
      let rect = table.rect(ofRow: clickedRow)
      probe.click(at: table.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil))
    case .downArrow:
      probe.activateAndMakeKey()
      probe.window.makeFirstResponder(table)
      probe.keyDown(.downArrow)
      probe.keyUp(.downArrow)
    case .none:
      break
    }
    probe.settle { [log.writes.count, table.selectedRowIndexes.count] }
    let outcome = SelectionOutcome(
      writes: log.writes,
      selectedRows: Array(table.selectedRowIndexes),
      tableRows: table.numberOfRows
    )
    ReferenceExperiments.report(
      "exp4",
      "\(label) [\(driver.rawValue)\(driver == .click ? " row \(clickedRow)" : "")]: "
        + "writes=\(outcome.writes) selectedTableRows=\(outcome.selectedRows)"
    )
    return outcome
  }

  extension SwiftUIReferenceExperiments {
    /// Experiment 4. A tag whose type is the selection's value type replaces
    /// the element's ID as the row's selection value. A tag of any other type
    /// (an `Optional` of the value type included) is ignored, and the ID is
    /// used if its type matches. A row with neither cannot be selected.
    @MainActor
    @Suite("4. An explicit tag against the implicit ID under List(selection:)")
    struct TagAgainstID {
      static let items = ProbeItem.make(5)

      /// The value that the driver selects: element 2 for a click on row 2,
      /// element 0 for Down Arrow from an empty selection.
      private func element(for driver: SelectionDriver) -> Int {
        driver == .click ? 2 : 0
      }

      @Test("No tag: the selection is the element's ID", arguments: SelectionDriver.inputDrivers)
      func noTag(driver: SelectionDriver) {
        let items = Self.items
        let data = measureSelection("List(data), no tag, Int?", initial: Int?.none, driver: driver)
        { selection in
          List(items, selection: selection) { item in Text("Row \(item.id)") }
        }
        let forEach = measureSelection(
          "List { ForEach }, no tag, Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)") }
          }
        }
        let selected = element(for: driver)
        for outcome in [data, forEach] {
          // Observed on macOS 27.2.1: one write, the element's ID.
          #expect(outcome.writes == [selected])
          #expect(outcome.selectedRows == [selected])
        }
      }

      @Test(
        "A tag of the selection's type: the selection is the tag",
        arguments: SelectionDriver.inputDrivers)
      func tagOfTheSelectionType(driver: SelectionDriver) {
        let items = Self.items
        let data = measureSelection(
          "List(data), tag(id + 100), Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(items, selection: selection) { item in
            Text("Row \(item.id)").tag(item.id + 100)
          }
        }
        let forEach = measureSelection(
          "List { ForEach }, tag(id + 100), Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag(item.id + 100) }
          }
        }
        let selected = element(for: driver)
        for outcome in [data, forEach] {
          // Observed on macOS 27.2.1: one write, the tag (102 for element 2),
          // not the ID. Both spellings agree.
          #expect(outcome.writes == [selected + 100])
          #expect(outcome.selectedRows == [selected])
        }

        let set = measureSelection(
          "List { ForEach }, tag(id + 100), Set<Int>", initial: Set<Int>(), driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag(item.id + 100) }
          }
        }
        // Observed on macOS 27.2.1: the same with a `Set` selection.
        #expect(set.writes == [[selected + 100]])
        #expect(set.selectedRows == [selected])

        let string = measureSelection(
          "List { ForEach }, tag(String), String?", initial: String?.none, driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag("tag-\(item.id)") }
          }
        }
        // Observed on macOS 27.2.1: the tag is the selection also when the ID
        // (an `Int`) could not be: the selection type here is `String`.
        #expect(string.writes == ["tag-\(selected)"])
        #expect(string.selectedRows == [selected])
      }

      @Test(
        "A tag of another type: the tag is ignored and the ID is used",
        arguments: SelectionDriver.inputDrivers)
      func tagOfAnotherType(driver: SelectionDriver) {
        let items = Self.items
        let data = measureSelection(
          "List(data), tag(String), Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(items, selection: selection) { item in
            Text("Row \(item.id)").tag("tag-\(item.id)")
          }
        }
        let forEach = measureSelection(
          "List { ForEach }, tag(String), Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag("tag-\(item.id)") }
          }
        }
        let optional = measureSelection(
          "List { ForEach }, tag(Optional(id + 100)), Int?", initial: Int?.none, driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag(Optional(item.id + 100)) }
          }
        }
        let selected = element(for: driver)
        for outcome in [data, forEach, optional] {
          // Observed on macOS 27.2.1: the row is still selectable, and the
          // write is the element's ID. A `String` tag does not match an `Int`
          // selection. Nor does an `Int?` tag: the selection binding is
          // `Binding<Int?>`, but its value type is `Int`.
          #expect(outcome.writes == [selected])
          #expect(outcome.selectedRows == [selected])
        }
      }

      @Test(
        "No tag, and an ID of another type: the row cannot be selected",
        arguments: SelectionDriver.inputDrivers)
      func noMatchingValue(driver: SelectionDriver) {
        let items = Self.items
        let outcome = measureSelection(
          "List { ForEach }, no tag, String? (the ID is an Int)", initial: String?.none,
          driver: driver
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)") }
          }
        }
        // Observed on macOS 27.2.1: nothing is written and no row is selected.
        #expect(outcome.writes.isEmpty)
        #expect(outcome.selectedRows.isEmpty)
      }

      @Test("Static rows: only a tagged row can be selected")
      func staticRows() {
        func staticList(_ selection: Binding<Int?>) -> some View {
          List(selection: selection) {
            Text("Static 0")
            Text("Static 1")
            Text("Static 2").tag(7)
            Text("Static 3")
          }
        }
        let tagged = measureSelection(
          "static rows, row 2 tagged 7", initial: Int?.none, driver: .click, clickedRow: 2,
          content: staticList)
        // Observed on macOS 27.2.1: a click on the tagged row writes its tag.
        #expect(tagged.writes == [7])
        #expect(tagged.selectedRows == [2])

        let untagged = measureSelection(
          "static rows, row 2 tagged 7", initial: Int?.none, driver: .click, clickedRow: 0,
          content: staticList)
        // Observed on macOS 27.2.1: a click on a row with no tag writes nothing.
        #expect(untagged.writes.isEmpty)
        #expect(untagged.selectedRows.isEmpty)

        let arrow = measureSelection(
          "static rows, row 2 tagged 7", initial: Int?.none, driver: .downArrow,
          content: staticList)
        // Observed on macOS 27.2.1: Down Arrow from an empty selection skips
        // rows 0 and 1 and selects the tagged row.
        #expect(arrow.writes == [7])
        #expect(arrow.selectedRows == [2])
      }

      @Test("A selection set in code: the tag selects the row, the ID does not")
      func selectionSetInCode() {
        let items = Self.items
        func taggedList(_ selection: Binding<Int?>) -> some View {
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag(item.id + 100) }
          }
        }
        let byTag = measureSelection(
          "tag(id + 100), selection starts as 102", initial: Int?.some(102), driver: .none,
          content: taggedList)
        // Observed on macOS 27.2.1: the row tagged 102 (element 2) is selected.
        #expect(byTag.selectedRows == [2])
        #expect(byTag.writes.isEmpty)

        let byID = measureSelection(
          "tag(id + 100), selection starts as 2", initial: Int?.some(2), driver: .none,
          content: taggedList)
        // Observed on macOS 27.2.1: the ID of a tagged row selects nothing.
        // The tag replaces the ID; it is not a second way to name the row.
        #expect(byID.selectedRows.isEmpty)
        #expect(byID.writes.isEmpty)

        let mismatched = measureSelection(
          "tag(String), selection starts as 2", initial: Int?.some(2), driver: .none
        ) { selection in
          List(selection: selection) {
            ForEach(items) { item in Text("Row \(item.id)").tag("tag-\(item.id)") }
          }
        }
        // Observed on macOS 27.2.1: with a tag of another type, the ID selects
        // the row.
        #expect(mismatched.selectedRows == [2])
        #expect(mismatched.writes.isEmpty)
      }
    }
  }
#endif
