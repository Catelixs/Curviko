import AppKit
import SwiftUI
@MainActor func sheet(_ path: String) {
    let side = 150, kinds = BuddyKind.drawn, cols: [(BuddyMood, Int, Bool)] = [(.walk, 0, false), (.walk, 2, false), (.walk, 5, true), (.sit, 0, false), (.sit, 13, false), (.sleep, 3, false), (.sleep, 8, true)]
    let c = CGContext(data: nil, width: side * cols.count, height: side * kinds.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!
    c.setFillColor(CGColor(gray: 0.93, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 9999, height: 9999)); c.setFillColor(CGColor(gray: 0.15, alpha: 1)); c.fill(CGRect(x: side * 4, y: 0, width: side * 2, height: 9999))
    for (r, k) in kinds.enumerated() { for (i, m) in cols.enumerated() { if let g = BuddyArt(kind: k, mood: m.0, main: k.colors.0, second: k.colors.1).image(pixels: side, frame: m.1, flipped: m.2) { c.draw(g, in: CGRect(x: i * side, y: (kinds.count - 1 - r) * side, width: side, height: side)) } } }
    try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
func rgba(_ i: CGImage) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: i.width * i.height * 4)) }
import UniformTypeIdentifiers
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func until(_ s: Double, _ ok: () -> Bool) -> Bool { let t = CACurrentMediaTime(); while !ok(), CACurrentMediaTime() - t < s { spin(0.01) }; return ok() }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = false
    // Walking
    var m = BuddyModel(near: .zero); m.position = CGPoint(x: -800, y: 0); var n = 0; while m.step(to: .zero, 1 / 60.0), n < 2000 { n += 1 }; let rest = hypot(m.position.x, m.position.y); check("komt aan in \(n / 60) s op \(Int(rest)) pt", n < 400 && rest < 75 && rest > 45 && !m.looksLeft)
    check("kleine beweging: blijft staan", !m.step(to: CGPoint(x: 8, y: 5), 1 / 60.0)); check("grote beweging: loopt", m.step(to: CGPoint(x: -900, y: 0), 1 / 60.0)); for _ in 0..<30 { _ = m.step(to: CGPoint(x: -1500, y: 0), 1 / 60.0) }; check("kijkt naar links", m.looksLeft)
    var slow = BuddyModel(near: .zero), fast = slow; slow.speed = 0.3; fast.speed = 3; for _ in 0..<30 { _ = slow.step(to: CGPoint(x: 2000, y: 0), 1 / 60.0); _ = fast.step(to: CGPoint(x: 2000, y: 0), 1 / 60.0) }; check("snelheid", fast.position.x - 70 > (slow.position.x - 70) * 5); _ = fast.step(to: .zero, 99); check("na slaapstand geen sprong", hypot(fast.position.x, fast.position.y) < 5000 && fast.position.x.isFinite)
    for hz in [30.0, 120] { var q = BuddyModel(near: .zero); q.speed = 3; q.distance = 0; q.size = 28; var turns = 0, k = 0, left = q.looksLeft; while q.step(to: CGPoint(x: 900, y: 400), 1 / hz), k < 3000 { k += 1; if q.looksLeft != left { turns += 1; left = q.looksLeft } }; check("geen getril bij \(Int(hz)) Hz", k < 3000 && turns <= 1) }
    var up = BuddyModel(near: .zero); for _ in 0..<30 { _ = up.step(to: CGPoint(x: 70, y: 3000), 1 / 60.0) }; check("raket kantelt omhoog", up.lean(0.9) > 1 && up.lean(0) == 0)
    // Drawing
    for k in BuddyKind.drawn { var edge = 0, all = Set<[UInt8]>(); for mood in BuddyMood.allCases { for f in 0..<BuddyArt.length(mood).count { let p = rgba(BuddyArt(kind: k, mood: mood, main: k.colors.0, second: k.colors.1).image(pixels: 100, frame: f, flipped: f % 2 == 1)!); all.insert(p); for i in 0..<100 { for o in [i, 9900 + i, i * 100, i * 100 + 99] where p[o * 4 + 3] > 60 { edge += 1 } } } }; check("\(k): \(all.count) beeldjes, rand \(edge)", all.count >= 24 && edge == 0) }
    sheet(out.appendingPathComponent("buddies.png").path)
    // Engine, with a made-up mouse: the real cursor is never touched
    let e = BuddyEngine(); var mouse = CGPoint(x: 300, y: 300); e.cursor = { mouse }; e.start(); var s = BuddySettings(); s.isOn = true; s.sleepAfter = 0.6; check("uit: geen vensters", e.windowCount == 0); e.apply(s); check("verschijnt", e.windowCount == NSScreen.screens.count); check("staat stil zonder rekenwerk", until(3) { !e.isRunning } && e.mood == .sit)
    mouse = CGPoint(x: 900, y: 500); e.refresh(); spin(0.2); check("loopt", e.isRunning && e.mood == .walk); check("komt aan", until(4) { !e.isRunning } && e.mood == .sit && hypot(e.position!.x - 900, e.position!.y - 500) < 80); check("valt in slaap", until(2) { e.mood == .sleep }); e.refresh(); check("slaapt door als je weinig beweegt", e.mood == .sleep); e.jump(); check("wakker van een klik", e.mood == .sit); check("weer in slaap", until(2) { e.mood == .sleep }); mouse = CGPoint(x: 300, y: 500); e.refresh(); check("wakker als je wegloopt", until(1) { e.mood == .walk }); _ = until(4) { !e.isRunning }
    e.isQuiet = { true }; mouse = CGPoint(x: 1000, y: 200); e.refresh(); check("rust in schermvullende app", !e.isRunning); e.isQuiet = { false }; s.kind = .own; e.apply(s); check("eigen zonder plaatje: weg", e.windowCount == 0); var d = CursorDesign.sticker("", .emoji("🦊")); if case .sticker(var q) = d.source { q.hasPointer = false; d.source = .sticker(q) }; let op = OwnBuddy(name: "x", sit: d); s.pals = [op]; s.pal = op.id; e.apply(s); check("eigen emoji", e.windowCount > 0 && BuddyMood.allCases.allSatisfy { BuddyStudio.film(s, $0, left: false)!.frames.count == 24 }); e.apply(nil); check("uit: alles weg", e.windowCount == 0 && !e.isRunning)
    let t = CACurrentMediaTime(); var big = BuddySettings(); big.size = 160; for mood in BuddyMood.allCases { _ = BuddyStudio.film(big, mood, left: false) }; print("    alle beeldjes op 160 pt: \(Int((CACurrentMediaTime() - t) * 1000)) ms")
    // Store
    let store = Store(); store.buddy.isOn = true; check("aan", store.activeBuddy?.kind == .cat); store.mode = .game; check("gamestand met reden", store.activeBuddy == nil && store.buddyReason != nil); store.mode = .normal; store.buddy.kind = .own; check("eigen nog leeg met reden", store.activeBuddy == nil && store.buddyReason != nil)
    let g = store.readFiles([out.appendingPathComponent("buddies.png")], for: nil)[0]; store.keep(OwnBuddy(name: "g", sit: g)); store.sweep(); check("plaatje blijft bewaard", ImageFiles.read(g.files[0]) != nil); store.saveNow(); check("teruggelezen", Store().buddy == store.buddy); check("oude instellingen", (try! AppState.decode(Data(#"{"prefs":{"saveEnergy":true}}"#.utf8))).buddy == BuddySettings())
    let files = try! FileManager.default.contentsOfDirectory(atPath: "Sources/Curviko").map { try! String(contentsOfFile: "Sources/Curviko/" + $0, encoding: .utf8) }.joined(), rx = try! NSRegularExpression(pattern: #"(?<![A-Za-z])L\("([^"\\]+)"\)"#)
    let missing = Set(rx.matches(in: files, range: NSRange(files.startIndex..., in: files)).map { String(files[Range($0.range(at: 1), in: files)!]) }).filter { Language.table[$0] == nil && !["Nederlands", "Emoji", "Trail", "Cursor", "Ring", "…"].contains($0) }; check("alles vertaald \(missing)", missing.isEmpty); check("geen dubbele toetsen", Set(ShortcutAction.allCases.map(\.standard)).count == ShortcutAction.allCases.count)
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
    store.prefs.language = .english; store.buddy.kind = .cat; shot(ContentView(store: store, page: .buddies), 900, 900, "buddy.png"); store.buddy.kind = .own; shot(ContentView(store: store, page: .buddies), 780, 760, "buddy-eigen.png", dark: true)
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
