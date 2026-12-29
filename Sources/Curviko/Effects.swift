import AppKit
import SwiftUI
import QuartzCore

/// Everything visible in one frame, in global screen coordinates.
struct EffectScene {
    /// `part` runs from 0 at the cursor to 1 at the end; nil is a copy of the cursor in a trail.
    struct Ghost { var position: CGPoint, alpha: Double, scale = 1.0, part: Double? = nil }
    struct Capsule { var from: CGPoint, to: CGPoint, width: Double, color: RGBA }
    struct Dot { var center: CGPoint, diameter: Double, color: RGBA, alpha: Double }
    struct Ring { var center: CGPoint, diameter: Double, alpha: Double, color: RGBA, width: Double, isSquare = false }
    struct Piece { var center: CGPoint, size: CGSize, angle: Double, color: RGBA, alpha: Double, corner: Double }
    struct Stamp { var center: CGPoint, size: Double, angle: Double, alpha: Double
        /// Seconds since it appeared, and the part of its life that is over.
        var age = 0.0, part = 0.0
    }
    var ghosts: [Ghost] = []
    var capsules: [Capsule] = []
    var dots: [Dot] = []
    var stamps: [Stamp] = []
    // Clicks
    var rings: [Ring] = []
    var pops: [Piece] = []
    var clickStamps: [Stamp] = []
    /// 0...1 for everything except the clicks.
    var fade = 1.0
    var isEmpty: Bool { ghosts.isEmpty && capsules.isEmpty && dots.isEmpty && stamps.isEmpty && rings.isEmpty && pops.isEmpty && clickStamps.isEmpty }
}

/// Repeatable, so a still preview always looks the same.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64 = 1) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Finds screens that are filled by one app, such as games, films and presentations.
enum FullScreen {
    private typealias ConnectionFn = @convention(c) () -> Int32
    private typealias CurrentSpaceFn = @convention(c) (Int32, CFString) -> UInt64
    private typealias SpaceTypeFn = @convention(c) (Int32, UInt64) -> Int32
    private static func load<T>(_ name: String, _ type: T.Type) -> T? {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW), let p = dlsym(lib, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }
    private static let connection = load("SLSMainConnectionID", ConnectionFn.self)?() ?? 0
    private static let currentSpace = load("SLSManagedDisplayGetCurrentSpace", CurrentSpaceFn.self)
    private static let spaceType = load("SLSSpaceGetType", SpaceTypeFn.self)

    /// macOS gives a full-screen window a space of its own, of type 4.
    private static func hasFullScreenSpace(_ screen: NSScreen) -> Bool {
        guard let currentSpace, let spaceType,
              let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let name = CFUUIDCreateString(nil, uuid) else { return false }
        return spaceType(connection, currentSpace(connection, name)) == 4
    }

    /// Some games cover the screen with an ordinary window instead. Only window positions are read,
    /// no names or contents, so this needs no permission.
    static func frames(coveredBy pid: pid_t) -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let windows = list.compactMap { w -> CGRect? in
            guard w[kCGWindowOwnerPID as String] as? pid_t == pid, let layer = w[kCGWindowLayer as String] as? Int, layer >= 0,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: dict)
        }
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.filter { screen in
            let f = screen.frame
            let area = CGRect(x: f.minX, y: mainHeight - f.maxY, width: f.width, height: f.height)
            return hasFullScreenSpace(screen) || windows.contains { $0.contains(area) }
        }.map(\.frame)
    }
}

/// Turns mouse positions into a scene. Knows nothing about windows, so it can be tested on its own.
struct EffectModel {
    /// `s` is the distance walked so far, which gives every dot a fixed place on the path.
    struct Sample { var p: CGPoint, t: Double, s = 0.0 }
    private struct Spark { var p: CGPoint, v: CGVector, born: Double, life: Double, size: Double, hue: Double, heading: Double }
    private struct Click { var p: CGPoint, t: Double, isRight: Bool, number: Int }

    var settings = EffectSettings()
    /// Slow movement stays sharp. Previews are small and slow, so they switch this off.
    var needsSpeed = true
    var shutterScale = 1.0
    private var shutter: Double { (settings.blur == .custom ? settings.blurTime : settings.blur.shutter) * shutterScale }
    private var random = SeededRandom()
    private(set) var samples: [Sample] = []
    private var sparks: [Spark] = []
    private var clicks: [Click] = []
    private var sparkDistance = 0.0
    /// Where the mouse was last, so one that lies still does not start a new path.
    private var place: CGPoint?
    // Shaking: sharp turns back, shortly after each other.
    private var heading = CGVector.zero
    private var run = 0.0
    private var turns: [Double] = []
    private var shakesUntil = -1.0
    private(set) var fade = 1.0
    private var lastMove: Double?
    private var clickCounter = 0
    private var clickLife: Double { (settings.click == .emoji || settings.click == .image || settings.click == .echo ? 0.7 : settings.click == .confetti ? 0.9 : 0.45) * settings.clickLife }

