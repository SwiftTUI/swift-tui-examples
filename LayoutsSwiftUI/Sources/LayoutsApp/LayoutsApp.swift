import Splash
import SwiftUI
import SwiftUILayouts

@main
struct LayoutsApp: App {
  var body: some Scene {
    WindowGroup {
      LayoutsRoot()
    }
  }
}

struct LayoutsRoot: View {
  @State private var selectedID = LayoutCatalog.all.first?.id
  @FocusState private var receivesLayoutNavigation: Bool

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      LayoutSidebar(selectedID: $selectedID)
        .frame(minWidth: 260, idealWidth: 320, maxWidth: 360)

      Divider()

      if let selectedEntry {
        LayoutDetail(entry: selectedEntry)
      } else {
        ContentUnavailableView("No Layout", systemImage: "rectangle.split.2x1")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .focusable(true)
    .focused($receivesLayoutNavigation)
    .defaultFocus($receivesLayoutNavigation, true)
    .onAppear {
      receivesLayoutNavigation = true
    }
    .onKeyPress(.upArrow) {
      moveSelection(by: -1)
      return .handled
    }
    .onKeyPress(.downArrow) {
      moveSelection(by: 1)
      return .handled
    }
  }

  private var selectedEntry: LayoutEntry? {
    guard let selectedID else {
      return nil
    }

    return LayoutCatalog.entry(id: selectedID)
  }

  private func moveSelection(by offset: Int) {
    guard !LayoutCatalog.all.isEmpty else {
      selectedID = nil
      return
    }

    guard
      let selectedID,
      let currentIndex = LayoutCatalog.all.firstIndex(where: { $0.id == selectedID })
    else {
      selectedID = LayoutCatalog.all.first?.id
      return
    }

    let nextIndex = min(
      max(currentIndex + offset, LayoutCatalog.all.startIndex),
      LayoutCatalog.all.index(before: LayoutCatalog.all.endIndex)
    )
    self.selectedID = LayoutCatalog.all[nextIndex].id
  }
}

private struct LayoutSidebar: View {
  @Binding var selectedID: LayoutEntry.ID?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Layouts")
          .font(.title2.weight(.semibold))
        Text("\(LayoutCatalog.all.count) examples")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .padding()

      Divider()

      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(LayoutEntry.Category.allCases, id: \.rawValue) { category in
              let entries = LayoutCatalog.all.filter { $0.category == category }
              if !entries.isEmpty {
                LayoutSidebarSection(
                  category: category,
                  entries: entries,
                  selectedID: $selectedID
                )
              }
            }
          }
          .padding(12)
        }
        .onChange(of: selectedID) { _, newValue in
          guard let newValue else {
            return
          }

          withAnimation {
            proxy.scrollTo(newValue, anchor: .center)
          }
        }
      }
    }
    .background(.background)
  }
}

private struct LayoutSidebarSection: View {
  let category: LayoutEntry.Category
  let entries: [LayoutEntry]
  @Binding var selectedID: LayoutEntry.ID?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(category.rawValue)
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .textCase(.uppercase)
        .padding(.horizontal, 6)

      VStack(alignment: .leading, spacing: 2) {
        ForEach(entries) { entry in
          Button {
            selectedID = entry.id
          } label: {
            LayoutSidebarRow(
              entry: entry,
              isSelected: selectedID == entry.id
            )
          }
          .id(entry.id)
          .buttonStyle(.plain)
        }
      }
    }
  }
}

private struct LayoutSidebarRow: View {
  let entry: LayoutEntry
  let isSelected: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(entry.title)
        .font(.callout.weight(isSelected ? .semibold : .regular))
        .foregroundStyle(.primary)
        .lineLimit(1)
      Text(entry.blurb)
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background {
      RoundedRectangle(cornerRadius: 6)
        .fill(isSelected ? SwiftUI.Color.accentColor.opacity(0.14) : SwiftUI.Color.clear)
    }
    .contentShape(Rectangle())
  }
}

private struct LayoutDetail: View {
  let entry: LayoutEntry

  @State private var codeSectionHeight: CGFloat = Self.defaultCodeSectionHeight

  private static let defaultCodeSectionHeight: CGFloat = 260
  private static let minimumCodeSectionHeight: CGFloat = 160
  private static let minimumPreviewHeight: CGFloat = 220

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        Text(entry.title)
          .font(.title2.weight(.semibold))
        Text(entry.blurb)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      .padding()

