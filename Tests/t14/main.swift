import AppKit
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
typealias RegFn = @convention(c) (Int32, UnsafePointer<CChar>, Bool, Bool, CGSize, CGPoint, UInt, CGFloat, CFArray, UnsafeMutablePointer<Int32>) -> Int32
let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
let cid = unsafeBitCast(dlsym(lib, "SLSMainConnectionID")!, to: (@convention(c) () -> Int32).self)()
let reg = unsafeBitCast(dlsym(lib, "SLSRegisterCursorWithImages")!, to: RegFn.self)
func spoil(_ name: String) { let c = CGContext(data: nil, width: 12, height: 12, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
  c.setFillColor(.black); c.fill(CGRect(x: 0, y: 0, width: 12, height: 12)); var seed: Int32 = 0; _ = reg(cid, name, true, true, CGSize(width: 12, height: 12), .zero, 1, 0, [c.makeImage()!] as CFArray, &seed) }
@MainActor func run() {
    _ = NSApplication.shared
    let sc = SystemCursor.shared
    let ocean = Catalog.designs.first { $0.id == UUID(uuidString: "C0000000-0000-4000-8000-000000000191") }!
    check("Oceaan beweegt", CursorRenderer.animation(of: ocean) != nil)
    check("toepassen", sc.apply(ocean, to: .arrow))
    let side = CGFloat(ocean.size.rounded())
    func size(_ n: String) -> CGFloat { sc.read(n)?.size.width ?? -1 }
    check("geregistreerd \(size("com.apple.coregraphics.ArrowS"))", size("com.apple.coregraphics.ArrowS") == side)
    // The fastest of five: one hiccup of the window server says nothing about Curviko.
    let ms = (0..<5).map { _ in let t = CACurrentMediaTime(); sc.reassert(); return (CACurrentMediaTime() - t) * 1000 }.min()!
    check("controle zonder fout is snel: \(String(format: "%.1f", ms)) ms", ms < 30)
    check("blijft staan", size("com.apple.coregraphics.ArrowS") == side && sc.read("com.apple.coregraphics.ArrowS")?.frames == 24)
    spoil("com.apple.coregraphics.ArrowS"); spoil("com.apple.coregraphics.Arrow")
    check("kapot gemaakt", size("com.apple.coregraphics.ArrowS") == 12)
    let t2 = CACurrentMediaTime(); sc.reassert(); let ms2 = (CACurrentMediaTime() - t2) * 1000
    check("hersteld in \(String(format: "%.1f", ms2)) ms", size("com.apple.coregraphics.ArrowS") == side && size("com.apple.coregraphics.Arrow") == side && sc.read("com.apple.coregraphics.ArrowS")?.frames == 24)
    sc.restoreAll()
    check("terug naar macOS", size("com.apple.coregraphics.ArrowS") != side)
    sc.reassert()
    check("na terugzetten doet herstel niets", size("com.apple.coregraphics.ArrowS") != side)
    // Damaged settings come back from the copy of the last good start.
    let file = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CURVIKO_DATA"]!).appendingPathComponent("instellingen.json")
    let s1 = Store(); s1.prefs.windowAtLaunch = true; s1.prefs.mainScreenOnly = true; s1.saveNow()
    let s2 = Store(); check("goede start: geen herstel", !s2.restoredFromBackup && s2.prefs.mainScreenOnly)
    try! Data("{kapot".utf8).write(to: file)
    let s3 = Store(); check("kapotte instellingen terug van reservekopie", s3.restoredFromBackup && s3.prefs.mainScreenOnly && s3.prefs.windowAtLaunch)
    check("kapotte versie bewaard", FileManager.default.fileExists(atPath: file.deletingLastPathComponent().appendingPathComponent("instellingen-onleesbaar.json").path))
    try! Data("{kapot".utf8).write(to: file); try! Data("ook kapot".utf8).write(to: file.deletingLastPathComponent().appendingPathComponent("instellingen-vorige.json"))
    let s4 = Store(); check("alles kapot: gewoon beginnen", !s4.restoredFromBackup && !s4.prefs.mainScreenOnly)
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
