import AppKit
import AVFoundation
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
func save(_ c: CGContext, _ n: String) { try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)) }
func canvas(_ w: Int, _ h: Int) -> CGContext { let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.setFillColor(CGColor(gray: 0.9, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); return c }

var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func until(_ s: Double, _ ok: () -> Bool) -> Bool { let t = CACurrentMediaTime(); while !ok(), CACurrentMediaTime() - t < s { spin(0.01) }; return ok() }
/// A hand-like path: fast and slow, with curves, in whole points like a real mouse.
func hand(_ t: Double) -> CGPoint { CGPoint(x: (700 + 500 * sin(t * 3.1) + 120 * sin(t * 9)).rounded(), y: (450 + 300 * sin(t * 4.3 + 1)).rounded()) }
func rgba(_ i: CGImage) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: i.width * i.height * 4)) }
func dist(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
@MainActor func run() {
    Language.isEnglish = false
    _ = NSApplication.shared
    // All arrow designs, with the click point in red
    let ds = Catalog.designs.filter { $0.role == .arrow }, cols = 9, side = 120, rows = (ds.count + cols - 1) / cols, c = canvas(cols * side, rows * side)
    for (i, d) in ds.enumerated() { let x = i % cols * side, y = (rows - 1 - i / cols) * side; c.draw(CursorRenderer.image(for: d, pixels: side)!, in: CGRect(x: x, y: y, width: side, height: side)); c.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); c.fillEllipse(in: CGRect(x: Double(x) + d.hotspot.x * Double(side) - 2.5, y: Double(y + side) - d.hotspot.y * Double(side) - 2.5, width: 5, height: 5)) }
    save(c, "shapes.png")
    let p = canvas(8 * 130, 4 * 130)
    for (r, (k, pat)) in [(ShapeKind.sharp, ShapePattern.stars), (.bold, .stripes), (.facet, .shine), (.facet, .rainbow)].enumerated() { var d = CursorDesign.shape("", k, r == 1 ? 0xFF3B5C : 0x2B1A7A, r == 1 ? 0xFFFFFF : 0x8A3FFC); if case .shape(var s) = d.source { s.pattern = pat; d.source = .shape(s) }
        for f in 0..<8 { p.draw(CursorRenderer.image(for: d, pixels: 130, frame: f * 2)!, in: CGRect(x: f * 130, y: (3 - r) * 130, width: 130, height: 130)) } }
    save(p, "patterns.png")

    // Trails
    for hz in [60.0, 120] { for style in TrailStyle.allCases where style != .none {
        var m = EffectModel(); m.settings.trail = style; m.settings.blur = .off; m.settings.trailLife = 0.6; m.settings.trailWidth = 12
        var before: EffectScene?, slide = 0.0, tail = 0.0, popped = 0, most = 0, ink0 = 0.0, inkJump = 0.0
        for i in 0..<Int(4 * hz) { let t = Double(i) / hz; m.move(to: hand(t), time: t); let s = m.scene(time: t, cursorSize: 32); defer { before = s }
            let ink = s.dots.reduce(0) { $0 + $1.alpha * $1.diameter } + s.ghosts.reduce(0) { $0 + $1.alpha * 12 } + s.stamps.reduce(0) { $0 + $1.alpha * $1.size }; most = max(most, s.capsules.count + s.dots.count + s.ghosts.count + s.stamps.count + s.rings.count + s.pops.count)
            guard t > 1, let b = before else { ink0 = ink; continue }
            inkJump = max(inkJump, abs(ink - ink0) / max(ink, 60)); ink0 = ink
            if style == .dots || style == .ghosts { // every faded piece must stay where it was
                let gap = style == .dots ? 15.6 : 19.2, limit = style == .dots ? 100 : 40, new = m.marks(age: 0.6, time: t, spacing: gap, limit: limit).filter { $0.age > 0.1 && $0.strength > 0.5 }.map(\.p)
                let old = style == .dots ? b.dots.map(\.center) : b.ghosts.map(\.position)
                for p in new { slide = max(slide, old.map { dist($0, p) }.min() ?? 99) } }
            if let a = b.capsules.first, let c = s.capsules.first { tail = max(tail, dist(a.to, c.to) / max(dist(hand(t - 0.6), hand(t - 0.6 - 1 / hz)), 12)) }
            popped = max(popped, s.dots.filter { d in d.diameter > 9 && !b.dots.contains { dist($0.center, d.center) < 8 } }.count) }
        print("    \(Int(hz)) Hz \(style): schuift \(String(format: "%.2f", slide)), staart \(String(format: "%.2f", tail)), sprong \(String(format: "%.2f", inkJump)), hooguit \(most) lagen")
        check("\(style) vloeiend", slide < 2.5 && tail < 1.8 && (style == .line || inkJump < 0.45) && popped == 0 && most > 8 && most < 420)
    } }
    var still = EffectModel(); still.settings.trail = .comet; for i in 0..<60 { still.move(to: hand(Double(i) / 60), time: Double(i) / 60) }; for i in 60..<160 { still.move(to: hand(1), time: Double(i) / 60) }; check("stilstaan: alles weg", still.isIdle)
    var jump = EffectModel(); jump.settings.trail = .dots; jump.settings.trailWidth = 2; jump.settings.trailLife = 1.2; for i in 0..<200 { jump.move(to: CGPoint(x: Double(i % 2) * 3000, y: 0), time: Double(i) / 60) }; check("extreem snel: \(jump.marks(age: 1.2, time: 3.33, spacing: 4, limit: 50).count) stippen", jump.marks(age: 1.2, time: 3.33, spacing: 4, limit: 50).count <= 102)
    // Shapes and patterns
    for k in ShapeKind.allCases { let d = CursorDesign.shape("", k, 0xFF0000); let i = CursorRenderer.image(for: d, pixels: 64)!, p = rgba(i); var edge = 0, ink = 0; for y in 0..<64 { for x in 0..<64 where p[(y * 64 + x) * 4 + 3] > 120 { ink += 1; if x == 0 || y == 0 || x == 63 || y == 63 { edge += 1 } } }; if edge > 0 || ink < 150 || k.title.isEmpty { check("vorm \(k) rand \(edge) vulling \(ink)", false) } }
    for pat in ShapePattern.allCases { let d = CursorDesign.shape("", .facet, 0x2B1A7A, 0x8A3FFC, pattern: pat), f = CursorFace(d)!; let a = f.frames.map(rgba); func gap(_ x: [UInt8], _ y: [UInt8]) -> Double { zip(x, y).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(x.count) }; let steps = (0..<23).map { gap(a[$0], a[$0 + 1]) }; check("patroon \(pat): 24 beeldjes, sluit aan", f.frames.count == 24 && Set(a).count >= 8 && gap(a[23], a[0]) <= steps.max()! * 1.3 + 0.5) }
    // Themes
    let ids = Catalog.themes.map(\.id) + Catalog.designs.map(\.id); check("\(Catalog.themes.count) thema's, \(Catalog.designs.count) cursors, unieke nummers", Set(ids).count == ids.count); let grouped = Catalog.groups.flatMap(\.themes).map(\.id); check("elk thema precies één keer op de pagina", grouped.count == Catalog.themes.count && Set(grouped) == Set(Catalog.themes.map(\.id)))
    check("elk thema heeft zijn cursors", Catalog.themes.allSatisfy { t in t.cursors.values.allSatisfy { id in Catalog.designs.contains { $0.id == id } } }); check("namen", Catalog.designs.allSatisfy { !$0.name.isEmpty } && Catalog.themes.allSatisfy { Language.table[$0.name] != nil || ["macOS", "Motion", "Curviko", "Neon"].contains($0.name) } && Catalog.designs.allSatisfy { Language.table[$0.name] != nil || ["macOS", "Motion", "Curviko", "Neon", "Ring"].contains($0.name) } && ShapeKind.allCases.allSatisfy { Language.table[$0.title] != nil || $0 == .ring })
    check("oude instellingen blijven leesbaar", (try? JSONDecoder().decode(ShapeStyle.self, from: Data(#"{"kind":"arrow","fill":{"r":0,"g":0,"b":0,"a":1},"fill2":{"r":0,"g":0,"b":0,"a":1},"outline":{"r":0,"g":0,"b":0,"a":1},"glow":false}"#.utf8)))?.pattern == nil)
    // Reading aloud, written to memory instead of the speakers
    func lang(_ t: String) -> String { Speaker.voice(for: t, SpeechSettings())?.language ?? "-" }
    let nl = "Goedemorgen, vandaag schijnt de zon en gaan we fietsen.", en = "Good morning, the sun is shining and we are going for a ride."
    check("stem past bij de taal: \(lang(nl)), \(lang(en)), \(lang("Bonjour tout le monde, il fait beau aujourd'hui"))", lang(nl).hasPrefix("nl") && lang(en).hasPrefix("en") && lang("Bonjour tout le monde, il fait beau aujourd'hui").hasPrefix("fr")); check("leeg is niets", Speaker.utterance("  \n ", SpeechSettings()) == nil && Speaker.utterance("...", SpeechSettings()) == nil)
    let t0 = CACurrentMediaTime(), list = Speaker.choices(); print("    \(list.count) stemmen in \(Int((CACurrentMediaTime() - t0) * 1000)) ms"); check("stemmen om uit te kiezen", list.count > 1 && Set(list.map(\.id)).count == list.count)
    print("    zonder vertaling:", (Catalog.themes.map(\.name) + Catalog.designs.map(\.name) + ShapeKind.allCases.map(\.title)).filter { Language.table[$0] == nil })
    if let v = list.first(where: { $0.id.contains("nl") }) { var s = SpeechSettings(); s.voice = v.id; check("gekozen stem leest zijn eigen taal", Speaker.voice(for: nl, s)?.identifier == v.id && Speaker.voice(for: en, s)!.language.hasPrefix("en")) }
    func length(_ speed: Double) -> Double { var n = 0.0, done = false, s = SpeechSettings(); s.speed = speed; let y = AVSpeechSynthesizer(); y.write(Speaker.utterance(nl, s)!) { b in if let p = b as? AVAudioPCMBuffer { if p.frameLength == 0 { done = true } else { n += Double(p.frameLength) / p.format.sampleRate } } }; _ = until(15) { done }; return n }
    let slow = length(0.5), normal = length(1), fast = length(2); print(String(format: "    voorlezen duurt %.1f, %.1f en %.1f s", slow, normal, fast)); check("snelheid werkt, en er is echt geluid", normal > 1 && slow > normal * 1.2 && fast < normal * 0.8)
    var quiet = SpeechSettings(); quiet.volume = 0; check("begint en stopt", Speaker.shared.speak(nl, quiet) && Speaker.shared.isSpeaking); Speaker.shared.stop(); check("gestopt", !Speaker.shared.isSpeaking); quiet.speed = 2; _ = Speaker.shared.speak("Hoi.", quiet); check("klaar is klaar", until(8) { !Speaker.shared.isSpeaking })
    let files = try! FileManager.default.contentsOfDirectory(atPath: "Sources/Curviko").map { try! String(contentsOfFile: "Sources/Curviko/" + $0, encoding: .utf8) }.joined(), rx = try! NSRegularExpression(pattern: #"(?<![A-Za-z])L\("([^"\\]+)"\)"#)
    let missing = Set(rx.matches(in: files, range: NSRange(files.startIndex..., in: files)).map { String(files[Range($0.range(at: 1), in: files)!]) }).filter { Language.table[$0] == nil && !["Nederlands", "Emoji", "Trail", "Cursor", "Ring", "…"].contains($0) }; check("alles vertaald \(missing)", missing.isEmpty)
    let store = Store()
    if ProcessInfo.processInfo.environment["ALLEEN_REKENEN"] == nil {
        let galaxy = Catalog.themes.first { $0.name == "Galaxy" }!
        store.apply(galaxy); check("Galaxy past", store.isCurrent(galaxy) && SystemCursor.shared.read("com.apple.coregraphics.ArrowS")?.frames == 24)
        store.apply(store.themes[2]); check("samenvatting \(store.summary)", store.summary.contains("Motion blur") && store.summary.contains(store.effects.trail.title)); store.effects.enabled = false; check("uit: geen effecten in beeld", store.shownEffects.trail == .none && store.summary == L("Zonder effecten")); store.effects.enabled = true; store.apply(galaxy)
        for p in Store.Piece.allCases { if p == .sound { store.effects.clickSound = "Pop"; spin(0.75) }; let was = store.isUsed(p); store.remove(p); check("weghalen \(p)", was && !store.isUsed(p)) }
        check("alles weg is gewoon macOS", !store.effects.isActive && SystemCursor.shared.read("com.apple.coregraphics.ArrowS")?.frames == 1); store.undo(); check("en het komt terug", store.effects.clickSound == "Pop")
        store.apply(galaxy); store.effects.trail = .line; check("geen eigen thema: alleen nieuw", store.ownBase == nil); store.saveTheme(named: "A"); let a = store.ownBase!; check("bewaard", store.isCurrent(a) && a.name == "A"); store.toggleFavorite(a)
        store.effects.trail = .bubbles; check("gewijzigd", !store.isCurrent(store.ownBase!)); store.updateTheme(a); check("bijgewerkt op zijn plek", store.state.themes.count == 1 && store.ownBase!.name == "A" && store.isCurrent(store.ownBase!) && store.favorites.map(\.id) == [a.id]); store.rename(a, to: " B "); check("naam", store.ownBase!.name == "B"); store.duplicate(store.ownBase!); check("kopie", store.state.themes.count == 2)
        store.apply(Catalog.themes[0]); check("macOS: grootte grijs met reden", store.sizeReason != nil && store.colorReason != nil && store.cursorBlocker == nil && store.effectsBlocker == nil); store.apply(galaxy); check("Galaxy: alles werkt", store.sizeReason == nil && store.colorReason == nil); store.recolor(Tint.choices[4]); check("Galaxy kleurt mee", { if case .shape(let s)? = store.shown(for: .arrow)?.source { return s.fill == Tint.choices[4].first && s.pattern == .stars } else { return false } }())
        store.mode = .game; check("gamestand: reden en knop", store.effectsBlocker != nil); store.effectsBlocker!.solve(); check("opgelost", store.mode == .normal && store.effectsBlocker == nil); store.effects.enabled = false; store.effectsBlocker!.solve(); check("effecten weer aan", store.effects.enabled); store.cursorsEnabled = false; check("cursors uit: reden", store.sizeReason != nil); store.cursorBlocker!.solve(); check("cursors weer aan", store.cursorsEnabled)
        store.onPause = { store.isPaused = store.pausedByKey }; store.pausedByKey = true; check("pauze: reden", store.effectsBlocker != nil && store.cursorBlocker != nil && store.activeEffects.enabled == false); store.effectsBlocker!.solve(); check("pauze voorbij", !store.isPaused && store.effectsBlocker == nil); store.prefs.battery = .off; store.onBattery = true; store.effectsBlocker!.solve(); check("batterij opgelost", store.effectsBlocker == nil); store.onBattery = false
        var d = store.editable(store.design(for: .arrow)!); d.idle = .init(source: .sticker(Sticker(picture: .emoji("😴"))), hotspot: .zero); d.idleAfter = 8; store.finish(d, as: .arrow); store.prefs.tools.hideIdle = true; store.prefs.tools.hideAfter = 5; check("verbergen zit stilstandbeeld in de weg", store.hiddenBeforeRest == 8); store.hideAfterRest(); check("opgelost", store.hiddenBeforeRest == nil && store.prefs.tools.hideAfter == 13)
        store.saveTheme(named: "C"); store.delete(store.design(for: .arrow)!); check("verwijderde cursor ook uit thema", store.state.themes.last!.cursors["arrow"] == nil); store.saveNow(); check("teruggelezen", Store().state.themes == store.state.themes)
        SystemCursor.shared.restoreAll()
    }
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

    store.prefs.language = .english; store.prefs.tools.hideIdle = false
    shot(ContentView(store: store), 1000, 2700, "themas.png"); shot(ContentView(store: store, page: .customize, part: .cursor), 900, 1500, "cursors.png"); shot(ContentView(store: store, page: .customize, part: .trail), 900, 900, "trail.png", dark: true); shot(ContentView(store: store, page: .tools), 900, 1300, "handig.png")
    store.mode = .game; shot(ContentView(store: store, page: .customize, part: .click), 900, 1100, "grijs.png"); shot(ContentView(store: store, page: .tools), 900, 1000, "handig-grijs.png"); store.mode = .normal
    shot(EditorView(design: Catalog.designs.first { $0.name == "Galaxy" }!, save: { _ in }, cancel: {}), 700, 620, "editor.png")
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
