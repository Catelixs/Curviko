import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func until(_ limit: Double, _ c: () -> Bool) -> Bool { let t = Date(); while !c() { if Date().timeIntervalSince(t) > limit { return false }; spin(0.02) }; return true }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); UserDefaults.standard.setVolatileDomain(["AppleLanguages": ["nl"]], forName: UserDefaults.argumentDomain); Language.isEnglish = false
    // Old 0.1 file
    let old = """
    {"designs":[],"assigned":{},"cursorsEnabled":true,"effects":{"enabled":true,"blur":false,"blurShutter":0.1,"blurOpacity":0.5,"trail":"dots","trailLife":0.6,"trailWidth":12,"trailOpacity":0.7,"trailStart":{"r":1,"g":0,"b":0,"a":1},"trailEnd":{"r":0,"g":0,"b":1,"a":1},"rainbow":false,"clickRing":true,"clickColor":{"r":0,"g":1,"b":0,"a":1}}}
    """
    let m = try? AppState.decode(Data(old.utf8))
    check("oude instellingen gelezen", m?.effects.blur == .off && m?.effects.trail == .dots && m?.effects.trailLife == 0.6 && m?.effects.pauseInFullScreen == true)
    do { var s = AppState(); s.designs = Catalog.oldStarters; s.assigned = ["arrow": s.designs[4].id]
        try! JSONEncoder().encode(s).write(to: AppFolders.folder("").appendingPathComponent("instellingen.json"))
        let st = Store(); check("oude voorbeelden opgeruimd, gekozen blijft", st.state.designs.map(\.name) == ["Snoep"] && st.design(for: .arrow)?.name == "Snoep")
        try! FileManager.default.removeItem(at: AppFolders.folder("").appendingPathComponent("instellingen.json")) }
    check("unieke vaste ids", Set(Catalog.designs.map(\.id)).count == Catalog.designs.count && Set(Catalog.themes.map(\.id)).count == Catalog.themes.count && Catalog.themes.count == 39)
    // Blur speed gate
    func blurCount(_ speed: Double) -> Double { var q = EffectModel(); q.settings.blur = .normal
        for i in 0...30 { q.move(to: CGPoint(x: Double(i) * speed / 120, y: 0), time: Double(i) / 120) }
        return q.scene(time: 0.25, cursorSize: 32).ghosts.map(\.alpha).max() ?? 0 }
    check("blur alleen bij snelheid", blurCount(150) == 0 && blurCount(500) > 0 && blurCount(1500) > blurCount(500))
    // Themes with real cursors
    let hand0 = NSCursor.pointingHand.image.size; let store = Store(), sc = SystemCursor.shared, arrow = "com.apple.coregraphics.ArrowS", base = sc.read(arrow)!.size
    for t in store.themes { store.apply(t); let want = store.design(for: .arrow).map { $0.size } ?? base.width
        check("thema \(t.name)", store.isCurrent(t) && store.themes.filter { store.isCurrent($0) }.count == 1 && sc.read(arrow)!.size.width == want && store.message == nil) }
    check("origineel handje bewaard", sc.originalFace(.hand)?.size == hand0 && hand0.width != 52)
    store.apply(store.themes[2]); var e = store.effects; e.trail = .ghosts; store.effects = e
    check("afwijking is eigen mix", !store.themes.contains { store.isCurrent($0) })
    store.saveTheme(named: "Test"); store.saveNow(); let again = Store()
    check("eigen thema bewaard", again.state.themes.map(\.name) == ["Test"] && again.isCurrent(again.themes.last!))
    store.delete(store.themes.last!); store.apply(store.themes[0]); check("pijl terug naar macOS", sc.read(arrow)!.size == base)
    // Views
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
    store.apply(store.themes[2])
    shot(ContentView(store: store), 800, 860, "themas.png"); shot(ContentView(store: store), 800, 860, "themas-donker.png", dark: true)
    shot(ContentView(store: store, page: .customize), 800, 640, "cursors.png"); shot(ContentView(store: store, page: .customize, part: .trail), 800, 720, "effecten.png")
    shot(EditorView(design: store.design(for: .arrow)!, save: { _ in }, cancel: {}), 720, 480, "editor.png"); shot(SettingsView(store: store), 700, 900, "opties.png")
    do { let w = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 800, height: 720), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: CustomizeView(store: store, part: .trail)); w.contentView = host; w.orderFrontRegardless(); spin(0.4)
        func all(_ v: NSView) -> [PreviewView] { (v as? PreviewView).map { [$0] } ?? v.subviews.flatMap(all) }
        func moving() -> Int { let p = all(host), a = p.map { $0.layer!.sublayers!.last!.position }; spin(0.25); return zip(p, a).filter { $0.layer!.sublayers!.last!.position != $1 }.count }
        let mouse = host.window!.frame.contains(NSEvent.mouseLocation), n = moving()
        // macOS only drives a display link while the window can be seen: covered or on a dimmed screen nothing moves,
        // which is right (it saves energy), so that case is reported, not counted as a failure.
        if n == 0 && !w.occlusionState.contains(.visible) { print("skip gekozen voorbeeld beweegt: testvenster niet zichtbaar (bedekt of scherm uit)") }
        else { check("gekozen voorbeeld beweegt (\(n) van \(all(host).count))", n == 1 || (mouse && n == 2)) }
        w.orderOut(nil); spin(0.3); check("stopt bij dicht venster", moving() == 0); w.close() }
    sc.restoreAll(); check("pijl hersteld", sc.read(arrow)!.size == base)
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
