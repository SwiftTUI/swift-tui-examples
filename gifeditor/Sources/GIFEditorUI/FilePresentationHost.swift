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
/// Presentations hoist to the terminal surface, so these sheets can share
/// a zero-size host without affecting the editor's layout.
///
/// The parameter list is long and flat on purpose. Every one of these is
/// state `EditorView` owns and this view only forwards; bundling them
/// into a context struct would hide which of them are bindings that
/// write back.
struct FilePresentationHost: View {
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
      .sheet(item: $fileSheet) { sheet in
        content(for: sheet)
      }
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