      Divider()

      GeometryReader { proxy in
        let maximumCodeSectionHeight = Self.maximumCodeSectionHeight(in: proxy.size)

        let height = codeSectionHeightBinding(maximum: maximumCodeSectionHeight)

        VStack(alignment: .leading, spacing: 0) {
          entry.makeView()
            .border(.red, width: 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .layoutPriority(1)
            .clipped()

          CodeSectionResizeHandle(
            codeSectionHeight: height,
            minimumHeight: Self.minimumCodeSectionHeight,
            maximumHeight: maximumCodeSectionHeight
          )

          LayoutSourceCodeView(source: LayoutSourceSnippets.byID[entry.id])
            .frame(height: height.wrappedValue)
        }
      }
    }
    .id(entry.id)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private static func maximumCodeSectionHeight(in size: CGSize) -> CGFloat {
    max(
      minimumCodeSectionHeight,
      size.height - minimumPreviewHeight
    )
  }

  private func codeSectionHeightBinding(maximum: CGFloat) -> Binding<CGFloat> {
    Binding(
      get: {
        clampedCodeSectionHeight(codeSectionHeight, maximum: maximum)
      },
      set: { newValue in
        codeSectionHeight = clampedCodeSectionHeight(newValue, maximum: maximum)
      }
    )
  }

  private func clampedCodeSectionHeight(_ value: CGFloat, maximum: CGFloat) -> CGFloat {
    min(
      max(value, Self.minimumCodeSectionHeight),
      maximum
    )
  }
}

private struct LayoutSourceCodeView: View {
  private let sourceText: String

  @State private var highlightedSource: AttributedString

  init(source: String?) {
    let sourceText = source ?? "Source unavailable"
    self.sourceText = sourceText
    _highlightedSource = State(initialValue: CodeHighlighter.highlight(sourceText))
  }

  var body: some View {
    ScrollView([.vertical, .horizontal]) {
      Text(highlightedSource)
        .textSelection(.enabled)
        .padding(12)
        .fixedSize(horizontal: true, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    .background(CodeHighlighter.backgroundColor)
    .onChange(of: sourceText) { _, newValue in
      highlightedSource = CodeHighlighter.highlight(newValue)
    }
  }
}

private struct CodeSectionResizeHandle: View {
  @Binding var codeSectionHeight: CGFloat
  let minimumHeight: CGFloat
  let maximumHeight: CGFloat

  @State private var dragStartHeight: CGFloat?
  @State private var isHovering = false

  init(
    codeSectionHeight: Binding<CGFloat>,
    minimumHeight: CGFloat,
    maximumHeight: CGFloat
  ) {
    _codeSectionHeight = codeSectionHeight
    self.minimumHeight = minimumHeight
    self.maximumHeight = maximumHeight
  }

  var body: some View {
    ZStack {
      Divider()
      Rectangle()
        .fill(isHovering ? SwiftUI.Color.accentColor.opacity(0.45) : SwiftUI.Color.clear)
        .frame(height: 6)
    }
    .frame(height: 8)
    .contentShape(Rectangle())
    .onHover { hovering in
      isHovering = hovering
    }
    .gesture(
      DragGesture(minimumDistance: 0)
        .onChanged { value in
          let startHeight = dragStartHeight ?? codeSectionHeight
          dragStartHeight = startHeight
          codeSectionHeight = clamped(startHeight - value.translation.height)
        }
        .onEnded { _ in
          dragStartHeight = nil
        }
    )
  }

  private func clamped(_ value: CGFloat) -> CGFloat {
    min(
      max(value, minimumHeight),
      maximumHeight
    )
  }
}

private enum CodeHighlighter {
  static var backgroundColor: SwiftUI.Color {
    SwiftUI.Color(red: 0.163, green: 0.163, blue: 0.182)
  }

  static func highlight(_ source: String) -> AttributedString {
    let theme = Splash.Theme.wwdc18(withFont: Splash.Font(size: 12))
    let highlighter = Splash.SyntaxHighlighter(
      format: Splash.AttributedStringOutputFormat(theme: theme)
    )
    return AttributedString(highlighter.highlight(source))
  }
}
