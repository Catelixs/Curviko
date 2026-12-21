import AppKit
MainActor.assumeIsolated {
  _ = NSApplication.shared
  func ws() -> Double { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/ps"); p.arguments = ["-axo", "time=,comm="]; let o = Pipe(); p.standardOutput = o; try! p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); let l = String(decoding: d, as: UTF8.self).split(separator: "\n").first { $0.contains("WindowServer") }!; return l.split(separator: " ")[0].split(separator: ":").reduce(0) { $0 * 60 + Double($1)! } }
  @MainActor func m(_ d: CursorDesign) -> Double { _ = SystemCursor.shared.apply(d, to: .arrow); RunLoop.main.run(until: Date() + 0.7); let a = ws(), t = CACurrentMediaTime(); RunLoop.main.run(until: Date() + 3); return (ws() - a) / (CACurrentMediaTime() - t) * 100 }
  @MainActor func s(_ p: ShapePattern?) -> CursorDesign { .shape("", .arrow, 0xFF2D55, 0x21D4FD, pattern: p) }
  let all: [(String, ShapePattern?)] = [("stil", nil), ("regenboog", .rainbow), ("strepen", .stripes), ("noorderlicht", .aurora)]
  var r: [String: [Double]] = [:]
  for k in 0..<8 { for i in 0..<all.count { let a = all[(i + k) % all.count]; r[a.0, default: []].append(m(s(a.1))) } }
  for a in all { let v = r[a.0]!.sorted(); print(a.0, String(format: "WindowServer laagste %.1f%%, midden %.1f%%, hoogste %.1f%%", v[0], (v[3] + v[4]) / 2, v[7])) }
  _ = SystemCursor.shared.restore(.arrow)
}