    var isIdle: Bool { samples.isEmpty && sparks.isEmpty && clicks.isEmpty }

    mutating func click(at p: CGPoint, time: Double, isRight: Bool = false) {
        guard settings.enabled && settings.click != .none else { return }
        clickCounter += 1
        clicks.append(Click(p: p, t: time, isRight: isRight, number: clickCounter))
        // Wild clicking should not pile up layers.
        if clicks.count > 8 { clicks.removeFirst() }
    }

    mutating func move(to p: CGPoint, time: Double) {
        guard settings.enabled else { clear(); return }
        if let last = samples.last {
            let d = hypot(p.x - last.p.x, p.y - last.p.y)
            if d > 0 {
                samples.append(Sample(p: p, t: time, s: last.s + d))
                watchForShake(CGVector(dx: p.x - last.p.x, dy: p.y - last.p.y), distance: d, time: time)
                if let shower { emit(shower, from: last, to: p, distance: d, time: time) }
            }
        } else if p != place {
            samples.append(Sample(p: p, t: time))
        }
        place = p
        // Effects drawn at normal size look wrong around the enlarged cursor, so they step aside and come back softly.
        let passed = time - (lastMove ?? -.infinity)
        lastMove = time
        fade = time < shakesUntil ? max(fade - passed / 0.1, 0) : min(fade + passed / 0.35, 1)
        let keep = max(shutter, settings.trail == .none ? 0 : settings.trailLife)
        // A few older points stay: the end of a line shrinks evenly, and its curve does not change.
        if let last = samples.last, time - last.t > keep { samples = [] }
        if let i = samples.firstIndex(where: { time - $0.t <= keep }), i > 3 { samples.removeFirst(i - 3) }
        sparks.removeAll { time - $0.born > $0.life }
        let life = clickLife
        clicks.removeAll { time - $0.t > life }
    }

    private mutating func watchForShake(_ step: CGVector, distance: Double, time: Double) {
        if step.dx * heading.dx + step.dy * heading.dy < 0 {
            if run > 40 { turns.append(time) }
            run = 0
        }
        run += distance
        heading = step
        turns.removeAll { time - $0 > 0.6 }
        // macOS shrinks the cursor again about half a second after the last turn.
        if turns.count >= 3 { shakesUntil = time + 0.6 }
    }

    mutating func clear() { samples = []; sparks = []; clicks = [] }

    /// How a trail of loose pieces is sown: distance between the pieces, how many at most, size and life.
    private struct Shower { var gap: Double, most: Int, size: ClosedRange<Double>, life: ClosedRange<Double> }
    private var shower: Shower? {
        switch settings.trail {
        case .emoji, .image: return Shower(gap: max(settings.trailWidth * 1.6, 12), most: 60, size: 0.25...0.7, life: 0.8...1.8)
        case .sparkles: return Shower(gap: 9, most: 160, size: 0.25...0.7, life: 0.8...1.8)
        case .comet: return Shower(gap: 16, most: 80, size: 0.12...0.35, life: 0.7...1.6)
        case .stars: return Shower(gap: max(settings.trailWidth * 1.3, 12), most: 60, size: 0.5...1.2, life: 1...2)
        case .bubbles: return Shower(gap: max(settings.trailWidth * 1.2, 12), most: 60, size: 0.5...1.3, life: 1...2)
        default: return nil
        }
    }

    private mutating func emit(_ k: Shower, from a: Sample, to b: CGPoint, distance: Double, time: Double) {
        // At most 12 pieces per frame, also when the mouse flies.
        let gap = max(k.gap * max(settings.trailGap, 0.2), distance / 12)
        var at = max(gap - sparkDistance, 0)
        sparkDistance += distance
        while at <= distance {
            sparkDistance = distance - at
            let f = at / distance
            at += gap
            guard sparks.count < k.most else { continue }
            // Born at the moment the mouse was really there, so pieces do not appear in groups.
            sparks.append(Spark(p: CGPoint(x: a.p.x + (b.x - a.p.x) * f, y: a.p.y + (b.y - a.p.y) * f),
                                v: CGVector(dx: Double(Int.random(in: -45...45, using: &random)) * settings.trailSpread, dy: Double(Int.random(in: -30...50, using: &random)) * settings.trailSpread),
                                born: time - (1 - f) * min(time - a.t, 0.05), life: settings.trailLife * .random(in: k.life, using: &random),
                                size: settings.trailWidth * .random(in: k.size, using: &random), hue: .random(in: 0...1, using: &random), heading: atan2(b.y - a.p.y, b.x - a.p.x)))
        }
    }

