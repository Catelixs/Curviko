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
    check("stijl van de app op naam (Wazig glas)", jumps(L("Wazig glas")).contains(.page(.settings, section: "style")))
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
    // At most 200 own buddies: a file with more keeps the ones on the screen, adding one more says why it cannot.
    var many = BuddySettings()
    many.pals = (0..<500).map { OwnBuddy(name: "b\($0)", sit: CursorDesign.sticker("", .emoji("🦊"))) }
    let onScreen = many.pals[450].id
    many.add(.own, pal: onScreen)
    let back = try! JSONDecoder().decode(BuddySettings.self, from: JSONEncoder().encode(many))
    check("hooguit \(BuddySettings.mostPals) eigen buddy's uit een bestand", back.pals.count == BuddySettings.mostPals)
    check("de buddy op je scherm blijft", back.pals.contains { $0.id == onScreen })
    store.buddy = back; store.message = nil
    store.keep(OwnBuddy(name: "nog een", sit: CursorDesign.sticker("", .emoji("🐼"))))
    check("er past er niet nog een bij, met uitleg", store.buddy.pals.count == BuddySettings.mostPals && store.message != nil)
    // Opening a buddy file past the limit leaves no pictures behind.
    let before = Set(ImageFiles.all)
    var art = OwnBuddy(name: "met plaatje", sit: CursorDesign.sticker("", .emoji("🐼")))
    let pic = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
    try! ImageFiles.write(pic, "extra.png"); art.sit = CursorDesign(name: "", source: .image("extra.png"), hotspot: .zero)
    store.keep(art)
    let after = Set(ImageFiles.all)
    check("geen plaatjes achtergebleven", after.subtracting(before).isEmpty)
    store.message = nil
    // A search result for a section further down scrolls the page there.
    SearchJumper.shared.section = "about"
    shot(ContentView(store: store, page: .settings), 920, 480, "jump-about.png")
    check("sprong naar een stuk is gebruikt", SearchJumper.shared.section == nil)
    // Safety: a backup with names of a megabyte gets names of at most 60 letters.
    do {
        var raw = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state)) as! [String: Any]
        let long = String(repeating: "x", count: 1_000_000)
        var themes = raw["themes"] as! [[String: Any]]; themes[0]["name"] = long; raw["themes"] = themes
        let state = try! AppState.decode(JSONSerialization.data(withJSONObject: raw))
        check("veiligheid: lange naam uit een reservekopie ingekort", state.themes[0].name.count == 60)
        // Break: one letter with 200 000 accents counts as one letter for Swift.
        let zalgo = "e" + String(repeating: "\u{0301}", count: 200_000)
        themes[0]["name"] = String(repeating: zalgo, count: 5)
        var empty = themes[0]; empty["id"] = UUID().uuidString; empty["name"] = "  "; themes.append(empty)
        raw["themes"] = themes
        let st2 = try! AppState.decode(JSONSerialization.data(withJSONObject: raw))
        check("break: naam met duizenden accenten ingekort", st2.themes[0].name.unicodeScalars.count <= 480)
        check("break: lege naam wordt Thema, geen verborgen bestand", st2.themes.last?.name == L("Thema"))
        check("break: hernoemen met duizenden accenten ingekort", Store.themeName(zalgo + zalgo).unicodeScalars.count <= 480)
        let t0 = CACurrentMediaTime()
        _ = SearchIndex.hits(String(repeating: zalgo, count: 3), store: store)
        check(String(format: "break: zoeken met duizenden accenten %.0f ms", (CACurrentMediaTime() - t0) * 1000), CACurrentMediaTime() - t0 < 0.05)
        check("break: deelnaam nooit verborgen of met mappen", [".verborgen", "../../x", " . ", ""].map(Store.fileName).allSatisfy { !$0.hasPrefix(".") && !$0.contains("/") && $0.hasSuffix("." + ThemeFile.ending) })
        check("emoji-familie blijft heel", "👨‍👩‍👧‍👦 thuis".limited(60) == "👨‍👩‍👧‍👦 thuis")
    }
    // Small proposals S-02, S-09, S-10, C-08.
    check("schuifjes met woorden: doorzichtig – vol", DetailUnit.words(L("doorzichtig"), L("vol")).ends?.low == L("doorzichtig") && DetailUnit.words("a", "b").text(0.8) == "80%")
    check("stap 2 heet Onscherpte", Part.effect.title == L("Onscherpte"))
    check("rondleiding noemt ⌘F", Tour.Step.begin.text.contains("⌘F"))
    let dropped = out.appendingPathComponent("gesleept.png")
    try! NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!.write(to: dropped)
    SearchJumper.shared.part = .cursor; SearchJumper.shared.drop = [dropped]
    shot(ContentView(store: store, page: .customize), 920, 480, "drop.png")
    check("foto gesleept op Thema's komt aan bij de cursormaker", SearchJumper.shared.drop == nil && SearchJumper.shared.part == nil)
    // The search window itself, offscreen.
    let host = NSHostingView(rootView: SearchSheet(store: store, query: "kl") { _ in }.background(Color(nsColor: .windowBackgroundColor)))
    host.frame = CGRect(x: 0, y: 0, width: 460, height: 420)
    host.layoutSubtreeIfNeeded()
    if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) { host.cacheDisplay(in: host.bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("search.png")) }
    check("zoekvenster tekent", FileManager.default.fileExists(atPath: out.appendingPathComponent("search.png").path))
    // Applying a theme put cursors on the screen: leave the Mac as it was for the next test.
    SystemCursor.shared.restoreAll()
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT"); exit(failures == 0 ? 0 : 1)
