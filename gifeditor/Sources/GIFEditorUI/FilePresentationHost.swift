import GIFEditorCore
import SwiftTUI

#if os(Linux)
  import FoundationEssentials
#else
  import Foundation
#endif

/// Carries the file-lifecycle presentations — the unsaved-changes guard
/// and the New / Open / Save As sheets — on a view node of its own.
///
/// The file panel uses the scene viewport. Its zero-size declaration
/// leaves the editor's layout alone, including when the terminal shrinks.
///
/// The parameter list is long and flat on purpose. Every one of these is
/// state `EditorView` owns and this view only forwards; bundling them
/// into a context struct would hide which of them are bindings that
/// write back.
struct FilePresentationHost: View {
  @Environment(\.terminalSize) private var terminalSize
  @Binding var isUnsavedChangesPresented: Bool
  @Binding var fileSheet: FileSheet?
  @Binding var openPathText: String
  @Binding var projectSavePathText: String
  @Binding var overwriteProjectSaveConfirmed: Bool

  /// The verb the guard is holding, so its message can name it.
  let pendingAction: PendingDocumentAction?
  let recentDocuments: [URL]
  let openErrorMessage: String?
  let isOpening: Bool
  let isSavingProject: Bool
  /// Why `Save` sent the author to `Save As`, when it did.
  let saveAsFallThroughReason: String?

  let onGuardSave: @MainActor @Sendable () -> Void
  let onGuardDiscard: @MainActor @Sendable () -> Void
  let onGuardCancel: @MainActor @Sendable () -> Void
  let onCreateDocument: @MainActor @Sendable (GIFEditorCore.PixelSize) -> Void
  let onOpenDocument: @MainActor @Sendable (URL) -> Void
  let onSaveProject: @MainActor @Sendable (URL, Bool) -> Void
  /// Dismisses whichever sheet is up, and undoes whatever presenting it
  /// had staged.
  let onCancelSheet: @MainActor @Sendable () -> Void

  var body: some View {
    Text("")
      .frame(width: 0, height: 0)
      .confirmationDialog(
        "Unsaved changes",
        isPresented: $isUnsavedChangesPresented,
        actions: {
          Button("Save…", action: onGuardSave)
          Button("Discard", action: onGuardDiscard)
          Button("Cancel", action: onGuardCancel)
        },
        message: {
          Text(EditorView.unsavedChangesMessage(for: pendingAction))
        }
      )
      .presentation("File", item: $fileSheet, layout: fileLayout) { sheet in
        filePanel(for: sheet)
      }
  }

  /// Filling a small terminal keeps the same form and its current field active.
  private var fileLayout: PresentationLayout {
    if terminalSize.width < 76 || terminalSize.height < 24 {
      .fill
    } else {
      .container(width: .cells(74), height: .cells(23))
    }
  }

  /// Keep the close action above the scrollable form. The panel accommodates
  /// the path and completion button side by side in an 80-column terminal
  /// and provides up to 20 rows for the form in its centered layout.
  private func filePanel(for sheet: FileSheet) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 1) {
        Text("File").bold()
        Spacer(minLength: 0)
        Button("×", role: .close, action: onCancelSheet)
          .buttonStyle(.borderedProminent)
          .accessibilityLabel("Close file panel")
      }
      .frame(height: 1, alignment: .leading)
      .padding(.horizontal, 1)
      .background(.terminalRow(.accent, isSelected: true))
      ScrollView(.vertical) {
        content(for: sheet).padding(1)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .padding(1)
    .border(.terminalBorder(.accent))
  }

  @ViewBuilder
  private func content(for sheet: FileSheet) -> some View {
    switch sheet {
    case .new:
      NewDocumentSheetView(
        onCreate: onCreateDocument,
        onCancel: onCancelSheet
      )
    case .open:
      OpenDocumentSheetView(
        pathText: $openPathText,
        recentDocuments: recentDocuments,
        errorMessage: openErrorMessage,
        isOpening: isOpening,
        onOpen: onOpenDocument,
        onCancel: onCancelSheet
      )
    case .saveAs:
      SaveProjectSheetView(
        pathText: $projectSavePathText,
        overwriteConfirmed: $overwriteProjectSaveConfirmed,
        isSaving: isSavingProject,
        fallThroughReason: saveAsFallThroughReason,
        onSave: onSaveProject,
        onCancel: onCancelSheet
      )
    }
  }
}