    /// A point between two samples, `u` from the older to the newer. A Catmull-Rom curve keeps fast movements round.
    /// Smoothing takes the small steps out that a mouse makes, which a wide line would show.
    private func point(_ i: Int, _ u: Double) -> CGPoint {
        func at(_ k: Int) -> CGPoint {
            let k = min(max(k, 0), samples.count - 1)
            guard k > 0, k < samples.count - 1 else { return samples[k].p }
            let a = samples[k - 1].p, b = samples[k].p, c = samples[k + 1].p
            return CGPoint(x: (a.x + 2 * b.x + c.x) / 4, y: (a.y + 2 * b.y + c.y) / 4)
        }
        let a = at(i - 2), b = at(i - 1), c = at(i), d = at(i + 1)
        func curve(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u)
        }
        return CGPoint(x: curve(a.x, b.x, c.x, d.x), y: curve(a.y, b.y, c.y, d.y))
    }

    /// Points along the recent path, newest first, at equal distances and no older than `age`.
    func path(age: Double, time: Double, spacing: Double, limit: Int) -> [(p: CGPoint, age: Double)] {
        guard samples.count > 1, let newest = samples.last, time - newest.t < age else { return [] }
        var fine: [(p: CGPoint, age: Double)] = [(newest.p, time - newest.t)], total = 0.0
        walk: for i in stride(from: samples.count - 1, to: 0, by: -1) {
            let a = samples[i - 1], b = samples[i], steps = min(max(Int((b.s - a.s) / 4), 1), 24)
            for k in 1...steps {
                let u = 1 - Double(k) / Double(steps), old = fine[fine.count - 1]
                var new = (p: point(i, u), age: time - (a.t + (b.t - a.t) * u))
                let isEnd = new.age >= age
                if isEnd {
                    // Cut exactly at the age, between two points.
                    let f = new.age > old.age ? (age - old.age) / (new.age - old.age) : 1
                    new = (CGPoint(x: old.p.x + (new.p.x - old.p.x) * f, y: old.p.y + (new.p.y - old.p.y) * f), age)
                }
                total += hypot(new.p.x - old.p.x, new.p.y - old.p.y)
                fine.append(new)
                if isEnd { break walk }
            }
        }
        guard total > 0 else { return [] }
        let gap = max(spacing, total / Double(limit - 1))
        var result = [fine[0]], walked = 0.0
        for i in 1..<fine.count {
            let a = fine[i - 1], b = fine[i], d = hypot(b.p.x - a.p.x, b.p.y - a.p.y)
            guard d > 0 else { continue }
            var at = gap - walked
            while at <= d {
                let f = at / d
                result.append((CGPoint(x: a.p.x + (b.p.x - a.p.x) * f, y: a.p.y + (b.p.y - a.p.y) * f), a.age + (b.age - a.age) * f))
                at += gap
            }
            walked = d - (at - gap)
        }
        // Without the last bit the end of a line would jump from piece to piece.
        if walked > 0.5 { result.append(fine[fine.count - 1]) }
        return result
    }

    /// Fixed places on the path, so dots and shadows stay where they are and fade there.
    /// On a long path every second one fades away (`strength`), so their number never jumps.
    func marks(age: Double, time: Double, spacing: Double, limit: Int) -> [(p: CGPoint, age: Double, strength: Double)] {
        guard samples.count > 1, let first = samples.first, let newest = samples.last, spacing > 0 else { return [] }
        let crowd = max(log2((newest.s - first.s) / spacing / Double(limit)), 0), step = Int(pow(2, crowd.rounded(.down))), rest = crowd - crowd.rounded(.down)
        var result: [(p: CGPoint, age: Double, strength: Double)] = [], i = 1
        var n = (Int((first.s / spacing).rounded(.up)) + step - 1) / step * step
        while Double(n) * spacing <= newest.s {
            let s = Double(n) * spacing
            while i < samples.count - 1, samples[i].s < s { i += 1 }
            let a = samples[i - 1], b = samples[i], u = min(max((s - a.s) / max(b.s - a.s, 0.001), 0), 1), old = time - (a.t + (b.t - a.t) * u)
            if old < age { result.append((point(i, u), old, n % (step * 2) == 0 ? 1 : 1 - rest)) }
            n += step
        }
        return result
    }

    private func color(_ f: Double, time: Double) -> RGBA {
        guard settings.rainbow else { return settings.trailStart.mixed(with: settings.trailEnd, f) }
        let h = (f * 0.8 + time * 0.4).truncatingRemainder(dividingBy: 1)
        func channel(_ o: Double) -> Double { min(max(abs((h * 6 + o).truncatingRemainder(dividingBy: 6) - 3) - 1, 0), 1) }
        return RGBA(r: channel(0), g: channel(4), b: channel(2), a: 1)
    }

    func scene(time: Double, cursorSize: Double) -> EffectScene {
        var s = EffectScene()
        s.fade = fade
        guard settings.enabled else { return s }
        let life = settings.trailLife, width = settings.trailWidth, taper = settings.trailTaper, fall = settings.trailFall
        switch settings.trail {
        case .none: break
        case .emoji, .image:
            let isImage = settings.trail == .image
            for k in sparks {
                let a = time - k.born, f = min(a / k.life, 1)
                let at = CGPoint(x: k.p.x + k.v.dx * a, y: k.p.y + k.v.dy * a + (fall - 60) * a * a)
                let size: Double = (width * (isImage ? 2.4 : 1.4) + k.size) * max(1 - f * 0.4 * taper, 0) * grown(a)
                let angle: Double = isImage && settings.trailAims ? k.heading : (k.hue - 0.5) * 1.6 * settings.trailTurn
                s.stamps.append(.init(center: at, size: size, angle: angle, alpha: settings.trailOpacity * (1 - f * f), age: a, part: f))
            }
        case .sparkles: addSparks(to: &s, time: time)
        case .line: addLine(to: &s, time: time)
        case .comet:
            addSparks(to: &s, time: time)
            addLine(to: &s, time: time)
        case .dots:
            for m in marks(age: life, time: time, spacing: max(width * 1.3, 4) * max(settings.trailGap, 0.2), limit: 100) {
                let f = m.age / life
                s.dots.append(.init(center: m.p, diameter: width * max(1 - f * 0.7 * taper, 0) * grown(m.age), color: color(f, time: time), alpha: settings.trailOpacity * (1 - f) * m.strength))
            }
        case .stars:
            for k in sparks {
                // Four rays: two thin bars across each other. They twinkle, each at its own moment.
                let a = time - k.born, f = min(a / k.life, 1), twinkle = 0.7 + 0.3 * sin(a * 11 + k.hue * 20)
                let less: Double = max(1 - f * 0.5 * taper, 0), size: Double = k.size * twinkle * less * grown(a)
                let c = color(k.hue, time: time), alpha: Double = settings.trailOpacity * (1 - f * f) * fade
                let at = CGPoint(x: k.p.x + k.v.dx * a * 0.35, y: k.p.y + k.v.dy * a * 0.35 + fall * a * a)
                for angle in [0, Double.pi / 2] { s.pops.append(.init(center: at, size: CGSize(width: size * 1.5, height: size * 0.18), angle: angle, color: c, alpha: alpha, corner: size * 0.09)) }
                s.pops.append(.init(center: at, size: CGSize(width: size * 0.46, height: size * 0.46), angle: 0, color: c.mixed(with: RGBA(0xFFFFFF), 0.5), alpha: alpha, corner: size * 0.23))
            }
        case .bubbles:
            for k in sparks {
                let a = time - k.born, f = min(a / k.life, 1), d = k.size * (0.6 + 0.4 * f) * grown(a), c = color(k.hue, time: time), alpha = settings.trailOpacity * (1 - f * f * f) * fade
                let at = CGPoint(x: k.p.x + sin(a * 5 + k.hue * 6) * 3 + k.v.dx * a * 0.2, y: k.p.y + (28 + k.hue * 30) * a + fall * a * a)
                s.rings.append(.init(center: at, diameter: d, alpha: alpha, color: c, width: max(d * 0.1, 1)))
                s.pops.append(.init(center: CGPoint(x: at.x - d * 0.18, y: at.y + d * 0.18), size: CGSize(width: d * 0.2, height: d * 0.2), angle: 0, color: RGBA(0xFFFFFF), alpha: alpha, corner: d * 0.1))
            }
        case .ghosts:
            for m in marks(age: life, time: time, spacing: max(cursorSize * 0.6, 10) * max(settings.trailGap, 0.2), limit: 40) {
                let alpha: Double = settings.trailOpacity * 0.7 * (1 - m.age / life) * m.strength * grown(m.age)
                s.ghosts.append(EffectScene.Ghost(position: m.p, alpha: alpha))
            }
        }
        if settings.blur != .off {
            let isOwn = settings.blur == .custom, opacity = isOwn ? settings.blurStrength : settings.blur.opacity, from = isOwn ? settings.blurFrom : 250
            let tail = isOwn ? settings.blurTail : 1, size = cursorSize * (settings.art(.blur) == nil ? 1 : settings.blurImageSize)
            let pts = path(age: shutter, time: time, spacing: isOwn ? max(settings.blurGap, 1) : 2.5, limit: 40)
            if pts.count > (isOwn ? 1 : 3) {
                // Copies overlap. Lower the alpha of each so together they reach the chosen strength.
                let gap = hypot(pts[1].p.x - pts[0].p.x, pts[1].p.y - pts[0].p.y)
                let speed = gap * Double(pts.count - 1) / shutter
                // Fades in between these speeds (points per second), so the blur never pops.
                let ramp = needsSpeed ? min(max((speed - from) / 500, 0), 1) : 1
                let overlap = min(max(size * 0.45 / max(gap, 0.5), 1), Double(pts.count))
                for (i, pt) in pts.enumerated().dropFirst() {
                    let strength = ramp * opacity * (1 - Double(i) / Double(pts.count)), part = Double(i) / Double(pts.count - 1)
                    let alpha: Double = 1 - pow(1 - min(strength, 0.98), 1 / overlap)
                    s.ghosts.append(EffectScene.Ghost(position: pt.p, alpha: alpha, scale: 1 + (tail - 1) * part, part: part))
                }
            }
        }
        for c in clicks { add(c, to: &s, time: time) }
        return s
    }
}

