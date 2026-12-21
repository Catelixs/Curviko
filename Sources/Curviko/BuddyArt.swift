import AppKit

enum BuddyKind: String, Codable, CaseIterable, Identifiable {
    case cat, dog, ghost, robot, ship, own
    // Pixel art, with the name of the drawing as raw value.
    case fox, rabbit, squirrel, duck, frog, owl, kitten, panther, wolf, bear, deer, boar, slime
    case butterfly = "m_rosewing"
    case beetle = "m_tangerusk"
    case spider = "m_widoweb"
    case sparkcat = "m_voltcat"
    case firefox = "m_pyrokit"
    case penguin = "m_icyguin"
    case starbear = "m_starbear"
    case sprout = "m_tropicool"
    case wizard = "m_wizcap"
    case candle = "m_waxlit"
    case axolotl = "m_bluelotl"
    case dragon = "m_chamelord"
    case poodle = "m_poodlemix"

    /// Drawn in two colors of your choice.
    static let drawn: [BuddyKind] = [.cat, .dog, .ghost, .robot, .ship]
    static let bugs: [BuddyKind] = [.butterfly, .beetle, .spider]
    static let monsters: [BuddyKind] = [.sparkcat, .firefox, .penguin, .starbear, .sprout, .wizard, .candle, .axolotl, .dragon, .poodle]
    static let animals: [BuddyKind] = [.fox, .rabbit, .squirrel, .duck, .frog, .owl, .kitten, .panther, .wolf, .bear, .deer, .boar, .slime]
    static let sprites = animals + bugs + monsters
    var isSprite: Bool { Self.sprites.contains(self) }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cat: return L("Kat")
        case .dog: return L("Hond")
        case .ghost: return L("Spookje")
        case .robot: return L("Robot")
        case .ship: return L("Ruimteschip")
        case .own: return L("Eigen")
        case .fox: return L("Vos")
        case .rabbit: return L("Konijn")
        case .squirrel: return L("Eekhoorn")
        case .duck: return L("Eendje")
        case .frog: return L("Kikker")
        case .owl: return L("Uil")
        case .kitten: return L("Poesje")
        case .panther: return L("Zwarte kat")
        case .wolf: return L("Wolf")
        case .bear: return L("Beer")
        case .deer: return L("Hert")
        case .boar: return L("Zwijn")
        case .slime: return L("Slijm")
        case .butterfly: return L("Vlinder")
        case .beetle: return L("Kever")
        case .spider: return L("Spin")
        case .sparkcat: return L("Vonkkat")
        case .firefox: return L("Rode vos")
        case .penguin: return L("Pinguïn")
        case .starbear: return L("Sterrenbeer")
        case .sprout: return L("Spruitje")
        case .wizard: return L("Tovenaar")
        case .candle: return L("Kaarsje")
        case .axolotl: return L("Axolotl")
        case .dragon: return L("Draakje")
        case .poodle: return L("Poedel")
        }
    }
    var colors: (RGBA, RGBA) {
        switch self {
        case .cat: return (RGBA(0xF6A04D), RGBA(0xFFF0DA))
        case .dog: return (RGBA(0xC98D5E), RGBA(0xFFF0DA))
        case .ghost: return (RGBA(0xF5F3FF), RGBA(0xFF9EC4))
        case .robot: return (RGBA(0x9DBCE0), RGBA(0x3CF2C8))
        case .ship: return (RGBA(0xEDF0F8), RGBA(0xFF5A5F))
        default: return (RGBA(0x7C5CFF), RGBA(0x21D4FD))
        }
    }
    /// Goes through the air instead of over the ground.
    var flies: Bool { [.ghost, .ship, .butterfly].contains(self) }
    /// How far it leans into the direction it flies.
    var tilt: Double { self == .ship ? 0.9 : self == .ghost ? 0.3 : 0 }
}

enum BuddyMood: CaseIterable { case walk, sit, sleep }

/// Draws the buddies in a square of 100 by 100, looking to the right. Every mood is a short loop.
struct BuddyArt {
    static let ink = RGBA(0x2B2330)
    let kind: BuddyKind, mood: BuddyMood, main: RGBA, second: RGBA

    static func length(_ mood: BuddyMood) -> (count: Int, frameDuration: Double) {
        switch mood {
        case .walk: return (8, 0.07)
        case .sit: return (16, 0.2)
        case .sleep: return (12, 0.22)
        }
    }

