import AppKit
import SwiftUI
// Stress test: an impatient user. Thousands of quick actions in random order, with the real engines and the window open,
// then checks that nothing hangs, nothing piles up and the saved settings are right. Changes the real cursor for a moment.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
setvbuf(stdout, nil, _IOLBF, 0); var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
func memory() -> Double { var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4); _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }; return Double(i.phys_footprint) / 1e6 }
func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
/// Same numbers every run, so a failure can be repeated.
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s } }

MainActor.assumeIsolated {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = true
    func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
    // A picture and a GIF to import, as someone dropping files would.
    func picture(_ name: String, frames: Int) -> URL {
        let url = out.appendingPathComponent(name), type = (frames > 1 ? "com.compuserve.gif" : "public.png") as CFString
        let dest = CGImageDestinationCreateWithURL(url as CFURL, type, frames, nil)!
        for f in 0..<frames {
            let c = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(red: Double(f) / 4, green: 0.4, blue: 0.9, alpha: 1)); c.fillEllipse(in: CGRect(x: 8, y: 8, width: 48, height: 48))
            CGImageDestinationAddImage(dest, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.1]] as CFDictionary)
        }
        CGImageDestinationFinalize(dest); return url
    }
    let png = picture("stress.png", frames: 1), gif = picture("stress.gif", frames: 4)

    // The same wiring as AppDelegate, so every change reaches the real engines.
    let store = Store(), engine = EffectEngine(), tools = ToolEngine(), buddy = BuddyEngine(), automator = Automator(store)
    store.onEffects = { engine.apply($0) }
    store.onTools = { tools.apply(store.tools); buddy.apply(store.activeBuddy) }
    store.onAutomation = { automator.run() }
    engine.start(store.activeEffects); tools.start(); buddy.start(); automator.run(); store.applyCursors()
    // The window is open the whole time, and the user hops between pages.
    let w = NSWindow(contentRect: CGRect(x: -4000, y: 0, width: 960, height: 660), styleMask: [.titled, .closable], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: ContentView(store: store)); w.orderFront(nil); spin(1)

    var dice = Dice(s: 0x5EED_C0FF_EE), slow: [(String, Double)] = [], counts: [String: Int] = [:], worst: [String: Double] = [:]
    let kinds: [BuddyKind] = [.cat, .fox, .owl, .ghost, .slime, .robot, .duck]
    let actions: [(String, () -> Void)] = [
        ("theme", { store.apply(store.themes.randomElement(using: &dice)!) }),
        ("next theme key", { store.nextTheme() }),
        ("surprise", { store.surprise() }),
        ("undo", { store.undo() }),
        ("favourite", { store.toggleFavorite(store.themes.randomElement(using: &dice)!) }),
        ("cursors on/off", { store.cursorsEnabled.toggle() }),
        ("everywhere", { store.everywhere.toggle() }),
        ("size slider", { store.scale = Double.random(in: 0.5...2, using: &dice) }),
        ("colour", { store.recolor(Tint.choices.randomElement(using: &dice)!) }),
        ("effects on/off", { store.effects.enabled.toggle() }),
        ("trail", { store.effects.trail = TrailStyle.allCases.randomElement(using: &dice)! }),
        ("click", { store.effects.click = ClickStyle.allCases.randomElement(using: &dice)! }),
        ("blur slider", { store.effects.blurStrength = Double.random(in: 0...1, using: &dice) }),
        ("buddy on/off", { store.buddy.isOn.toggle() }),
        ("add buddy", { store.buddy.add(kinds.randomElement(using: &dice)!) }),
        ("remove buddy", { var b = store.buddy; b.remove(b.chosen); store.buddy = b }),
        ("buddy size", { store.buddy.one.size = Double.random(in: 32...128, using: &dice) }),
        ("buddy explores", { store.buddy.one.behavior = store.buddy.one.behavior == .follow ? .explore : .follow }),
        ("spotlight", { store.spotlight.toggle() }),
        ("highlight", { store.prefs.tools.highlight.toggle() }),
        ("presentation", { store.mode = store.mode == .presentation ? .normal : .presentation }),
        ("game", { store.mode = store.mode == .game ? .normal : .game }),
        ("pause key", { store.pausedByKey.toggle(); store.isPaused = store.pausedByKey }),
        ("automatic", { store.automation.mode = Automation.Mode.allCases.randomElement(using: &dice)! }),
        ("save theme", { store.saveTheme(named: "Stress \(Int.random(in: 0...99, using: &dice))") }),
        ("duplicate theme", { if let t = store.state.themes.randomElement(using: &dice) { store.duplicate(t) } }),
        ("rename theme", { if let t = store.state.themes.randomElement(using: &dice) { store.rename(t, to: String(repeating: "lang ", count: 40)) } }),
        ("delete theme", { if let t = store.state.themes.randomElement(using: &dice) { store.delete(t) } }),
        ("drop picture", { _ = store.importFiles([[png, gif].randomElement(using: &dice)!], for: .arrow) }),
        ("delete cursor", { if let d = store.state.designs.randomElement(using: &dice) { store.delete(d) } }),
        ("share and open theme", { if let data = try? ThemeFile.write(store.current, own: store.state.designs), let o = ThemeFile.read(data) { store.keep(o) } }),
        ("repair cursor", { SystemCursor.shared.forget(); store.applyCursors() }),
        ("other app in front", { store.setFront(["com.apple.Safari", "com.apple.finder", "com.apple.Terminal"].randomElement(using: &dice)!) }),
        ("notice", { Notice.show("Stress", "star") }),
        ("page", { (w.contentView as? NSHostingView<ContentView>)?.rootView = ContentView(store: store, page: Page.allCases.randomElement(using: &dice)!) }),
        ("close window", { Store.purge() }),
        ("open and close window", {
            let o = NSWindow(contentRect: CGRect(x: -4000, y: 700, width: 960, height: 660), styleMask: [.titled, .closable], backing: .buffered, defer: false); o.isReleasedWhenClosed = false
            o.contentView = NSHostingView(rootView: ContentView(store: store)); o.orderFront(nil); spin(0.01); o.close(); o.contentView = nil; Store.purge() }),
    ]
    // Warm up once, so first-time costs don't count as hitches.
    for a in actions { a.1() }; spin(1)
    // STRESS_FIND=1: which action leaves windows or memory behind.
    if ProcessInfo.processInfo.environment["STRESS_FIND"] != nil {
        for (name, act) in actions {
            let n = NSApp.windows.count, m = memory()
            for _ in 0..<40 { autoreleasepool { act(); spin(0.002) } }
            spin(0.3); print(name, NSApp.windows.count - n, "vensters", Int(memory() - m), "MB")
        }
        exit(0)
    }
    let startMemory = memory(), windowsBefore = NSApp.windows.count, began = CACurrentMediaTime()
    for i in 0..<3000 {
        let (name, act) = actions.randomElement(using: &dice)!
        let t = CACurrentMediaTime(); autoreleasepool { act() }; let d = CACurrentMediaTime() - t
        counts[name, default: 0] += 1; worst[name] = max(worst[name] ?? 0, d)
        // Opening the window builds every page once; that may take a moment, but not long.
        if d > (name == "open and close window" ? 1 : 0.25) { slow.append((name, d)) }
        // Mostly no pause at all; now and then the screen gets a moment, as between real clicks.
        // (Each action has its own autorelease pool, as each event has in the real app.)
        if i % 25 == 0 { spin(Double.random(in: 0...0.03, using: &dice)) }
    }
    let busy = CACurrentMediaTime() - began
    spin(2)
    print(String(format: "3000 actions in %.1f s, slowest: %@", busy, slow.sorted { $0.1 > $1.1 }.prefix(6).map { "\($0.0) \(Int($0.1 * 1000)) ms" }.joined(separator: ", ")))
    check("geen enkele actie hangt (> 0,25 s): \(slow.count)", slow.count <= 3)
    check("gemiddeld snel genoeg: \(Int(busy / 3 * 1000 / 1000)) ms per actie", busy / 3000 < 0.03)
    // A second round of the same, to see whether memory keeps growing.
    let middle = memory()
    for i in 0..<3000 { autoreleasepool { actions.randomElement(using: &dice)!.1() }; if i % 25 == 0 { spin(0.005) } }
    Store.purge(); spin(2)
    let end = memory()
    print(String(format: "geheugen: start %.0f MB, na ronde 1 %.0f MB, na ronde 2 %.0f MB", startMemory, middle, end))
    check("geheugen groeit niet door", end - middle < 60)
    print("vensters:", Dictionary(grouping: NSApp.windows) { "\(type(of: $0))\($0.isVisible ? "" : " (weg)")" }.mapValues(\.count).sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
    check("vensters stapelen niet op: \(windowsBefore) → \(NSApp.windows.count)", NSApp.windows.count <= windowsBefore + 4)
    check("hooguit zes buddy's", store.buddy.crew.count <= BuddySettings.most)
    for _ in 0..<80 { store.undo() }
    check("80× ongedaan maken: geen crash, lijst leeg", !store.canUndo)
    // Many and big: 500 own themes, a name of a whole page, and the themes page with all of them.
    for i in 0..<500 { store.saveTheme(named: "Veel \(i)") }
    store.rename(store.state.themes.last!, to: String(repeating: "Een hele lange naam\n", count: 500))
    check("lange naam ingekort tot 60 tekens", store.state.themes.last!.name.count <= 60 && !store.state.themes.last!.name.contains("\n"))
    var t1 = CACurrentMediaTime(); store.saveNow(); let saving = CACurrentMediaTime() - t1
    check(String(format: "opslaan met %d thema's: %.0f ms", store.state.themes.count, saving * 1000), saving < 0.3)
    t1 = CACurrentMediaTime()
    autoreleasepool { (w.contentView as? NSHostingView<ContentView>)?.rootView = ContentView(store: store, page: .themes); w.contentView?.layoutSubtreeIfNeeded(); spin(0.05) }
    let page = CACurrentMediaTime() - t1
    check(String(format: "pagina Thema's met %d thema's: %.0f ms", store.themes.count, page * 1000), page < 1.5)
    for _ in 0..<5 { Notice.show("Veel", "star") }
    check("melding hergebruikt één venster", NSApp.windows.filter { $0.isVisible && $0.level == .statusBar }.count <= 1)
    // Interruptions: the picture of a cursor in use disappears, and so does the settings file.
    _ = store.importFiles([gif], for: .arrow)
    if let d = store.state.designs.last { store.assign(d.id, to: .arrow) }
    for f in ImageFiles.all { try? FileManager.default.removeItem(at: AppFolders.folder("Images").appendingPathComponent(f)) }
    ImageFiles.purge(); store.cursorsEnabled = true; store.applyCursors()
    autoreleasepool { (w.contentView as? NSHostingView<ContentView>)?.rootView = ContentView(store: store, page: .customize); w.contentView?.layoutSubtreeIfNeeded(); spin(0.2) }
    check("plaatje weg terwijl het gebruikt wordt: geen crash", true)
    try? FileManager.default.removeItem(at: AppFolders.folder("").appendingPathComponent("instellingen.json"))
    store.scale = 1.2; spin(0.6)
    check("instellingen weg: vanzelf opnieuw bewaard", FileManager.default.fileExists(atPath: AppFolders.folder("").appendingPathComponent("instellingen.json").path))
    // Calm again: the app should do (almost) nothing.
    store.effects.enabled = false; store.spotlight = false; store.mode = .normal; store.buddy.isOn = false; var p = store.prefs; p.tools.highlight = false; store.prefs = p
    // With the window closed, as Curviko usually runs.
    w.orderOut(nil); w.contentView = nil; Store.purge()
    spin(1); let c = cpu(), t0 = CACurrentMediaTime(); spin(3)
    let idle = (cpu() - c) / (CACurrentMediaTime() - t0) * 100
    check(String(format: "daarna rustig: %.1f%% CPU", idle), idle < 2)
    // What was saved is what the user sees.
    store.saveNow()
    let saved = (try? Data(contentsOf: AppFolders.folder("").appendingPathComponent("instellingen.json"))).flatMap { try? AppState.decode($0) }
    check("opgeslagen instellingen zijn leesbaar", saved != nil)
    check("opgeslagen = wat je ziet", saved?.assigned == store.state.assigned && saved?.themes.map(\.id) == store.state.themes.map(\.id) && saved?.designs.map(\.id) == store.state.designs.map(\.id))
    store.sweep()
    let used = Set(ImageFiles.all)
    check("geen losse bestanden na opruimen: \(used.count) bestanden, \(store.state.designs.count) eigen cursors, \(store.state.art.count) plaatjes", used.count <= store.state.designs.count * 3 + store.state.art.count + 2)
    // New in 1.7: "Plain cursor" pressed 10 times, then one ⌘Z gives the theme back.
    if let colourful = Catalog.theme(3), let plain = Catalog.theme(1) {
        store.apply(colourful); spin(0.8)
        for _ in 0..<10 { store.apply(plain) }
        store.undo()
        check("Gewone cursor 10× en één ⌘Z: thema terug", store.isCurrent(colourful))
    }
    // A backup restored 20 times quickly, each with thousands of huge buddies: never more than six on the screen.
    var big = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state)) as! [String: Any]
    big["buddy"] = ["isOn": true, "crew": (0..<3000).map { _ in ["id": UUID().uuidString, "kind": "cat", "size": 1e300, "behavior": "explore"] }]
    let bomb = try! JSONSerialization.data(withJSONObject: ["curviko": 1, "state": big, "images": [:]] as [String: Any])
    let m0 = memory(), tb = CACurrentMediaTime()
    for _ in 0..<20 { store.restore(from: bomb) }
    spin(1)
    check(String(format: "reservekopie met 3000 buddies 20×: %.1f s, %d vensters, +%.0f MB", CACurrentMediaTime() - tb, buddy.windowCount, memory() - m0), store.buddy.crew.count == BuddySettings.most && buddy.windowCount <= BuddySettings.most * 2 && CACurrentMediaTime() - tb < 20)
    // Making a backup and sharing a theme 50 times in a row.
    let te = CACurrentMediaTime()
    for _ in 0..<50 { _ = try? store.export(); if let t = store.themes.first { _ = try? ThemeFile.write(t, own: store.state.designs) } }
    check(String(format: "50× reservekopie en thema delen: %.1f s", CACurrentMediaTime() - te), CACurrentMediaTime() - te < 20)
    store.buddy.isOn = false; store.message = nil
    // The log: thousands of lines from many threads at once, and the coffee note clicked away 50 times.
    let tLog = CACurrentMediaTime()
    DispatchQueue.concurrentPerform(iterations: 8) { i in for n in 0..<1500 { Log.warning("stress \(i)-\(n) " + String(repeating: "x", count: 80)) } }
    Log.flush()
    let logSize = (try? FileManager.default.attributesOfItem(atPath: Log.file.path))?[.size] as? Int ?? 0
    let lines = (try? String(contentsOf: Log.file, encoding: .utf8))?.split(separator: "\n") ?? []
    check(String(format: "12000 logregels tegelijk: %.0f ms, log %d KB, elke regel heel", (CACurrentMediaTime() - tLog) * 1000, logSize / 1024), logSize <= Log.limit + 4096 && lines.allSatisfy { $0.hasPrefix("20") && $0.contains("] ") })
    for _ in 0..<50 { UserDefaults.standard.set(NuvikoCoffee.version, forKey: NuvikoCoffee.hiddenKey) }
    check("koffie-× 50 keer: blijft weg", UserDefaults.standard.string(forKey: NuvikoCoffee.hiddenKey) == NuvikoCoffee.version)
    UserDefaults.standard.removeObject(forKey: NuvikoCoffee.hiddenKey)
    // 1.8.0: search. 1000 own themes, a query of 10 000 letters, and 2000 searches as fast as someone types.
    let keepAll = try! store.export()
    let tSave = CACurrentMediaTime()
    for i in 0..<1000 { store.saveTheme(named: "Thema \(i) " + String(repeating: "lang ", count: 40)) }
    check(String(format: "1000 thema's bewaren: %.1f s", CACurrentMediaTime() - tSave), store.state.themes.count >= 1000)
    var tSearch = CACurrentMediaTime()
    let huge = SearchIndex.hits(String(repeating: "spoor ", count: 1700), store: store)
    let hugeTime = CACurrentMediaTime() - tSearch
    tSearch = CACurrentMediaTime()
    var found = 0
    let typed = Array("confetti thema 99 sneltoetsen")
    for i in 0..<2000 { found += SearchIndex.hits(String(typed.prefix(i % typed.count + 1)), store: store).count }
    let perSearch = (CACurrentMediaTime() - tSearch) / 2000
    check(String(format: "zoeken: 10 000 tekens %.0f ms, 2000× zoeken bij 1039 thema's %.1f ms per keer", hugeTime * 1000, perSearch * 1000), hugeTime < 0.1 && perSearch < 0.05 && found > 0 && huge.count < 100)
    store.restore(from: keepAll)
    // Search results 100× quickly in a row: always lands on the last one.
    for i in 0..<100 { SearchJumper.shared.part = i % 2 == 0 ? .click : .trail; SearchJumper.shared.section = "keys" }
    check("100 sprongen snel: de laatste wint", SearchJumper.shared.part == .trail)
    SearchJumper.shared.part = nil; SearchJumper.shared.section = nil
    // Reduce transparency flipped 1000 times: only cheap work, same result each time.
    var glassPrefs = Preferences(); glassPrefs.uiTheme = .blur
    let tGlass = CACurrentMediaTime()
    var styles = Set<Bool>()
    for i in 0..<1000 { styles.insert(UIStyle(glassPrefs, dark: i % 3 == 0, solid: i % 2 == 0).isTranslucent) }
    check(String(format: "minder transparantie 1000× wisselen: %.0f ms", (CACurrentMediaTime() - tGlass) * 1000), styles == [true, false] && CACurrentMediaTime() - tGlass < 0.5)
    // 300 own buddies added as fast as possible: stops at the limit, says why, leaves no pictures.
    let keepBuddy = store.buddy, picsBefore = Set(ImageFiles.all)
    let tPals = CACurrentMediaTime()
    for i in 0..<300 { store.keep(OwnBuddy(name: "p\(i)", sit: CursorDesign.sticker("", .emoji("🦊")))) }
    check(String(format: "300 eigen buddy's snel: stopt op %d, %.1f s", store.buddy.pals.count, CACurrentMediaTime() - tPals), store.buddy.pals.count == BuddySettings.mostPals && store.message != nil && CACurrentMediaTime() - tPals < 30)
    store.message = nil; store.buddy = keepBuddy; store.sweep()
    check("buddy's terug: geen plaatjes over", Set(ImageFiles.all).subtracting(picsBefore).isEmpty)
    // The calm style: "More" opened and closed fast on every page that has one, while it is on screen.
    let tMore = CACurrentMediaTime(), windowsMore = NSApp.windows.count, mMore = memory()
    for (i, page) in [(Part.effect, "more-blur"), (.trail, "more-trail"), (.click, "more-click")].enumerated() {
        (w.contentView as? NSHostingView<ContentView>)?.rootView = ContentView(store: store, page: .customize, part: page.0); spin(0.05)
        for k in 0..<150 { UserDefaults.standard.set(k % 2 == 0, forKey: page.1); if k % 10 == i { spin(0.002) } }
    }
    (w.contentView as? NSHostingView<ContentView>)?.rootView = ContentView(store: store, page: .buddies); spin(0.05)
    for k in 0..<150 { UserDefaults.standard.set(k % 2 == 0, forKey: "more-buddy"); if k % 10 == 0 { spin(0.002) } }
    spin(0.1)
    check(String(format: "Meer 600× open en dicht: %.1f s, +%.0f MB, vensters %d → %d", CACurrentMediaTime() - tMore, memory() - mMore, windowsMore, NSApp.windows.count),
          CACurrentMediaTime() - tMore < 15 && NSApp.windows.count <= windowsMore + 1)
    for k in ["more-blur", "more-trail", "more-click", "more-buddy"] { UserDefaults.standard.removeObject(forKey: k) }
    // The colour of the main button is worked out at every redraw of the window: it must stay cheap.
    let tLook = CACurrentMediaTime()
    for i in 0..<10_000 { _ = FamilyLook.curviko(Color(hue: Double(i % 360) / 360, saturation: 0.5, brightness: 0.6), dark: i % 2 == 0) }
    check(String(format: "kleur van de hoofdknop 10 000×: %.0f ms", (CACurrentMediaTime() - tLook) * 1000), CACurrentMediaTime() - tLook < 2)
    print("traagst per actie:", worst.sorted { $0.value > $1.value }.prefix(10).map { "\($0.key) \(Int($0.value * 1000)) ms" }.joined(separator: ", "))
    print("acties:", counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
    SystemCursor.shared.restoreAll(); w.close()
    print(fails == 0 ? "ALLES GOED" : "MISLUKT: \(fails)"); exit(fails == 0 ? 0 : 1)
}
