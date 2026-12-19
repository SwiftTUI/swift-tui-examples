import SwiftTUI
import SwiftTUIAnimatedImage

#if os(Linux)
  import FoundationEssentials
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Musl)
    import Musl
  #endif
#else
  import Foundation
#endif

public struct GifCatItem: Equatable, Hashable, Identifiable, Sendable {
  public var id: Int
  public var originalPath: String
  public var path: String
  public var exists: Bool
  public var animation: AnimatedImageSequence?
  var decodingError: String?

  public init(
    id: Int,
    originalPath: String,
    path: String,
    exists: Bool,
    animation: AnimatedImageSequence? = nil
  ) {
    self.id = id
    self.originalPath = originalPath
    self.path = path
    self.exists = exists
    self.animation = animation
  }

  public var displayName: String {
    let name = URL(fileURLWithPath: path).lastPathComponent
    return name.isEmpty ? originalPath : name
  }
}

public enum GifCatInput {
  #if os(Linux)
    private static func expandedTilde(_ path: String) -> String {
      guard path.first == "~" else { return path }
      let user = path.dropFirst().prefix { $0 != "/" }
      let manager = FileManager.default
      let home =
        user.isEmpty
        ? manager.homeDirectoryForCurrentUser
        : manager.homeDirectory(forUser: String(user))
      guard let home else { return path }
      return home.path + path.dropFirst(1 + user.count)
    }
  #endif

  /// Loads `paths` (raw file paths, no argv[0] convention) into `GifCatItem`s.
  ///
  /// Each entry is normalized against `currentDirectory`, checked for
  /// existence, and decoded as an `AnimatedGIF` when present.
  public static func items(
    paths: [String],
    currentDirectory: String = FileManager.default.currentDirectoryPath
  ) -> [GifCatItem] {
    paths.enumerated().map { offset, rawPath in
      let path = normalizedPath(rawPath, currentDirectory: currentDirectory)
      let exists = FileManager.default.fileExists(atPath: path)
      var item = GifCatItem(id: offset, originalPath: rawPath, path: path, exists: exists)
      let url = URL(fileURLWithPath: path)
      guard exists, isGIF(url) else { return item }
      do {
        item.animation = try AnimatedGIF.decode(contentsOf: path)
      } catch {
        item.decodingError = String(describing: error)
      }
      return item
    }
  }

  /// A GIF can have any filename. Other image formats keep their static-image fallback.
  private static func isGIF(_ url: URL) -> Bool {
    if url.pathExtension.lowercased() == "gif" { return true }
    #if os(Linux)
      let fd = url.path.withCString { open($0, O_RDONLY | O_CLOEXEC) }
      guard fd >= 0 else { return false }
      defer { _ = close(fd) }
      var signature = [UInt8](repeating: 0, count: 6)
      var offset = 0
      while offset < 6 {
        let count = signature.withUnsafeMutableBytes { buffer in
          read(fd, buffer.baseAddress?.advanced(by: offset), 6 - offset)
        }
        if count == -1 && errno == EINTR { continue }
        guard count > 0 else { return false }
        offset += count
      }
    #else
      guard let file = try? FileHandle(forReadingFrom: url) else { return false }
      defer { try? file.close() }
      guard let signature = try? file.read(upToCount: 6) else { return false }
    #endif
    return signature.elementsEqual("GIF87a".utf8) || signature.elementsEqual("GIF89a".utf8)
  }

  public static func loadItems(
    paths: [String],
    currentDirectory: String = FileManager.default.currentDirectoryPath
  ) async -> [GifCatItem] {
    await Task.detached(priority: .userInitiated) {
      items(paths: paths, currentDirectory: currentDirectory)
    }.value
  }

  public static func normalizedPath(
    _ rawPath: String,
    currentDirectory: String = FileManager.default.currentDirectoryPath
  ) -> String {
    if rawPath.hasPrefix("file://"),
      let url = URL(string: rawPath),
      url.isFileURL
    {
      return url.standardizedFileURL.path
    }

    #if os(Linux)
      let expandedPath = expandedTilde(rawPath)
    #else
      let expandedPath = (rawPath as NSString).expandingTildeInPath
    #endif
    if expandedPath.hasPrefix("/") {
      return URL(fileURLWithPath: expandedPath).standardizedFileURL.path
    }

    let baseURL = URL(fileURLWithPath: currentDirectory, isDirectory: true)
    return URL(fileURLWithPath: expandedPath, relativeTo: baseURL)
      .standardizedFileURL
      .path
  }
}

public struct GifCatGridPlan: Equatable, Sendable {
  public var itemCount: Int
  public var columns: Int
  public var rows: Int

  public init(
    itemCount: Int
  ) {
    self.itemCount = max(0, itemCount)

    guard itemCount > 0 else {
      columns = 0
      rows = 0
      return
    }

    let targetColumns = Int(Double(itemCount).squareRoot().rounded(.up))

    columns = max(1, targetColumns)
    rows = max(1, (itemCount + columns - 1) / columns)
  }

  public func itemIndices(inRow row: Int) -> Range<Int> {
    guard row >= 0, row < rows else {
      return 0..<0
    }
    let start = row * columns
    return start..<min(start + columns, itemCount)
  }
}

public struct GifCatView: View {
  private static let imageSpacing = 1

  public var items: [GifCatItem]

  public init(items: [GifCatItem]) {
    self.items = items
  }

  public var body: some View {
    if items.isEmpty {
      emptyState
    } else {
      grid(GifCatGridPlan(itemCount: items.count))
    }
  }

  private var emptyState: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("gifcat").foregroundStyle(.foreground)
      Text("usage: gifcat <gif> [gif ...]")
        .foregroundStyle(.muted)
    }
    .padding(1)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func grid(_ plan: GifCatGridPlan) -> some View {
    VStack(alignment: .leading, spacing: Self.imageSpacing) {
      ForEach(0..<plan.rows, id: \.self) { row in
        HStack(alignment: .top, spacing: Self.imageSpacing) {
          ForEach(plan.itemIndices(inRow: row), id: \.self) { index in
            tile(item: items[index])
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .clipped()
  }

  @ViewBuilder
  private func tile(
    item: GifCatItem
  ) -> some View {
    if let animation = item.animation {
      AnimatedImage(animation)
    } else if let error = item.decodingError {
      Text("failed: \(item.displayName) — \(error)")
        .foregroundStyle(.muted)
        .lineLimit(1)
        .truncationMode(.tail)
    } else if item.exists {
      Image(path: item.path)
    } else {
      Text("missing: \(item.displayName)")
        .foregroundStyle(.muted)
        .lineLimit(1)
        .truncationMode(.tail)
    }
  }
}
