import AppKit
import SwiftUI
// The style of the window, the tour, and the round hand.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
setvbuf(stdout, nil, _IOLBF, 0); var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
MainActor.assumeIsolated {
    _ = NSApplication.shared; Language.isEnglish = false
    let store = Store()
    // The round hand
    for kind in [ShapeKind.pointer, .pointerUp] {
        let box = kind.path.boundingBoxOfPath, h = kind.hotspot
        check("\(kind) past in het vak \(box)", box.minX >= 0.05 && box.minY >= 0.05 && box.maxX <= 0.95 && box.maxY <= 0.95)
        check("\(kind) klikt met de vingertop \(h)", h.y < 0.15 && kind.path.contains(CGPoint(x: h.x, y: h.y + 0.03)))
        let d = CursorDesign.shape("x", kind, 0xFFFFFF, outline: 0x30344A, glow: true, size: 40)
        check("\(kind) wordt getekend", CursorRenderer.image(for: d, pixels: 120) != nil && CursorRenderer.tip(of: d).map { abs($0.y - h.y) < 0.08 } == true)
    }
    check("rechte hand wijst recht omhoog, scheve naar links", ShapeKind.pointer.hotspot.x < ShapeKind.pointerUp.hotspot.x)
    let soft = Catalog.themes.first { $0.name == "Zachte hand" }
    check("thema Zachte hand", soft != nil && soft!.cursors.count == 3 && Catalog.groups[0].themes.contains { $0.id == soft!.id })
    check("losse handen", Catalog.designs.contains { $0.name == "Zwaaiende hand" && $0.play != nil } && Catalog.designs.contains { $0.name == "Wijzende hand" && Catalog.isLoose($0) })
    check("oude nummers blijven", Catalog.designs.first { $0.id == UUID(uuidString: "C0000000-0000-4000-8000-000000001001") }?.name == "Hart")
    if let soft { store.apply(soft); check("thema aan", store.isCurrent(soft) && store.design(for: .arrow).map { if case .shape(let s) = $0.source { return s.kind == .pointer }; return false } == true) }
    // Style of the window
    for t in UITheme.allCases { for dark in [false, true] {
        let s = UIStyle(t, dark: dark)
        check("stijl \(t.rawValue) \(dark ? "donker" : "licht")", !s.colours.isEmpty && (t == .standard) == s.isPlain && (t == .standard) == (s.accent == nil) && (t == .blur) == s.isTranslucent)
    } }
    var p = store.prefs; p.uiTheme = .frost; store.prefs = p
    check("effect volgt thema", UIStyle(store.prefs, dark: false).effect == .snow)
    p.uiEffect = .none; store.prefs = p; check("eigen effect", UIStyle(store.prefs, dark: false).effect == .none)
    p.uiEffect = .rain; p.uiTheme = .standard; store.prefs = p; check("effect ook bij standaard", UIStyle(store.prefs, dark: true).effect == .rain)
    // The accent follows the theme, unless you chose one.
    func rgb(_ c: Color, dark: Bool) -> NSColor { var out = NSColor.black; NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance { out = NSColor(c).usingColorSpace(.sRGB)! }; return out }
    p.uiTheme = .green; store.prefs = p
    let light = rgb(Color.accent, dark: false), dark = rgb(Color.accent, dark: true)
    check("accent van het thema, licht en donker \(light) \(dark)", light.greenComponent > light.redComponent && dark.greenComponent > light.greenComponent)
    p.accent = Preferences.accents[5]; store.prefs = p; check("eigen accent wint", rgb(Color.accent, dark: false).redComponent > 0.9)
    store.saveNow(); let again = Store(); check("bewaard", again.prefs.uiTheme == .green && again.prefs.uiEffect == .rain && again.prefs.accent == Preferences.accents[5])
    // Older settings, without these fields
    var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state)) as! [String: Any]
    var prefs = json["prefs"] as! [String: Any]; prefs["uiTheme"] = nil; prefs["uiEffect"] = nil; json["prefs"] = prefs
    let old = try? AppState.decode(JSONSerialization.data(withJSONObject: json))
    check("oude instellingen leesbaar", old?.prefs.uiTheme == .standard && old?.prefs.uiEffect == .theme)
    // Tour
    let tour = Tour.shared; tour.start(); check("rondleiding begint", tour.step == .welcome)
    var pages: [Page] = []; for _ in 0..<20 { tour.next(); if let pg = tour.page { pages.append(pg) }; if tour.step == nil { break } }
    check("langs de pagina's \(pages)", Array(pages.prefix(5)) == [.themes, .customize, .buddies, .tools, .settings] && tour.step == nil)
    tour.start(); tour.next(); tour.back(); check("terug", tour.step == .welcome); tour.finish(.customize); check("klaar", tour.step == nil && tour.page == .customize)
    Language.isEnglish = false; let texts = Tour.Step.allCases.flatMap { [$0.title, $0.text] } + UITheme.allCases.map(\.title) + UIEffect.allCases.map(\.title) + [ShapeKind.pointer.title, ShapeKind.pointerUp.title]
    check("teksten vertaald \(texts.filter { Language.table[$0] == nil })", texts.allSatisfy { Language.table[$0] != nil })
    // Pictures, to look at
    func shot(_ page: Page, _ n: String, dark: Bool, during: (() -> Void)? = nil) {
        let r = CGRect(x: -5000, y: 0, width: 900, height: 660), w = NSWindow(contentRect: r, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: ContentView(store: store, page: page).environment(\.controlActiveState, .key).frame(width: 900, height: 660)); w.contentView = host
        during?(); host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date() + 0.8)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        // The window's own colour is behind the view.
        let img = NSImage(size: host.bounds.size); img.lockFocus(); (w.backgroundColor ?? .windowBackgroundColor).setFill(); host.bounds.fill(); rep.draw(in: host.bounds); img.unlockFocus()
        try! NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); w.close() }
    tour.page = nil; p = store.prefs; p.accent = nil; p.uiEffect = .theme
    for (t, dark) in [(UITheme.space, true), (.frost, false), (.sunset, true), (.standard, false)] { p.uiTheme = t; store.prefs = p; shot(.settings, "stijl-\(t.rawValue).png", dark: dark) }
    p.uiTheme = .aurora; store.prefs = p; shot(.themes, "themas-aurora.png", dark: true)
    store.prefs.language = .english; shot(.customize, "tour.png", dark: false) { tour.start(); tour.next(); tour.next() }; shot(.themes, "tour-welkom.png", dark: true) { tour.start() }; shot(.themes, "tour-eind.png", dark: false) { tour.start(); for _ in 0..<7 { tour.next() } }; tour.finish()
    for (k, n) in [(ShapeKind.pointer, "hand.png"), (.pointerUp, "hand-recht.png")] { let d = CursorDesign.shape("x", k, 0xFFFFFF, 0xE6EAFF, outline: 0x30344A, glow: true, size: 40); try! NSBitmapImageRep(cgImage: CursorRenderer.image(for: d, pixels: 256)!).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)) }
    SystemCursor.shared.restoreAll(); print(fails == 0 ? "ALLES GOED" : "MISLUKT: \(fails)"); exit(fails == 0 ? 0 : 1)
}
