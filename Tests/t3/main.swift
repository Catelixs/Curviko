import AppKit
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
func ctx(_ w: Int, _ h: Int) -> CGContext { CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! }
func pixel(_ i: CGImage, _ x: Double, _ y: Double) -> [Int] { let c = ctx(i.width, i.height); c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); let p = c.data!.assumingMemoryBound(to: UInt8.self), o = Int(y * Double(i.height)) * c.bytesPerRow + Int(x * Double(i.width)) * 4; return (0..<4).map { Int(p[o + $0]) } }
func visible(_ i: CGImage) -> Int { let c = ctx(i.width, i.height); c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); let p = c.data!.assumingMemoryBound(to: UInt8.self); return (0..<i.width * i.height).filter { p[$0 * 4 + 3] > 40 }.count }
func gif(_ name: String, _ n: Int, _ delay: (Int) -> Double) -> URL { let u = out.appendingPathComponent(name), d = CGImageDestinationCreateWithURL(u as CFURL, "com.compuserve.gif" as CFString, n, nil)!
    CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for i in 0..<n { let c = ctx(120, 120); c.setFillColor(CGColor(srgbRed: 1 - Double(i) / Double(n - 1), green: 0, blue: Double(i) / Double(n - 1), alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 120, height: 120)); c.setFillColor(.white); c.fillEllipse(in: CGRect(x: 10 + Double(i) / Double(n) * 60, y: 40, width: 40, height: 40))
        CGImageDestinationAddImage(d, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay(i), kCGImagePropertyGIFUnclampedDelayTime: delay(i)]] as CFDictionary) }
    CGImageDestinationFinalize(d); return u }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); UserDefaults.standard.setVolatileDomain(["AppleLanguages": ["nl"]], forName: UserDefaults.argumentDomain); Language.isEnglish = false
    // Emoji
    let all = EmojiCatalog.groups.flatMap(\.items); print("     emoji's:", all.count, "met tinten:", all.filter { !$0.tones.isEmpty }.count)
    check("alle groepen", EmojiCatalog.groups.count == 8 && all.count > 1800 && all.allSatisfy { [0, 6].contains($0.tones.count) })
    check("zoeken Nederlands", EmojiCatalog.find("hond").contains { $0.string == "🐶" } && EmojiCatalog.find("Hart").contains { $0.string == "❤️" } && EmojiCatalog.find("belgie").contains { $0.string == "🇧🇪" } && EmojiCatalog.find("xqzw").isEmpty)
    check("huidtint", all.first { $0.string == "👋" }?.toned(3) == "👋🏽" && all.first { $0.string == "😀" }?.toned(3) == "😀")
    var bad: [String] = []; for e in all { var s = Sticker(picture: .emoji(e.string)); s.hasPointer = false; if visible(CursorRenderer.image(for: CursorDesign(name: "", source: .sticker(s), hotspot: .zero), pixels: 48)!) < 100 { bad.append(e.string) } }
    check("elke emoji is zichtbaar \(bad.prefix(10))", bad.isEmpty)
    let dog = CursorDesign.sticker("🐶", .emoji("🐶")), di = CursorRenderer.image(for: dog, pixels: 224)!
    let tip = pixel(di, dog.hotspot.x + 0.02, dog.hotspot.y + 0.05); check("klikpunt ligt op het pijltje \(tip)", tip[0] < 60 && tip[3] > 250)
    // Files
    let store = Store(), long = gif("lang.gif", 40) { $0 % 2 == 0 ? 0.05 : 0.15 }, short = gif("kort.gif", 8) { _ in 0.1 }
    store.importFiles([long, short], for: .arrow); let gl = store.state.designs[0], gs = store.state.designs[1]
    let al = CursorRenderer.animation(of: gl)!, sh = CursorRenderer.animation(of: gs)!
    check("lange GIF naar 24 beeldjes, zelfde duur", al.count == 24 && abs(Double(al.count) * al.frameDuration - 4) < 0.01); check("korte GIF blijft gelijk", sh.count == 8 && abs(sh.frameDuration - 0.1) < 0.001)
    let a0 = pixel(CursorRenderer.image(for: gl, pixels: 112, frame: 0)!, 0.9, 0.9), a9 = pixel(CursorRenderer.image(for: gl, pixels: 112, frame: 23)!, 0.9, 0.9)
    check("eerste rood, laatste blauw \(a0) \(a9)", a0[0] > 200 && a0[2] < 60 && a9[2] > 200 && a9[0] < 60)
    let pc = ctx(400, 200); pc.setFillColor(CGColor(srgbRed: 0.1, green: 0.6, blue: 0.3, alpha: 1)); pc.fill(CGRect(x: 0, y: 0, width: 400, height: 200)); pc.setFillColor(CGColor(srgbRed: 1, green: 0.8, blue: 0.2, alpha: 1)); pc.fillEllipse(in: CGRect(x: 130, y: 30, width: 140, height: 140))
    let photo = out.appendingPathComponent("foto.png"); try! NSBitmapImageRep(cgImage: pc.makeImage()!).representation(using: .png, properties: [:])!.write(to: photo)
    var ph = store.readFiles([photo], for: .arrow)[0]; check("foto nog niet bewaard", store.state.designs.count == 2 && CursorRenderer.animation(of: ph) == nil)
    func exists(_ d: CursorDesign) -> Bool { FileManager.default.fileExists(atPath: AppFolders.folder("Images").appendingPathComponent(d.files[0]).path) }
    let cancelled = store.readFiles([photo], for: .arrow)[0]; check("annuleren ruimt bestand op", exists(cancelled) && { store.discard(cancelled); return !exists(cancelled) }())
    if case .sticker(var s) = ph.source { s.crop = .circle; ph.source = .sticker(s) }
    // Real cursor
    let sc = SystemCursor.shared, arrow = "com.apple.coregraphics.ArrowS", base = sc.read(arrow)!
    var e = store.effects; e.enabled = false; store.effects = e
    store.finish(ph, as: .arrow); check("foto als cursor", sc.read(arrow)!.size.width == 56 && store.state.designs.count == 3)
    store.duplicate(ph); store.delete(store.state.designs.last!); check("kopie weg, foto blijft", exists(ph))
    for (n, d, frames) in [("lange GIF", gl, 24), ("korte GIF", gs, 8)] { store.assign(d.id, to: .arrow); let r = sc.read(arrow)!
        let top = pixel(r.images[1], 0.9, 0.9 / Double(frames)), bottom = pixel(r.images[1], 0.9, 1 - 0.1 / Double(frames))
        check("\(n) beweegt als cursor", r.frames == UInt(frames) && r.images[1].height == 112 * frames && store.message == nil && top[0] > 200 && bottom[2] > 200) }
    store.assign(gl.id, to: .arrow); var big = gl; big.size = 128; store.put(big); check("GIF op 128 pt", sc.read(arrow)!.size.width == 128 && store.message == nil)
    for role in [CursorRole.hand, .text] { store.assign(gs.id, to: role) }; check("GIF als handje en tekst", sc.read("com.apple.cursor.13")?.frames == 8 && sc.read("com.apple.coregraphics.IBeamS")?.frames == 8)
    store.saveNow(); let again = Store(); check("bewaard en teruggelezen", again.state.designs == store.state.designs && again.state.designs.count == 3)
    sc.restoreAll(); let back = sc.read(arrow)!; check("macOS-pijl terug", back.size == base.size && back.frames == 1 && back.images.map(\.width) == base.images.map(\.width))
    // Views
    func shot<V: View>(_ v: V, _ w: Double, _ h: Double, _ n: String, dark: Bool = false) {
        let win = NSWindow(contentRect: CGRect(x: 60, y: 60, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false); win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: v.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor))); win.contentView = host; host.layoutSubtreeIfNeeded(); win.orderFrontRegardless(); spin(0.5)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); win.close() }
    store.assign(ph.id, to: .arrow); for s in ["🐶", "🚀", "🇳🇱"] { var d = CursorDesign.sticker(s, .emoji(s)); d.role = .arrow; store.put(d) }
    shot(ContentView(store: store, page: .customize), 800, 700, "cursors.png"); shot(MakerView(store: store, role: .arrow, close: {}), 560, 520, "emoji.png", dark: true)
    shot(MakerView(store: store, role: .arrow, design: dog, close: {}), 720, 520, "maker-emoji.png"); shot(MakerView(store: store, role: .arrow, design: ph, close: {}), 720, 520, "maker-foto.png")
    sc.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