    private typealias Part = (path: CGPath, color: RGBA)

    func image(pixels: Int, frame: Int, flipped: Bool) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        let k = Double(pixels) / 100, count = Self.length(mood).count, f = Double(frame) / Double(count), isBlinking = mood == .sleep || (mood == .sit && frame == count - 3)
        ctx.scaleBy(x: k, y: k)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.saveGState()
        if flipped { ctx.translateBy(x: 100, y: 0); ctx.scaleBy(x: -1, y: 1) }
        // The flame, the antenna and the whiskers need some room.
        if kind == .ship { ctx.translateBy(x: 17, y: 8.5); ctx.scaleBy(x: 0.83, y: 0.83) }
        if kind == .cat || kind == .dog { ctx.translateBy(x: 4, y: 2); ctx.scaleBy(x: 0.92, y: 0.92) }
        if kind == .robot { ctx.translateBy(x: 4, y: 0); ctx.scaleBy(x: 0.92, y: 0.92) }
        switch kind {
        case .cat, .dog: pet(ctx, f, isBlinking)
        case .ghost: ghost(ctx, f, isBlinking)
        case .robot: robot(ctx, f, isBlinking)
        default: ship(ctx, f)
        }
        ctx.restoreGState()
        // Outside the mirror, so the letters stay readable.
        if mood == .sleep {
            let isLow = kind == .cat || kind == .dog
            Self.snore(ctx, f, from: isLow ? CGPoint(x: flipped ? 26 : 70, y: 58) : CGPoint(x: flipped ? 16 : 84, y: 74), rise: isLow ? 30 : 18, flipped: flipped)
        }
        return ctx.makeImage()
    }

    // MARK: Tools

    /// One dark line around everything together, then the colors.
    private func paint(_ ctx: CGContext, _ parts: [Part], line: Double = 5) {
        ctx.setStrokeColor(Self.ink.cg)
        ctx.setLineWidth(line)
        for p in parts { ctx.addPath(p.path); ctx.strokePath() }
        for p in parts { ctx.setFillColor(p.color.cg); ctx.addPath(p.path); ctx.fillPath() }
    }
    private func fill(_ ctx: CGContext, _ path: CGPath, _ color: RGBA) { ctx.setFillColor(color.cg); ctx.addPath(path); ctx.fillPath() }
    private func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), transform: nil) }
    private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath { CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(r, w / 2, h / 2), cornerHeight: min(r, w / 2, h / 2), transform: nil) }
    private func poly(_ p: [(Double, Double)]) -> CGPath { let path = CGMutablePath(); path.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); path.closeSubpath(); return path }
    /// A thick round line as a shape.
    private func limb(_ from: (Double, Double), _ bend: (Double, Double), _ to: (Double, Double), _ width: Double) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: from.0, y: from.1))
        p.addQuadCurve(to: CGPoint(x: to.0, y: to.1), control: CGPoint(x: bend.0, y: bend.1))
        return p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }
    private func line(_ ctx: CGContext, _ from: (Double, Double), _ bend: (Double, Double), _ to: (Double, Double), _ width: Double, _ color: RGBA) { fill(ctx, limb(from, bend, to, width), color) }
    private func eye(_ ctx: CGContext, _ x: Double, _ y: Double, _ closed: Bool, size: Double = 6, color: RGBA = BuddyArt.ink) {
        if closed { line(ctx, (x - size * 0.6, y), (x, y - size * 0.6), (x + size * 0.6, y), 2.4, color) } else {
            fill(ctx, oval(x, y, size, size * 1.25), color)
            if color.r + color.g + color.b < 1 { fill(ctx, oval(x + size * 0.18, y + size * 0.28, size * 0.34, size * 0.34), RGBA(0xFFFFFF)) }
        }
    }
    private var shade: RGBA { main.mixed(with: Self.ink, 0.28) }

    /// Two letters that float away from the head, in the square of 100 by 100.
    static func snore(_ ctx: CGContext, _ f: Double, from p: CGPoint, rise: Double, flipped: Bool) {
        for i in 0..<2 {
            let t = (f + Double(i) * 0.5).truncatingRemainder(dividingBy: 1), s = 4 + 5 * t, x = p.x + (flipped ? -8 : 8) * t, y = p.y + rise * t
            let z = CGMutablePath()
            z.addLines(between: [CGPoint(x: x - s / 2, y: y + s / 2), CGPoint(x: x + s / 2, y: y + s / 2), CGPoint(x: x - s / 2, y: y - s / 2), CGPoint(x: x + s / 2, y: y - s / 2)])
            ctx.setAlpha(sin(t * .pi))
            // White behind the letter, so it shows on a dark screen too.
            for (w, c) in [(5.5, RGBA(0xFFFFFF)), (2.4, RGBA(0x5B5BD6))] { ctx.setStrokeColor(c.cg); ctx.setLineWidth(w); ctx.addPath(z); ctx.strokePath() }
        }
        ctx.setAlpha(1)
    }

    // MARK: Cat and dog

    private func pet(_ ctx: CGContext, _ f: Double, _ closed: Bool) {
        let isDog = kind == .dog, a = f * 2 * .pi
        switch mood {
        case .walk:
            let bob = abs(sin(a)) * 3
            func leg(_ x: Double, _ phase: Double) -> CGPath { let s = sin(a + phase); return limb((x, 34), (x + s * 3, 22), (x + s * 10, 9 + max(0, cos(a + phase)) * 5), 9) }
            let tail = isDog ? limb((22, 46 + bob), (12, 54), (10 + sin(a * 2) * 4, 68), 8) : limb((22, 44 + bob), (2, 48), (12 + sin(a) * 4, 76), 7)
            paint(ctx, [(leg(34, .pi), shade), (leg(64, 0), shade), (tail, main), (leg(28, 0), main), (leg(58, .pi), main), (box(18, 27 + bob, 54, 27, 13), main)] + head(72, 60 + bob, 17, isDog, isSide: true))
            face(ctx, 72, 60 + bob, 17, isDog, isSide: true, closed)
            fill(ctx, oval(44, 31 + bob, 30, 6), second)
        case .sit:
            let breath = sin(a), wag = sin(a * 2) * 5
            let tail = isDog ? limb((66, 16), (84, 18), (86 + wag, 32), 8) : limb((64, 12), (92, 10), (84 + wag, 36), 7)
            paint(ctx, [(tail, main), (oval(50, 27, 44, 44 + breath), main), (oval(40, 9, 15, 10), main), (oval(60, 9, 15, 10), main)] + head(50, 62 + breath, 22, isDog, isSide: false))
            fill(ctx, oval(50, 27, 22, 28), second)
            face(ctx, 50, 62 + breath, 22, isDog, isSide: false, closed)
        case .sleep:
            let breath = sin(a) * 1.5
            paint(ctx, [(oval(44, 23 + breath / 2, 70, 34 + breath), main)] + head(70, 25, 17, isDog, isSide: false) + [(limb((12, 18), (24, 2), (54, 9), 8), main)])
            face(ctx, 70, 25, 17, isDog, isSide: false, true)
        }
    }

    private func head(_ x: Double, _ y: Double, _ r: Double, _ isDog: Bool, isSide: Bool) -> [Part] {
        let skull: Part = (oval(x, y, r * 2.15, r * 1.9), main)
        if isDog {
            let left: Part = (limb((x - r * 0.75, y + r * 0.7), (x - r * 1.35, y + r * 0.5), (x - r * 1.15, y - r * 0.35), r * 0.55), shade)
            let right: Part = (limb((x + r * 0.75, y + r * 0.7), (x + r * 1.35, y + r * 0.5), (x + r * 1.15, y - r * 0.35), r * 0.55), shade)
            return isSide ? [skull, left] : [skull, left, right]
        }
        func ear(_ s: Double) -> Part { (poly([(x + s * r * 0.98, y + r * 0.25), (x + s * r * 0.85, y + r * 1.4), (x + s * r * 0.15, y + r * 0.85)]), main) }
        return [ear(-1), ear(1), skull]
    }

    private func face(_ ctx: CGContext, _ x: Double, _ y: Double, _ r: Double, _ isDog: Bool, isSide: Bool, _ closed: Bool) {
        // From the side the face sits a little to the right.
        let c = isSide ? x + r * 0.3 : x, gap = r * (isSide ? 0.36 : 0.45)
        fill(ctx, oval(c, y - r * 0.36, r * (isDog ? 1.1 : 0.95), r * (isDog ? 0.8 : 0.62)), second)
        if !isDog { for s in [-1.0, 1] { fill(ctx, poly([(x + s * r * 0.82, y + r * 0.6), (x + s * r * 0.76, y + r * 1.12), (x + s * r * 0.4, y + r * 0.84)]), RGBA(0xFFB3C1)) } }
        for s in [-1.0, 1] { eye(ctx, c + s * gap, y + r * 0.12, closed, size: r * 0.3) }
        fill(ctx, oval(c, y - r * 0.16, r * (isDog ? 0.36 : 0.24), r * (isDog ? 0.26 : 0.18)), isDog ? Self.ink : RGBA(0xE8657F))
        line(ctx, (c, y - r * 0.25), (c - r * 0.02, y - r * 0.5), (c - r * 0.22, y - r * 0.46), 1.5, Self.ink)
        line(ctx, (c, y - r * 0.25), (c + r * 0.02, y - r * 0.5), (c + r * 0.22, y - r * 0.46), 1.5, Self.ink)
        if isDog, mood == .walk { fill(ctx, oval(c + r * 0.05, y - r * 0.68, r * 0.28, r * 0.36), RGBA(0xFF7A90)) }
        if !isDog { for s in [-1.0, 1] { for d in [-0.1, 0.12] { line(ctx, (c + s * r * 0.62, y - r * 0.3), (c + s * r * 0.8, y - r * 0.3 + d * 5), (c + s * r * 1.08, y - r * 0.3 + d * 18), 1, Self.ink) } } }
    }

    // MARK: Ghost, robot and spaceship

    private func ghost(_ ctx: CGContext, _ f: Double, _ closed: Bool) {
        let a = f * 2 * .pi, up = sin(a) * (mood == .walk ? 2 : 3.5) + (mood == .sleep ? -4 : 0), lean = mood == .walk ? -8.0 : 0
        let p = CGMutablePath(), base = 20 + up, top = 88 + up
        p.move(to: CGPoint(x: 20 + lean, y: base))
        p.addCurve(to: CGPoint(x: 50, y: top), control1: CGPoint(x: 20, y: 60 + up), control2: CGPoint(x: 22, y: top))
        p.addCurve(to: CGPoint(x: 80 + lean, y: base), control1: CGPoint(x: 78, y: top), control2: CGPoint(x: 80, y: 60 + up))
        for i in 0..<3 {
            let x = 80.0 - Double(i) * 20 + lean, d = sin(a + Double(i) * 2.1) * 3
            p.addQuadCurve(to: CGPoint(x: x - 10, y: base + 7), control: CGPoint(x: x - 4, y: base - 11 + d))
            p.addQuadCurve(to: CGPoint(x: x - 20, y: base), control: CGPoint(x: x - 14, y: base + 13 + d))
        }
        p.closeSubpath()
        let arms: [Part] = mood == .walk ? [(limb((24, 46 + up), (14, 46), (8, 40 + up), 9), main), (limb((74, 48 + up), (84, 50), (90, 56 + up), 9), main)] : [(limb((24, 44 + up), (14, 40), (14, 34 + up), 9), main), (limb((76, 44 + up), (86, 40), (86, 34 + up), 9), main)]
        paint(ctx, arms + [(p, main)])
        let x = mood == .walk ? 55.0 : 50
        for s in [-1.0, 1] { eye(ctx, x + s * 11, 62 + up, closed, size: 9); fill(ctx, oval(x + s * 20, 51 + up, 9, 6), second) }
        if mood == .sleep { fill(ctx, oval(x, 49 + up, 6, 6), Self.ink) } else { line(ctx, (x - 6, 52 + up), (x, 44 + up), (x + 6, 52 + up), 2.6, Self.ink) }
    }

    private func robot(_ ctx: CGContext, _ f: Double, _ closed: Bool) {
        let a = f * 2 * .pi, bob = mood == .walk ? abs(sin(a)) * 2 : mood == .sit ? sin(a) : -3, x = mood == .walk ? 3.0 : 0
        let swing = mood == .walk ? sin(a) * 7 : 0
        paint(ctx, [(limb((50 + x, 84 + bob), (50 + x, 90), (50 + x - swing * 0.4, 92 + bob), 4), shade), (oval(50 + x - swing * 0.4, 93 + bob, 9, 9), second),
                    (limb((28, 34 + bob), (18, 30), (18 + swing, 20 + bob), 8), shade), (limb((72, 34 + bob), (82, 30), (82 - swing, 20 + bob), 8), shade),
                    (box(30, 18 + bob, 40, 26, 9), main), (box(24, 5, 52, 14, 7), RGBA(0x565064)),
                    (box(13 + x, 58 + bob, 8, 14, 3), shade), (box(79 + x, 58 + bob, 8, 14, 3), shade), (box(19 + x, 44 + bob, 62, 42, 14), main)])
        for i in 0..<4 {
            // The wheels in the track turn while it drives.
            let t = mood == .walk ? f * 12.5 : 0
            fill(ctx, oval(31 + Double(i) * 12.5 + t.truncatingRemainder(dividingBy: 12.5) * 0.5, 12, 6, 6), RGBA(0xB9B4C7))
        }
        fill(ctx, box(26 + x, 50 + bob, 48, 30, 9), RGBA(0x1E2433))
        let e = x * 2 + 50, glow = mood == .sleep ? second.mixed(with: RGBA(0x1E2433), 0.45) : second
        for s in [-1.0, 1] { if closed { fill(ctx, box(e + s * 11 - 5, 66 + bob, 10, 2.6, 1.3), glow) } else { fill(ctx, box(e + s * 11 - 4, 62 + bob, 8, 12, 4), glow) } }
        if mood != .sleep { line(ctx, (e - 6, 58 + bob), (e, 53 + bob), (e + 6, 58 + bob), 2.4, glow) }
        fill(ctx, oval(50, 31 + bob, 10, 10), mood == .sleep ? glow : second.mixed(with: RGBA(0xFFFFFF), 0.3 + 0.3 * sin(a)))
    }

    private func ship(_ ctx: CGContext, _ f: Double) {
        let a = f * 2 * .pi, up = mood == .walk ? 0 : sin(a) * 3
        if mood != .sleep {
            let size = mood == .walk ? 24 + sin(a * 3) * 6 : 9 + sin(a * 2) * 2
            for (k, c) in [(1.0, RGBA(0xFF8A1E)), (0.55, RGBA(0xFFE066))] {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 24, y: 50 + up + 9 * k))
                p.addQuadCurve(to: CGPoint(x: 24 - size * k, y: 50 + up), control: CGPoint(x: 20 - size * k * 0.4, y: 50 + up + 8 * k))
                p.addQuadCurve(to: CGPoint(x: 24, y: 50 + up - 9 * k), control: CGPoint(x: 20 - size * k * 0.4, y: 50 + up - 8 * k))
                fill(ctx, p, c)
            }
        }
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x: 95, y: 50 + up))
        hull.addCurve(to: CGPoint(x: 26, y: 64 + up), control1: CGPoint(x: 76, y: 74 + up), control2: CGPoint(x: 46, y: 72 + up))
        hull.addQuadCurve(to: CGPoint(x: 26, y: 36 + up), control: CGPoint(x: 20, y: 50 + up))
        hull.addCurve(to: CGPoint(x: 95, y: 50 + up), control1: CGPoint(x: 46, y: 28 + up), control2: CGPoint(x: 76, y: 26 + up))
        hull.closeSubpath()
        func fin(_ s: Double) -> CGPath { poly([(52, 50 + up + s * 17), (30, 50 + up + s * 38), (22, 50 + up + s * 36), (27, 50 + up + s * 12)]) }
        paint(ctx, [(fin(1), second), (fin(-1), second), (box(17, 41 + up, 10, 18, 3), RGBA(0x8B87A0)), (hull, main)])
        // The nose has the second color as well.
        ctx.saveGState()
        ctx.addPath(hull)
        ctx.clip()
        fill(ctx, box(79, 20 + up, 30, 60, 0), second)
        fill(ctx, box(20, 28 + up, 60, 12, 0), shade.mixed(with: main, 0.6))
        ctx.restoreGState()
        paint(ctx, [(oval(58, 52 + up, 20, 20), mood == .sleep ? RGBA(0x3A4460) : RGBA(0x7FD6FF))], line: 4)
        if mood != .sleep { fill(ctx, oval(54, 56 + up, 6, 5), RGBA(0xFFFFFF, a: 0.85)) }
    }
}
