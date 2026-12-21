import AppKit
import SwiftUI
import UniformTypeIdentifiers
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func until(_ s: Double, _ ok: () -> Bool) -> Bool { let t = CACurrentMediaTime(); while !ok(), CACurrentMediaTime() - t < s { spin(0.01) }; return ok() }
func bytes(_ i: CGImage) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: i.width * i.height * 4)) }
func le(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(v >> ($0 * 8) & 255) } }
func cur(_ c: CGColor) -> [UInt8] { let x = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; x.setFillColor(c); x.fill(CGRect(x: 0, y: 0, width: 32, height: 32)); let png = [UInt8](NSBitmapImageRep(cgImage: x.makeImage()!).representation(using: .png, properties: [:])!); return le(0, 2) + le(2, 2) + le(1, 2) + [32, 32, 0, 0] + le(8, 2) + le(16, 2) + le(png.count, 4) + le(22, 4) + png }
func chunk(_ n: String, _ d: [UInt8]) -> [UInt8] { Array(n.utf8) + le(d.count, 4) + d + (d.count % 2 == 1 ? [0] : []) }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = false
    // Order and speed
    func line(_ n: Int, _ d: Double, _ m: Playback.Mode, _ s: Double = 1) -> Timeline { Timeline(count: n, frameDuration: d, play: Playback(speed: s, mode: m)) }
    check("heen en terug", line(4, 0.1, .bounce).order == [0, 1, 2, 3, 2, 1]); check("achterstevoren", line(3, 0.1, .reverse).order == [2, 1, 0]); check("één keer blijft op het laatste beeld", line(5, 0.1, .once).still == 4)
    let long = line(24, 0.1, .bounce); check("nooit meer dan 24, zelfde duur", long.count == 24 && abs(long.frameDuration * 24 - 4.6) < 0.001); check("dubbele snelheid", line(4, 0.1, .loop, 2).frameDuration == 0.05); let fast = line(24, 0.04, .loop, 4); check("niet sneller dan 60 per seconde \(fast.count)", fast.frameDuration >= 0.0159 && abs(fast.frameDuration * Double(fast.count) - 0.24) < 0.001)
    // Old files
    let old = try! JSONDecoder().decode(CursorDesign.self, from: Data(#"{"id":"C0000000-0000-4000-8000-000000000999","name":"x","size":32,"hotspot":[0,0],"source":{"shape":{"_0":{"kind":"arrow","glow":false,"fill":{"r":1,"g":0,"b":0,"a":1},"fill2":{"r":1,"g":0,"b":0,"a":1},"outline":{"r":1,"g":1,"b":1,"a":1}}}}}"#.utf8)); check("oude cursor leesbaar", old.play == nil && old.idle == nil)
    // Movements
    let arrow = CursorDesign.shape("p", .arrow, 0xFF0000), dog = CursorDesign.sticker("h", .emoji("🐶"))
    for m in Playback.Motion.allCases { for (n, b) in [("pijl", arrow), ("emoji", dog)] { var d = b; d.play = Playback(motion: m); let a = CursorRenderer.image(for: d, pixels: 96, frame: 0)!, q = CursorRenderer.image(for: d, pixels: 96, frame: 8)!
        var edge = 0; for f in 0..<24 { let p = bytes(CursorRenderer.image(for: d, pixels: 96, frame: f)!); for i in 0..<96 { for o in [i, 95 * 96 + i, i * 96, i * 96 + 95] where p[o * 4 + 3] > 140 { edge += 1 } } }
        check("\(m) \(n): beweegt, rand geraakt \(edge)", bytes(a) != bytes(q) && edge < 30) } }
    do { var d = dog; d.play = Playback(motion: .spin); let a = bytes(CursorRenderer.image(for: d, pixels: 96, frame: 0)!), b = bytes(CursorRenderer.image(for: d, pixels: 96, frame: 9)!); var same = true; for y in 2..<20 { for x in 2..<14 { let o = (y * 96 + x) * 4; if a[o..<o + 4] != b[o..<o + 4] { same = false } } }; check("pijltje blijft staan", same) }
    // .ani
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), blue = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    let anih = le(36, 4) + le(2, 4) + le(3, 4) + [UInt8](repeating: 0, count: 16) + le(6, 4) + le(1, 4), body = Array("ACON".utf8) + chunk("anih", anih) + chunk("rate", le(6, 4) + le(12, 4) + le(6, 4)) + chunk("seq ", le(0, 4) + le(1, 4) + le(0, 4)) + chunk("LIST", Array("fram".utf8) + chunk("icon", cur(red)) + chunk("icon", cur(blue)))
    let ani = Array("RIFF".utf8) + le(body.count, 4) + body, u = out.appendingPathComponent("Test.ani"); try! Data(ani).write(to: u)
    let c = AniFile.read(Data(ani)); check("ani gelezen", c?.order == [0, 1, 0] && c?.icons.count == 2 && c!.delays == [0.1, 0.2, 0.1]); for n in stride(from: 0, to: ani.count, by: 37) { _ = AniFile.read(Data(ani[0..<n])) }; var junk = ani; var rnd = SeededRandom(); for _ in 0..<300 { junk[Int.random(in: 8..<200, using: &rnd)] = UInt8.random(in: 0...255, using: &rnd); _ = AniFile.read(Data(junk)) }; check("kapotte bestanden geven geen crash", true)
    if ProcessInfo.processInfo.environment["ALLEEN_REKENEN"] != nil { // nothing below this line runs, so the real cursor is never touched
        let g = ImageFiles.importDesign(from: u), tl = g.flatMap { CursorRenderer.animation(of: $0) }; check("ani ingelezen \(g?.hotspot ?? .zero) \(tl?.count ?? 0)", tl?.count == 24 && abs(g!.hotspot.x - 0.25) < 0.01); print(fails == 0 ? "REKENWERK GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1) }
    let store = Store(), sc = SystemCursor.shared, S = "com.apple.coregraphics.ArrowS", base = sc.read(S)!
    let got = store.readFiles([u], for: .arrow).first, a = got.flatMap { CursorRenderer.animation(of: $0) }; check("ani als cursor, klikpunt \(got?.hotspot ?? .zero)", a?.count == 24 && abs(a!.frameDuration * 24 - 0.4) < 0.01 && abs(got!.hotspot.x - 0.25) < 0.01 && abs(got!.hotspot.y - 0.5) < 0.01)
    if let got { let p = (0..<24).map { bytes(CursorRenderer.image(for: got, pixels: 32, frame: $0)!)[16 * 32 * 4 + 64] > 128 }; check("rood, blauw, rood", p.first == true && p[12] == false && p.last == true); check("ani-bestand zonder ani geweigerd", store.readFiles([out.appendingPathComponent("main.swift")], for: nil).isEmpty); store.message = nil }
    // Real cursor
    NSCursor.arrow.set(); let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height; CGAssociateMouseAndMouseCursorPosition(0)
    let w = NSWindow(contentRect: CGRect(x: 200, y: 200, width: 700, height: 500), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.backgroundColor = .white; w.level = .floating; w.orderFrontRegardless(); CGWarpMouseCursorPosition(CGPoint(x: 500, y: H - 480)); spin(0.2)
    var d = arrow; d.id = UUID(); d.role = .arrow; d.play = Playback(motion: .pulse); d.size = 64; var t = CACurrentMediaTime(); store.finish(d, as: .arrow); print("    plaatsen met beweging, 64 pt, overal: \(Int((CACurrentMediaTime() - t) * 1000)) ms"); check("beweging op de echte cursor", sc.read(S)!.frames == 24 && store.message == nil && sc.restDelay == nil)
    d.size = 32; d.play = Playback(speed: 2, mode: .once, motion: .pulse); store.put(d); check("één keer: begint bewegend", sc.read(S)!.frames == 24 && sc.restDelay == 1); check("en stopt", until(1.5) { sc.read(S)!.frames == 1 }); check("ook het handje", until(0.5) { sc.read("com.apple.cursor.13")!.frames == 1 } && sc.read("com.apple.cursor.20")!.frames == 1)
    spin(0.1); sc.rest(true); check("rust verandert niets", sc.read(S)!.frames == 1); sc.rest(false); check("oppakken speelt opnieuw", sc.read(S)!.frames == 24); check("en stopt weer", until(1.5) { sc.read(S)!.frames == 1 })
    d.play = nil; d.idle = .init(source: dog.source, hotspot: dog.hotspot, play: Playback(motion: .wiggle)); d.idleAfter = 2; d.pressed = .init(source: .shape(ShapeStyle(kind: .heart, fill: RGBA(0xFF0000), fill2: RGBA(0xFF0000), outline: RGBA(0xFFFFFF))), hotspot: d.hotspot); store.put(d); check("stilstand na 2 s", sc.restDelay == 2 && sc.read(S)!.frames == 1)
    let n0 = bytes(sc.read(S)!.images[0]); spin(0.3); sc.rest(true); check("stilstandbeeld beweegt", sc.read(S)!.frames == 24); t = CACurrentMediaTime(); sc.rest(false); let ms = (CACurrentMediaTime() - t) * 1000; check("terug in \(String(format: "%.1f", ms)) ms", bytes(sc.read(S)!.images[0]) == n0 && ms < 30)
    spin(0.2); sc.rest(true); _ = sc.press(); check("klik tijdens stilstand", sc.read(S)!.frames == 1 && bytes(sc.read(S)!.images[0]) != n0); sc.rest(false); check("muis los van klik", bytes(sc.read(S)!.images[0]) != n0); sc.release(); check("weer gewoon", bytes(sc.read(S)!.images[0]) == n0)
    // Watch
    let iw = IdleWatch(); var idle = 0.0, seen: [Bool] = []; iw.idle = { idle }; iw.onChange = { seen.append($0); sc.rest($0) }; iw.update(after: 0.3); spin(0.5); check("beweegt: niets", seen.isEmpty); idle = 50; check("stil: gezien", until(1) { seen == [true] } && sc.read(S)!.frames == 24); idle = 0; check("weer bewegen", until(2) { seen.prefix(2) == [true, false] } && sc.read(S)!.frames == 1); iw.update(after: nil)
    // Page
    let first = Catalog.designs.first { $0.role == .arrow || $0.role == nil }!; store.assign(first.id, to: .arrow); store.adjust(first, for: .arrow) { $0.play = Playback(motion: .float) }; let mine = store.design(for: .arrow)!; check("ingebouwde wordt eigen kopie", mine.id != first.id && store.isOwn(mine)); for i in 1...5 { store.adjust(store.design(for: .arrow)!, for: .arrow) { $0.play?.speed = Double(i) / 4 } }; check("schuiven maakt geen nieuwe kopieën", store.design(for: .arrow)!.id == mine.id); check("echte cursor volgt", until(1) { sc.read(S)!.frames == 24 })
    store.recolor(Tint.choices[2]); check("kleur behoudt beweging", Store.tinted(store.design(for: .arrow), store.state.tint)!.play?.motion == .float)
    store.saveNow(); check("alles teruggelezen", Store().state.designs == store.state.designs)
    // Files of the idle picture
    let again = store.readFiles([u], for: .arrow).first; var keep = again!; keep.id = UUID(); keep.idle = .init(source: again!.source, hotspot: .zero); keep.source = arrow.source; store.put(keep); store.sweep(); check("stilstandbestand blijft", ImageFiles.read(again!.source.file!) != nil); let b = try! store.export(); store.reset(); check("weg na herstellen", ImageFiles.read(again!.source.file!) == nil); store.restore(from: b); check("zit in reservekopie", ImageFiles.read(again!.source.file!) != nil)
    let gif = Exporter.animation({ var x = arrow; x.play = Playback(mode: .once, motion: .wiggle); return x }(), as: .gif)!, src = CGImageSourceCreateWithData(gif as CFData, nil)!; check("beweging als GIF", CGImageSourceGetCount(src) == 24)
    let files = try! FileManager.default.contentsOfDirectory(atPath: "Sources/Curviko").map { try! String(contentsOfFile: "Sources/Curviko/" + $0, encoding: .utf8) }.joined(), rx = try! NSRegularExpression(pattern: #"(?<![A-Za-z])L\("([^"\\]+)"\)"#)
    let missing = Set(rx.matches(in: files, range: NSRange(files.startIndex..., in: files)).map { String(files[Range($0.range(at: 1), in: files)!]) }).filter { Language.table[$0] == nil && !["Nederlands", "Emoji", "Trail", "Cursor", "Ring", "…"].contains($0) }; check("alles vertaald \(missing)", missing.isEmpty)
    sc.restoreAll(); check("macOS-pijl terug", sc.read(S)!.size == base.size); CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1); w.close()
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
    var v = dog; v.idle = .init(source: CursorDesign.sticker("", .emoji("😴")).source, hotspot: dog.hotspot, play: Playback(motion: .float)); v.play = Playback(speed: 1.5, motion: .wiggle); v.name = "Hond"; v.role = .arrow; store.finish(v, as: .arrow)
    shot(ContentView(store: store, page: .customize), 900, 760, "cursor.png")
    shot(MakerView(store: store, role: .arrow, design: v, part: .idle, close: {}), 720, 700, "stil.png"); shot(MakerView(store: store, role: .arrow, design: arrow, part: .idle, close: {}), 720, 620, "stil-leeg.png"); shot(MakerView(store: store, role: .arrow, design: arrow, close: {}), 720, 640, "vorm.png")
    let px = CursorDesign(name: "Film", source: PixelFrames([PixelArt(side: 16), PixelArt(side: 16)]).source, hotspot: .zero); shot(MakerView(store: store, role: .arrow, design: px, close: {}), 740, 720, "pixels.png")
    sc.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
