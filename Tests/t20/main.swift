import AppKit
import SwiftUI
// 1.8.0: search with ⌘F, and the small things.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
@MainActor func run() {
    _ = NSApplication.shared
    let store = Store()
    func titles(_ q: String) -> [String] { SearchIndex.hits(q, store: store).map(\.title) }
    func jumps(_ q: String) -> [SearchJump] { SearchIndex.hits(q, store: store).map(\.jump) }

    for english in [false, true] {
        Language.isEnglish = english
        let tag = english ? "en" : "nl"
        check("\(tag): leeg zoekt niets", SearchIndex.hits("  ", store: store).isEmpty)
        check("\(tag): confetti vindt het klikeffect", jumps("confetti").contains(.click(.confetti)))
        check("\(tag): spoor/trail vindt het spoor", jumps(english ? "trail" : "spoor").contains(.part(.trail)))
        check("\(tag): sneltoets vindt de sneltoetsen", jumps(english ? "shortcut" : "sneltoets").contains(.page(.tools, section: "keys")))
        check("\(tag): taal/language", jumps(english ? "language" : "taal").contains(.page(.settings, section: "general")))
        check("\(tag): hoofdletters maken niet uit", titles("CONFETTI") == titles("confetti"))
        check("\(tag): onzin vindt niets", SearchIndex.hits("qqzzxx", store: store).isEmpty)
        check("\(tag): elk resultaat heeft een titel en plek", SearchIndex.hits("e", store: store).allSatisfy { !$0.title.isEmpty && !$0.place.isEmpty })
        check("\(tag): geen dubbele id's", { let h = SearchIndex.hits("a", store: store); return Set(h.map(\.id)).count == h.count }())
    }
    Language.isEnglish = false
    check("accenten maken niet uit", SearchIndex.matches("pinguin", ["Pinguïn"]) && SearchIndex.matches("PINGUÏN", ["pinguin"]))
    check("begin van een woord: kl vindt klikken, niet spoorkleuren", SearchIndex.matches("kl", ["Klikken"]) && !SearchIndex.matches("kl", ["Eigen spoorkleuren"]))
    check("eigen naam eerst", titles("geluid").first == L("Geluid bij klikken"))
    check("woorden in elke volgorde", SearchIndex.matches("klik geluid", ["Geluid bij klikken"]))
    if let t = Catalog.themes.first {
        let name = store.title(t)
        check("thema op naam: \(name)", jumps(name).contains(.theme(t.id)))
    }
    // Reduce transparency: the glass theme becomes solid, other themes stay as they are.
    var glass = Preferences(); glass.uiTheme = .blur
    for dark in [false, true] {
        let see = UIStyle(glass, dark: dark), solid = UIStyle(glass, dark: dark, solid: true)
        check("minder transparantie (\(dark ? "donker" : "licht")): glas wordt vast", see.isTranslucent && !solid.isTranslucent && !solid.isPlain && solid.colours.allSatisfy { $0.alphaComponent == 1 })
    }
    check("minder transparantie: andere thema's blijven gelijk", UITheme.allCases.filter { $0 != .blur }.allSatisfy { t in var p = Preferences(); p.uiTheme = t; return UIStyle(p, dark: true, solid: true) == UIStyle(p, dark: true) })
    // Share: your own theme in use shows a share button, also in Dutch in the smallest window.
    store.apply(store.themes[3]); store.saveTheme(named: "Mijn mooie thema")
    check("eigen thema in gebruik", store.state.themes.contains { store.isCurrent($0) })
    func shot<V: View>(_ v: V, _ w: Double, _ h: Double, _ n: String) {
        let win = NSWindow(contentRect: CGRect(x: -5000, y: 0, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: v.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor))); win.contentView = host; host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date() + 0.3)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); win.close()
    }
    store.prefs.language = .dutch; Language.isEnglish = false
    shot(ContentView(store: store, page: .themes), 920, 480, "share-nl.png")
    store.prefs.language = .english; Language.isEnglish = true
    shot(ContentView(store: store, page: .themes), 920, 480, "share-en.png")
    store.prefs.language = .dutch; Language.isEnglish = false
    // The search window itself, offscreen.
    let host = NSHostingView(rootView: SearchSheet(store: store, query: "kl") { _ in }.background(Color(nsColor: .windowBackgroundColor)))
    host.frame = CGRect(x: 0, y: 0, width: 460, height: 420)
    host.layoutSubtreeIfNeeded()
    if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("search.png")) }
    check("zoekvenster tekent", FileManager.default.fileExists(atPath: out.appendingPathComponent("search.png").path))
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT"); exit(failures == 0 ? 0 : 1)
