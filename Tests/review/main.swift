import AppKit
import SwiftUI
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
@MainActor func run() {
    _ = NSApplication.shared
    let store = Store()
    store.prefs.language = .english
    func shot<V: View>(_ v: V, _ w: Double, _ h: Double, _ n: String, dark: Bool = false) {
        let win = NSWindow(contentRect: CGRect(x: -5000, y: 0, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: v.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor))); win.contentView = host; if n.contains("busy") { win.orderFrontRegardless(); spin(1.5) }; host.layoutSubtreeIfNeeded(); spin(0.5)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        func previews(_ v: NSView) -> [NSView] { (v is PreviewView ? [v] : []) + v.subviews.flatMap(previews) }
        NSGraphicsContext.saveGraphicsState(); let gc = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = gc
        for v in previews(host) { let r = v.convert(v.bounds, to: host), c = gc.cgContext; c.saveGState(); c.translateBy(x: r.minX, y: host.isFlipped ? host.bounds.height - r.maxY : r.minY); c.clip(to: v.bounds); v.layer!.sublayers!.forEach { l in c.saveGState(); c.translateBy(x: l.frame.minX, y: l.frame.minY); l.render(in: c); c.restoreGState() }; c.restoreGState() }
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); win.close() }
    shot(ContentView(store: store, page: .buddies), 900, 660, "6-buddies-off.png")
    store.buddy.isOn = true; store.buddy.kind = .starbear; store.buddy.add(.owl); store.buddy.add(.fox)
    shot(ContentView(store: store, page: .buddies), 900, 660, "6-buddies.png"); shot(ContentView(store: store, page: .buddies), 920, 480, "6-buddies-small.png", dark: true)
    store.prefs.language = .dutch; shot(ContentView(store: store, page: .buddies), 900, 660, "6-buddies-nl.png"); store.prefs.language = .english
    shot(ContentView(store: store, page: .themes), 900, 1400, "1-themes.png")
    store.apply(store.themes[2]); store.toggleFavorite(store.themes[5])
    shot(ContentView(store: store, page: .themes), 900, 660, "1-themes-window.png"); shot(ContentView(store: store, page: .themes), 920, 480, "1-themes-small.png", dark: true)
    shot(ContentView(store: store, page: .customize), 900, 660, "2-window.png"); shot(ContentView(store: store, page: .customize, part: .trail), 900, 660, "2-window-dark.png", dark: true)
    store.prefs.language = .dutch; shot(ContentView(store: store, page: .customize), 920, 480, "2-small-nl.png"); store.prefs.language = .english
    shot(VStack { TryStage(store: store, isLow: false, save: {}, ground: .busy); TryStage(store: store, isLow: true, save: {}, ground: .busy) }.padding(20), 900, 320, "2-busy.png")
    do { let keep = store.effects
        func file(_ p: EffectArt.Place) -> URL { let u = out.appendingPathComponent("voorbeeld-\(p.rawValue).png"); try! ArtFiles.example(p)!.write(to: u); return u }
        store.addArt([file(.blur)], for: .blur); store.addArt([file(.trail)], for: .trail); store.addArt([file(.click)], for: .click)
        shot(ContentView(store: store, page: .customize, part: .effect), 900, 1300, "7-effect.png"); shot(ContentView(store: store, page: .customize, part: .trail), 900, 1500, "7-trail.png"); shot(ContentView(store: store, page: .customize, part: .click), 900, 1700, "7-click.png", dark: true)
        for (n, p) in [("blur", EffectArt.Place.blur), ("trail", .trail), ("click", .click)] { shot(ArtInfo(place: p), 380, 470, "8-info-\(n).png") }
        store.effects = keep }
    for p in Part.allCases { shot(ContentView(store: store, page: .customize, part: p), 900, 1500, "2-\(p.rawValue)-\(p.title).png") }
    shot(ContentView(store: store, page: .tools), 900, 1700, "3-tools.png")
    shot(ContentView(store: store, page: .tools), 900, 2600, "4-tools-auto.png")
    shot(ContentView(store: store, page: .settings), 900, 1700, "5-settings.png")
    SystemCursor.shared.restoreAll(); exit(0)
}
MainActor.assumeIsolated { run() }
