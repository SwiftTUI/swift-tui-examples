import SwiftTUIRuntime

/// Both presentations follow the same row as it scrolls behind the viewport edge.
struct MovingSourceDemo: View {
  @Environment(\.dismiss) private var dismiss
  @State private var showingDetails = true
  @State private var position = ScrollCellOffset.zero

  var body: some View {
    ScrollViewReader { proxy in
      VStack(spacing: 0) {
        Text("Track the selected file").bold()
        HStack(spacing: 2) {
          Button("To edge") { _ = proxy.scrollTo(y: 3) }
          Button("Offscreen") { _ = proxy.scrollTo(edge: .bottom) }
          Button("Return") { _ = proxy.scrollTo(edge: .top) }
          Button("Done") { dismiss() }
        }
        Divider()
        Text("Files").foregroundStyle(.muted)
        ScrollView(.vertical, position: $position) {
          VStack(alignment: .leading, spacing: 0) {
            Text("Agenda")
            Text("Budget")
            Text("Drafts")
            selectedFile
            ForEach(1...10, id: \.self) { number in Text("Report \(number)") }
          }
        }
        .scrollIndicators(.hidden)
        .frame(width: 11, height: 6, alignment: .topLeading)
        Divider()
        Text("Scroll offset \(position.y)").foregroundStyle(.muted)
      }
      .buttonStyle(.plain)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
  }

  private var selectedFile: some View {
    Button("Notes.txt") { showingDetails = true }
      .foregroundStyle(.cyan)
      .presentation(
        "File details", isPresented: $showingDetails,
        layout: .besideSource(.trailing), interaction: .modeless
      ) {
        VStack(alignment: .leading, spacing: 0) {
          Text("Plain text").bold()
          Button("Close card") { showingDetails = false }
        }
        .buttonStyle(.plain)
        .padding(1)
        .border(.cyan)
      }
      .presentation(
        "File hint", isPresented: .constant(showingDetails),
        layout: .besideSource(.leading), interaction: .passive
      ) {
        Text("Selected →").foregroundStyle(.cyan)
      }
  }
}
