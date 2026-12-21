import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
func raw(_ i: CGImage) -> Data { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 8194)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Data(bytes: c.data!, count: i.width * i.height * 4) }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
    // Click point of old drawings
    var art = PixelArt(); for y in 10..<20 { for x in 14..<22 { art[x, y] = RGBA(0xFF0000) } }
    var s0 = AppState(); s0.prefs.language = .dutch; s0.designs = [CursorDesign(name: "Oud", source: .pixels(art), hotspot: .zero)]
    let settings = AppFolders.folder("").appendingPathComponent("instellingen.json"); try! JSONEncoder().encode(s0).write(to: settings)
    let store = Store(), sc = SystemCursor.shared, arrow = "com.apple.coregraphics.ArrowS"; let base = sc.read(arrow)!
    let h = store.state.designs[0].hotspot; check("klikpunt oude tekening naar de punt \(h)", h == CGPoint(x: 14.0 / 32, y: 10.0 / 32))
    for d in Catalog.designs { if case .shape(let st) = d.source, st.kind == .arrow || st.kind == .sharp { let t = CursorRenderer.tip(of: d)!; if hypot(t.x - d.hotspot.x, t.y - d.hotspot.y) * 32 > 3 { check("punt \(d.name) \(t) \(d.hotspot)", false) } } }
    // Picture A and B
    let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height, P = CGPoint(x: 500, y: H - 480)
    let w = NSWindow(contentRect: CGRect(x: 200, y: 200, width: 700, height: 500), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.backgroundColor = .white; w.level = .floating; w.orderFrontRegardless()
    CGAssociateMouseAndMouseCursorPosition(0); CGWarpMouseCursorPosition(P); NSCursor.arrow.set(); spin(0.2)
    func screen(_ n: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-C", "-R", "\(Int(P.x) - 60),\(Int(P.y) - 60),160,160", out.appendingPathComponent(n).path]; try! p.run(); p.waitUntilExit() }
    var d = CursorDesign.sticker("Hond", .emoji("🐶")); d.role = .arrow
    store.put(d); store.assign(d.id, to: .arrow); check("zonder klikbeeld luistert hij niet", !sc.reactsToClicks && sc.press() == nil)
    let b = CursorDesign.sticker("", .emoji("💥")); d.pressed = .init(source: b.source, hotspot: b.hotspot); store.put(d); spin(0.2)
    let a0 = raw(sc.read(arrow)!.images[1]); screen("a.png")
    var t = CACurrentMediaTime(); let hold = sc.press(); print(String(format: "     wisselen kost %.1f ms", (CACurrentMediaTime() - t) * 1000)); spin(0.1); screen("b.png")
    check("bij klik beeld B, zelfde klikpunt", hold == 0.12 && raw(sc.read(arrow)!.images[1]) != a0 && abs(sc.read(arrow)!.hotspot.x - d.hotspot.x * 56) < 0.01)
    _ = sc.press(); sc.release(); spin(0.1); screen("a2.png"); check("loslaten: weer beeld A", raw(sc.read(arrow)!.images[1]) == a0)
    sc.press(); store.applyCursors(); sc.release(); check("instelling tijdens klik", raw(sc.read(arrow)!.images[1]) == a0)
    sc.press(); store.isPaused = true; sc.release(); check("pauze tijdens klik geeft macOS terug", sc.read(arrow)!.size == base.size && !store.activeEffects.enabled && store.effects.enabled); store.isPaused = false; check("na pauze weer eigen cursor", sc.read(arrow)!.size.width == 56)
    // GIF to GIF
    func gif(_ name: String, _ c1: CGColor, _ n: Int) -> URL { let u = out.appendingPathComponent(name), g = CGImageDestinationCreateWithURL(u as CFURL, "com.compuserve.gif" as CFString, n, nil)!; for i in 0..<n { let c = CGContext(data: nil, width: 120, height: 120, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.setFillColor(c1); c.fill(CGRect(x: 0, y: 0, width: 120, height: 120)); c.setFillColor(.white); c.fillEllipse(in: CGRect(x: Double(i) * 80 / Double(n), y: 40, width: 40, height: 40)); CGImageDestinationAddImage(g, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary) }; CGImageDestinationFinalize(g); return u }
    var ga = store.readFiles([gif("ga.gif", CGColor(red: 0, green: 0.5, blue: 1, alpha: 1), 24)], for: .arrow)[0]; let gb = store.readFiles([gif("gb.gif", CGColor(red: 1, green: 0.2, blue: 0, alpha: 1), 12)], for: .arrow)[0]
    ga.pressed = .init(source: gb.source, hotspot: gb.hotspot); store.finish(ga, as: .arrow); check("GIF speelt", sc.read(arrow)!.frames == 24)
    t = CACurrentMediaTime(); let gh = sc.press(); print(String(format: "     GIF wisselen kost %.1f ms", (CACurrentMediaTime() - t) * 1000)); check("klik-GIF speelt één keer af", abs((gh ?? 0) - 0.6) < 0.01 && sc.read(arrow)!.frames == 12); sc.release(); check("gewone GIF terug", sc.read(arrow)!.frames == 24)
    check("beide bestanden bewaard", ImageFiles.all.count == 2); _ = store.readFiles([gif("gc.gif", .black, 3)], for: .arrow); store.sweep(); check("niet gebruikte import opgeruimd", ImageFiles.all.count == 2)
    // Backup
    let data = try! store.export(), count = store.state.designs.count; store.prefs.saveEnergy = true; store.reset(); check("alles terug naar begin", store.state.designs.isEmpty && ImageFiles.all.isEmpty && !store.prefs.saveEnergy && sc.read(arrow)!.size == base.size)
    store.restore(from: Data("{}".utf8)); check("verkeerd bestand geweigerd", store.message != nil && store.state.designs.isEmpty); store.message = nil
    store.restore(from: data); check("reservekopie terug", store.state.designs.count == count && ImageFiles.all.count == 2 && sc.read(arrow)!.frames == 24 && store.prefs.language == .dutch)
    store.saveNow(); check("opgeslagen met klikbeeld", Store().state.designs == store.state.designs)
    sc.restoreAll(); check("macOS-pijl terug", sc.read(arrow)!.size == base.size); CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1); w.close()
    // Language and views
    store.assign(d.id, to: .arrow)
    func shot<V: View>(_ v: V, _ w: Double, _ h: Double, _ n: String, dark: Bool = false) {
        let win = NSWindow(contentRect: CGRect(x: -5000, y: 0, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: v.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor))); win.contentView = host; host.layoutSubtreeIfNeeded(); spin(0.3)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        func previews(_ v: NSView) -> [NSView] { (v is PreviewView ? [v] : []) + v.subviews.flatMap(previews) }
        NSGraphicsContext.saveGraphicsState(); let gc = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = gc
        for v in previews(host) { let r = v.convert(v.bounds, to: host), c = gc.cgContext; c.saveGState(); c.translateBy(x: r.minX, y: host.isFlipped ? host.bounds.height - r.maxY : r.minY); c.clip(to: v.bounds); v.layer!.sublayers!.forEach { l in c.saveGState(); c.translateBy(x: l.frame.minX, y: l.frame.minY); l.render(in: c); c.restoreGState() }; c.restoreGState() }
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); win.close() }

    var p = d; p.name = "Tekening"; p.source = .pixels(art); p.hotspot = h; p.pressed = nil
    shot(ContentView(store: store, page: .customize, part: .click), 900, 660, "stap4.png"); shot(ContentView(store: store, page: .customize, part: .effect), 900, 660, "stap2.png"); shot(ContentView(store: store, page: .customize, part: .trail), 780, 600, "stap3.png")
    shot(MakerView(store: store, role: .arrow, design: d, part: .pressed, close: {}), 700, 550, "editor-b.png"); shot(MakerView(store: store, role: .arrow, design: p, part: .pressed, close: {}), 700, 550, "editor-leeg.png"); shot(MakerView(store: store, role: .arrow, design: p, close: {}), 700, 550, "editor-teken.png")
    shot(ContentView(store: store, page: .settings), 900, 1150, "instellingen.png")
    store.prefs.language = .english; store.prefs.accent = Preferences.accents[6]; check("Engels", L("Thema's") == "Themes" && store.title(Catalog.themes[10]) == "Fire" && EmojiCatalog.name(of: "🚀") == "Rocket")
    shot(ContentView(store: store, page: .customize), 900, 660, "engels.png", dark: true); shot(ContentView(store: store, page: .settings), 900, 660, "engels-instellingen.png", dark: true)
    sc.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
