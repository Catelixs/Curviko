import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); UserDefaults.standard.setVolatileDomain(["AppleLanguages": ["nl"]], forName: UserDefaults.argumentDomain); Language.isEnglish = false
    let old = #"{"assigned":{},"effects":{"enabled":true,"blur":"strong","trail":"ghosts","clickRing":true},"themes":[{"id":"\#(UUID())","name":"Oud","cursors":{},"effects":{"clickRing":false}}]}"#
    let m = try? AppState.decode(Data(old.utf8)); check("0.3-bestand: ring blijft aan, schaal 1", m?.effects.click == .ring && m?.scale == 1 && m?.tint == nil && m?.prefs.language == .dutch && m?.themes.first?.effects.click == ClickStyle.none)
    for st in ClickStyle.allCases { var q = EffectModel(); q.settings.click = st; q.settings.blur = .off; q.move(to: .zero, time: 0); q.click(at: .zero, time: 0); let s = q.scene(time: 0.1, cursorSize: 32)
        check("klik \(st)", (s.rings.count + s.pops.count + s.clickStamps.count > 0) == (st != .none)); q.move(to: CGPoint(x: 1, y: 0), time: 2); check("  weer stil", q.scene(time: 2, cursorSize: 32).isEmpty) }
    do { var q = EffectModel(); q.settings.trail = .emoji; q.settings.blur = .off; for i in 0...60 { q.move(to: CGPoint(x: i * 25, y: 0), time: Double(i) / 120) }; let n = q.scene(time: 0.5, cursorSize: 32).stamps.count; check("emoji-trail \(n)", n > 5 && n <= 60) }
    let store0 = Catalog.themes[14]; var s = AppState(); s.assigned = Catalog.themes[2].cursors; s.effects = Catalog.themes[2].effects; s.scale = 1.5; s.tint = Tint.choices[6]
    try! JSONEncoder().encode(s).write(to: AppFolders.folder("").appendingPathComponent("instellingen.json"))
    let store = Store(); check("teruggelezen", store.scale == 1.5 && store.state.tint == s.tint && !store.canUndo)
    let f = store.previewFace!, d = store.shown(for: .arrow)!; check("voorbeeld even groot als echte cursor", f.size.width == d.size && abs(f.hotspot.x - d.hotspot.x * d.size) < 0.01)
    let e0 = store.effects; var e = e0; e.trailLife = 0.9; store.effects = e; e.trailLife = 1; store.effects = e; check("schuiven is één stap", store.canUndo)
    spin(0.8); e.trail = .emoji; store.effects = e; check("ongedaan", store.canUndo)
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

    _ = store0
    shot(ContentView(store: store), 900, 1000, "themas.png")
    shot(ContentView(store: store, page: .customize), 900, 660, "cursor.png"); shot(ContentView(store: store, page: .customize, part: .trail), 900, 660, "beweging.png", dark: true)
    e.click = .emoji; store.effects = e; shot(ContentView(store: store, page: .customize, part: .click), 900, 660, "klik.png"); shot(ContentView(store: store, page: .customize), 780, 480, "klein.png")
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
