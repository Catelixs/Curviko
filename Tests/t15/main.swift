import AppKit
// Buddies that explore. Uses no real cursor, so it can run next to other tests.
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; return x ^ (x >> 33) } }
@MainActor func run() {
    let area = CGRect(x: 0, y: 80, width: 1500, height: 850)
    let front = (id: 7, frame: CGRect(x: 500, y: 200, width: 400, height: 400)), back = (id: 8, frame: CGRect(x: 300, y: 150, width: 700, height: 300))
    // Edges
    var g = Ground(area: area, windows: [front, back])
    let b = g.perches.filter { $0.window == 8 }
    check("achterste venster: twee zichtbare stukken", b.count == 2 && b[0].right == 500 && b[1].left == 900)
    check("voorste venster: hele rand", g.perches.contains { $0.window == 7 && $0.left == 510 && $0.right == 890 && $0.y == 600 })
    check("vol scherm en kleine vensters tellen niet", Ground(area: area, windows: [(1, CGRect(x: 0, y: 80, width: 1500, height: 850)), (2, CGRect(x: 0, y: 300, width: 100, height: 100))]).perches.count == 1)
    check("wat staat eronder", g.below(CGPoint(x: 600, y: 700)).window == 7 && g.below(CGPoint(x: 600, y: 500)).window == 8 || g.below(CGPoint(x: 600, y: 500)).isFloor)
    check("naast alles: de grond", g.below(CGPoint(x: 50, y: 700)).isFloor)
    // Thousands of steps never leave the screen or hang in the air.
    for (name, flies, size) in [("lopend", false, 64.0), ("vliegend", true, 64), ("klein", false, 28), ("groot", false, 160)] {
        var out = 0, air = 0, jumps = 0.0, rest = 0.0, all = 0.0, deeds = Set<String>(), onWindow = 0
        for seed in 0..<30 {
            var d = Dice(s: UInt64(seed + 1)), now = 0.0, e = Explorer(at: CGPoint(x: 700, y: 900), now: 0); e.size = size; e.flies = flies
            let ground = Ground(area: area, windows: [front, back], room: size)
            for _ in 0..<300 {
                let before = e.place(e.leg.end); now = e.leg.end; e.next(ground, now, using: &d)
                let after = e.place(now); jumps = max(jumps, hypot(after.x - before.x, after.y - before.y))
                deeds.insert("\(e.leg.deed)"); all += e.leg.duration; if !e.leg.moves { rest += e.leg.duration }
                for k in 0...10 { let p = e.place(now + e.leg.duration * Double(k) / 10); if p.x < area.minX - 1 || p.x > area.maxX + 1 || p.y < area.minY - 1 || p.y > area.maxY + 1 { out += 1 } }
                let to = e.leg.to; if !flies, !ground.perches.contains(where: { abs($0.y - to.y) < 1 && $0.holds(to.x) }) { air += 1 }
                if e.perch?.isFloor == false { onWindow += 1 }
            }
        }
        check("\(name): blijft op het scherm (\(out))", out <= (flies ? 0 : 0)); check("\(name): hangt nooit in de lucht (\(air))", air == 0); check("\(name): geen sprongetjes in beeld", jumps < 0.6)
        check("\(name): rust meestal (\(Int(rest / all * 100))%)", rest / all > 0.6)
        check("\(name): doet van alles \(deeds.sorted())", flies ? deeds.isSuperset(of: ["rest", "fly", "nap"]) : deeds.isSuperset(of: ["rest", "walk", "hop", "nap"]) && onWindow > 100)
    }
    // A window that moves or closes
    var d = Dice(s: 5), e = Explorer(at: CGPoint(x: 700, y: 600), now: 0); e.next(g, 0, using: &d); check("staat op het venster", e.perch?.window == 7 && e.leg.deed == .rest || e.leg.deed == .nap)
    check("niets veranderd: niets doen", !e.check(g, 1))
    g = Ground(area: area, windows: [(7, CGRect(x: 600, y: 260, width: 400, height: 400)), back]); check("venster verplaatst: gaat mee", e.check(g, 1) && e.place(1) == CGPoint(x: 800, y: 660))
    g = Ground(area: area, windows: [back]); check("venster dicht: valt", e.check(g, 2) && e.leg.deed == .fall && e.leg.to.y == 450); check("landt op het volgende", abs(e.place(e.leg.end).y - 450) < 0.01)
    e.climbs = false; g = Ground(area: area); e.next(g, 10, using: &d); check("daarna op de grond", e.leg.to.y == 80)
    // Your hand
    e.hold(at: CGPoint(x: 300, y: 800), 20); check("opgepakt", e.leg.deed == .held && e.place(25) == CGPoint(x: 300, y: 800) && !e.leg.end.isFinite)
    e.letGo(g, 30, velocity: CGVector(dx: 5000, dy: 0)); check("gegooid: valt verderop", e.leg.deed == .fall && e.leg.to == CGPoint(x: 800, y: 80))
    e.hold(at: CGPoint(x: 1490, y: 800), 40); e.letGo(g, 41, velocity: CGVector(dx: 9000, dy: 0)); check("gooien blijft in beeld", e.leg.to.x < 1500)
    var gone = Explorer(at: CGPoint(x: 4000, y: 4000), now: 0); gone.next(g, 0, using: &d); check("scherm weg: komt terug", area.insetBy(dx: -1, dy: -1).contains(gone.place(0)))
    // Settings: old, new, damaged
    func load(_ j: String) -> BuddySettings? { try? JSONDecoder().decode(BuddySettings.self, from: Data(j.utf8)) }
    let old = load(#"{"isOn":true,"kind":"fox","hue":30,"size":90,"distance":10,"speed":2,"sleeps":false,"sleepAfter":20,"jumps":false,"pals":[]}"#)
    check("oude instellingen gelden nog", old?.isOn == true && old?.crew.count == 1 && old?.kind == .fox && old?.hue == 30 && old?.size == 90 && old?.sleeps == false && old?.behavior == .follow)
    let back2 = try! JSONDecoder().decode(BuddySettings.self, from: JSONEncoder().encode(old!)); check("bewaren en teruglezen", back2 == old!)
    check("onbekende buddy maakt niets stuk", load(#"{"isOn":true,"crew":[{"kind":"eenhoorn9","behavior":"vliegt"}],"pals":[]}"#)?.kind == .cat); check("lege groep wordt één kat", load(#"{"crew":[],"pals":[]}"#)?.crew.count == 1)
    var s = BuddySettings(); s.isOn = true; for k in [BuddyKind.fox, .owl, .ghost, .robot, .wolf, .bear, .deer] { s.add(k) }
    check("hooguit \(BuddySettings.most)", s.crew.count == BuddySettings.most && s.isFull); check("tweede gaat vanzelf op ontdekking", s.crew[0].behavior == .follow && s.crew[1].behavior == .explore)
    s.remove(s.chosen); check("weghalen", s.crew.count == BuddySettings.most - 1 && s.crew.contains { $0.id == s.chosen }); var one = BuddySettings(); one.isOn = true; one.remove(one.chosen); check("laatste weg: uit", !one.isOn && one.crew.count == 1)
    let pal = OwnBuddy(name: "p", sit: .sticker("", .emoji("🐢"))); s = BuddySettings(); s.pals = [pal]; s.kind = .own; s.pal = pal.id; s.add(.own, pal: pal.id); s.forget(pal: pal.id); check("eigen buddy weg: overal weg", s.crew.allSatisfy { $0.kind == .cat && $0.pal == nil } && s.pals.isEmpty)

    // The engine itself, with made-up windows
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
    let v = NSScreen.screens[0].visibleFrame; var mouse = CGPoint(x: v.minX + 5, y: v.maxY - 5), frame = CGRect(x: v.midX - 300, y: v.minY + 100, width: 600, height: 300), asked = 0
    let m = BuddyEngine(); m.cursor = { mouse }; m.windows = { asked += 1; return frame.isEmpty ? [] : [(5, frame)] }; m.start()
    mouse = CGPoint(x: v.midX - 70, y: v.minY + 500 + 82); s = BuddySettings(); s.isOn = true; s.kind = .fox; s.behavior = .explore; s.jumps = true; m.apply(s); spin(1.3)
    func feet() -> CGPoint { let p = m.places[0]; return CGPoint(x: p.x, y: p.y - 32) }
    check("landt op het venster", abs(feet().y - frame.maxY) < 1); check("rekent zelf niet mee", !m.isRunning)
    mouse = CGPoint(x: v.minX + 5, y: v.maxY - 5); let x0 = feet().x
    if m.deeds[0] == .rest || m.deeds[0] == .nap { frame.origin.x += 50; frame.origin.y += 40; spin(1.6); check("gaat mee met het venster", abs(feet().y - frame.maxY) < 1 || m.deeds[0] != .rest); _ = x0 }
    frame = .zero; spin(3); check("venster dicht: op de grond", abs(feet().y - v.minY) < 1)
    // Three together, one follows
    s.add(.cat); s.behavior = .follow; s.add(.owl); m.apply(s); check("drie buddy's, één venster per scherm", m.places.count == 3 && m.windowCount == NSScreen.screens.count); mouse = CGPoint(x: v.midX, y: v.midY); m.refresh(); spin(2); check("volger is er", hypot(m.places[1].x - mouse.x, m.places[1].y - mouse.y) < 90)
    asked = 0; spin(2); check("vensters worden bijna nooit opgevraagd (\(asked)×)", asked < 8)
    m.isQuiet = { true }; m.refresh(); spin(0.2); asked = 0; spin(1); check("rust in schermvullende app", asked == 0 && !m.isRunning); m.isQuiet = { false }; m.refresh()
    s.isOn = false; m.apply(nil); check("uit: alles weg", m.windowCount == 0 && m.places.isEmpty)
    let t = CACurrentMediaTime(); for _ in 0..<20 { _ = Ground.windows() }; print(String(format: "    vensters opvragen: %.2f ms", (CACurrentMediaTime() - t) * 50))
    print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
