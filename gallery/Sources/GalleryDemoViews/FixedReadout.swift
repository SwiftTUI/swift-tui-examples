#if os(Linux)
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Musl)
    import Musl
  #endif
#else
  import Foundation
#endif

/// Fixed-point readouts share printf rounding, including halfway and negative values.
func fixedReadout(_ value: Double, places: Int = 1) -> String {
  #if os(Linux)
    // The integer part of a finite Double needs at most 309 digits.
    var buffer = [CChar](repeating: 0, count: 312 + places)
    let capacity = buffer.count
    let length = withVaList([Int32(places), value]) {
      vsnprintf(&buffer, capacity, "%.*f", $0)
    }
    return String(
      decoding: buffer.prefix(max(0, Int(length))).map(UInt8.init(bitPattern:)), as: UTF8.self)
  #else
    String(format: "%.\(places)f", value)
  #endif
}
