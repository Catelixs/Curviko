import AppKit
import SwiftUI
import UniformTypeIdentifiers
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
func canvas(_ w: Int, _ h: Int, _ g: Double = 0.9) -> CGContext { let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.setFillColor(CGColor(gray: g, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); return c }
func png(_ i: CGImage) -> Data { NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])! }
func save(_ c: CGContext, _ n: String) { try! png(c.makeImage()!).write(to: out.appendingPathComponent(n)) }
func rgba(_ i: CGImage) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: i.width * i.height * 4)) }
func mirrored(_ p: [UInt8], _ n: Int) -> [UInt8] { var q = p; for y in 0..<n { for x in 0..<n { for k in 0..<4 { q[(y*n+x)*4+k] = p[(y*n+n-1-x)*4+k] } } }; return q }
@MainActor func run() {
    _ = NSApplication.shared; Language.isEnglish = false
    // Pictures to look at
    let pats = ShapePattern.allCases, c = canvas(8 * 100, pats.count * 100)
    for (r, p) in pats.enumerated() { let col: (UInt32, UInt32) = p == .flames ? (0xFFD60A, 0xFF453A) : p == .waves ? (0x2FD9FF, 0x1467E8) : p == .code ? (0x36FF7A, 0x0FBF4F) : p == .aurora ? (0x2AF5A0, 0x8B5CFF) : p == .snow ? (0x8FD0FF, 0x2F86F0) : (0xFF6F8A, 0x7C2BFF)
        let d = CursorDesign.shape("", r % 2 == 0 ? .arrow : .sharp, col.0, col.1, outline: r % 2 == 0 ? 0xFFFFFF : 0x101018, pattern: p); for f in 0..<8 { c.draw(CursorRenderer.image(for: d, pixels: 100, frame: f * 3)!, in: CGRect(x: f * 100, y: (pats.count - 1 - r) * 100, width: 100, height: 100)) } }
    save(c, "patronen.png")
    let pix = Catalog.designs.filter { Catalog.isLoose($0) && $0.isPixels }, pc = canvas(8 * 120, (pix.count + 7) / 8 * 120)
    for (i, d) in pix.enumerated() { let x = i % 8 * 120, y = ((pix.count - 1) / 8 - i / 8) * 120; pc.draw(CursorRenderer.image(for: d, pixels: 96)!, in: CGRect(x: x + 12, y: y + 12, width: 96, height: 96)); pc.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); pc.fillEllipse(in: CGRect(x: Double(x + 12) + d.hotspot.x * 96 - 2, y: Double(y + 108) - d.hotspot.y * 96 - 2, width: 4, height: 4)) }
    save(pc, "pixels.png")
    let sp = BuddyKind.sprites, bc = canvas(9 * 130, sp.count * 130, 0.75)
    for (r, k) in sp.enumerated() { var s = BuddySettings(); s.kind = k; let y = (sp.count - 1 - r) * 130; for (i, (m, f, l)) in [(BuddyMood.walk, 0, false), (.walk, 2, false), (.walk, 3, true), (.sit, 0, false), (.sit, 2, false), (.sleep, 2, false), (.sleep, 6, true)].enumerated() { let film = BuddyStudio.film(s, m, left: l)!; bc.draw(film.frames[f % film.frames.count], in: CGRect(x: i * 130, y: y, width: 128, height: 128)) }; s.hue = 120; bc.draw(BuddyStudio.film(s, .sit, left: false)!.frames[0], in: CGRect(x: 7 * 130, y: y, width: 128, height: 128)); s.hue = -90; bc.draw(BuddyStudio.film(s, .sit, left: false)!.frames[0], in: CGRect(x: 8 * 130, y: y, width: 128, height: 128)) }
    save(bc, "dieren.png")
    // Patterns
    for p in pats { let d = CursorDesign.shape("", .sharp, 0x3060FF, 0xFF40A0, pattern: p), t = CACurrentMediaTime(), fr = (0..<24).map { rgba(CursorRenderer.image(for: d, pixels: 64, frame: $0)!) }, ms = (CACurrentMediaTime() - t) * 1000; func gap(_ a: [UInt8], _ b: [UInt8]) -> Double { zip(a, b).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(a.count) }
        let g = (0..<23).map { gap(fr[$0], fr[$0 + 1]) }, end = gap(fr[23], fr[0]); check("\(p): \(String(format: "%.0f ms, stap %.1f, sluit %.1f, %.0f per s", ms, g.max()!, end, 24 / p.length))", end <= g.max()! * 1.25 + 0.4 && Set(fr).count >= (p == .shine ? 10 : 15)) }
    check("snelle patronen minstens 15 beeldjes per seconde", [ShapePattern.rainbow, .stripes, .flames, .waves, .shine, .code].allSatisfy { 1 / $0.frameDuration >= 15 })
    let moving = Catalog.themes.filter { t in t.cursors["arrow"].flatMap { id in Catalog.designs.first { $0.id == id } }.map { CursorRenderer.animation(of: $0) != nil } ?? false }; check("\(moving.count) van \(Catalog.themes.count) thema's bewegen; Regenboog ook", moving.contains { $0.name == "Regenboog" } && moving.count >= 24)
    // Pixel cursors
    check("\(pix.count) pixelcursors met een eigen naam", pix.count == 24 && Set(pix.map(\.name)).count == 24); check("geen twee dezelfde", Set(pix.map { rgba(CursorRenderer.image(for: $0, pixels: 64)!) }).count == 24)
    for d in pix where d.hotspot.x < 0.3 { let t = CursorRenderer.tip(of: d)!; if hypot(t.x - d.hotspot.x, t.y - d.hotspot.y) > 0.09 { check("klikpunt \(d.name) \(t) \(d.hotspot)", false) } }
    check("pixelcursor opent in de tekenstudio", pix.allSatisfy { PixelArt.sizes.contains(PixelFrames($0.source)!.side) })
    // Animals
    for k in sp { var s = BuddySettings(); s.kind = k; s.size = 50; var edge = 0; for m in BuddyMood.allCases { let a = BuddyStudio.film(s, m, left: false)!, b = BuddyStudio.film(s, m, left: true)!; if a.frames.count != b.frames.count || a.frames.count > 24 || a.frames.count < 2 { check("\(k) \(m) \(a.frames.count)", false) }; if m != .sleep, rgba(b.frames[1]) != mirrored(rgba(a.frames[1]), 100) { edge += 1 } }; if edge > 0 { check("\(k) spiegelt", false) } }
    check("\(sp.count) pixelbuddy's", sp.count == 26 && sp.allSatisfy { Language.table[$0.title] != nil }); var h = BuddySettings(); h.kind = .fox; let plain = BuddyStudio.film(h, .sit, left: false)!; h.hue = 120; check("kleur draaien", rgba(plain.frames[0]) != rgba(BuddyStudio.film(h, .sit, left: false)!.frames[0])); check("rond is rond", abs(RGBA(0xC04010).turned(360).r - RGBA(0xC04010).r) < 0.01)
    // Old setting with one own picture
    let emo = CursorDesign.sticker("", .emoji("🐢")), old = try! JSONSerialization.data(withJSONObject: ["prefs": ["saveEnergy": true], "buddy": ["isOn": true, "kind": "own", "own": JSONSerialization.jsonObject(with: JSONEncoder().encode(emo))]]); let up = try! AppState.decode(old).buddy; check("oude eigen buddy blijft", up.friend?.sit == emo && up.isComplete && up.friend?.facing == OwnBuddy.Facing.none); let again = try! AppState.decode(JSONEncoder().encode(AppState.decode(old))).buddy; check("maar één keer omgezet", again.pals.count == 1)
    // Own buddies
    let store = Store(); store.prefs.language = .dutch
    var mine = OwnBuddy(name: " Schildpad ", sit: OwnBuddy.picture(emo), facing: .left); store.keep(mine); check("bewaard en gekozen", store.activeBuddy?.friend?.name == "Schildpad")
    func film(_ b: OwnBuddy, _ m: BuddyMood, _ l: Bool) -> BuddyFilm { BuddyStudio.film(b, m, left: l, pixels: 64)! }
    check("emoji kijkt links en draait om", mirrored(rgba(film(mine, .walk, true).frames[0]), 64) == rgba(film(mine, .walk, false).frames[0])); mine.facing = .none; check("niet draaien", rgba(film(mine, .walk, true).frames[3]) == rgba(film(mine, .walk, false).frames[3]))
    var art = PixelArt(side: 16); for i in 0..<10 { art[i, 12] = RGBA(0xFF0000) }; mine.sleep = OwnBuddy.picture(PixelFrames([art])); store.keep(mine); check("aanpassen maakt geen tweede", store.buddy.pals.count == 1 && store.buddy.friend?.sleep != nil); for m in BuddyMood.allCases { check("\(m): beweegt", film(mine, m, false).frames.count > 1) }
    store.duplicate(mine); check("dupliceren", store.buddy.pals.count == 2 && store.buddy.friend!.name.hasSuffix("kopie")); store.delete(store.buddy.friend!); store.delete(store.buddy.pals[0]); check("weg: terug naar de kat", store.buddy.pals.isEmpty && store.buddy.kind == .cat)
    // Sheets
    // Sheets made from our own sprites, in the layouts found on the internet.
    let P = out.path + "/"
    func sheet(_ name: String, _ kind: BuddyKind, cell: Int, _ rows: [(BuddyMood, Int)], columns: Int) {
        let c = CGContext(data: nil, width: cell * columns, height: cell * rows.count, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.interpolationQuality = .none
        for (r, row) in rows.enumerated() { let f = BuddyStudio.sprite(kind, row.0)!.frames; for q in 0..<row.1 { let n = f[q % f.count].side, side = min(n, cell - 2); c.draw(f[q % f.count].image!, in: CGRect(x: q * cell + (cell - side) / 2, y: (rows.count - 1 - r) * cell + 1, width: side, height: side)) } }
        try! png(c.makeImage()!).write(to: URL(fileURLWithPath: P + name))
    }
    sheet("Fox_Walk.png", .fox, cell: 64, [(.walk, 8)], columns: 8); sheet("Rabbit_Hop.png", .rabbit, cell: 64, [(.walk, 10)], columns: 10); sheet("Deer_Idle.png", .deer, cell: 72, [(.sit, 10)], columns: 10); sheet("Cat-5-Run.png", .kitten, cell: 50, [(.walk, 8)], columns: 8)
    sheet("duck-Sheet.png", .duck, cell: 32, [(.sit, 24), (.walk, 10), (.walk, 24), (.sit, 24), (.sleep, 4)], columns: 24)
    for (f, w) in [("Fox_Walk.png", (8, 1)), ("Rabbit_Hop.png", (10, 1)), ("Deer_Idle.png", (10, 1)), ("Cat-5-Run.png", (8, 1)), ("duck-Sheet.png", (24, 5))] { let s = SpriteSheet(try! Data(contentsOf: URL(fileURLWithPath: P + f)))!; if w.0 == 0 { print("    vossenblad: \(s.image.width)x\(s.image.height) → \(s.columns)x\(s.rows)") } else { check("raster \((f as NSString).lastPathComponent): \(s.columns)x\(s.rows)", s.columns == w.0 && s.rows == w.1) } }
    switch store.openBuddy(URL(fileURLWithPath: P + "duck-Sheet.png")) { case .cut(let s, let n, _): let b = s.buddy(n, sit: 0, walk: 1, sleep: 4, facing: .right)!; check("spritesheet wordt buddy", PixelFrames(b.sit.source)!.frames.count == 24 && PixelFrames(b.walk!.source)!.frames.count == 10 && PixelFrames(b.walk!.source)!.side < 32); store.keep(b); default: check("blad herkend", false) }
    // A made-up sheet in the layout of the well-known cat
    let o = CGContext(data: nil, width: 256, height: 128, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; for r in 0..<4 { for q in 0..<8 { o.setFillColor(CGColor(srgbRed: Double(q) / 8, green: Double(r) / 4, blue: 0.5, alpha: 1)); o.fill(CGRect(x: q * 32 + 6, y: (3 - r) * 32 + 2, width: 20, height: 20)) } }
    let on = out.appendingPathComponent("oneko-vorm.png"); try! png(o.makeImage()!).write(to: on); if case .make(let b) = store.openBuddy(on) { let w = PixelFrames(b.walk!.source)!, s = PixelFrames(b.sit.source)!; let q = s.frames[0][10, 10]!; check("oneko-indeling vanzelf", w.frames.count == 2 && s.frames.count == 1 && abs(q.r - 3.0 / 8) < 0.02 && abs(q.g - 0.75) < 0.02 && PixelFrames(b.sleep!.source)!.frames.count == 2) } else { check("oneko-indeling vanzelf", false) }
    if case .make(let b) = store.openBuddy(out.appendingPathComponent("pixels.png")) { check("gewone foto is één plaatje", b.sit.files.count == 1); store.keep(b)
        // Sharing
        let file = out.appendingPathComponent("test.curvikobuddy"); try! BuddyFile.write(store.buddy.friend!).write(to: file); let n = store.buddy.pals.count, was = store.buddy.friend!; guard case .done = store.openBuddy(file) else { check("delen", false); return }; let new = store.buddy.friend!; check("delen: nieuw exemplaar met eigen plaatje", store.buddy.pals.count == n + 1 && new.id != was.id && new.files != was.files && ImageFiles.read(new.files[0]) == ImageFiles.read(was.files[0])); store.delete(was); check("plaatje van de ander blijft", ImageFiles.read(new.files[0]) != nil && ImageFiles.read(was.files[0]) == nil)
        let bak = try! store.export(); store.reset(); check("leeg", store.buddy.pals.isEmpty); store.restore(from: bak); check("reservekopie met buddy's", store.buddy.friend?.files.allSatisfy { ImageFiles.read($0) != nil } == true)
        // Hostile files
        var j = try! JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]; let k = (j["images"] as! [String: String]).keys.first!, raw = String(data: try! Data(contentsOf: file), encoding: .utf8)!; let evil = raw.replacingOccurrences(of: k, with: "..\\/..\\/kwaad.png"); let e = BuddyFile.read(Data(evil.utf8)); check("vreemde bestandsnaam wordt vervangen", e.map { !$0.files[0].contains("/") } ?? true); check("niets buiten de map", !FileManager.default.fileExists(atPath: out.appendingPathComponent("kwaad.png").path) && !FileManager.default.fileExists(atPath: out.appendingPathComponent("data/kwaad.png").path))
        j["images"] = [k: Data("geen plaatje".utf8).base64EncodedString()]; check("geen plaatje: geweigerd", BuddyFile.read(try! JSONSerialization.data(withJSONObject: j)) == nil); check("rommel: geweigerd", BuddyFile.read(Data("hallo".utf8)) == nil) } else { check("gewone foto is één plaatje", false) }
    check("film zonder beeldjes: geweigerd", (try? JSONDecoder().decode(PixelFrames.self, from: Data(#"{"frames":[],"perSecond":8}"#.utf8))) == nil)
    for k in sp { let b = store.ownCopy(of: k)!; let f = PixelFrames(b.sit.source)!.editable; if !PixelArt.sizes.contains(f.side) || f.frames[0].isEmpty { check("hertekenen \(k)", false) } }; check("elk dier is te hertekenen", true)
    let big = canvas(2000, 1500, 0.3); let bf = out.appendingPathComponent("groot.png"); try! png(big.makeImage()!).write(to: bf); let t0 = CACurrentMediaTime(); if case .make = store.openBuddy(bf) { check("grote foto: \(Int((CACurrentMediaTime() - t0) * 1000)) ms", true) } else { check("grote foto", false) }
    store.sweep()
    // Memory and time of everything on the pages
    let t = CACurrentMediaTime(); var bytes = 0; for k in BuddyKind.allCases where k != .own { var s = BuddySettings(); s.kind = k; s.size = 56; bytes += BuddyStudio.face(s)!.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height } }; print("    buddypagina: \(Int((CACurrentMediaTime() - t) * 1000)) ms, \(bytes / 1_048_576) MB"); let t1 = CACurrentMediaTime(); bytes = 0; for d in Catalog.designs where d.role == .arrow { bytes += CursorFace(d)!.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height } }; print("    cursorpagina: \(Int((CACurrentMediaTime() - t1) * 1000)) ms, \(bytes / 1_048_576) MB")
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
    store.buddy.kind = .fox; shot(ContentView(store: store, page: .buddies), 900, 1000, "ui-buddy.png")
    store.prefs.language = .english; shot(ContentView(store: store, page: .buddies), 780, 1000, "ui-buddy-en.png", dark: true); store.prefs.language = .dutch
    shot(BuddyMaker(store: store, buddy: store.ownCopy(of: .owl), cut: nil) {}, 600, 420, "ui-maker.png"); shot(BuddyMaker(store: store, buddy: nil, cut: nil) {}, 600, 420, "ui-maker-leeg.png")
    shot(BuddyMaker(store: store, buddy: nil, cut: (SpriteSheet(try! Data(contentsOf: URL(fileURLWithPath: P + "duck-Sheet.png")))!, "duck", on)) {}, 600, 560, "ui-blad.png")
    shot(ContentView(store: store, page: .themes), 900, 1300, "ui-themas.png"); shot(ContentView(store: store, page: .customize, part: .cursor), 900, 1500, "ui-cursors.png")
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
