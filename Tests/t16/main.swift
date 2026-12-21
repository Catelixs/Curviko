import AppKit
import SwiftUI
// Own pictures for effects, and the details of every effect.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
setvbuf(stdout, nil, _IOLBF, 0); var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
func pic(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> Data { let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; draw(c); return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])! }
func px(_ i: CGImage, _ x: Double, _ y: Double) -> [UInt8] { let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); let p = c.data!.assumingMemoryBound(to: UInt8.self), k = (Int(y * Double(i.height - 1)) * i.width + Int(x * Double(i.width - 1))) * 4; return (0..<4).map { p[k + $0] } }
MainActor.assumeIsolated {
    _ = NSApplication.shared; Language.isEnglish = false
    let store = Store()
    func write(_ d: Data, _ n: String) -> URL { let u = out.appendingPathComponent(n); try! d.write(to: u); return u }
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), blue = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
    // Reading
    let small = write(pic(400, 400) { $0.setFillColor(red); $0.fill(CGRect(x: 100, y: 300, width: 60, height: 40)) }, "rand.png")
    check("plaatje erbij", store.addArt([small], for: .trail) && store.effects.trail == .image && store.art(.trail).count == 1 && store.art(.click).isEmpty)
    let f1 = store.effects.trailImage, a1 = ArtFiles.load(f1)!
    check("lege rand weg \(a1.size)", a1.size == CGSize(width: 60, height: 40) && px(a1.frames[0], 0, 0)[0] > 240 && px(a1.frames[0], 1, 1)[0] > 240)
    check("controle: goed", ArtFiles.checks(f1).list.allSatisfy(\.isGood) && !ArtFiles.checks(f1).canClean)
    for p in [EffectArt.Place.blur, .trail, .click] {
        let u = write(ArtFiles.example(p)!, "voorbeeld \(p.rawValue).png"); check("voorbeeld \(p) klopt met de uitleg", store.addArt([u], for: p)); let f = store.effects.art(p)!, c = ArtFiles.checks(f)
        check("  controles groen \(c.list.map(\.text))", c.list.allSatisfy(\.isGood)); check("  beeldjes", ArtFiles.load(f)!.frames.count == (p == .click ? 12 : 1)) }
    // Background
    let solid = write(pic(200, 200) { $0.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 200, height: 200)); $0.setFillColor(blue); $0.fillEllipse(in: CGRect(x: 50, y: 50, width: 100, height: 100)); $0.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); $0.fillEllipse(in: CGRect(x: 90, y: 90, width: 20, height: 20)) }, "wit.png")
    store.addArt([solid], for: .click); let before = store.effects.clickImage; check("witte achtergrond gemeld", ArtFiles.checks(before).canClean); store.cleanArt(before)
    let after = store.effects.clickImage, cl = ArtFiles.load(after)!; check("achtergrond weg, midden blijft wit", after != before && px(cl.frames[0], 0, 0)[3] == 0 && px(cl.frames[0], 0.5, 0.5)[3] == 255 && px(cl.frames[0], 0.5, 0.5)[0] > 240 && abs(cl.size.width - 100) < 4)
    check("lijst volgt mee", store.art(.click).contains { $0.file == after } && !store.art(.click).contains { $0.file == before })
    var random = SeededRandom(); let noise = write(pic(64, 64) { c in for x in 0..<64 { for y in 0..<64 { c.setFillColor(CGColor(srgbRed: .random(in: 0...1, using: &random), green: .random(in: 0...1, using: &random), blue: .random(in: 0...1, using: &random), alpha: 1)); c.fill(CGRect(x: x, y: y, width: 1, height: 1)) } } }, "ruis.png")
    store.addArt([noise], for: .click); let nf = store.effects.clickImage; store.cleanArt(nf); check("drukke foto: uitleg in plaats van gaten", store.message != nil && store.effects.clickImage == nf); check("te klein gemeld", !ArtFiles.checks(nf).list[0].isGood); store.message = nil
    // Refusing
    let bad = write(Data("geen plaatje".utf8), "stuk.png"), n = store.state.art.count; check("kapot bestand geweigerd", !store.addArt([bad], for: .trail) && store.message != nil && store.state.art.count == n); store.message = nil
    let big = out.appendingPathComponent("groot.png"); FileManager.default.createFile(atPath: big.path, contents: nil); let h = try! FileHandle(forWritingTo: big); try! h.truncate(atOffset: 25_000_000); try! h.close(); check("te groot geweigerd", !store.addArt([big], for: .trail) && store.message?.contains("20 MB") == true); store.message = nil; try? FileManager.default.removeItem(at: big)
    // Keeping files
    let inTheme = store.effects.trailImage; store.saveTheme(named: "met plaatje"); RunLoop.main.run(until: Date() + 0.8); store.deleteArt(store.state.art.first { $0.file == inTheme }!); store.sweep()
    check("weg uit de lijst, thema houdt het bestand", store.effects.trail == .none && ImageFiles.read(inTheme) != nil); store.undo(); check("ongedaan maken", store.effects.art(.trail) == inTheme)
    let backup = try! store.export(); store.saveNow(); check("teruggelezen", Store().state.effects == store.state.effects && Store().state.art == store.state.art); store.reset(); check("na herstellen leeg", store.state.art.isEmpty); store.restore(from: backup); check("reservekopie heeft de plaatjes", ArtFiles.load(store.effects.trailImage) != nil && !store.state.art.isEmpty)
    // Model
    func scene(_ change: (inout EffectSettings) -> Void, speed: Double = 1500, at: Double = 0.3) -> EffectScene { var m = EffectModel(); m.settings.blur = .off; change(&m.settings); var t = 0.0
        while t < at { m.move(to: CGPoint(x: t * speed, y: 100), time: t); if t == 0 || abs(t - 0.1) < 0.004 { m.click(at: CGPoint(x: 0, y: 0), time: t) }; t += 1 / 120.0 }; return m.scene(time: t, cursorSize: 32) }
    var same = EffectSettings(); same.blur = .strong; let strong = same; same.tuneBlur()
    let a = scene { $0.blur = .strong }.ghosts, b = scene { $0 = same }.ghosts; check("zelf instellen begint precies gelijk", !a.isEmpty && a.map(\.alpha) == b.map(\.alpha) && a.map(\.position) == b.map(\.position)); check("en verandert het voorbeeld niet", strong.blur == .strong)
    let long = scene { $0.blur = .custom; $0.blurTime = 0.2; $0.blurGap = 30; $0.blurTail = 0.2 }.ghosts; check("lengte, ruimte en eindgrootte \(long.count)", long.count > 6 && long.count < 14 && abs(long.last!.scale - 0.2) < 0.01 && long[0].position.x - long.last!.position.x > 200)
    check("begint pas bij hogere snelheid", scene({ $0.blur = .custom; $0.blurFrom = 2000 }).ghosts.allSatisfy { $0.alpha < 0.001 })
    let still = scene { $0.trail = .image; $0.trailImage = "x"; $0.trailSpread = 0; $0.trailAims = true; $0.trailFall = 60 }.stamps; check("trail-plaatje recht, stil en in de richting", !still.isEmpty && still.allSatisfy { abs($0.center.y - 100) < 0.01 && $0.angle == 0 })
    let wide = scene { $0.trail = .sparkles; $0.trailGap = 4 }.dots.count, normal = scene { $0.trail = .sparkles }.dots.count; check("ruimte: minder vonken \(wide) \(normal)", wide * 2 < normal)
    let flat = scene { $0.trail = .line; $0.trailTaper = 0 }.capsules; check("lint blijft even breed", !flat.isEmpty && flat.allSatisfy { abs($0.width - 10) < 0.01 })
    let one = scene { $0.click = .image; $0.clickImage = "x"; $0.clickLife = 2 }.clickStamps; check("één plaatje op de klik", one.count == 2 && one.allSatisfy { $0.center == .zero } && one[0].part > one[1].part)
    let many = scene { $0.click = .image; $0.clickImage = "x"; $0.clickEmojiCount = 6; $0.clickSpread = 3; $0.clickLife = 2 }.clickStamps; check("zes vliegen uit", many.count == 12 && many.allSatisfy { hypot($0.center.x, $0.center.y) > 30 })
    for t in TrailStyle.allCases { for c in ClickStyle.allCases { let s = scene { $0.trail = t; $0.click = c; $0.blur = .custom; $0.trailTaper = 1.4; $0.trailSpread = 4; $0.trailGap = 0.3; $0.trailWidth = 48; $0.trailLife = 2; $0.clickSize = 4; $0.clickCount = 30; $0.clickLife = 4; $0.clickSpin = 2; $0.blurTail = 0 }
        let n = s.ghosts.count + s.capsules.count + s.dots.count + s.stamps.count + s.rings.count + s.pops.count + s.clickStamps.count
        if n > 900 || s.dots.contains(where: { $0.diameter < 0 }) || s.stamps.contains(where: { $0.size < 0 }) || s.pops.contains(where: { $0.size.width < 0 }) { check("uiterste waarden \(t) \(c): \(n)", false) } } }; check("uiterste waarden blijven binnen de perken", true)
    // Drawing
    var e = EffectSettings(); e.blur = .custom; e.blurImage = store.state.art.first { $0.place == .blur }!.file; e.trail = .image; e.trailImage = store.effects.trailImage
    let layers = SceneLayers(scale: 2); layers.frame = CGRect(x: 0, y: 0, width: 600, height: 200); layers.draw(scene { $0 = e }, cursor: CursorFace(image: a1.frames[0], size: CGSize(width: 32, height: 32), hotspot: .zero), settings: e, origin: .zero)
    func pictures(_ l: CALayer) -> Set<ObjectIdentifier> { Set((l.contents as AnyObject?).map { [ObjectIdentifier($0)] } ?? []).union((l.sublayers ?? []).flatMap(pictures)) }
    let seen = pictures(layers.root); check("eigen plaatjes echt getekend", seen.contains(ObjectIdentifier(ArtFiles.load(e.blurImage)!.frames[0])) && seen.contains(ObjectIdentifier(ArtFiles.load(e.trailImage)!.frames[0])))
    let green = ArtFiles.tinted(a1.frames[0], RGBA(0x00FF00)); check("één kleur", px(green, 0.5, 0.5)[1] > 240 && px(green, 0.5, 0.5)[0] < 10 && ArtFiles.tinted(a1.frames[0], RGBA(0x00FF00)) === green)
    // Wallpaper: which film
    let film = "DD7690D7-1B94-4FAA-910C-993C182B6874"; func desk(_ provider: String, _ id: String, _ t: Double) -> [String: Any] { ["Desktop": ["Content": ["Choices": [["Provider": provider, "Configuration": try! PropertyListSerialization.data(fromPropertyList: ["assetID": id], format: .binary, options: 0)]]], "LastUse": Date(timeIntervalSince1970: t)] as [String: Any]] }
    let air = "com.apple.wallpaper.choice.aerials"
    check("film van dit scherm", Wallpaper.asset(in: ["Displays": ["A": desk(air, film, 5), "B": desk(air, UUID().uuidString, 9)]], display: "A") == film)
    check("later een gewone foto: geen film", Wallpaper.asset(in: ["SystemDefault": desk(air, film, 5), "Displays": ["A": desk("com.apple.wallpaper.choice.image", film, 9)]], display: "A") == nil)
    check("rare inhoud: geen film", Wallpaper.asset(in: ["Desktop": 3], display: nil) == nil && Wallpaper.asset(in: "x", display: nil) == nil && Wallpaper.asset(in: ["X": desk(air, "../../geheim", 1)], display: nil) == nil)
    // Old file and reset
    let old = try! AppState.decode(Data(#"{"prefs":{"language":"english"},"effects":{"blur":"strong","trail":"line"}}"#.utf8)); check("oud bestand", old.effects.trailGap == 1 && old.effects.blur == .strong && old.art.isEmpty)
    store.effects.trailGap = 3; store.effects.trailWidth = 40; store.resetDetails(.trail); check("standaardwaarden", store.effects.trailGap == 1 && store.effects.trailWidth == 10 && store.effects.trail == .image)
    for _ in 0..<40 { store.surprise(); if store.effects.trail == .image || store.effects.click == .image { check("verras me kiest geen leeg plaatje", false) } }
    SystemCursor.shared.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
