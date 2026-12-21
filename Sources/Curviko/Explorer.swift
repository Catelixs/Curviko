import AppKit

/// Something a buddy can stand on: the bottom of the screen or the visible top edge of a window.
struct Perch: Hashable {
    /// The number of the window; 0 is the bottom of the screen.
    var window: Int
    var left: Double, right: Double, y: Double
    var isFloor: Bool { window == 0 }
    func holds(_ x: Double) -> Bool { x >= left && x <= right }
    func clamped(_ x: Double) -> Double { min(max(x, left), right) }
}

/// What one screen looks like to a buddy.
struct Ground {
    /// Without the menu bar and the Dock.
    var area: CGRect
    var perches: [Perch]
    var floor: Perch { Perch(window: 0, left: area.minX, right: area.maxX, y: area.minY) }

    /// `windows` run from front to back. A window in front hides the edges behind it, so nobody stands on something you cannot see.
    init(area: CGRect, windows: [(id: Int, frame: CGRect)] = [], room: Double = 64) {
        self.area = area
        perches = [Perch(window: 0, left: area.minX, right: area.maxX, y: area.minY)]
        for (i, w) in windows.enumerated() {
            let y = w.frame.maxY
            guard w.frame.width >= 160, w.frame.height >= 60, y > area.minY + room, y + room <= area.maxY else { continue }
            var parts: [(Double, Double)] = [(max(w.frame.minX + 10, area.minX), min(w.frame.maxX - 10, area.maxX))]
            for front in windows[..<i] where front.frame.minY <= y && front.frame.maxY > y {
                parts = parts.flatMap { l, r -> [(Double, Double)] in
                    if front.frame.maxX <= l || front.frame.minX >= r { return [(l, r)] }
                    return [(l, front.frame.minX), (front.frame.maxX, r)]
                }
            }
            for (l, r) in parts where r - l >= room { perches.append(Perch(window: w.id, left: l, right: r, y: y)) }
        }
    }

    /// The first thing under a point.
    func below(_ p: CGPoint) -> Perch {
        perches.filter { $0.y <= p.y + 0.5 && $0.holds(p.x) }.max { $0.y < $1.y } ?? floor
    }

    /// The windows of all apps, front to back. Only their place, so this needs no permission.
    static func windows() -> [(id: Int, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let top = NSScreen.screens.first?.frame.height ?? 0
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1, let id = w[kCGWindowNumber as String] as? Int,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: dict) else { return nil }
            return (id, CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height))
        }
    }
}

/// A buddy that goes its own way. It plans one step at a time, and the window server plays that step: while it walks, the app has nothing to do.
/// Only arithmetic, so it can be tested without a screen.
struct Explorer {
    enum Deed { case rest, nap, walk, hop, fall, fly, held }
    struct Leg {
        var deed: Deed
        var from: CGPoint, to: CGPoint
        var start: Double, duration: Double
        /// How far a hop goes above the straight line.
        var lift = 0.0
        var end: Double { start + duration }

