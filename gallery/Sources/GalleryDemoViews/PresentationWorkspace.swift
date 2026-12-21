import SwiftTUIRuntime

/// A compact version of the Presentation Lab for comparing terminal and web hosts.
public struct PresentationWorkspace: View {
  private struct File: Identifiable, Sendable { let id: String }
  private enum Placement {
    case source, sheet, cover

    var layout: PresentationLayout {
      switch self {
      case .source: .besideSource(.trailing, width: .cells(34), height: .cells(10))
      case .sheet: .container(pinned: .bottom, width: .cells(42), height: .cells(10))
      case .cover: .fill
      }
    }
  }

  @State private var file: File?
  @State private var placement = Placement.source
  @State private var search = false
  @State private var inspector = false
  @State private var expanded = false
  @State private var saved = false
  @State private var queued = false
  @State private var copied = false
  @State private var hasCopy = true
  @State private var showUndo = false
  @State private var tracking = false
  @State private var dismissals = 0
  @State private var motion = false
  @Environment(\.dismiss) private var dismiss
  @Environment(\.isPresented) private var isPresented
  @Environment(\.terminalSize) private var terminalSize

  public init() {}

  // Keep the lower leading corner free for both toast rows on short screens.
  private var controls: AnyLayout {
    if terminalSize.height < 22 && terminalSize.width >= 40 {
      AnyLayout(HStackLayout(alignment: .top, spacing: 1))
    } else {
      AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
    }
  }

  public var body: some View {
    controls {
      VStack(alignment: .leading, spacing: 0) {
        Text("Presentation Lab").bold()
        Text(hasCopy ? "Notes and copy" : "Notes only").foregroundStyle(.muted)
        Button("Edit Notes") {
          placement = .source
          file = File(id: "Notes")
        }
        .frame(width: 20, alignment: .leading)
        .presentation(
          "File editor", item: $file, layout: placement.layout,
          backdrop: placement == .source ? .unchanged : .dim(0.35),
          transition: motion ? .asymmetric(insertion: slide, removal: .identity) : nil,
          onDismiss: { dismissals += 1 }
        ) { file in
          Editor(name: file.id, placement: $placement)
        }
        Button("Inspector") { inspector.toggle() }
          .presentation(
            "File inspector", isPresented: $inspector,
            layout: .container(pinned: [.trailing, .vertical], width: .cells(expanded ? 36 : 22)),
            interaction: expanded ? .modal : .modeless,
            backdrop: expanded ? .dim(0.4) : .unchanged,
            surfaceBackground: .terminalSurface(expanded ? .accent : .neutral),
            onDismiss: { expanded = false }
          ) {
            VStack(alignment: .leading) {
              Text("Notes").bold()
              Text("Plain text")
              Button(expanded ? "Make modeless" : "Make modal") { expanded.toggle() }
              Button("Close inspector") { inspector = false }
            }.padding(1)
          }
      }
      VStack(alignment: .leading, spacing: 0) {
        Button("Search files") { search = true }
          .presentation(
            "Search files", isPresented: $search,
            layout: .container(pinned: [.top, .horizontal], height: .fit(max: 6)),
            transition: motion ? slide : nil
          ) { Search() }
        Button("Show notices") {
          saved = true
          queued = true
          copied = true
        }
        Button("Clear notices") {
          saved = false
          queued = false
          copied = false
        }
        Button(hasCopy ? "Delete copy" : "Make copy") {
          hasCopy.toggle()
          showUndo = !hasCopy
        }
        Button("Track source") { tracking = true }
          .presentation("Track source", isPresented: $tracking, layout: .fill) {
            MovingSourceDemo()
          }
        Button(motion ? "Motion on" : "Motion off") { motion.toggle() }
        Text("Editors closed \(dismissals)")
        if isPresented { Button("Back to gallery") { dismiss() } }
      }
    }
    .buttonStyle(.plain)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .toast("Saved Notes", isPresented: $saved, duration: 6)
    .toast("Sync queued", isPresented: $queued, duration: 9)
    .presentation(
      "Copied", isPresented: $copied,
      layout: .container(
        in: UnitRect(origin: .top, size: .init(width: 0.5, height: 1)), alignment: .bottom),
      interaction: .passive
    ) {
      Text("Copied").padding(.horizontal, 1)
    }
    .presentation(
      "Recovery", isPresented: $showUndo,
      layout: .container(alignment: .bottomTrailing), interaction: .modeless
    ) {
      HStack {
        Text("Copy deleted")
        Button("Undo") {
          hasCopy = true
          showUndo = false
        }
      }
    }
  }

  private var slide: AnyTransition {
    AnyTransition.move(edge: .bottom).combined(with: .opacity)
      .animation(.easeOut(duration: .milliseconds(180)))
  }

  private struct Editor: View {
    let name: String
    @Binding var placement: Placement
    @State private var draft = ""
    @State private var confirm = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        Text(name).bold()
        TextField("Draft", text: $draft)
        Text("Preview \(draft)")
        HStack {
          Button("Sheet") { placement = .sheet }
          Button("Cover") { placement = .cover }
          Button("Beside") { placement = .source }
        }
        HStack {
          Button("Review") { confirm = true }
          Button("Close editor") { dismiss() }
        }
      }
      .buttonStyle(.plain)
      .padding(1)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .border(.cyan)
      .presentation("Review draft", isPresented: $confirm, layout: .container(width: .fit(max: 36)))
      {
        VStack(alignment: .leading, spacing: 0) {
          Text("Keep changes?").bold()
          Text(draft)
          Button("Keep editing") { confirm = false }
        }.padding(1)
      }
    }
  }

  private struct Search: View {
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        TextField("Find by name", text: $query)
        Text(
          "Notes".lowercased().contains(query.lowercased()) || query.isEmpty ? "Notes" : "No files")
        Button("Done") { dismiss() }
      }
    }
  }
}
