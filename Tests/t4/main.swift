import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func until(_ limit: Double, _ c: () -> Bool) -> Bool { let t = Date(); while !c() { if Date().timeIntervalSince(t) > limit { return false }; spin(0.005) }; return true }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
    // Shake
    func play(_ x: (Double) -> CGPoint, _ seconds: Double) -> (EffectModel, Double) { var m = EffectModel(); m.settings.blur = .strong; m.settings.trail = .ghosts; var low = 1.0
        for i in 0...Int(seconds * 120) { let t = Double(i) / 120; m.move(to: x(t), time: t); low = min(low, m.fade) }; return (m, low) }
    var (m, low) = play({ CGPoint(x: 500 + 200 * sin($0 * 2 * .pi * 4), y: 300) }, 1); check("schudden: effecten weg", low == 0 && m.fade == 0 && m.scene(time: 1, cursorSize: 32).fade == 0)
    for i in 1...200 { m.move(to: CGPoint(x: 500 + Double(i) * 4, y: 300), time: 1 + Double(i) / 120) }; check("daarna komen ze terug", m.fade == 1)
    check("rechte lijn, cirkel en twee keer heen en weer blijven normaal", play({ CGPoint(x: $0 * 1500, y: 0) }, 1).1 == 1 && play({ CGPoint(x: 200 * cos($0 * 12), y: 200 * sin($0 * 12)) }, 2).1 == 1 && play({ CGPoint(x: 300 * sin($0 * 2 * .pi), y: 0) }, 1).1 == 1)
    // Every cursor of macOS
    let store = Store(), sc = SystemCursor.shared, arrow = "com.apple.coregraphics.ArrowS", base = sc.read(arrow)!
    var all: [(String, NSCursor)] = [("pijl", .arrow), ("tekst", .iBeam), ("handje", .pointingHand), ("open hand", .openHand), ("dichte hand", .closedHand), ("kruis", .crosshair), ("verboden", .operationNotAllowed), ("kopie", .dragCopy), ("link", .dragLink), ("contextmenu", .contextualMenu), ("tekst verticaal", .iBeamCursorForVerticalLayout), ("links-rechts", .resizeLeftRight), ("boven-onder", .resizeUpDown), ("links", .resizeLeft), ("rechts", .resizeRight), ("boven", .resizeUp), ("onder", .resizeDown)]
    if #available(macOS 15, *) { all += [("zoom in", .zoomIn), ("zoom uit", .zoomOut), ("kolom", .columnResize), ("rij", .rowResize), ("rand rechts", .frameResize(position: .right, directions: .all)), ("rand onder", .frameResize(position: .bottom, directions: .all)), ("hoek", .frameResize(position: .bottomRight, directions: .all))] }
    let w = NSWindow(contentRect: CGRect(x: 200, y: 200, width: 700, height: 500), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.backgroundColor = .white; w.level = .floating; w.orderFrontRegardless()
    let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height; CGWarpMouseCursorPosition(CGPoint(x: 500, y: H - 480)); spin(0.1)
    func size() -> CGSize { NSCursor.currentSystem?.image.size ?? .zero }
    var original: [CGSize] = []; for (_, c) in all { let seen = NSCursor.currentSystem?.image.tiffRepresentation; c.set(); _ = until(0.3) { NSCursor.currentSystem?.image.tiffRepresentation != seen }; original.append(size()) }
    var d = CursorDesign.sticker("Raket", .emoji("🚀")); d.size = 57; d.role = .arrow; store.put(d)
    let t = Date(); store.assign(d.id, to: .arrow); print(String(format: "     alles vervangen in %.2f s", Date().timeIntervalSince(t)))
    func missed(_ want: CGFloat) -> [String] { all.compactMap { n, c in c.set(); return until(0.3) { size().width == want } ? nil : "\(n) \(size())" } }
    let miss = missed(57); check("geen gewone cursor meer zichtbaar (\(all.count) soorten) \(miss)", miss.isEmpty)
    check("10x beeld aanwezig", sc.read(arrow)!.images.map(\.width) == [57, 114, 285, 570])
    let t2 = Date(); store.applyCursors(); print(String(format: "     nog eens toepassen %.3f s", Date().timeIntervalSince(t2)))
    // Enlarged look
    let L = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    let cid = unsafeBitCast(dlsym(L, "SLSMainConnectionID")!, to: (@convention(c) () -> Int32).self)(), setScale = unsafeBitCast(dlsym(L, "SLSSetCursorScale")!, to: (@convention(c) (Int32, Float) -> Int32).self)
    NSCursor.arrow.set(); spin(0.05)
    for (k, n) in [(Float(1), "klein.png"), (4, "groot.png")] { print("     schaal", k, setScale(cid, k)); spin(0.25)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-C", "-R", "400,\(Int(H) - 600),500,400", out.appendingPathComponent(n).path]; try! p.run(); p.waitUntilExit() }
    _ = setScale(cid, 1)
    // Off, and back to the originals
    store.everywhere = false; var wrong: [String] = []
    for (i, (n, c)) in all.enumerated() where i > 0 { c.set(); if !until(0.3, { size() == original[i] }) { wrong.append("\(n) \(original[i]) \(size())") } }
    check("schakelaar uit: alle andere weer gewoon \(wrong)", wrong.isEmpty && sc.read(arrow)!.size.width == 57)
    store.everywhere = true; sc.forget(); store.applyCursors(); check("na sluimerstand opnieuw toegepast", sc.read("com.apple.cursor.28")?.size.width == 57)
    store.cursorsEnabled = false; wrong = []
    for (i, (n, c)) in all.enumerated() { c.set(); if !until(0.3, { size() == original[i] }) { wrong.append(n) } }
    check("eigen cursors uit: alles gewoon \(wrong)", wrong.isEmpty && sc.read(arrow)!.images.map(\.width) == base.images.map(\.width))
    sc.restoreAll(); NSCursor.arrow.set(); CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1); w.close()
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