        /// The place of its feet.
        func place(_ now: Double) -> CGPoint {
            guard duration > 0 else { return to }
            let p = min(max((now - start) / duration, 0), 1)
            switch deed {
            case .rest, .nap, .held: return to
            case .walk: return CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p)
            case .hop: return CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p + lift * 4 * p * (1 - p))
            case .fall: return CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p * p)
            case .fly:
                let e = p * p * (3 - 2 * p)
                return CGPoint(x: from.x + (to.x - from.x) * e, y: from.y + (to.y - from.y) * e + lift * sin(p * .pi))
            }
        }
        var moves: Bool { ![.rest, .nap, .held].contains(deed) }
    }

    private(set) var leg: Leg
    private(set) var perch: Perch?
    private(set) var looksLeft = false
    var size = 64.0, speed = 1.0
    var flies = false, climbs = true, sleeps = true
    private var rests = 0

    init(at p: CGPoint, now: Double) { leg = Leg(deed: .rest, from: p, to: p, start: now, duration: 0) }

    func place(_ now: Double) -> CGPoint { leg.place(now) }
    /// The part of the screen it fills.
    func body(_ now: Double) -> CGRect {
        let p = place(now)
        return CGRect(x: p.x - size / 2, y: p.y, width: size, height: size)
    }

    private mutating func go(_ deed: Deed, to: CGPoint, at now: Double, _ duration: Double, lift: Double = 0) {
        let from = place(now)
        if abs(to.x - from.x) > 1 { looksLeft = to.x < from.x }
        leg = Leg(deed: deed, from: from, to: to, start: now, duration: duration, lift: lift)
    }

    /// What it does after the step that has ended.
    mutating func next<R: RandomNumberGenerator>(_ ground: Ground, _ now: Double, using r: inout R) {
        let p = place(now)
        // First back into sight, for example after a change of screens.
        guard ground.area.insetBy(dx: -1, dy: -1).contains(p) else {
            let x = min(max(p.x, ground.area.minX), ground.area.maxX), y = min(max(p.y, ground.area.minY), ground.area.maxY)
            leg = Leg(deed: .rest, from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: y), start: now, duration: 0.05)
            return
        }
        if flies { return flutter(ground, now, using: &r) }
        let here = ground.below(p)
        guard p.y - here.y < 1.5 else { return fall(ground, now) }
        perch = here
        // Mostly it sits still. That is restful for you and for the battery.
        if leg.moves || rests == 0 || Double.random(in: 0..<1, using: &r) < 0.25 { return rest(p, now, using: &r) }
        rests = 0
        let others = !climbs ? [] : ground.perches.filter { q in
            guard q != here else { return false }
            let x = q.clamped(p.x)
            return abs(x - p.x) < 420 && q.y - p.y < 520 && q.right - q.left > size * 0.6
        }
        if let q = others.randomElement(using: &r), Double.random(in: 0..<1, using: &r) < 0.45 {
            let side = size * 0.3, a = max(q.left + side, p.x - 420), b = min(q.right - side, p.x + 420)
            return hop(to: CGPoint(x: a < b ? Double.random(in: a...b, using: &r) : q.clamped(p.x), y: q.y), now)
        }
        let edge = min(size * 0.35, (here.right - here.left) / 2), a = max(here.left + edge, p.x - 520), b = min(here.right - edge, p.x + 520)
        guard a < b else { return rest(p, now, using: &r) }
        var x = Double.random(in: a...b, using: &r)
        // A step of nothing looks like a mistake.
        if abs(x - p.x) < size { x = p.x - a > b - p.x ? max(a, p.x - size * 1.5) : min(b, p.x + size * 1.5) }
        go(.walk, to: CGPoint(x: x, y: here.y), at: now, max(abs(x - p.x) / pace, 0.1))
    }

    /// Points in a second. A large buddy takes larger steps.
    private var pace: Double { 60 * max(speed, 0.1) * min(max(size / 64, 0.6), 1.8) }

    private mutating func rest<R: RandomNumberGenerator>(_ p: CGPoint, _ now: Double, using r: inout R) {
        rests += 1
        let naps = sleeps && Double.random(in: 0..<1, using: &r) < 0.12
        go(naps ? .nap : .rest, to: p, at: now, naps ? Double.random(in: 20...60, using: &r) : Double.random(in: 2.5...8, using: &r))
    }

    private mutating func flutter<R: RandomNumberGenerator>(_ ground: Ground, _ now: Double, using r: inout R) {
        let p = place(now)
        if leg.moves || rests == 0 || Double.random(in: 0..<1, using: &r) < 0.2 { return rest(p, now, using: &r) }
        rests = 0
        let area = ground.area.insetBy(dx: size / 2, dy: 0)
        guard area.width > 0, area.height > size else { return rest(p, now, using: &r) }
        var to = CGPoint(x: Double.random(in: max(area.minX, p.x - 600)...max(area.minX, min(area.maxX, p.x + 600)), using: &r), y: Double.random(in: area.minY...(area.maxY - size), using: &r))
        if climbs, Double.random(in: 0..<1, using: &r) < 0.4, let q = ground.perches.filter({ !$0.isFloor }).randomElement(using: &r) { to = CGPoint(x: q.clamped(to.x), y: q.y) }
        go(.fly, to: to, at: now, max(hypot(to.x - p.x, to.y - p.y) / (pace * 1.6), 0.4), lift: size * 0.25)
    }

    private mutating func hop(to: CGPoint, _ now: Double) {
        let p = place(now), up = max(to.y - p.y, 0), lift = up / 2 + size * 0.5 + abs(to.x - p.x) * 0.06
        go(.hop, to: to, at: now, min(max(0.35 + hypot(to.x - p.x, to.y - p.y) / 620, 0.45), 1.3), lift: lift)
    }

    /// Down to the first thing under it. `drift` is where a throw takes it.
    mutating func fall(_ ground: Ground, _ now: Double, drift: Double = 0) {
        let p = place(now), x = min(max(p.x + drift, ground.area.minX + size * 0.3), ground.area.maxX - size * 0.3)
        let q = ground.below(CGPoint(x: x, y: p.y)), d = max(p.y - q.y, 0)
        go(.fall, to: CGPoint(x: x, y: q.y), at: now, min(max(sqrt(2 * d / 2600), 0.12), 1.2))
        rests = 0
    }

    /// Whether what it stands on, or is walking on, moved away. Follows a window that was dragged and falls when it is gone.
    mutating func check(_ ground: Ground, _ now: Double) -> Bool {
        guard !flies, let old = perch, !old.isFloor, leg.deed == .rest || leg.deed == .nap || leg.deed == .walk else { return false }
        let p = place(now), same = ground.perches.filter { $0.window == old.window }
        if same.contains(where: { abs($0.y - old.y) < 1 && $0.holds(p.x) && $0.holds(leg.to.x) }) { return false }
        // Along with the window, as long as its place on it can still be seen.
        if let q = same.min(by: { abs($0.left - old.left) < abs($1.left - old.left) }) {
            let x = p.x + (q.left - old.left)
            if q.holds(x) {
                perch = q
                let to = CGPoint(x: x, y: q.y)
                leg = Leg(deed: .rest, from: to, to: to, start: now, duration: 2)
                rests = 1
                return true
            }
        }
        perch = nil
        fall(ground, now)
        return true
    }

    // MARK: Your hand

    /// Stands still, because the mouse is on it.
    mutating func wait(_ now: Double) {
        guard leg.deed != .held else { return }
        let p = place(now)
        leg = Leg(deed: .rest, from: p, to: p, start: now, duration: 1.5)
        rests = 1
    }
    mutating func hold(at p: CGPoint, _ now: Double) {
        if abs(p.x - leg.to.x) > 2 { looksLeft = p.x < leg.to.x }
        perch = nil
        leg = Leg(deed: .held, from: p, to: p, start: now, duration: .infinity)
    }
    mutating func letGo(_ ground: Ground, _ now: Double, velocity: CGVector) {
        let p = place(now)
        leg = Leg(deed: .rest, from: p, to: p, start: now, duration: 0)
        if flies { rests = 1; leg.duration = 2 } else { fall(ground, now, drift: min(max(velocity.dx * 0.25, -500), 500)) }
    }
    mutating func look(at x: Double, _ now: Double) { if !leg.moves { looksLeft = x < place(now).x } }
}
