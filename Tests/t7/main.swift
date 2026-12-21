import AppKit
import SwiftUI
import UniformTypeIdentifiers
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
func rgba(_ i: CGImage) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: i.width * i.height * 4)) }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = false
    let red = RGBA(0xFF0000), blue = RGBA(0x0000FF)
    // Old file, new file
    let cells = (0..<1024).map { $0 == 33 ? #"{"r":1,"g":0,"b":0,"a":1}"# : "null" }.joined(separator: ",")
    let old = try? JSONDecoder().decode(PixelArt.self, from: Data("{\"cells\":[\(cells)]}".utf8)); check("oude tekening leesbaar", old?.side == 32 && old?[1, 1] == red && old?[0, 0] == nil)
    var big = PixelFrames((0..<24).map { n in var a = PixelArt(side: 64); for i in 0..<64 { a[i, (i * n) % 64] = RGBA(UInt32(n * 9999)) }; return a }); let json = try! JSONEncoder().encode(big); check("24 beeldjes van 64: \(json.count / 1024) KB", json.count < 150_000 && (try? JSONDecoder().decode(PixelFrames.self, from: json)) == big)
    check("kapotte tekening geweigerd", (try? JSONDecoder().decode(PixelArt.self, from: Data(#"{"side":64,"zip":"AAAA"}"#.utf8))) == nil)
    // Tools
    var pen = PixelPen(), f = PixelFrames([PixelArt(side: 16)]); pen.ink = red
    func draw(_ t: PixelTool, _ pts: [(Int, Int)]) { pen.tool = t; for p in pts { pen.drag(&f, to: p) }; pen.lift(f) }
    draw(.pen, [(0, 0), (10, 5)]); check("snelle lijn zonder gaten", (0...10).allSatisfy { x in (0..<16).contains { f.frames[0][x, $0] == red } })
    pen.stepBack(&f); check("ongedaan", f.frames[0].isEmpty); pen.stepForward(&f); check("opnieuw", !f.frames[0].isEmpty); pen.stepBack(&f)
    draw(.box, [(2, 2), (4, 4), (9, 9)]); check("rechthoek", f.frames[0][2, 2] == red && f.frames[0][9, 9] == red && f.frames[0][4, 4] == nil && f.frames[0][5, 5] == nil)
    pen.ink = blue; draw(.fill, [(5, 5)]); check("vullen binnen de lijnen", f.frames[0][5, 5] == blue && f.frames[0][0, 0] == nil)
    draw(.move, [(5, 5), (7, 5)]); check("verschuiven", f.frames[0][4, 2] == red && f.frames[0][2, 2] == nil); draw(.picker, [(4, 2)]); check("kleur oppakken", pen.ink == red)
    let before = pen.undo.count; draw(.eraser, [(15, 15)]); check("lege gum telt niet als stap", pen.undo.count == before)
    draw(.oval, [(-5, -5), (40, 40)]); draw(.pen, [(-9, 3), (99, 3)]); check("buiten het vlak gaat goed", true)
    f = PixelFrames([PixelArt(side: 16)]); pen = PixelPen(); pen.mirror = true; pen.brush = 3; draw(.pen, [(3, 3)]); check("spiegel en dik penseel", f.frames[0][2, 2] != nil && f.frames[0][4, 4] != nil && f.frames[0][12, 3] != nil && f.frames[0][8, 8] == nil)
    draw(.oval, [(1, 1), (14, 14)]); check("cirkel", f.frames[0][1, 7] != nil && f.frames[0][14, 8] != nil)
    pen.addFrame(&f, copy: true); pen.addFrame(&f, copy: false); check("beeldjes", f.frames.count == 3 && pen.index == 2 && f.frames[1] == f.frames[0] && f.frames[2].isEmpty)
    pen.moveFrame(&f, by: -1); check("volgorde", f.frames[1].isEmpty && pen.index == 1); for _ in 0..<40 { pen.addFrame(&f, copy: true) }; check("nooit meer dan 24", f.frames.count == 24); while !pen.undo.isEmpty { pen.stepBack(&f) }; check("alles ongedaan", f.frames.count == 1 && pen.index == 0)
    check("groter en kleiner raster", old!.resized(to: 64)[2, 2] == red && old!.resized(to: 64)[3, 3] == red && old!.resized(to: 64).resized(to: 32) == old!); check("spiegelen en draaien", old!.flipped()[30, 1] == red && old!.turned().turned().turned().turned() == old! && old!.turned() != old!)
    // Export and back
    var movie = PixelFrames((0..<6).map { n in var a = PixelArt(side: 32); for y in 8..<14 { for x in (n * 4)..<(n * 4 + 6) { a[x, y] = n % 2 == 0 ? red : blue } }; return a }, perSecond: 10)
    let d = CursorDesign(name: "Blokje/1", source: movie.source, hotspot: .zero)
    for type in [UTType.gif, .png] { let data = Exporter.animation(d, as: type)!, u = out.appendingPathComponent("film." + (type == .gif ? "gif" : "png")); try! data.write(to: u)
        let src = CGImageSourceCreateWithData(data as CFData, nil)!, last = rgba(CGImageSourceCreateImageAtIndex(src, 5, nil)!), w = 512
        func px(_ x: Int, _ y: Int) -> [UInt8] { let o = (y * 16 + 8) * w * 4 + (x * 16 + 8) * 4; return Array(last[o..<o + 4]) }
        check("\(type.preferredFilenameExtension!): 6 beeldjes, doorzichtig, geen sporen \(px(22, 10)) \(px(2, 10))", CGImageSourceGetCount(src) == 6 && px(22, 10)[2] > 200 && px(22, 10)[3] == 255 && px(2, 10)[3] == 0)
        let back = PixelFrames(url: u, side: 32); check("  terug naar pixels: snelheid \(back?.perSecond ?? 0)", back?.frames == movie.frames && abs((back?.perSecond ?? 0) - 10) < 0.1) }
    check("PNG heeft scherpe blokken", NSBitmapImageRep(data: Exporter.picture(d)!)?.pixelsWide == 512)
    let folder = out.appendingPathComponent("map-\(getpid())"); try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); var ab = d; ab.pressed = .init(source: .pixels(old!), hotspot: .zero); try! Exporter.writeBoth(ab, to: folder); try! Exporter.writeBoth(ab, to: folder)
    check("A en B, nooit overschrijven", (try! FileManager.default.contentsOfDirectory(atPath: folder.path)).sorted() == ["Blokje-1 A 2.gif", "Blokje-1 A.gif", "Blokje-1 B 2.png", "Blokje-1 B.png"])
    check("emoji exporteren", (Exporter.picture(.sticker("x", .emoji("🐶")))?.count ?? 0) > 5000)
    // Click styles
    for st in ClickStyle.allCases { var q = EffectModel(); q.settings.click = st; q.settings.blur = .off; q.settings.clickCount = 24; q.settings.clickEmojiCount = 8; q.settings.clickLife = 2.5; q.move(to: .zero, time: 0); for _ in 0..<20 { q.click(at: .zero, time: 0) }; let s = q.scene(time: 0.3, cursorSize: 32), n = s.rings.count + s.pops.count + s.clickStamps.count; check("klik \(st): \(n) lagen", (n > 0) == (st != .none) && n <= 400); q.move(to: .zero, time: 4); check("  stil", q.scene(time: 4, cursorSize: 32).isEmpty) }
    do { var q = EffectModel(); q.settings.click = .ring; q.settings.clickRightOwn = true; q.settings.clickRightColor = blue; q.settings.clickColor = red; q.click(at: .zero, time: 0); q.click(at: .zero, time: 0, isRight: true); let c = q.scene(time: 0.1, cursorSize: 32).rings.map(\.color); check("rechts eigen kleur", c == [red, blue]); q.settings.clickRainbow = true; let k = q.scene(time: 0.1, cursorSize: 32).rings.map(\.color); check("elke klik andere kleur", k[0] != k[1]) }
    // Sound
    check("macOS-geluiden bestaan", ClickSound.system.allSatisfy { NSSound(named: $0) != nil }); check("nepgeluid geweigerd", ClickSound.add(out.appendingPathComponent("film.gif")) == nil)
    let store = Store(), sc = SystemCursor.shared, arrow = "com.apple.coregraphics.ArrowS", base = sc.read(arrow)!
    let own = ClickSound.add(URL(fileURLWithPath: "/System/Library/Sounds/Pop.aiff"))!; store.effects.clickSound = own; store.sweep(); check("eigen geluid blijft bewaard", ImageFiles.read(own) != nil)
    let backup = try! store.export(); store.reset(); check("geluid weg na herstellen", ImageFiles.read(own) == nil); store.restore(from: backup); check("geluid zit in reservekopie", ImageFiles.read(own) != nil && store.effects.clickSound == own)
    store.effects.clickSound = ""; store.sweep(); check("geluid blijft voor ongedaan maken", ImageFiles.read(own) != nil)
    store.saveNow(); let fresh = Store(); fresh.sweep(); check("ongebruikt geluid opgeruimd na opnieuw starten", ImageFiles.read(own) == nil)
    // Real cursor
    NSCursor.arrow.set(); let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height; CGAssociateMouseAndMouseCursorPosition(0)
    let w = NSWindow(contentRect: CGRect(x: 200, y: 200, width: 700, height: 500), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.backgroundColor = .white; w.level = .floating; w.orderFrontRegardless(); CGWarpMouseCursorPosition(CGPoint(x: 500, y: H - 480)); spin(0.2)
    var art = d; art.name = "Film"; art.role = .arrow; art.hotspot = CursorRenderer.tip(of: art)!; store.finish(art, as: .arrow); check("pixelanimatie als cursor", sc.read(arrow)!.frames == 6 && abs(sc.read(arrow)!.duration - 0.1) < 0.001 && store.message == nil)
    big.perSecond = 12; var huge = art; huge.source = big.source; huge.size = 128; store.put(huge); check("24 beeldjes op 128 pt", sc.read(arrow)!.frames == 24 && store.message == nil); store.put(art)
    store.effects.pressScale = 0.75; spin(0.4); let n0 = sc.read(arrow)!; _ = sc.press(); let n1 = sc.read(arrow)!; check("krimpt bij klik, zelfde punt \(n1.size) \(n1.hotspot)", n0.size.width == 32 && n1.size.width == 24 && abs(n1.hotspot.x / 24 - n0.hotspot.x / 32) < 0.01); sc.release(); check("weer gewone grootte", sc.read(arrow)!.size.width == 32)
    store.effects.pressScale = 1; spin(0.4); check("schaal 1 luistert niet meer", !sc.reactsToClicks)
    store.saveNow(); check("alles teruggelezen", Store().state.designs == store.state.designs)
    sc.restoreAll(); check("macOS-pijl terug", sc.read(arrow)!.size == base.size); CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1); w.close()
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

    movie.perSecond = 8; art.pressed = .init(source: .pixels(old!), hotspot: .zero)
    shot(MakerView(store: store, role: .arrow, design: art, close: {}), 740, 640, "studio.png"); shot(MakerView(store: store, role: .arrow, design: CursorDesign(name: "Nieuw", source: .pixels(PixelArt()), hotspot: .zero), close: {}), 740, 640, "studio-leeg.png", dark: true)
    var e = store.effects; e.click = .confetti; e.clickSound = "Pop"; store.effects = e
    shot(ContentView(store: store, page: .customize, part: .click), 900, 1150, "klikken.png"); shot(ContentView(store: store, page: .customize), 900, 660, "cursor.png")
    let ph = store.readFiles([out.appendingPathComponent("smal.png")], for: .arrow); if let p = ph.first { shot(MakerView(store: store, role: .arrow, design: p, close: {}), 720, 660, "foto.png") }
    sc.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
