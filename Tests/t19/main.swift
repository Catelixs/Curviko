import AppKit
// The bugs the owner found on 26 December 2026: every check repeats the attack.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
func memory() -> Double { var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4); _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }; return Double(i.phys_footprint) / 1_048_576 }
@MainActor func run() {
    _ = NSApplication.shared
    // A save cut off by a crash leaves a half file; the next start removes it.
    let half = AppFolders.folder("").appendingPathComponent("instellingen.json.sb-1234abcd-Xy12Z")
    try! Data("{".utf8).write(to: half)
    // Break: a link with the same kind of name must not take a file outside with it.
    let outsideFile = out.appendingPathComponent("buiten-mag-blijven.txt"), link = AppFolders.folder("").appendingPathComponent("instellingen.json.sb-link-1")
    try! Data("blijf".utf8).write(to: outsideFile); try? FileManager.default.removeItem(at: link)
    try! FileManager.default.createSymbolicLink(at: link, withDestinationURL: outsideFile)
    let store = Store()
    check("half opgeslagen bestand na crash opgeruimd", !FileManager.default.fileExists(atPath: half.path))
    check("link opgeruimd, bestand buiten blijft", FileManager.default.fileExists(atPath: outsideFile.path) && (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == nil)

    // 1, 2, 8: a backup with extreme numbers and far too many buddies.
    var state = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state)) as! [String: Any]
    var effects = state["effects"] as! [String: Any]
    (effects["clickCount"], effects["trailLife"]) = (1e308, 1e9)
    state["effects"] = effects
    state["scale"] = 1e308
    let huge: [String: Any] = ["id": UUID().uuidString, "kind": "cat", "size": 1e308, "distance": -1e308, "speed": 1e308, "sleepAfter": 0, "hue": 1e300]
    state["buddy"] = ["isOn": true, "crew": (0..<2000).map { _ in var c = huge; c["id"] = UUID().uuidString; return c }]
    store.restore(from: try! JSONSerialization.data(withJSONObject: ["curviko": 1, "state": state, "images": [:]] as [String: Any]))
    let b = store.state.buddy
    check("1: buddy-grootte begrensd (\(b.size))", b.size <= 160 && b.size >= 28 && Int((b.size * store.state.scale).rounded()) > 0)
    check("1: afstand, snelheid, slaap en kleur begrensd", b.distance == 0 && b.speed == 3 && b.sleepAfter == 3 && b.hue == 180)
    check("2: aantal deeltjes per klik begrensd", store.state.effects.clickCount <= 30)
    check("2: levensduur van het spoor begrensd", store.state.effects.trailLife <= 2)
    check("2: grootte van alle cursors begrensd", store.state.scale <= 2.5)
    check("8: hooguit \(BuddySettings.most) buddies (\(b.crew.count))", b.crew.count == BuddySettings.most)

    // The same for the settings file itself, and a 1.2 file with one buddy.
    let old = try! JSONSerialization.data(withJSONObject: ["buddy": ["kind": "dog", "size": 1e308]])
    check("1: oude instellingen begrensd", (try? AppState.decode(old))?.buddy.size == 160)
    // Break, 29 Dec: the same numbers through another door. An own cursor in a backup with a size and hotspot far out of range.
    var withDesign = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(AppState())) as! [String: Any]
    var wild = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.designs.first { SystemCursor.canvas(for: $0) > 40 }!)) as! [String: Any]
    let wildID = UUID()
    (wild["id"], wild["size"], wild["hotspot"], wild["idleAfter"]) = (wildID.uuidString, 1e308, [1e308, -1e308], -5)
    (withDesign["designs"], withDesign["assigned"]) = ([wild], ["arrow": wildID.uuidString])
    var prefs = withDesign["prefs"] as! [String: Any], tools = prefs["tools"] as! [String: Any], speech = prefs["speech"] as! [String: Any]
    (tools["hideAfter"], tools["spotlightSize"], tools["highlightSize"], speech["speed"], speech["volume"]) = (1e308, 1e308, -1e308, 1e308, 1e308)
    (prefs["tools"], prefs["speech"]) = (tools, speech); withDesign["prefs"] = prefs
    let wildState = try? AppState.decode(JSONSerialization.data(withJSONObject: withDesign))
    let wt = wildState?.prefs
    check("hulpmiddelen en spraak uit reservekopie begrensd", wt.map { $0.tools.hideAfter == 30 && $0.tools.spotlightSize == 700 && $0.tools.highlightSize == 40 && $0.speech.speed == 2 && $0.speech.volume == 1 } == true)
    check("gewone hulpmiddelen blijven gelijk", ToolSettings().limited() == ToolSettings() && store.designs.allSatisfy { $0.limited() == $0 })
    let wd = wildState?.designs.first
    check("eigen cursor uit reservekopie begrensd (\(wd?.size ?? -1))", wd.map { $0.size <= 128 && $0.size >= 16 && (0...1).contains($0.hotspot.x) && (0...1).contains($0.hotspot.y) && ($0.idleAfter ?? 1) >= 1 } == true)
    // The limits never change a normal choice: every built-in theme and the defaults stay exactly as they are.
    let changedThemes = Catalog.themes.filter { $0.effects.limited() != $0.effects }.map(\.name)
    check("grenzen veranderen geen ingebouwd thema \(changedThemes)", changedThemes.isEmpty && EffectSettings().limited() == EffectSettings())
    var plain = Companion(); let before = plain; plain.limit()
    check("grenzen veranderen een gewone buddy niet", plain == before)

    // 3: delete an own cursor, then undo. The deleted one must not come back as an empty spot.
    store.reset()
    var mine = store.designs.first { $0.size > 40 }!
    (mine.id, mine.name) = (UUID(), "Mijn pijl")
    store.put(mine)
    store.assign(mine.id, to: .arrow)
    RunLoop.main.run(until: Date() + 0.8)
    store.delete(mine)
    while store.canUndo { store.undo() }
    check("3: ⌘Z zet geen verwijderde cursor terug", !store.state.assigned.values.contains(mine.id))

    // 4: the copy of the macOS cursor is gone (crash, wiped folder) while ours is on the screen.
    let sc = SystemCursor.shared, S = "com.apple.coregraphics.ArrowS"
    // Sizes macOS never uses for its own arrow, so the check cannot mix them up.
    let built = store.designs.filter { !store.isOwn($0) && SystemCursor.canvas(for: $0) > 40 }, a = built[0], z = built.first { SystemCursor.canvas(for: $0) != SystemCursor.canvas(for: a) }!
    print("    maten:", SystemCursor.canvas(for: a), SystemCursor.canvas(for: z))
    _ = sc.apply(a, to: .arrow)
    check("4: eigen pijl staat erop", sc.read(S)?.size.width == SystemCursor.canvas(for: a))
    // Keep the real copy aside, so the Mac gets its own arrow back after the test.
    let fm = FileManager.default, saved = AppFolders.root.appendingPathComponent("Origineel"), aside = out.appendingPathComponent("Origineel-apart")
    try? fm.removeItem(at: aside); try! fm.moveItem(at: saved, to: aside)
    let r1 = sc.apply(z, to: .arrow)
    let kept = (try? Data(contentsOf: saved.appendingPathComponent(S + "/info.json"))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    check("4: onze pijl niet bewaard als origineel", r1 && kept == nil)
    sc.missingOriginal = false
    let r2 = sc.restore(.arrow)
    check("4: terugzetten zet onze oude pijl niet terug", sc.read(S)?.size.width != SystemCursor.canvas(for: a))
    // 1.8.0: no copy at all. Say once that logging in again brings the macOS arrow back, instead of failing every time.
    check("4: zonder kopie: één keer melden, niet steeds mislukken", r2 && sc.missingOriginal)
    sc.missingOriginal = false
    // Break: ten times again does not say it again.
    for _ in 0..<10 { _ = sc.restore(.arrow) }
    check("4: tien keer opnieuw: niet nog eens melden", !sc.missingOriginal)
    try? fm.removeItem(at: saved); try! fm.moveItem(at: aside, to: saved)
    // With the copy back, put the real arrow back for this Mac.
    _ = sc.apply(a, to: .arrow)
    sc.restoreAll()
    check("4: met de kopie terug komt de macOS-pijl terug", sc.read(S).map { $0.size.width != SystemCursor.canvas(for: a) && $0.size.width != SystemCursor.canvas(for: z) } ?? true)

    // 5: a picture that is gone. Sharing refuses with a clear message instead of a file Curviko itself refuses.
    let png = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
    try! ImageFiles.write(png, "weg.png")
    var pic = mine; (pic.id, pic.source) = (UUID(), .image("weg.png"))
    store.put(pic)
    var theme = store.themes[0]; theme.cursors = ["arrow": pic.id]
    check("5: thema met plaatje gaat goed", (try? ThemeFile.write(theme, own: store.state.designs)) != nil)
    ImageFiles.delete("weg.png")
    var why = ""
    do { _ = try ThemeFile.write(theme, own: store.state.designs) } catch { why = error.localizedDescription }
    check("5: thema zonder plaatje geweigerd met uitleg (\(why))", why.contains("weg.png"))
    check("5: buddy zonder plaatje geweigerd", (try? BuddyFile.write(OwnBuddy(name: "x", sit: pic))) == nil)
    store.message = nil
    check("5: reservekopie lukt en zegt dat er iets mist", (try? store.export()) != nil && store.message != nil)

    // 6: a drawing whose few kilobytes unpack to a gigabyte.
    let bomb = try! (Data(count: 1_000_000_000) as NSData).compressed(using: .zlib) as Data
    struct Holder: Codable { var art: PixelArt }
    let json = try! JSONSerialization.data(withJSONObject: ["art": ["side": 32, "zip": bomb.base64EncodedString()]])
    var t = CACurrentMediaTime()
    check("6: uitpakbom geweigerd (\(bomb.count / 1024) KB)", (try? JSONDecoder().decode(Holder.self, from: json)) == nil && CACurrentMediaTime() - t < 2)
    // Break: many small frames add up. 3000 frames of 256 × 256 would need 786 MB.
    let empty = try! (Data(count: 256 * 256 * 4) as NSData).compressed(using: .zlib) as Data
    struct Film: Codable { var film: PixelFrames }
    let many = try! JSONSerialization.data(withJSONObject: ["film": ["frames": Array(repeating: ["side": 256, "zip": empty.base64EncodedString()], count: 3000), "perSecond": 8]])
    let m0 = memory()
    let film = try? JSONDecoder().decode(Film.self, from: many)
    check("6: veel beeldjes geweigerd of begrensd (\(film?.film.frames.count ?? 0) beeldjes, +\(Int(memory() - m0)) MB)", (film?.film.frames.count ?? 0) <= ImageFiles.maxFrames && memory() - m0 < 200)
    var art = PixelArt(side: 32); art[3, 4] = RGBA(0xFF0000)
    check("6: gewone tekening blijft goed", (try? JSONDecoder().decode(Holder.self, from: JSONEncoder().encode(Holder(art: art))))?.art == art)

    // 7: a huge sheet with almost nothing on it.
    let big = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8192, pixelsHigh: 8192, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    for x in 0..<8 { big.setColor(NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1), atX: x * 1024 + 500, y: 500) }
    let sheet = big.representation(using: .png, properties: [:])!
    t = CACurrentMediaTime()
    _ = SpriteSheet(sheet)
    let took = CACurrentMediaTime() - t
    check("7: grote lege afbeelding snel bekeken (\(String(format: "%.1f", took)) s)", took < 5)
    let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let blue = NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1)
    for i in 0..<8 { for x in 4..<28 { for y in 4..<28 { small.setColor(blue, atX: i * 32 + x, y: y); small.setColor(blue, atX: i * 32 + x, y: 32 + y) } } }
    let s2 = SpriteSheet(small.representation(using: .png, properties: [:])!)
    // Tooltips van andere apps (Velieko): de overlay laat de muis helemaal door.
    if let screen = NSScreen.screens.first {
        let o = Overlay(screen: screen, level: -1) {}
        let w = o.window
        check("overlay: muis gaat erdoor, nooit key of main, geen cursor rects", w.ignoresMouseEvents && !w.canBecomeKey && !w.canBecomeMain && !w.areCursorRectsEnabled && !w.acceptsMouseMovedEvents && w is PassWindow)
        o.close()
    }
    check("7: rooster wordt nog geraden (\(s2.map { "\($0.columns)x\($0.rows)" } ?? "-"))", s2?.columns == 8 && s2?.rows == 2)
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT"); exit(failures == 0 ? 0 : 1)
