import SwiftTUIRuntime

public struct GalleryView: View {
  @State private var selection: GalleryTab
  @State private var showPalette: Bool = false
  // Owned here, above the TabView: the Life model is a class, which the
  // dormant-tab archive cannot carry, so the game would reset on every return
  // to its tab if the tab owned it. See `LifeTab`.
  @State private var lifeModel = LifeModel()

  // The pages the Animations and Styles tabs open on. Held as plain values:
  // each tab owns the live selection as its own @State.
  private let initialAnimationsPage: AnimationsPage
  private let initialStylesPage: StylesPage

  public init(
    initialTab: GalleryTab? = nil,
    initialAnimationsPage: AnimationsPage? = nil,
    initialStylesPage: StylesPage? = nil
  ) {
    _selection = State(initialValue: initialTab ?? .logo)
    self.initialAnimationsPage = initialAnimationsPage ?? .basics
    self.initialStylesPage = initialStylesPage ?? .controls
  }

  public var body: some View {
    // Keep tab construction below the small shell boundary. Commands are
    // siblings, so adding a descriptor does not deepen the modifier chain.
    ToolbarView {
      GalleryShellContent(
        selection: $selection,
        lifeModel: lifeModel,
        initialAnimationsPage: initialAnimationsPage,
        initialStylesPage: initialStylesPage
      )
      .toolbarItem(
        .init(
          title: "⌃K Palette",
          action: { showPalette = true }
        )
      )
      .background {
        ForEach(Self.tabDescriptors) { descriptor in
          Text("").frame(width: 0, height: 0)
            .paletteCommand(name: descriptor.title) {
              selection = descriptor.value
            }
        }
      }
    }
    .toolbarStyle(.defaultBottom)
    .paletteSheet("Command palette", isPresented: $showPalette)
    .focusedSceneValue(\.openGalleryPalette, { showPalette = true })
  }
}

/// The tab strip and every tab's content, kept one struct below the shell's
/// root modifier chain so the chain copies this small value rather than the
/// tab tuple (see `GalleryView.body`).
private struct GalleryShellContent: View {
  @Binding var selection: GalleryView.GalleryTab
  let lifeModel: LifeModel
  let initialAnimationsPage: AnimationsPage
  let initialStylesPage: StylesPage

  var body: some View {
    TabView(selection: $selection) {
      ForEach(GalleryView.tabDescriptors) { descriptor in
        Tab(descriptor.title, value: descriptor.value) {
          descriptor.content(
            in: .init(
              lifeModel: lifeModel, animationsPage: initialAnimationsPage,
              stylesPage: initialStylesPage))
        }
      }
    }
    .tabViewStyle(.literalTabs)
  }
}

extension GalleryView {
  public enum GalleryTab: Hashable, CaseIterable, Sendable {
    case logo
    case life
    case counter
    case styles
    case todo
    case formsAndContainers
    case textInput
    case scrollControl
    case calculator
    case bordersAndShapes
    case presentationLab
    case navigationCollections
    case images
    case animations
    case fileDrop
    case pointerLab
    case focusContext
    case taskProgress
    case glyphs

    /// The stable command-line key for this tab. One key per case.
    public var key: String {
      GalleryView.descriptor(for: self).key
    }

    /// Resolves a tab from its command-line key, or `nil` when unknown.
    public init?(key: String) {
      if key == "popovers" {
        self = .presentationLab
        return
      }
      guard let descriptor = GalleryView.tabDescriptors.first(where: { $0.key == key })
      else {
        return nil
      }
      self = descriptor.value
    }
  }

  struct TabContext {
    var lifeModel: LifeModel?
    var animationsPage: AnimationsPage = .basics
    var stylesPage: StylesPage = .controls
  }

  struct GalleryTabDescriptor: Identifiable, Sendable {
    let value: GalleryTab
    let title: String
    let key: String
    let coverageTags: [String]

    var id: GalleryTab { value }

    @MainActor var content: some View { content(in: TabContext()) }

    @MainActor @ViewBuilder
    func content(in context: TabContext) -> some View {
      switch value {
      case .logo:
        LogoTab()
      case .counter:
        CounterTab()
      case .styles:
        StylesTabHost(initialPage: context.stylesPage)
      case .life:
        LifeTab(model: context.lifeModel ?? LifeModel())
      case .todo:
        TodoTab()
      case .formsAndContainers:
        FormsAndContainersTab()
      case .textInput:
        TextInputTab()
      case .scrollControl:
        ScrollControlTab()
      case .calculator:
        CalculatorTab()
      case .bordersAndShapes:
        BordersAndShapesTab()
      case .presentationLab:
        PresentationLabTab()
      case .navigationCollections:
        NavigationCollectionsTab()
      case .images:
        ImagesTab()
      case .animations:
        AnimationsTab(initialPage: context.animationsPage)
      case .fileDrop:
        FileDropTab()
      case .pointerLab:
        PointerLabTab()
      case .focusContext:
        FocusContextTab()
      case .taskProgress:
        TaskProgressTab()
      case .glyphs:
        GlyphsTab()
      }
    }
  }