extension EffectModel {
    /// New pieces grow in a few frames instead of popping up.
    private func grown(_ age: Double) -> Double { min(max(age / 0.07, 0), 1) }

    private func addLine(to s: inout EffectScene, time: Double) {
        let life = settings.trailLife, pts = path(age: life, time: time, spacing: 4, limit: 90)
        // Oldest first, so the wide new end covers the narrow old pieces.
        for i in pts.indices.dropFirst().reversed() {
            let f = min(pts[i].age / life, 1)
            s.capsules.append(.init(from: pts[i - 1].p, to: pts[i].p, width: max(settings.trailWidth * (1 - f * settings.trailTaper), 0.5), color: color(f, time: time)))
        }
    }

    private func addSparks(to s: inout EffectScene, time: Double) {
        for k in sparks {
            let a = time - k.born, f = min(a / k.life, 1)
            s.dots.append(.init(center: CGPoint(x: k.p.x + k.v.dx * a, y: k.p.y + k.v.dy * a + (settings.trailFall - 90) * a * a), diameter: k.size * max(1 - f * 0.6 * settings.trailTaper, 0) * grown(a),
                                color: color(k.hue, time: time), alpha: settings.trailOpacity * (1 - f * f)))
        }
    }

    private func clickColor(_ c: Click) -> RGBA {
        // Steps of the golden ratio keep neighbouring colors apart.
        if settings.clickRainbow { return RGBA(Color(hue: (Double(c.number) * 0.618).truncatingRemainder(dividingBy: 1), saturation: 0.85, brightness: 1)) }
        return c.isRight && settings.clickRightOwn ? settings.clickRightColor : settings.clickColor
    }

