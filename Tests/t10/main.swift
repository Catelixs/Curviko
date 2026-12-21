import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = false
    let T = Catalog.themes, A = T[1].id, B = T[2].id, C = T[3].id
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
    func at(_ mo: Int, _ d: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: mo, day: d, hour: h, minute: m))! }
    var a = Automation(); func now(_ d: Date, dark: Bool = false) -> Automation.Moment? { a.moment(at: d, isDark: dark, calendar: cal, launch: "x") }
    check("uit doet niets", now(at(12, 20, 9, 0)) == nil)
    a.mode = .appearance; a.light = A; a.dark = B; check("licht en donker", now(at(1, 1, 1, 1))!.choice == .theme(A) && now(at(1, 1, 1, 1), dark: true)!.choice == .theme(B) && now(at(1, 1, 1, 1))!.next == nil); a.light = nil; check("niets veranderen", now(at(1, 1, 1, 1))!.choice == .none)
    a.mode = .times; check("geen tijden", now(at(1, 1, 1, 1)) == nil); a.times = [.init(minute: 1320, theme: C), .init(minute: 480, theme: A), .init(minute: 1080, theme: B)]
    check("ochtend", now(at(12, 20, 8, 0))!.choice == .theme(A) && now(at(12, 20, 8, 0))!.next == at(12, 20, 18, 0)); check("net ervoor: nog van gisteren", now(at(12, 20, 7, 59))!.choice == .theme(C) && now(at(12, 20, 7, 59))!.next == at(12, 20, 8, 0)); check("nacht: volgende is morgen", now(at(12, 31, 23, 0))!.choice == .theme(C) && now(at(12, 31, 23, 0))!.next == cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 8))!)
    check("zelfde sleutel binnen een blok", now(at(12, 20, 8, 0))!.key == now(at(12, 20, 17, 59))!.key); a.times = [.init(minute: 150, theme: A)]; let dst = now(at(3, 28, 12, 0))!.next!; check("zomertijd: overgeslagen tijd gaat goed", dst > at(3, 29, 0, 0) && dst < at(3, 29, 4, 0)); check("één tijd: altijd dat thema", now(at(5, 5, 1, 0))!.choice == .theme(A))
    a.mode = .shuffle; a.interval = .hour; let h = now(at(12, 20, 9, 10))!; check("elk uur", h.choice == .random && h.next == at(12, 20, 10, 0) && h.key == now(at(12, 20, 9, 59))!.key && h.key != now(at(12, 20, 10, 0))!.key); a.interval = .quarter; check("elk kwartier", now(at(12, 20, 9, 10))!.next == at(12, 20, 9, 15)); a.interval = .day; check("elke dag", now(at(12, 20, 9, 10))!.next == at(12, 21, 0, 0)); a.interval = .launch; check("bij het starten", now(at(1, 1, 1, 1))!.next == nil)
    for m in Automation.Mode.allCases { for i in Automation.Interval.allCases { a.mode = m; a.interval = i; var d = at(3, 27, 0, 0); var ok = true; for _ in 0..<400 { d += 1777; if let n = now(d)?.next, n <= d { ok = false } }; if !ok { check("volgende wissel ligt altijd later \(m) \(i)", false) } } }; check("volgende wissel ligt altijd later", true)
    let old = try! AppState.decode(Data(#"{"prefs":{"saveEnergy":true}}"#.utf8)); check("oude instellingen", old.auto == Automation()); var st = AppState(); st.auto = a; check("bewaren en teruglezen", (try! AppState.decode(JSONEncoder().encode(st))).auto == a); print("    macOS donker:", Automator.isDark)
    let files = try! FileManager.default.contentsOfDirectory(atPath: "Sources/Curviko").map { try! String(contentsOfFile: "Sources/Curviko/" + $0, encoding: .utf8) }.joined(), rx = try! NSRegularExpression(pattern: #"(?<![A-Za-z])L\("([^"\\]+)"\)"#)
    let missing = Set(rx.matches(in: files, range: NSRange(files.startIndex..., in: files)).map { String(files[Range($0.range(at: 1), in: files)!]) }).filter { Language.table[$0] == nil && !["Nederlands", "Emoji", "Trail", "Cursor", "Ring", "…"].contains($0) }; check("alles vertaald \(missing)", missing.isEmpty)
    if ProcessInfo.processInfo.environment["ALLEEN_REKENEN"] != nil { print(fails == 0 ? "REKENWERK GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1) } // the real cursor is never touched before this line
    let store = Store(), sc = SystemCursor.shared, S = "com.apple.coregraphics.ArrowS", base = sc.read(S)!
    let themes = T.filter { $0.cursors["arrow"] != nil }, x = themes[0], y = themes.first { $0.cursors["arrow"] != x.cursors["arrow"] && store.design($0.cursors["arrow"])!.size != store.design(x.cursors["arrow"])!.size }!
    func side() -> Double { sc.read(S)!.size.width }; let sx = store.design(x.cursors["arrow"])!.size, sy = store.design(y.cursors["arrow"])!.size
    store.apply(x); check("begin \(sx)", side() == sx)
    // Per app
    store.automation.apps = [.init(app: "test.app", theme: y.id)]; check("andere app: niets", side() == sx); store.setFront("test.app"); check("thema van de app \(sy)", side() == sy && store.activeEffects.sameLook(as: y.effects)); check("keuze van de gebruiker blijft", store.isCurrent(x)); store.setFront("andere.app"); check("gewone thema terug", side() == sx && store.activeEffects.sameLook(as: x.effects))
    store.setFront("test.app"); store.effects.enabled = false; check("effecten uit blijft uit", !store.activeEffects.enabled); store.effects.enabled = true; store.isPaused = true; check("pauze wint", side() == base.size.width); store.isPaused = false; check("na pauze", side() == sy)
    store.nextTheme(); check("zelf kiezen wint", store.activeEffects.sameLook(as: store.effects)); store.setFront("andere.app"); store.setFront("test.app"); check("tot de volgende keer", store.activeEffects.sameLook(as: y.effects)); store.automation.apps[0].theme = nil; check("regel leeg: meteen gewoon", store.activeEffects.sameLook(as: store.effects)); store.setFront("")
    // Moments
    store.apply(x); var n = 0; store.handle(.init(key: "a", choice: .theme(y.id))); check("wissel", store.isCurrent(y) && side() == sy); store.apply(x); store.handle(.init(key: "a", choice: .theme(y.id))); check("zelf gekozen blijft", store.isCurrent(x)); store.handle(.init(key: "b", choice: .theme(y.id))); check("tot het volgende moment", store.isCurrent(y)); check("geen mix bewaard", store.state.themes.isEmpty)
    store.effects.trailWidth = 23.5; let mix = store.effects; store.handle(.init(key: "c", choice: .theme(x.id))); check("mix bewaard", store.state.themes.count == 1 && store.state.themes[0].effects == mix); store.effects.trailWidth = 24.5; store.handle(.init(key: "d", choice: .theme(y.id))); check("maar één mix", store.state.themes.count == 1 && store.state.themes[0].effects.trailWidth == 24.5)
    store.effects.enabled = false; store.cursorsEnabled = false; store.handle(.init(key: "e", choice: .theme(x.id))); check("schakelaars blijven", !store.effects.enabled && !store.cursorsEnabled && store.state.themes.count == 1); store.effects.enabled = true; store.cursorsEnabled = true; check("weggegooid thema", { store.handle(.init(key: "f", choice: .theme(UUID()))); return store.isCurrent(x) }())
    store.toggleFavorite(T[1]); check("één ster telt niet", !store.hasFavorites); store.toggleFavorite(T[2]); store.toggleFavorite(T[4]); var seen = Set<UUID>(), same = 0; for i in 0..<40 { let b4 = store.themes.first(where: store.isCurrent)?.id; store.handle(.init(key: "r\(i)", choice: .random)); let now = store.themes.first(where: store.isCurrent)!.id; seen.insert(now); if now == b4 { same += 1 } }; check("willekeurig uit sterren, nooit twee keer dezelfde", seen == [T[1].id, T[2].id, T[4].id] && same == 0)
    store.nextTheme(); check("sneltoets volgt sterren", [T[1].id, T[2].id, T[4].id].contains(store.themes.first(where: store.isCurrent)!.id)); store.automation.light = store.state.themes[0].id; store.toggleFavorite(store.state.themes[0]); store.delete(store.state.themes[0]); check("verwijderd thema uit regels", store.automation.light == nil && store.automation.favorites.count == 3)
    // Automator with the real clock
    let auto = Automator(store); store.onAutomation = { n += 1; auto.run() }; store.apply(x); store.automation.light = y.id; store.automation.dark = y.id; check("nog uit", store.isCurrent(x)); store.automation.mode = .appearance; check("meteen actief na kiezen", store.isCurrent(y) && n > 0); store.automation.mode = .off; check("uitzetten verandert niets", store.isCurrent(y))
    store.saveNow(); check("alles teruggelezen", Store().automation == store.automation); store.reset(); check("herstellen wist regels", store.automation == Automation()); sc.restoreAll(); check("macOS-pijl terug", sc.read(S)!.size == base.size)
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
    Language.isEnglish = true; store.prefs.language = .english
    store.automation.times = [.init(minute: 480, theme: A), .init(minute: 1080, theme: B), .init(minute: 1320, theme: nil)]; store.automation.mode = .times; store.automation.apps = [.init(app: "com.apple.Safari", theme: C), .init(app: "com.apple.TextEdit", theme: A)]; store.prefs.pausedApps = ["com.apple.TextEdit"]; store.toggleFavorite(T[1]); store.toggleFavorite(T[3])
    shot(ContentView(store: store, page: .automatic), 900, 820, "auto.png"); store.automation.mode = .shuffle; store.effects.enabled = false; shot(ContentView(store: store, page: .automatic), 780, 760, "auto2.png", dark: true); shot(ContentView(store: store), 900, 620, "themas.png")
    sc.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
