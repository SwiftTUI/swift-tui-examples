import SwiftTUIRuntime

private struct GalleryFocusedTitleKey: FocusedValueKey {
  typealias Value = Binding<String>
}

extension FocusedValues {
  var galleryFocusedTitle: Binding<String>? {
    get { self[GalleryFocusedTitleKey.self] }
    set { self[GalleryFocusedTitleKey.self] = newValue }
  }
}

/// A reusable command set reads exactly the same target as the scene builder.
struct ReviewTitleCommands: KeyCommands {
  @FocusedValue(\.galleryFocusedTitle) private var title

  var body: some KeyCommands {
    if let title {
      KeyCommand("Review title", key: .functionKey(6), modifiers: []) {
        title.wrappedValue += " reviewed"
      }
    }
  }
}

struct FocusContextTab: View {
  @State private var firstTitle = "Coverage matrix"
  @State private var secondTitle = "Focused test lane"
  @FocusedBinding(\.galleryFocusedTitle) private var focusedTitle

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      header
      Divider()
      GroupBox("Focused children publish editable title bindings") {
        VStack(alignment: .leading, spacing: 1) {
          TextField("First title", text: $firstTitle)
            .focusedValue(\.galleryFocusedTitle, $firstTitle)
          TextField("Second title", text: $secondTitle)
            .focusedValue(\.galleryFocusedTitle, $secondTitle)
        }
      }
      Text("Outside both editors").focusable()
      GroupBox("Current target") {
        VStack(alignment: .leading, spacing: 1) {
          LabeledContent("Focused title", value: focusedTitle ?? "none")
          Button("Mark focused reviewed") {
            guard let binding = $focusedTitle else { return }
            binding.wrappedValue = "\(binding.wrappedValue) reviewed"
          }
          .disabled($focusedTitle == nil)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(2)
    // The Gallery shell collects this item in its bottom toolbar.
    .toolbarItem(
      .init(
        title: "Mark Focused",
        action: {
          guard let binding = $focusedTitle else { return }
          binding.wrappedValue = "\(binding.wrappedValue) *"
        }
      )
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Focus Context").foregroundStyle(.foreground)
      Text("Tab between titles and then outside both editors.")
        .foregroundStyle(.separator)
      Text("F6 reviews the active title. F7 marks it. Ctrl-K opens the palette on any tab.")
        .foregroundStyle(.separator)
    }
  }
}
