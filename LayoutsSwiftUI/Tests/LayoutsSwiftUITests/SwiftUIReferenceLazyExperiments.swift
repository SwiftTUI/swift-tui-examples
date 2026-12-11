#if canImport(AppKit)
  import AppKit
  import SwiftUI
  import Testing

  // SwiftUI reference experiments 1, 2, 3 and 7 (plan items V13 and V14): how
  // many rows `LazyVStack` and `List` instantiate, and how many rows a `List`
  // makes from one element.
  //
  // Run (from the repository root):
  //
  //   SWIFTUI_REFERENCE_EXPERIMENTS=1 swiftly run swift test \
  //     --package-path LayoutsSwiftUI --filter SwiftUIReferenceExperiments -j 6
  //
  // Every value in an `#expect` was observed on macOS 27.2.1 (26B131) with the
  // macOS 27.2 SDK; `SwiftUIReferenceHarness.swift` has the full environment.
  // The window content is 400 x 300 points. A probe row is 20 points high. In a
  // `List` (default style) it makes a 28-point table row, and the first row
  // starts 10 points below the top of the list.
  //
  // Terms used in the comments:
  // - "row closure calls": how often the `ForEach` or `List` row content closure
  //   ran. SwiftUI runs it to make the row's view value, not to show the row.
  // - "row bodies": how many `ProbeRow.body` evaluations ran. A row that has a
  //   body evaluation is instantiated.

  /// What one hosted view did by the time it settled.
  struct InstantiationMeasurement {
    var counts: ProbeCounts
    /// Frame of the probed view in the hosting view's coordinates.
    var frame: CGRect?
    var bodySpan: String
    var appearSpan: String
    /// How many wrapper-view bodies ran (see `ProbeRecorder.wrapperBodies`).
    var wrapperBodies: Int
    var distinctWrapperBodies: Int
    /// `numberOfRows` of the `NSTableView` that backs a `List`, if there is one.
    var tableRows: Int?
    /// Height of the first table row, if there is a table.
    var firstRowHeight: CGFloat?
    var events: [String]

    var summary: String {
      var parts = [
        "\(counts)", "bodySpan=\(bodySpan)", "appearSpan=\(appearSpan)",
        "frame=\(frame.map { "\($0)" } ?? "nil")",
      ]
      if wrapperBodies > 0 {
        parts.append("wrapperBodies=\(wrapperBodies) (distinct \(distinctWrapperBodies))")
      }
      if let tableRows { parts.append("tableRows=\(tableRows)") }
      if let firstRowHeight { parts.append("firstRowHeight=\(firstRowHeight)") }
      if !events.isEmpty { parts.append("events=\(events.count)") }
      return parts.joined(separator: ", ")
    }
  }

  @MainActor
  func measureInstantiation(
    _ experiment: String,
    _ label: String,
    @ViewBuilder content: (ProbeRecorder) -> some View
  ) -> InstantiationMeasurement {
    let recorder = ProbeRecorder()
    let probe = ProbeWindow(size: CGSize(width: 400, height: 300)) {
      content(recorder)
    }
    defer { probe.close() }
    let counts = probe.settle { recorder.counts }
    let table = probe.descendants(of: NSTableView.self).first
    let measurement = InstantiationMeasurement(
      counts: counts,
      frame: recorder.frame.map(probe.contentFrame(fromGlobal:)),
      bodySpan: ProbeRecorder.span(recorder.bodies),
      appearSpan: ProbeRecorder.span(recorder.appears),
      wrapperBodies: recorder.wrapperBodies.count,
      distinctWrapperBodies: Set(recorder.wrapperBodies).count,
      tableRows: table?.numberOfRows,
      firstRowHeight: table.flatMap { $0.numberOfRows > 0 ? $0.rect(ofRow: 0).height : nil },
      events: recorder.events
    )
    ReferenceExperiments.report(experiment, "\(label): \(measurement.summary)")
    return measurement
  }

  private let probeItems = ProbeItem.make(1000)

  /// 1,000 probe rows in a `LazyVStack` with no spacing: 20,000 points of rows.
  private struct ProbeLazyStack: View {
    let recorder: ProbeRecorder

    var body: some View {
      LazyVStack(spacing: 0) {
        ForEach(0..<1000, id: \.self) { index in
          ProbeRow(index, recorder: recorder)
        }
      }
      .probeGeometry(into: recorder)
    }
  }

  /// The same 1,000 rows in an eager `VStack`.
  private struct ProbeEagerStack: View {
    let recorder: ProbeRecorder

    var body: some View {
      VStack(spacing: 0) {
        ForEach(0..<1000, id: \.self) { index in
          ProbeRow(index, recorder: recorder)
        }
      }
      .probeGeometry(into: recorder)
    }
  }

  /// A `List` of probe rows, one row for each element.
  private struct ProbeList: View {
    let recorder: ProbeRecorder
    var count = 1000

    var body: some View {
      List(ProbeItem.make(count)) { item in
        ProbeRow(item.id, recorder: recorder)
      }
      .probeGeometry(into: recorder)
    }
  }

  /// A row view whose body makes two views for one element.
  private struct PairRow: View {
    let index: Int
    let recorder: ProbeRecorder

    var body: some View {
      let _ = recorder.wrapperBodies.append(index)
      ProbeRow(index, recorder: recorder)
      ProbeRow(index + 100_000, recorder: recorder)
    }
  }

  /// A row view whose body makes one view or none.
  private struct MaybeRow: View {
    let index: Int
    let recorder: ProbeRecorder

    var body: some View {
      let _ = recorder.wrapperBodies.append(index)
      if index.isMultiple(of: 2) {
        ProbeRow(index, recorder: recorder)
      }
    }
  }

  /// A row view whose body always makes one view, from one of two branches.
  private struct EitherRow: View {
    let index: Int
    let recorder: ProbeRecorder

    var body: some View {
      let _ = recorder.wrapperBodies.append(index)
      if index.isMultiple(of: 2) {
        ProbeRow(index, recorder: recorder)
      } else {
        ProbeRow(index + 100_000, recorder: recorder)
      }
    }
  }

  /// A row that records the `isEnabled` value it sees.
  private struct EnabledProbeRow: View {
    let index: Int
    let recorder: ProbeRecorder
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
      let _ = recorder.events.append("isEnabled=\(isEnabled)")
      ProbeRow(index, recorder: recorder)
    }
  }

  extension SwiftUIReferenceExperiments {
    // MARK: - Experiment 1

    /// Experiment 1. A `LazyVStack` that is not inside a `ScrollView`
    /// instantiates every row, takes its full height whatever it is proposed,
    /// and overflows its parent. It behaves as an eager `VStack` does.
    @MainActor
    @Suite("1. LazyVStack outside a ScrollView")
    struct LazyStackOutsideScrollView {
      private func expectEveryRowInstantiated(_ measurement: InstantiationMeasurement) {
        // Observed on macOS 27.2.1: all 1,000 row bodies run, once each.
        #expect(measurement.counts.bodies == 1000)
        #expect(measurement.counts.distinctBodies == 1000)
        // Observed on macOS 27.2.1: `onAppear` runs for all 1,000 rows, although
        // the window shows at most 15 of them, and no `onDisappear` runs.
        #expect(measurement.counts.appears == 1000)
        #expect(measurement.counts.distinctAppears == 1000)
        #expect(measurement.counts.disappears == 0)
        // Observed on macOS 27.2.1: the row closure runs twice for each row.
        #expect(measurement.counts.inits == 2000)
        #expect(measurement.counts.distinctInits == 1000)
      }

      @Test("a. The root of a fixed-size window")
      func rootOfFixedSizeWindow() {
        let measurement = measureInstantiation("exp1", "a root of a 400x300 window") {
          ProbeLazyStack(recorder: $0)
        }
        expectEveryRowInstantiated(measurement)
        // Observed on macOS 27.2.1: the stack is 20,000 points high in a
        // 300-point window, centered, so it starts 9,850 points above the top.
        #expect(measurement.frame == CGRect(x: 0, y: -9850, width: 400, height: 20_000))
      }

      @Test("b. Inside a VStack with siblings")
      func insideVStackWithSiblings() {
        let measurement = measureInstantiation("exp1", "b VStack { header; stack; footer }") {
          recorder in
          VStack(spacing: 0) {
            Text("Header").frame(height: 30)
            ProbeLazyStack(recorder: recorder)
            Text("Footer").frame(height: 30)
          }
        }
        expectEveryRowInstantiated(measurement)
        // Observed on macOS 27.2.1: the siblings do not shrink the stack. The
        // VStack is 20,060 points high and centered in the window.
        #expect(measurement.frame == CGRect(x: 0, y: -9850, width: 400, height: 20_000))
      }

      @Test("c. Under fixedSize()")
      func underFixedSize() throws {
        let both = measureInstantiation("exp1", "c fixedSize()") { recorder in
          ProbeLazyStack(recorder: recorder).fixedSize()
        }
        expectEveryRowInstantiated(both)
        let frame = try #require(both.frame)
        // Observed on macOS 27.2.1: full height again.
        #expect(frame.height == 20_000)
        #expect(frame.minY == -9850)
        // Observed on macOS 27.2.1: the ideal width is 37.5 points, the width of
        // the first row's text ("Row 0"). Later rows are wider, and an eager
        // VStack reports the widest row (asserted below). So a LazyVStack
        // instantiates every row here but does not measure every row for its
        // ideal width. The exact widths depend on the system font, so the
        // assertions use ranges.
        #expect((37.0...38.0).contains(frame.width))

        let eager = measureInstantiation("exp1", "c eager VStack fixedSize()") { recorder in
          ProbeEagerStack(recorder: recorder).fixedSize()
        }
        let eagerFrame = try #require(eager.frame)
        // Observed on macOS 27.2.1: 54.5 points.
        #expect((54.0...55.0).contains(eagerFrame.width))
        #expect(eagerFrame.height == 20_000)

        let vertical = measureInstantiation(
          "exp1", "c fixedSize(horizontal: false, vertical: true)"
        ) { recorder in
          ProbeLazyStack(recorder: recorder).fixedSize(horizontal: false, vertical: true)
        }
        expectEveryRowInstantiated(vertical)
        // Observed on macOS 27.2.1.
        #expect(vertical.frame == CGRect(x: 0, y: -9850, width: 400, height: 20_000))
      }

      @Test("d. Given an explicit frame(height:)")
      func underExplicitFrameHeight() {
        let centered = measureInstantiation("exp1", "d frame(height: 200)") { recorder in
          ProbeLazyStack(recorder: recorder).frame(height: 200)
        }
        expectEveryRowInstantiated(centered)
        // Observed on macOS 27.2.1: the frame does not limit the stack. The
        // stack stays 20,000 points high and overflows the 200-point frame.
        #expect(centered.frame == CGRect(x: 0, y: -9850, width: 400, height: 20_000))

        let top = measureInstantiation("exp1", "d frame(height: 200, alignment: .top)") {
          recorder in
          ProbeLazyStack(recorder: recorder).frame(height: 200, alignment: .top)
        }
        expectEveryRowInstantiated(top)
        // Observed on macOS 27.2.1: with top alignment the stack starts at the
        // top of the frame (50 points down) and overflows downwards. Rows below
        // the window still get `onAppear`.
        #expect(top.frame == CGRect(x: 0, y: 50, width: 400, height: 20_000))
      }

      @Test("Comparison: an eager VStack, and a LazyVStack inside a ScrollView")
      func comparisons() {
        let eager = measureInstantiation("exp1", "comparison: eager VStack root") {
          ProbeEagerStack(recorder: $0)
        }
        // Observed on macOS 27.2.1: the same numbers as the LazyVStack in case a.
        expectEveryRowInstantiated(eager)
        #expect(eager.frame == CGRect(x: 0, y: -9850, width: 400, height: 20_000))

        let scrolled = measureInstantiation("exp1", "comparison: ScrollView { stack }") {
          recorder in
          ScrollView { ProbeLazyStack(recorder: recorder) }
        }
        // Observed on macOS 27.2.1: inside a ScrollView the stack instantiates
        // the 15 rows that fit in 300 points and no others.
        #expect(scrolled.counts.bodies == 15)
        #expect(scrolled.counts.appears == 15)
        #expect(scrolled.appearSpan == "0...14")
        #expect(scrolled.counts.inits == 30)
        #expect(scrolled.frame?.height == 20_000)

        let nested = measureInstantiation(
          "exp1", "comparison: ScrollView { VStack { header; stack; footer } }"
        ) { recorder in
          ScrollView {
            VStack(spacing: 0) {
              Text("Header").frame(height: 30)
              ProbeLazyStack(recorder: recorder)
              Text("Footer").frame(height: 30)
            }
          }
        }
        // Observed on macOS 27.2.1: the stack stays lazy when a VStack is
        // between it and the ScrollView. 270 points show 14 rows.
        #expect(nested.counts.bodies == 14)
        #expect(nested.counts.appears == 14)
        #expect(nested.appearSpan == "0...13")
      }
    }

    // MARK: - Experiment 2

    /// Experiment 2. A `List` has no ideal height: where its parent does not
    /// give it a height, it collapses to zero and shows no row.
    @MainActor
    @Suite("2. List in a VStack, under fixedSize(), and inside a ScrollView")
    struct ListPlacement {
      @Test("Baseline: the root of a fixed-size window")
      func rootOfFixedSizeWindow() {
        let measurement = measureInstantiation("exp2", "baseline: root of a 400x300 window") {
          ProbeList(recorder: $0)
        }
        // Observed on macOS 27.2.1: the list fills the window.
        #expect(measurement.frame == CGRect(x: 0, y: 0, width: 400, height: 300))
        #expect(measurement.tableRows == 1000)
        // Observed on macOS 27.2.1: 13 rows are instantiated. Rows 0...10 are
        // visible (row 10 in part); rows 11 and 12 are below the window. 13 is
        // 300 / 24 rounded up, and 24 points is the backing table's
        // `rowHeight` before it has measured a row (a real row is 28 points).
        // Experiment 7 shows the same 13 for taller rows.
        #expect(measurement.counts.bodies == 13)
        #expect(measurement.counts.appears == 13)
        #expect(measurement.appearSpan == "0...12")
        // Observed on macOS 27.2.1: the row closure runs for the first 301
        // elements before any scrolling, and 13 more times for the 13 rows
        // that are instantiated.
        #expect(measurement.counts.distinctInits == 301)
        #expect(measurement.counts.inits == 314)
      }

      @Test("a. In a VStack with siblings")
      func inVStackWithSiblings() {
        let measurement = measureInstantiation("exp2", "a VStack { header; list; footer }") {
          recorder in
          VStack(spacing: 0) {
            Text("Header").frame(height: 30)
            ProbeList(recorder: recorder)
            Text("Footer").frame(height: 30)
          }
        }
        // Observed on macOS 27.2.1: the list takes the height that the
        // siblings leave (300 - 30 - 30) and scrolls inside it.
        #expect(measurement.frame == CGRect(x: 0, y: 30, width: 400, height: 240))
        #expect(measurement.tableRows == 1000)
        // Observed on macOS 27.2.1: 10 rows are instantiated (240 / 24). Rows
        // 0...8 are visible (row 8 in part); row 9 is below the visible area.
        #expect(measurement.counts.bodies == 10)
        #expect(measurement.counts.appears == 10)
        #expect(measurement.appearSpan == "0...9")
        #expect(measurement.counts.distinctInits == 301)
      }

      @Test("b. Under fixedSize()")
      func underFixedSize() {
        let both = measureInstantiation("exp2", "b fixedSize()") { recorder in
          ProbeList(recorder: recorder).fixedSize()
        }
        // Observed on macOS 27.2.1: the list's ideal size is zero in both
        // dimensions. It is a 0 x 0 view at the center of the window.
        #expect(both.frame == CGRect(x: 200, y: 150, width: 0, height: 0))
        // Observed on macOS 27.2.1: no row is instantiated and no `onAppear`
        // runs. The table still has all 1,000 rows, and the row closure still
        // ran for the first 301 elements.
        #expect(both.counts.bodies == 0)
        #expect(both.counts.appears == 0)
        #expect(both.tableRows == 1000)
        #expect(both.counts.distinctInits == 301)
        #expect(both.counts.inits == 301)

        let vertical = measureInstantiation(
          "exp2", "b fixedSize(horizontal: false, vertical: true)"
        ) { recorder in
          ProbeList(recorder: recorder).fixedSize(horizontal: false, vertical: true)
        }
        // Observed on macOS 27.2.1: full width, zero height, no row.
        #expect(vertical.frame == CGRect(x: 0, y: 150, width: 400, height: 0))
        #expect(vertical.counts.bodies == 0)
        #expect(vertical.counts.appears == 0)
        #expect(vertical.tableRows == 1000)
      }

      @Test("c. Inside a ScrollView")
      func insideScrollView() {
        let measurement = measureInstantiation("exp2", "c ScrollView { list }") { recorder in
          ScrollView { ProbeList(recorder: recorder) }
        }
        // Observed on macOS 27.2.1: the ScrollView proposes no height, so the
        // list is 0 points high. No row is instantiated, and no `onAppear` runs.
        #expect(measurement.frame == CGRect(x: 0, y: 0, width: 400, height: 0))
        #expect(measurement.counts.bodies == 0)
        #expect(measurement.counts.appears == 0)
        #expect(measurement.tableRows == 1000)
        #expect(measurement.counts.distinctInits == 301)

        let short = measureInstantiation("exp2", "c ScrollView { list of 20 }") { recorder in
          ScrollView { ProbeList(recorder: recorder, count: 20) }
        }
        // Observed on macOS 27.2.1: the same for a list whose 20 rows would fit
        // on one screen. The list does not grow to its content.
        #expect(short.frame == CGRect(x: 0, y: 0, width: 400, height: 0))
        #expect(short.counts.bodies == 0)
        #expect(short.counts.appears == 0)
        #expect(short.tableRows == 20)
        #expect(short.counts.distinctInits == 20)
      }
    }

    // MARK: - Experiment 3

    /// Experiment 3. Each view that the row closure makes is one row, in both
    /// spellings. A constant number of views for each element keeps the list
    /// lazy. A number that can vary, or a row that comes from one of several
    /// branches, makes SwiftUI run the row closure (and a wrapper view's body)
    /// for every element; it still instantiates only the visible rows.
    @MainActor
    @Suite("3. Rows per element: List(data) { a; b } against List { ForEach(data) { a; b } }")
    struct RowsPerElement {
      @Test("One view for each element")
      func oneViewForEachElement() {
        let data = measureInstantiation("exp3", "List(data) { a }") { recorder in
          List(probeItems) { item in
            let _ = recorder.closureCalls.append(item.id)
            ProbeRow(item.id, recorder: recorder)
          }
        }
        let forEach = measureInstantiation("exp3", "List { ForEach(data) { a } }") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
          }
        }
        for measurement in [data, forEach] {
          // Observed on macOS 27.2.1: one row for each element.
          #expect(measurement.tableRows == 1000)
          // Observed on macOS 27.2.1: the row closure runs for 301 of the 1,000
          // elements, and 13 row bodies run.
          #expect(measurement.counts.distinctClosureCalls == 301)
          #expect(measurement.counts.closureCalls == 314)
          #expect(measurement.counts.bodies == 13)
          #expect(measurement.counts.appears == 13)
        }
      }

      @Test("Two views for each element")
      func twoViewsForEachElement() {
        let data = measureInstantiation("exp3", "List(data) { a; b }") { recorder in
          List(probeItems) { item in
            let _ = recorder.closureCalls.append(item.id)
            ProbeRow(item.id, recorder: recorder)
            ProbeRow(item.id + 100_000, recorder: recorder)
          }
        }
        let forEach = measureInstantiation("exp3", "List { ForEach(data) { a; b } }") {
          recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
              ProbeRow(item.id + 100_000, recorder: recorder)
            }
          }
        }
        for measurement in [data, forEach] {
          // Observed on macOS 27.2.1: two rows for each element in both
          // spellings. `a` and `b` are separate rows.
          #expect(measurement.tableRows == 2000)
          // Observed on macOS 27.2.1: still lazy. The row closure runs for 151
          // elements (302 rows), and 13 row bodies run: `a` of elements 0...6
          // and `b` of elements 0...5.
          #expect(measurement.counts.distinctClosureCalls == 151)
          #expect(measurement.counts.closureCalls == 158)
          #expect(measurement.counts.bodies == 13)
          #expect(measurement.counts.appears == 13)
          #expect(measurement.appearSpan == "0...100005")
        }

        let dataWrapper = measureInstantiation("exp3", "List(data) { PairRow }") { recorder in
          List(probeItems) { item in
            let _ = recorder.closureCalls.append(item.id)
            PairRow(index: item.id, recorder: recorder)
          }
        }
        let forEachWrapper = measureInstantiation("exp3", "List { ForEach(data) { PairRow } }") {
          recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              PairRow(index: item.id, recorder: recorder)
            }
          }
        }
        for measurement in [dataWrapper, forEachWrapper] {
          // Observed on macOS 27.2.1: a row view whose body makes two views
          // also gives two rows for each element, and stays lazy: 7 `PairRow`
          // bodies run for the 13 rows that are instantiated.
          #expect(measurement.tableRows == 2000)
          #expect(measurement.distinctWrapperBodies == 7)
          #expect(measurement.counts.distinctClosureCalls == 151)
          #expect(measurement.counts.bodies == 13)
        }
      }

      @Test("A number of views that varies from element to element")
      func varyingNumberOfViews() {
        let data = measureInstantiation("exp3", "List(data) { if even { a } }") { recorder in
          List(probeItems) { item in
            let _ = recorder.closureCalls.append(item.id)
            if item.id.isMultiple(of: 2) {
              ProbeRow(item.id, recorder: recorder)
            }
          }
        }
        let forEach = measureInstantiation("exp3", "List { ForEach(data) { if even { a } } }") {
          recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              if item.id.isMultiple(of: 2) {
                ProbeRow(item.id, recorder: recorder)
              }
            }
          }
        }
        for measurement in [data, forEach] {
          // Observed on macOS 27.2.1: 500 rows, one for each even element.
          #expect(measurement.tableRows == 500)
          // Observed on macOS 27.2.1: the row closure runs for every element
          // (twice each), not for the first 301 only.
          #expect(measurement.counts.distinctClosureCalls == 1000)
          #expect(measurement.counts.closureCalls == 2000)
          // Observed on macOS 27.2.1: only 13 row bodies run. Row instantiation
          // stays lazy.
          #expect(measurement.counts.bodies == 13)
          #expect(measurement.counts.appears == 13)
          #expect(measurement.appearSpan == "0...24")
        }

        let dataWrapper = measureInstantiation("exp3", "List(data) { MaybeRow }") { recorder in
          List(probeItems) { item in MaybeRow(index: item.id, recorder: recorder) }
        }
        let forEachWrapper = measureInstantiation("exp3", "List { ForEach(data) { MaybeRow } }") {
          recorder in
          List {
            ForEach(probeItems) { item in MaybeRow(index: item.id, recorder: recorder) }
          }
        }
        for measurement in [dataWrapper, forEachWrapper] {
          // Observed on macOS 27.2.1: when the `if` is inside a row view's
          // body, SwiftUI runs that body for all 1,000 elements to count the
          // rows. The rows inside it stay lazy: 13 `ProbeRow` bodies run.
          #expect(measurement.tableRows == 500)
          #expect(measurement.wrapperBodies == 1000)
          #expect(measurement.distinctWrapperBodies == 1000)
          #expect(measurement.counts.bodies == 13)
        }
      }

      @Test("One view for each element, from one of several branches")
      func oneViewFromSeveralBranches() {
        let closure = measureInstantiation(
          "exp3", "List { ForEach(data) { if even { a } else { b } } }"
        ) { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              if item.id.isMultiple(of: 2) {
                ProbeRow(item.id, recorder: recorder)
              } else {
                ProbeRow(item.id + 100_000, recorder: recorder)
              }
            }
          }
        }
        // Observed on macOS 27.2.1: 1,000 rows, but the row closure runs for
        // every element (twice each). The count is constant; the branch is not.
        #expect(closure.tableRows == 1000)
        #expect(closure.counts.distinctClosureCalls == 1000)
        #expect(closure.counts.closureCalls == 2000)
        #expect(closure.counts.bodies == 13)

        let wrapper = measureInstantiation("exp3", "List { ForEach(data) { EitherRow } }") {
          recorder in
          List {
            ForEach(probeItems) { item in EitherRow(index: item.id, recorder: recorder) }
          }
        }
        // Observed on macOS 27.2.1: with the `if`/`else` inside a row view's
        // body, that body runs for all 1,000 elements.
        #expect(wrapper.tableRows == 1000)
        #expect(wrapper.distinctWrapperBodies == 1000)
        #expect(wrapper.counts.bodies == 13)

        let erased = measureInstantiation("exp3", "List { ForEach(data) { AnyView(a) } }") {
          recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              AnyView(ProbeRow(item.id, recorder: recorder))
            }
          }
        }
        // Observed on macOS 27.2.1: an `AnyView` row also makes the row closure
        // run for every element.
        #expect(erased.tableRows == 1000)
        #expect(erased.counts.distinctClosureCalls == 1000)
        #expect(erased.counts.bodies == 13)

        let contained = measureInstantiation(
          "exp3", "List { ForEach(data) { VStack { MaybeRow } } }"
        ) { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              VStack { MaybeRow(index: item.id, recorder: recorder) }
            }
          }
        }
        // Observed on macOS 27.2.1: a container around the varying content
        // restores the lazy path: 1,000 rows, the row closure runs for 301
        // elements, and 13 `MaybeRow` bodies run.
        #expect(contained.tableRows == 1000)
        #expect(contained.counts.distinctClosureCalls == 301)
        #expect(contained.distinctWrapperBodies == 13)
      }

      @Test("Comparison: the same row closures in a LazyVStack inside a ScrollView")
      func lazyVStackComparison() {
        let pair = measureInstantiation("exp3", "ScrollView { LazyVStack { ForEach { a; b } } }") {
          recorder in
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(probeItems) { item in
                let _ = recorder.closureCalls.append(item.id)
                ProbeRow(item.id, recorder: recorder)
                ProbeRow(item.id + 100_000, recorder: recorder)
              }
            }
          }
        }
        // Observed on macOS 27.2.1: 15 rows fit; the row closure runs for the 8
        // elements that supply them. No fixed batch of 301.
        #expect(pair.counts.distinctClosureCalls == 8)
        #expect(pair.counts.bodies == 15)
        #expect(pair.counts.appears == 15)

        let varying = measureInstantiation(
          "exp3", "ScrollView { LazyVStack { ForEach { if even { a } } } }"
        ) { recorder in
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(probeItems) { item in
                let _ = recorder.closureCalls.append(item.id)
                if item.id.isMultiple(of: 2) {
                  ProbeRow(item.id, recorder: recorder)
                }
              }
            }
          }
        }
        // Observed on macOS 27.2.1: a varying number of views does not make a
        // LazyVStack eager. The row closure runs for elements 0...28 only.
        #expect(varying.counts.distinctClosureCalls == 29)
        #expect(varying.counts.bodies == 15)
        #expect(varying.appearSpan == "0...28")
      }
    }

    // MARK: - Experiment 7

    /// Experiment 7. A modifier on a `ForEach` inside a `List` applies to each
    /// row. The list stays lazy and the row count does not change.
    @MainActor
    @Suite("7. A modifier applied to a ForEach inside a List")
    struct ModifiedForEachInList {
      private func expectLazyAndUnchanged(_ measurement: InstantiationMeasurement) {
        // Observed on macOS 27.2.1: 1,000 rows, as without the modifier.
        #expect(measurement.tableRows == 1000)
        // Observed on macOS 27.2.1: the row closure runs for 301 elements, and
        // 13 rows are instantiated, as without the modifier.
        #expect(measurement.counts.distinctClosureCalls == 301)
        #expect(measurement.counts.closureCalls == 314)
        #expect(measurement.counts.bodies == 13)
        #expect(measurement.counts.appears == 13)
        #expect(measurement.counts.disappears == 0)
      }

      @Test("No modifier (baseline)")
      func baseline() {
        let measurement = measureInstantiation("exp7", "no modifier") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
          }
        }
        expectLazyAndUnchanged(measurement)
        // Observed on macOS 27.2.1: a table row is 28 points high.
        #expect(measurement.firstRowHeight == 28)
      }

      @Test("padding()")
      func padding() {
        let measurement = measureInstantiation("exp7", ".padding()") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .padding()
          }
        }
        expectLazyAndUnchanged(measurement)
        // Observed on macOS 27.2.1: the padding goes on each row. A row is 60
        // points high (28 + 16 + 16). 13 rows are still instantiated (asserted
        // above), although 5 of them fill the window: the first batch does not
        // depend on the real row height.
        #expect(measurement.firstRowHeight == 60)
      }

      @Test("frame(height:)")
      func frameHeight() {
        let measurement = measureInstantiation("exp7", ".frame(height: 40)") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .frame(height: 40)
          }
        }
        expectLazyAndUnchanged(measurement)
        // Observed on macOS 27.2.1: the frame goes on each row. A row is 48
        // points high (40 + 8). 13 rows are still instantiated.
        #expect(measurement.firstRowHeight == 48)
      }

      @Test("foregroundStyle(_:)")
      func foregroundStyle() {
        let measurement = measureInstantiation("exp7", ".foregroundStyle(.red)") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .foregroundStyle(.red)
          }
        }
        expectLazyAndUnchanged(measurement)
      }

      @Test("listRowBackground(_:)")
      func listRowBackground() {
        let measurement = measureInstantiation("exp7", ".listRowBackground(Color.yellow)") {
          recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .listRowBackground(Color.yellow)
          }
        }
        expectLazyAndUnchanged(measurement)
      }

      @Test("disabled(true)")
      func disabled() {
        let measurement = measureInstantiation("exp7", ".disabled(true)") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              EnabledProbeRow(index: item.id, recorder: recorder)
            }
            .disabled(true)
          }
        }
        expectLazyAndUnchanged(measurement)
        // Observed on macOS 27.2.1: each instantiated row sees
        // `isEnabled == false`.
        #expect(measurement.events == Array(repeating: "isEnabled=false", count: 13))
      }

      @Test("onDelete(perform:) and onMove(perform:)")
      func onDeleteAndOnMove() {
        let delete = measureInstantiation("exp7", ".onDelete") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .onDelete { _ in }
          }
        }
        expectLazyAndUnchanged(delete)

        let move = measureInstantiation("exp7", ".onMove") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .onMove { _, _ in }
          }
        }
        expectLazyAndUnchanged(move)
      }

      @Test("onAppear(perform:)")
      func onAppear() {
        let measurement = measureInstantiation("exp7", ".onAppear on the ForEach") { recorder in
          List {
            ForEach(probeItems) { item in
              let _ = recorder.closureCalls.append(item.id)
              ProbeRow(item.id, recorder: recorder)
            }
            .onAppear { recorder.events.append("forEachAppear") }
          }
        }
        expectLazyAndUnchanged(measurement)
        // Observed on macOS 27.2.1: 13 rows appear and each row's own `onAppear`
        // runs (asserted above), but the `onAppear` on the ForEach runs once,
        // not once for each row.
        #expect(measurement.events == ["forEachAppear"])
      }
    }
  }
#endif