    private func add(_ c: Click, to s: inout EffectScene, time: Double) {
        let k = settings.clickSize, f = min((time - c.t) / clickLife, 1), ease = 1 - pow(1 - f, 3)
        let color = clickColor(c), strength = settings.clickOpacity, count = Int(settings.clickCount.rounded())
        let age = time - c.t, turn = settings.clickSpin * 2 * .pi * f, drop = settings.clickFall * age * age, wide = settings.clickSpread
        func around(_ angle: Double, _ r: Double) -> CGPoint { CGPoint(x: c.p.x + cos(angle) * r, y: c.p.y + sin(angle) * r + drop) }
        switch settings.click {
        case .none: break
        case .ring, .square:
            s.rings.append(.init(center: c.p, diameter: (10 + 44 * ease) * k, alpha: (1 - f) * strength, color: color, width: settings.clickWidth, isSquare: settings.click == .square))
        case .echo:
            for i in 0..<3 {
                let g = min(max((f - Double(i) * 0.18) / 0.64, 0), 1)
                if g > 0, g < 1 { s.rings.append(.init(center: c.p, diameter: (8 + 56 * (1 - pow(1 - g, 2))) * k, alpha: (1 - g) * strength, color: color, width: settings.clickWidth)) }
            }
        case .pulse:
            let d = (8 + 48 * ease) * k
            s.pops.append(.init(center: c.p, size: CGSize(width: d, height: d), angle: 0, color: color, alpha: 0.5 * (1 - f) * strength, corner: d / 2))
        case .burst:
            for i in 0..<count {
                let d = 7 * k * (1 - f * 0.6)
                s.pops.append(.init(center: around(Double(i) * 2 * .pi / Double(count) + turn, (6 + (i % 2 == 0 ? 30 : 20) * ease * wide) * k), size: CGSize(width: d, height: d), angle: 0,
                                    color: color, alpha: (1 - f * f) * strength, corner: d / 2))
            }
        case .rays:
            for i in 0..<count {
                let a = Double(i) * 2 * .pi / Double(count) + turn, length = 14 * k * (1 - f)
                s.pops.append(.init(center: around(a, (12 + 22 * ease * wide) * k), size: CGSize(width: length, height: settings.clickWidth), angle: a, color: color, alpha: (1 - f * f) * strength, corner: settings.clickWidth / 2))
            }
        case .confetti:
            var random = SeededRandom(seed: UInt64(c.number))
            let age = f * 0.9
            for i in 0..<count * 2 {
                let a = Double.random(in: 0.15...0.85, using: &random) * .pi, v = Double.random(in: 70...190, using: &random) * k * wide, spin = Double.random(in: -12...12, using: &random)
                let tint = i % 3 == 0 ? color : Tint.choices[Int.random(in: 0..<9, using: &random)].first
                s.pops.append(.init(center: CGPoint(x: c.p.x + cos(a) * v * age, y: c.p.y + sin(a) * v * age - 170 * k * age * age + drop), size: CGSize(width: 7 * k, height: 4 * k), angle: spin * age,
                                    color: tint, alpha: (1 - pow(f, 3)) * strength, corner: 1))
            }
        case .emoji:
            let n = Int(settings.clickEmojiCount.rounded())
            for i in 0..<n {
                let a = n == 1 ? .pi / 2 : Double.pi * (0.15 + 0.7 * Double(i) / Double(n - 1)), r = 10 + 30 * ease * k * (n == 1 ? 1 : 1.3) * wide
                s.clickStamps.append(.init(center: around(a, r), size: (n == 1 ? 28 : 22) * k * (0.5 + 0.5 * ease), angle: turn, alpha: (1 - f * f) * strength))
            }
        case .image:
            // One picture stays on the spot of the click; more of them fly outward.
            let n = max(Int(settings.clickEmojiCount.rounded()), 1), art = 1 - pow(f, 4)
            for i in 0..<n {
                let p = n == 1 ? CGPoint(x: c.p.x, y: c.p.y + drop) : around(.pi / 2 + Double(i) * 2 * .pi / Double(n), (10 + 34 * ease * wide) * k)
                s.clickStamps.append(.init(center: p, size: (n == 1 ? 56 : 28) * k * (0.5 + 0.5 * ease), angle: turn, alpha: art * strength, age: age, part: f))
            }
        }
    }
}

