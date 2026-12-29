import AppKit
// Room around the cursor (MacBook Neo), and everything added in 1.5.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
setvbuf(stdout, nil, _IOLBF, 0); var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
func alpha(_ i: CGImage, _ x: Int, _ yFromTop: Int) -> UInt8 {
    let ctx = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    return ctx.data!.bindMemory(to: UInt8.self, capacity: i.width * i.height * 4)[(yFromTop * i.width + x) * 4 + 3]
}
MainActor.assumeIsolated {
    _ = NSApplication.shared; Language.isEnglish = false
    // Which Macs need room
    check("MacBook Neo herkend", SystemCursor.needsRoom(model: "Mac17,5"))
    check("andere Macs niet", !SystemCursor.needsRoom(model: "Mac16,1") && !SystemCursor.needsRoom(model: "Mac17,50") && !SystemCursor.needsRoom(model: ""))
    check("model gelezen: \(SystemCursor.hardwareModel)", !SystemCursor.hardwareModel.isEmpty)
    check("op deze Mac geen ruimte nodig", !SystemCursor.padsCanvas || ProcessInfo.processInfo.environment["CURVIKO_PAD"] == "1")
    let arrow = CursorDesign.shape("x", .arrow, 0xFFFFFF, outline: 0x000000, glow: false, size: 32)
    var big = arrow; big.size = 128
    check("vak zonder ruimte", SystemCursor.canvas(for: arrow, pads: false) == 32)
    check("vak met ruimte", SystemCursor.canvas(for: arrow, pads: true) == 96 && SystemCursor.canvas(for: big, pads: true) == 128)
    check("minder grote versies met ruimte", SystemCursor.scales(arrow, pads: true).max()! <= 5 && SystemCursor.scales(arrow, pads: false).max() == 10)
    // One picture with room: the drawing stays top left
    let plain = SystemCursor.strip(arrow, pixels: 64, canvas: 64, frames: 1, still: 0)!
    let roomy = SystemCursor.strip(arrow, pixels: 64, canvas: 192, frames: 1, still: 0)!
    check("zelfde beeld zonder ruimte", plain.width == 64)
    check("ruimte: 192 breed", roomy.width == 192 && roomy.height == 192)
    var same = true
    for y in stride(from: 0, to: 64, by: 3) { for x in stride(from: 0, to: 64, by: 3) where alpha(plain, x, y) != alpha(roomy, x, y) { same = false } }
    check("tekening staat linksboven, klikpunt blijft", same)
    var empty = true
    for y in stride(from: 0, to: 192, by: 5) { for x in stride(from: 70, to: 192, by: 5) where alpha(roomy, x, y) != 0 { empty = false } }
    for y in stride(from: 70, to: 192, by: 5) { for x in stride(from: 0, to: 192, by: 5) where alpha(roomy, x, y) != 0 { empty = false } }
    check("de rest is doorzichtig", empty)
    // Animation: every frame top left in its own square
    if let ani = Catalog.designs.first(where: { CursorRenderer.animation(of: $0) != nil }), let tl = CursorRenderer.animation(of: ani) {
        let px = Int(ani.size.rounded()), n = tl.count
        let s1 = SystemCursor.strip(ani, pixels: px, canvas: px, frames: n, still: 0)!, s2 = SystemCursor.strip(ani, pixels: px, canvas: 96, frames: n, still: 0)!
        check("animatie met ruimte \(n) beeldjes", s2.height == 96 * n && s2.width == 96)
        var ok = true
        for f in [0, n - 1] { for y in stride(from: 0, to: px, by: 2) { for x in stride(from: 0, to: px, by: 2) where alpha(s1, x, f * px + y) != alpha(s2, x, f * 96 + y) { ok = false } } }
        check("elk beeldje linksboven", ok)
    } else { check("animatie gevonden", false) }
    // Trails see the cursor without the room
    let face = CursorFace(image: roomy, size: CGSize(width: 96, height: 96), hotspot: CGPoint(x: 4, y: 3))
    let cut = SystemCursor.withoutRoom(face, pads: true)
    check("ruimte weg voor effecten \(cut.size)", cut.size.width <= 33 && cut.size.width >= 20 && cut.size.width == cut.size.height && cut.hotspot == face.hotspot)
    check("zonder ruimte niets geknipt", SystemCursor.withoutRoom(face, pads: false).size.width == 96)
    // Seasons and holidays
    for n in [37, 38, 39] { check("thema \(n): \(Catalog.theme(n)?.name ?? "-")", Catalog.theme(n).map { $0.cursors.count == 3 } == true) }
    let days: [(Int, Int, Int)] = [(1, 1, 38), (1, 2, 12), (2, 14, 13), (2, 15, 12), (3, 1, 14), (5, 31, 14), (6, 1, 39), (8, 31, 39), (9, 1, 32), (10, 23, 32), (10, 24, 31), (10, 31, 31), (11, 1, 32), (11, 30, 32), (12, 1, 37), (12, 26, 37), (12, 27, 38), (12, 31, 38)]
    for (m, d, t) in days { check("\(d)-\(m) is thema \(t)", Automation.season(month: m, day: d).theme == t) }
    // Every day of a leap year has a theme that exists, and a period only comes back after another one.
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
    var a = Automation(); a.mode = .seasons
    var keys: [String] = [], day = cal.date(from: DateComponents(year: 2028, month: 1, day: 1, hour: 12))!, allThemes = true
    for _ in 0..<366 {
        let m = a.moment(at: day, isDark: false, calendar: cal)!
        if case .theme = m.choice {} else { allThemes = false }
        if keys.last != m.key { keys.append(m.key) }
        day = cal.date(byAdding: .day, value: 1, to: day)!
    }
    check("elke dag een thema", allThemes)
    check("\(keys.count) periodes, geen dubbele: \(keys)", Set(keys).count == keys.count && keys.count == 11)
    let eve = a.moment(at: cal.date(from: DateComponents(year: 2028, month: 12, day: 31, hour: 23))!, isDark: false, calendar: cal)!
    let newYear = a.moment(at: cal.date(from: DateComponents(year: 2029, month: 1, day: 1, hour: 1))!, isDark: false, calendar: cal)!
    check("oudjaar en nieuwjaar één periode", eve.key == newYear.key && eve.next != nil)
    check("Alles toont elk thema één keer", Catalog.colourfulFirst.count == Catalog.themes.count && Set(Catalog.colourfulFirst.map(\.id)).count == Catalog.themes.count)
    check("groep Seizoenen", Catalog.groups.contains { $0.title == "Seizoenen" && $0.themes.count == 8 })
    // Sharing a theme as a file
    let store = Store()
    let wasNew = store.isNew
    func png(_ color: CGColor) -> Data {
        let c = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(color); c.fillEllipse(in: CGRect(x: 4, y: 4, width: 32, height: 32))
        return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
    }
    try! ImageFiles.write(png(CGColor(red: 1, green: 0, blue: 0, alpha: 1)), "mine.png")
    try! ImageFiles.write(png(CGColor(red: 0, green: 0, blue: 1, alpha: 1)), "trail.png")
    var mine = CursorDesign.sticker("Mijn foto", .file("mine.png")); mine.role = .arrow
    let builtHand = Catalog.designs.first { $0.role == .hand }!
    var e = EffectSettings(); e.trail = .image; e.trailImage = "trail.png"; e.click = .confetti; e.clickCount = 12
    let theme = Theme(name: "Van Sam", cursors: ["arrow": mine.id, "hand": builtHand.id], effects: e)
    let file = try! ThemeFile.write(theme, own: [mine, CursorDesign.sticker("los", .emoji("🙂"))])
    let before = Set(ImageFiles.all)
    let opened = ThemeFile.read(file)
    check("thema gelezen", opened != nil)
    if let o = opened {
        check("nieuw nummer, zelfde naam", o.theme.id != theme.id && o.theme.name == "Van Sam")
        check("alleen gebruikte cursors mee", o.designs.count == 1 && o.designs[0].id != mine.id && o.theme.cursors["arrow"] == o.designs[0].id)
        check("ingebouwde hand blijft", o.theme.cursors["hand"] == builtHand.id)
        let f = o.designs[0].files.first ?? ""
        check("plaatje heeft nieuwe naam en staat er", f != "mine.png" && ImageFiles.load(f) != nil)
        check("trailplaatje mee en in de lijst", o.theme.effects.trailImage != "trail.png" && ImageFiles.load(o.theme.effects.trailImage) != nil && o.art.map(\.file) == [o.theme.effects.trailImage] && o.art[0].place == .trail)
        check("effecten hetzelfde", o.theme.effects.clickCount == 12 && o.theme.effects.click == .confetti)
        store.keep(o)
        check("bewaard en in gebruik", store.state.themes.contains { $0.id == o.theme.id } && store.isCurrent(o.theme) && store.isOwn(o.designs[0]))
        store.sweep(); check("opruimen laat de plaatjes staan", ImageFiles.load(f) != nil && ImageFiles.load(o.theme.effects.trailImage) != nil)
    }
    // Files from somebody else that are wrong
    func json(_ d: Data) -> [String: Any] { try! JSONSerialization.jsonObject(with: d) as! [String: Any] }
    func data(_ j: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: j) }
    let count = ImageFiles.all.count
    var j = json(file); j["images"] = [:] as [String: Any]
    check("plaatje ontbreekt: geweigerd", ThemeFile.read(data(j)) == nil && ImageFiles.all.count == count)
    j = json(file); var imgs = j["images"] as! [String: Any]; imgs["trail.png"] = Data("geen plaatje".utf8).base64EncodedString(); j["images"] = imgs
    check("geen echt plaatje: geweigerd, niets achtergelaten", ThemeFile.read(data(j)) == nil && ImageFiles.all.count == count)
    check("rommel: geweigerd", ThemeFile.read(Data("hallo".utf8)) == nil && ThemeFile.read(Data()) == nil)
    var wild = EffectSettings(); wild.clickCount = 1e9; wild.trailWidth = -5; wild.trailLife = 99; wild.clickEmoji = String(repeating: "🎉", count: 500); wild.clickSound = "Pop"
    let odd = Theme(name: String(repeating: "x", count: 500), cursors: ["arrow": UUID(), "bestaatniet": builtHand.id], effects: wild)
    if let o = ThemeFile.read(try! ThemeFile.write(odd, own: [])) {
        check("getallen begrensd", o.theme.effects.clickCount == 30 && o.theme.effects.trailWidth == 2 && o.theme.effects.trailLife == 2 && o.theme.effects.clickEmoji.count <= 4)
        check("onbekende cursors weg, naam kort", o.theme.cursors.isEmpty && o.theme.name.count == 60 && o.theme.effects.clickSound == "Pop")
    } else { check("vreemd thema toch gelezen", false) }
    // Cleaning up removed the originals, which no theme used.
    try! ImageFiles.write(png(CGColor(red: 1, green: 0, blue: 0, alpha: 1)), "mine.png"); try! ImageFiles.write(png(CGColor(red: 0, green: 0, blue: 1, alpha: 1)), "trail.png")
    var huge = mine; huge.size = 5000; huge.hotspot = CGPoint(x: -3, y: 9)
    if let o = ThemeFile.read(try! ThemeFile.write(Theme(name: "b", cursors: ["arrow": huge.id], effects: e), own: [huge])) {
        check("grootte en klikpunt begrensd", o.designs[0].size == 128 && o.designs[0].hotspot == CGPoint(x: 0, y: 1))
    } else { check("groot thema gelezen", false) }
    _ = before
    // Reporting a problem
    let facts = ProblemReport.facts(kind: store.cursorKind)
    check("melding: versie, macOS, model \(store.cursorKind)", facts.contains("macOS: ") && facts.contains(SystemCursor.hardwareModel) && !facts.contains(NSUserName()) && !facts.contains(NSHomeDirectory()))
    let u = ProblemReport.url(kind: "theme").absoluteString
    check("melding opent het formulier", u.hasPrefix("https://github.com/Catelixs/Curviko/issues/new?template=bug.yml&version=") && u.contains("&macos=macOS") && u.contains("&more=") && !u.contains(" "))
    // Every field the link fills in is in the form, with the same id (run from the project folder, as Tests/run.sh does).
    let form = (try? String(contentsOfFile: ".github/ISSUE_TEMPLATE/bug.yml", encoding: .utf8)) ?? ""
    check("formulier heeft de velden van de link", ["version", "macos", "mac", "more"].allSatisfy { form.contains("id: \($0)\n") } && form.contains("- Apple Silicon (M1 or newer)"))
    // First start: a fresh folder is new, a saved one is not; the first theme is the colourful Curviko one.
    store.saveNow()
    check("verse start herkend, daarna niet meer", wasNew && !Store().isNew)
    check("eerste thema is Curviko met spoor", Catalog.theme(3)?.name == "Curviko" && Catalog.theme(3)?.effects.trail != .none)
    check("thema 1 is de gewone cursor", Catalog.theme(1).map { $0.cursors.isEmpty && $0.effects.blur == .off && $0.effects.trail == .none && $0.effects.click == .none } == true)
    // Leave the macOS cursor for the next test: one of ours left behind is never kept as the original.
    SystemCursor.shared.restoreAll()
}
print(fails == 0 ? "ALLES GOED" : "MISLUKT \(fails)")
exit(fails == 0 ? 0 : 1)