  nonisolated static let tabDescriptors: [GalleryTabDescriptor] = [
    .init(
      value: .logo,
      title: "Logo Breaker",
      key: "logo",
      coverageTags: ["canvas", "pixel-grid", "truecolor", "gestures", "physics"]
    ),
    .init(
      value: .counter,
      title: "Counter",
      key: "counter",
      coverageTags: ["state", "buttons"]
    ),
    .init(
      value: .styles,
      title: "Styles",
      key: "styles",
      coverageTags: [
        "style-protocols", "button-style", "toggle-style", "text-field-style", "picker-style",
        "link-style", "label-style", "slider-style", "stepper-style", "progress-view-style",
        "spinner-style", "text-editor-style", "group-box-style", "labeled-content-style",
        "disclosure-group-style", "control-group-style", "menu-style", "list-style",
        "table-style", "outline-style", "scroll-view-style", "tab-view-style", "toolbar-style",
        "sheet-style", "prompt-style", "popover-style", "full-screen-cover-style",
        "toast-style", "palette-style", "style-scoping",
      ]
    ),
    .init(
      value: .life,
      title: "Life",
      key: "life",
      coverageTags: ["custom-rendering", "simulation"]
    ),
    .init(
      value: .todo,
      title: "Todo",
      key: "todo",
      coverageTags: ["lists", "editing", "selection"]
    ),
    .init(
      value: .formsAndContainers,
      title: "Forms & Containers",
      key: "forms-and-containers",
      coverageTags: [
        "group-box", "control-group", "disclosure-group", "link", "picker-style",
        "button-style", "text-field-style", "disabled", "accessibility",
      ]
    ),
    .init(
      value: .textInput,
      title: "Text Input",
      key: "text-input",
      coverageTags: ["text-field", "text-editor", "focus", "paste"]
    ),
    .init(
      value: .scrollControl,
      title: "Scroll Control",
      key: "scroll-control",
      coverageTags: ["scrolling", "scroll-position"]
    ),
    .init(
      value: .calculator,
      title: "Calculator",
      key: "calculator",
      coverageTags: ["click-targets", "compact-controls"]
    ),
    .init(
      value: .bordersAndShapes,
      title: "Borders & Shapes",
      key: "borders-and-shapes",
      coverageTags: [
        "borders", "shapes", "blend-modes", "canvas", "mesh-gradient", "clipboard",
      ]
    ),
    .init(
      value: .presentationLab,
      title: "Presentation Lab",
      key: "presentation-lab",
      coverageTags: [
        "alert", "confirmation-dialog", "sheet", "toast", "popover", "item-popover",
        "popover-tip", "palette-sheet",
      ]
    ),
    .init(
      value: .navigationCollections,
      title: "Navigation & Collections",
      key: "navigation-collections",
      coverageTags: [
        "navigation-stack", "navigation-destination", "outline-group", "lazy-stack",
        "list-selection", "table-selection",
      ]
    ),
    .init(
      value: .images,
      title: "Images",
      key: "images",
      coverageTags: ["image-attachments", "animated-gif"]
    ),
    .init(
      value: .animations,
      title: "Animations",
      key: "animations",
      coverageTags: [
        "with-animation", "transitions", "phase-animator", "matched-geometry",
        "keyframe-animator", "transactions",
      ]
    ),
    .init(
      value: .fileDrop,
      title: "File Drop",
      key: "file-drop",
      coverageTags: ["file-drop"]
    ),
    .init(
      value: .pointerLab,
      title: "Pointer Lab",
      key: "pointer-lab",
      coverageTags: [
        "spatial-tap", "drag-gesture", "long-press", "content-shape",
        "coordinate-space",
      ]
    ),
    .init(
      value: .focusContext,
      title: "Focus Context",
      key: "focus-context",
      coverageTags: ["focused-value", "focused-binding", "toolbar"]
    ),
    .init(
      value: .taskProgress,
      title: "Progress",
      key: "task-progress",
      coverageTags: ["spinner", "timeline-view", "task-status"]
    ),
    .init(
      value: .glyphs, title: "Glyphs", key: "glyphs",
      coverageTags: ["glyph-tier", "borders", "shadows", "mosaics", "metrics", "chrome"]
    ),
  ]

  nonisolated static func descriptor(for tab: GalleryTab) -> GalleryTabDescriptor {
    guard let descriptor = tabDescriptors.first(where: { $0.value == tab }) else {
      preconditionFailure("missing descriptor for \(tab)")
    }
    return descriptor
  }
}

private enum OpenGalleryPaletteKey: FocusedValueKey {
  typealias Value = @MainActor @Sendable () -> Void
}

extension FocusedValues {
  var openGalleryPalette: (@MainActor @Sendable () -> Void)? {
    get { self[OpenGalleryPaletteKey.self] }
    set { self[OpenGalleryPaletteKey.self] = newValue }
  }
}

extension GalleryView {
  /// The app and its input harness use the same declaration. The palette is
  /// available across tabs, while only the focused editor offers title actions.
  @KeyCommandsBuilder
  public static func keyCommands(_ values: FocusedValues) -> KeyCommandSet {
    if let open = values.openGalleryPalette {
      KeyCommand("Command palette", key: .character("k"), modifiers: .ctrl, action: open)
    }
    ReviewTitleCommands()
    if let title = values.galleryFocusedTitle {
      KeyCommand("Mark title", key: .functionKey(7), modifiers: []) {
        title.wrappedValue += " *"
      }
    }
  }
}