/// Draws scenes with reusable layers; the window server does the work. Used by the overlay and by the previews.
@MainActor
final class SceneLayers {
    let root = CALayer()
    private let scale: CGFloat
    private let ribbon = CALayer(), dotHost = CALayer(), stampHost = CALayer(), ghostHost = CALayer(), ringHost = CALayer(), popHost = CALayer(), clickStampHost = CALayer()
    private var isClear = true

    init(scale: CGFloat) {
        self.scale = scale
        for host in [ribbon, dotHost, stampHost, ghostHost, ringHost, popHost, clickStampHost] { root.addSublayer(host) }
        // The pieces of the ribbon are opaque and fade as one, so their overlap stays invisible.
        ribbon.allowsGroupOpacity = true
    }

    var frame: CGRect {
        get { root.frame }
        set {
            root.frame = newValue
            for host in root.sublayers ?? [] { host.frame = root.bounds }
        }
    }

    private func update<T>(_ host: CALayer, _ items: [T], _ body: (CALayer, T) -> Void) {
        while (host.sublayers?.count ?? 0) < items.count {
            let l = CALayer()
            l.contentsScale = scale
            host.addSublayer(l)
        }
        for (i, layer) in (host.sublayers ?? []).enumerated() {
            if i < items.count { layer.isHidden = false; body(layer, items[i]) } else if !layer.isHidden { layer.isHidden = true }
        }
    }

