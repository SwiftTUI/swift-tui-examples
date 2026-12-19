#if os(Linux)
  import FoundationEssentials
#else
  import Foundation
#endif

extension String {
  package func editorTrimmed(includingNewlines: Bool = false) -> String {
    #if os(Linux)
      func trim(_ scalar: Unicode.Scalar) -> Bool {
        includingNewlines
          ? scalar.properties.isWhitespace
          : scalar == "\t" || scalar.properties.generalCategory == .spaceSeparator
      }
      var scalars = unicodeScalars[...]
      while let first = scalars.first, trim(first) { scalars.removeFirst() }
      while let last = scalars.last, trim(last) { scalars.removeLast() }
      return String(scalars)
    #else
      trimmingCharacters(in: includingNewlines ? .whitespacesAndNewlines : .whitespaces)
    #endif
  }

  package var expandingEditorTilde: String {
    #if os(Linux)
      guard first == "~" else { return self }
      let user = dropFirst().prefix { $0 != "/" }
      let manager = FileManager.default
      let home =
        user.isEmpty
        ? manager.homeDirectoryForCurrentUser
        : manager.homeDirectory(forUser: String(user))
      guard let home else { return self }
      return home.path + dropFirst(1 + user.count)
    #else
      (self as NSString).expandingTildeInPath
    #endif
  }
}

extension FileManager {
  package func editorDirectoryExists(atPath path: String) -> Bool {
    #if os(Linux)
      var directory = false
      return fileExists(atPath: path, isDirectory: &directory) && directory
    #else
      var directory: ObjCBool = false
      return fileExists(atPath: path, isDirectory: &directory) && directory.boolValue
    #endif
  }
}