    func draw(_ scene: EffectScene, cursor: CursorFace?, settings: EffectSettings, origin o: CGPoint) {
        if scene.isEmpty && isClear { return }
        isClear = scene.isEmpty
        func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - o.x, y: p.y - o.y) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ribbon.opacity = Float(settings.trailOpacity * scene.fade)
        dotHost.opacity = Float(scene.fade)
        ghostHost.opacity = Float(scene.fade)
        stampHost.opacity = Float(scene.fade)
        update(ribbon, scene.capsules) { l, c in
            let a = local(c.from), b = local(c.to), d = hypot(b.x - a.x, b.y - a.y)
            l.setAffineTransform(.identity)
            l.bounds = CGRect(x: 0, y: 0, width: d + c.width, height: c.width)
            l.cornerRadius = c.width / 2
            l.position = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            l.setAffineTransform(CGAffineTransform(rotationAngle: atan2(b.y - a.y, b.x - a.x)))
            l.backgroundColor = c.color.cg
        }
        func dot(_ l: CALayer, _ d: EffectScene.Dot) {
            l.bounds = CGRect(x: 0, y: 0, width: d.diameter, height: d.diameter)
            l.cornerRadius = d.diameter / 2
            l.position = local(d.center)
            l.backgroundColor = d.color.cg
            l.opacity = Float(d.alpha)
        }
        func stamp(_ image: @escaping (EffectScene.Stamp) -> CGImage?) -> (CALayer, EffectScene.Stamp) -> Void {
            { l, s in
                l.setAffineTransform(.identity)
                l.contents = image(s)
                l.contentsGravity = .resizeAspect
                l.bounds = CGRect(x: 0, y: 0, width: s.size, height: s.size)
                l.position = local(s.center)
                l.setAffineTransform(CGAffineTransform(rotationAngle: s.angle))
                l.opacity = Float(s.alpha)
            }
        }
        update(dotHost, scene.dots, dot)
        update(popHost, scene.pops) { l, d in
            l.setAffineTransform(.identity)
            l.bounds = CGRect(origin: .zero, size: d.size)
            l.cornerRadius = d.corner
            l.position = local(d.center)
            l.setAffineTransform(CGAffineTransform(rotationAngle: d.angle))
            l.backgroundColor = d.color.cg
            l.opacity = Float(d.alpha)
        }
        let trailArt = scene.stamps.isEmpty ? nil : settings.art(.trail).flatMap(ArtFiles.load), trailEmoji = scene.stamps.isEmpty || settings.trail != .emoji ? nil : CursorRenderer.stamp(settings.trailEmoji)
        let clickArt = scene.clickStamps.isEmpty ? nil : settings.art(.click).flatMap(ArtFiles.load), clickEmoji = scene.clickStamps.isEmpty || settings.click != .emoji ? nil : CursorRenderer.stamp(settings.clickEmoji)
        update(stampHost, scene.stamps, stamp { trailArt?.frame(age: $0.age) ?? trailEmoji })
        update(clickStampHost, scene.clickStamps, stamp { clickArt?.frame(progress: $0.part) ?? clickEmoji })
        let blurArt = scene.ghosts.isEmpty ? nil : settings.art(.blur).flatMap(ArtFiles.load), tint = settings.blur == .custom && settings.blurTinted ? settings.blurColor : nil
        update(ghostHost, scene.ghosts) { l, g in
            guard let cursor else { l.isHidden = true; return }
            @MainActor func color(_ i: CGImage) -> CGImage { tint.map { ArtFiles.tinted(i, $0) } ?? i }
            if let part = g.part, let blurArt {
                let k = max(cursor.size.width, cursor.size.height) * settings.blurImageSize * g.scale / max(blurArt.size.width, blurArt.size.height)
                l.contents = color(blurArt.frame(progress: part))
                l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                l.bounds = CGRect(x: 0, y: 0, width: blurArt.size.width * k, height: blurArt.size.height * k)
                // Behind the middle of the cursor, not behind its tip.
                let at = local(g.position)
                l.position = CGPoint(x: at.x + cursor.size.width / 2 - cursor.hotspot.x, y: at.y - cursor.size.height / 2 + cursor.hotspot.y)
                l.opacity = Float(g.alpha)
                return
            }
            l.contents = g.part == nil ? cursor.image : color(cursor.image)
            l.anchorPoint = CGPoint(x: cursor.hotspot.x / cursor.size.width, y: 1 - cursor.hotspot.y / cursor.size.height)
            l.bounds = CGRect(x: 0, y: 0, width: cursor.size.width * g.scale, height: cursor.size.height * g.scale)
            l.position = local(g.position)
            l.opacity = Float(g.alpha)
        }
        update(ringHost, scene.rings) { l, r in
            l.bounds = CGRect(x: 0, y: 0, width: r.diameter, height: r.diameter)
            l.cornerRadius = r.diameter * (r.isSquare ? 0.2 : 0.5)
            l.position = local(r.center)
            l.borderWidth = r.width
            l.borderColor = r.color.cg
            l.opacity = Float(r.alpha)
        }
        CATransaction.commit()
    }
}

/// A window the mouse goes straight through: never key or main, no cursor rects, so the tracking areas and
/// tooltips of other apps (also in the menu bar) keep working as if it was not there.
final class PassWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A click-through window over one screen, with a display link. Layers are reused; the window server does the drawing.
@MainActor
class Overlay: NSObject {
    let screen: NSScreen
    let host = CALayer()
    let window: NSWindow
    private var link: CADisplayLink?
    private let onTick: () -> Void

    /// `level` is relative to the cursor itself.
    init(screen: NSScreen, level: Int, onTick: @escaping () -> Void) {
        self.screen = screen
        self.onTick = onTick
        window = PassWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.disableCursorRects()
        window.acceptsMouseMovedEvents = false
        window.isExcludedFromWindowsMenu = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.cursorWindow)) + level)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        window.contentView = view
        host.frame = view.bounds
        view.layer?.addSublayer(host)
        window.setFrame(screen.frame, display: false)
        window.orderFrontRegardless()
        link = view.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        link?.isPaused = true
    }

    @objc private func tick() { onTick() }
    var isRunning: Bool {
        get { link?.isPaused == false }
        set {
            // Half the frames are plenty when the Mac is saving energy.
            if newValue { link?.preferredFrameRateRange = EffectEngine.saveEnergy || ProcessInfo.processInfo.isLowPowerModeEnabled ? CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) : .default }
            link?.isPaused = !newValue
        }
    }

    func close() {
        link?.invalidate()
        window.orderOut(nil)
    }
}

@MainActor
private final class EffectOverlay: Overlay {
    private let layers: SceneLayers

    init(screen: NSScreen, onTick: @escaping () -> Void) {
        layers = SceneLayers(scale: screen.backingScaleFactor)
        super.init(screen: screen, level: -1, onTick: onTick)
        layers.frame = host.bounds
        host.addSublayer(layers.root)
    }

    func draw(_ scene: EffectScene, cursor: CursorFace?, settings: EffectSettings) {
        layers.draw(scene, cursor: cursor, settings: settings, origin: screen.frame.origin)
    }
}

@MainActor
final class EffectEngine {
    static var saveEnergy = false
    private var model = EffectModel()
    /// Only the screen with the menu bar.
    static var mainScreenOnly = false
    private var overlays: [EffectOverlay] = []
    private var monitors: [Any] = []
    private var cursor: CursorFace?
    private var seed: Int32?
    private var observer: Any?
    private var fullScreens: [CGRect] = []
    private var checkedFullScreen = 0.0

    func start(_ settings: EffectSettings) {
        model.settings = settings
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkedFullScreen = 0 }
            }
        }
        rebuild()
    }

    func apply(_ settings: EffectSettings) {
        let was = model.settings.isActive
        checkedFullScreen = 0
        model.settings = settings
        if was != settings.isActive { rebuild() }
    }

    /// When effects are off there are no windows and no mouse monitors at all.
    private func rebuild() {
        overlays.forEach { $0.close() }
        overlays = []
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        guard model.settings.isActive else { return }
        overlays = NSScreen.screens.map { EffectOverlay(screen: $0) { [weak self] in self?.tick() } }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e) } }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e) }; return e }) { monitors.append(m) }
    }

    private func isPaused(at p: CGPoint, time: Double) -> Bool {
        if Self.mainScreenOnly, let main = NSScreen.screens.first, !NSMouseInRect(p, main.frame, false) { return true }
        guard model.settings.pauseInFullScreen else { return false }
        if time - checkedFullScreen > 2 {
            checkedFullScreen = time
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            fullScreens = front == getpid() ? [] : FullScreen.frames(coveredBy: front)
        }
        return fullScreens.contains { NSMouseInRect(p, $0, false) }
    }

    /// Whether a full-screen app is under the mouse and effects should wait.
    var isQuiet: Bool { isPaused(at: NSEvent.mouseLocation, time: CACurrentMediaTime()) }

    private func handle(_ event: NSEvent) {
        let p = NSEvent.mouseLocation, now = CACurrentMediaTime()
        guard !isPaused(at: p, time: now) else { return }
        if event.type == .leftMouseDown || event.type == .rightMouseDown { model.click(at: p, time: now, isRight: event.type == .rightMouseDown) }
        guard !overlays.contains(where: \.isRunning) else { return }
        model.move(to: p, time: now)
        run(near: p)
    }

    /// The display link of the screen under the mouse sets the pace.
    private func run(near p: CGPoint) {
        let active = overlays.first { NSMouseInRect(p, $0.screen.frame, false) } ?? overlays.first
        for o in overlays where o.isRunning != (o === active) { o.isRunning = o === active }
    }

    private func tick() {
        let p = NSEvent.mouseLocation, now = CACurrentMediaTime()
        let s = model.settings
        if isPaused(at: p, time: now) { model.clear() } else { model.move(to: p, time: now) }
        if s.blur != .off || s.trail == .ghosts { updateCursorPicture() }
        let scene = model.scene(time: now, cursorSize: max(cursor?.size.width ?? 28, cursor?.size.height ?? 28))
        for o in overlays {
            let near = o.screen.frame.insetBy(dx: -150, dy: -150)
            let visible = near.contains(p) || model.samples.contains { near.contains($0.p) }
            o.draw(visible ? scene : EffectScene(), cursor: cursor, settings: s)
        }
        if model.isIdle { overlays.forEach { $0.isRunning = false } } else { run(near: p) }
    }

    private func updateCursorPicture() {
        let current = SystemCursor.shared.seed
        guard current != seed || cursor == nil else { return }
        seed = current
        guard let c = NSCursor.currentSystem, c.image.size.width > 0, c.image.size.height > 0 else { return }
        var rect = CGRect(x: 0, y: 0, width: c.image.size.width * 2, height: c.image.size.height * 2)
        cursor = c.image.cgImage(forProposedRect: &rect, context: nil, hints: nil).map { SystemCursor.withoutRoom(CursorFace(image: $0, size: c.image.size, hotspot: c.hotSpot)) }
    }
}
