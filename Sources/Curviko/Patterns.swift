import AppKit

/// Something that moves inside a shape. The colors come from the shape, so every pattern can be recolored.
enum ShapePattern: String, Codable, CaseIterable, Identifiable {
    case flow, stars, stripes, shine, rainbow, aurora, waves, flames, snow, bubbles, confetti, code, heartbeat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .flow: return L("Kleurverloop")
        case .stars: return L("Sterrenhemel")
        case .stripes: return L("Strepen")
        case .shine: return L("Glans")
        case .rainbow: return L("Regenboog")
        case .aurora: return L("Noorderlicht")
        case .waves: return L("Golven")
        case .flames: return L("Vlammen")
        case .snow: return L("Sneeuw")
        case .bubbles: return L("Bubbels")
        case .confetti: return L("Confetti")
        case .code: return L("Code")
        case .heartbeat: return L("Hartslag")
        }
    }

    /// As many as macOS accepts, for the smoothest movement.
    static let frames = ImageFiles.maxFrames
    /// Seconds for one round, after which it starts again without a jump.
    var length: Double {
        switch self {
        case .stripes: return 0.96
        case .flames, .heartbeat: return 1.1
        case .rainbow: return 1.2
        case .shine, .waves, .code: return 1.6
        case .confetti, .bubbles: return 1.9
        case .flow, .stars, .snow: return 2.2
        case .aurora: return 2.8
        }
    }
    var frameDuration: Double { length / Double(Self.frames) }

    private struct Bit { var x: Double, y: Double, size: Double, start: Double, speed: Double }
    /// Spread over a grid, so there are no bare spots. Whole speeds, so every bit is back at the end of the round.
    private static func spread(_ columns: Int, _ rows: Int, seed: UInt64, size: ClosedRange<Double>, speeds: ClosedRange<Int> = 1...2) -> [Bit] {
        var random = SeededRandom(seed: seed)
        return (0..<columns * rows).map { i in
            Bit(x: (Double(i % columns) + .random(in: 0.15...0.85, using: &random)) / Double(columns), y: (Double(i / columns) + .random(in: 0.15...0.85, using: &random)) / Double(rows),
                size: .random(in: size, using: &random), start: .random(in: 0...1, using: &random), speed: Double(Int.random(in: speeds, using: &random)))
        }
    }
    private static let sky = spread(8, 7, seed: 11, size: 0.01...0.026)
    private static let flakes = spread(7, 6, seed: 5, size: 0.014...0.034, speeds: 1...1)
    private static let foam = spread(6, 4, seed: 9, size: 0.028...0.065, speeds: 1...1)
    private static let paper = spread(7, 7, seed: 21, size: 0.03...0.05, speeds: 1...1)
    private static let embers = spread(5, 2, seed: 4, size: 0.012...0.022)
    private static let party = [0xFFD60A, 0x21D4FD, 0x30D158, 0xFFFFFF, 0xFF9F0A, 0xBF5AF2].map { RGBA($0) }

    /// Draws in a unit square with the origin at the top left, already clipped to the shape and filled with its two colors.
    func draw(_ style: ShapeStyle, phase: Double, _ ctx: CGContext) {
        let turn = phase * 2 * .pi, space = CGColorSpace(name: CGColorSpace.sRGB), white = RGBA(0xFFFFFF)
        func clear(_ c: RGBA) -> RGBA { RGBA(r: c.r, g: c.g, b: c.b, a: 0) }
        func gradient(_ colors: [RGBA], _ stops: [Double]? = nil) -> CGGradient {
            CGGradient(colorsSpace: space, colors: colors.map(\.cg) as CFArray, locations: stops.map { $0.map { CGFloat($0) } } ?? (0..<colors.count).map { CGFloat($0) / CGFloat(max(colors.count - 1, 1)) })!
        }
        func glow(_ c: RGBA, _ x: Double, _ y: Double, _ r: Double) {
            let p = CGPoint(x: x, y: y)
            ctx.drawRadialGradient(gradient([c, clear(c)]), startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
        }
        func dot(_ x: Double, _ y: Double, _ r: Double) { ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        func cover(_ c: RGBA) { ctx.setFillColor(c.cg); ctx.fill(CGRect(x: -1, y: -1, width: 3, height: 3)) }
        /// 0...1, a whole number of rounds.
        func at(_ b: Bit) -> Double { (b.start + phase * b.speed).truncatingRemainder(dividingBy: 1) }
        let everywhere: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]

        switch self {
        case .flow:
            let a = style.fill, b = style.fill2, x = -1.1 * phase
            ctx.drawLinearGradient(gradient([a, b, a, b, a]), start: CGPoint(x: x, y: x), end: CGPoint(x: x + 2.2, y: x + 2.2), options: everywhere)
        case .stars:
            // Two clouds of light that circle slowly, with twinkling stars in front.
            ctx.saveGState()
            ctx.setAlpha(0.75)
            for (color, start, radius) in [(style.fill2.mixed(with: white, 0.35), 0.0, 0.42), (style.fill.mixed(with: RGBA(0xFF6BD6), 0.5), Double.pi, 0.36)] {
                glow(color, 0.42 + cos(turn + start) * 0.2, 0.45 + sin(turn + start) * 0.24, radius)
            }
            ctx.restoreGState()
            for s in Self.sky {
                let light = 0.5 + 0.5 * sin((phase * s.speed + s.start) * 2 * .pi)
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.35 + 0.65 * light))
                dot(s.x, s.y * 0.97, s.size * (0.6 + 0.6 * light))
            }
        case .stripes:
            cover(style.fill)
            ctx.setFillColor(style.fill2.cg)
            let gap = 0.3
            for i in -2..<9 {
                let x = (Double(i) + phase) * gap - 1
                ctx.addLines(between: [CGPoint(x: x, y: 0), CGPoint(x: x + gap / 2, y: 0), CGPoint(x: x + gap / 2 + 1, y: 1), CGPoint(x: x + 1, y: 1)])
                ctx.closePath()
            }
            ctx.fillPath()
        case .shine:
            let x = -0.12 + min(phase / 0.85, 1) * 1.14
            ctx.drawLinearGradient(gradient([clear(white), RGBA(0xFFFFFF, a: 0.95), clear(white)]), start: CGPoint(x: x - 0.17, y: x - 0.17), end: CGPoint(x: x + 0.17, y: x + 0.17), options: [])
        case .rainbow:
            let colors = (0...12).map { i -> RGBA in
                let c = NSColor(hue: (Double(i) / 6 + 1 - phase).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 1, alpha: 1)
                return RGBA(r: c.redComponent, g: c.greenComponent, b: c.blueComponent, a: 1)
            }
            ctx.drawLinearGradient(gradient(colors), start: .zero, end: CGPoint(x: 1.1, y: 1.1), options: everywhere)
        case .aurora:
            // Curtains of light that wave past each other.
            cover(style.fill2.mixed(with: RGBA(0x060B22), 0.72))
            let columns = 22
            for (i, color) in [style.fill2, style.fill, style.fill.mixed(with: white, 0.35)].enumerated() {
                for c in 0..<columns {
                    let x = Double(c) / Double(columns), w = 2 * Double.pi, a = w * x * (i == 1 ? -1 : 1) + turn + Double(i) * 2.1
                    let y = 0.34 + Double(i) * 0.14 + 0.15 * sin(a), light = 0.55 + 0.45 * sin(w * x * 2 - turn + Double(i))
                    var strong = color
                    strong.a = 0.85 * light
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: x, y: 0, width: 1.04 / Double(columns), height: 1))
                    ctx.drawLinearGradient(gradient([clear(color), strong, clear(color)], [0, 0.7, 1]), start: CGPoint(x: 0, y: y - 0.34), end: CGPoint(x: 0, y: y + 0.16), options: [])
                    ctx.restoreGState()
                }
            }
        case .waves:
            for (i, color) in [RGBA(0xFFFFFF, a: 0.42), style.fill, style.fill2, style.fill2.mixed(with: RGBA(0x04143C), 0.35)].enumerated() {
                let d = Double(i), way = i % 2 == 0 ? 1.0 : -1.0
                ctx.setFillColor(color.cg)
                ctx.move(to: CGPoint(x: 0, y: 1.1))
                for k in 0...32 {
                    let x = Double(k) / 32
                    ctx.addLine(to: CGPoint(x: x, y: 0.27 + d * 0.17 + 0.045 * sin(2 * .pi * (x * 1.7 + way * phase + d * 0.31)) + 0.02 * sin(2 * .pi * (x * 3.1 - way * phase + d * 0.2))))
                }
                ctx.addLine(to: CGPoint(x: 1, y: 1.1))
                ctx.closePath()
                ctx.fillPath()
            }
        case .flames:
            cover(style.fill2.mixed(with: RGBA(0x3A0500), 0.35))
            glow(style.fill2, 0.45, 0.95, 0.8)
            // Three rows of tongues that flicker at their own pace, the brightest in front.
            for (row, color) in [style.fill2.mixed(with: style.fill, 0.2), style.fill2.mixed(with: style.fill, 0.6), style.fill.mixed(with: white, 0.25)].enumerated() {
                let d = Double(row), tall = 0.98 - d * 0.27, n = 5, w = 1.16 / Double(n)
                ctx.setFillColor(color.cg)
                ctx.move(to: CGPoint(x: -0.1, y: 1.2))
                for k in 0..<n {
                    let o = Double(k) * 0.37 + d * 0.23, pace = Double(1 + (k + row) % 2), x = -0.1 + (Double(k) + 0.5 * Double(row % 2)) * w
                    let h = tall * (0.74 + 0.2 * sin(2 * .pi * (phase * pace + o)) + 0.08 * sin(2 * .pi * (phase * 3 - o))), sway = 0.05 * sin(2 * .pi * (phase * pace * 1 - o * 2)), low = 1.04 - tall * 0.32
                    ctx.addLine(to: CGPoint(x: x, y: low))
                    ctx.addCurve(to: CGPoint(x: x + w / 2 + sway, y: 1.02 - h), control1: CGPoint(x: x + w * 0.1, y: low - h * 0.3), control2: CGPoint(x: x + w * 0.5, y: 1.02 - h * 0.7))
                    ctx.addCurve(to: CGPoint(x: x + w, y: low), control1: CGPoint(x: x + w * 0.62, y: 1.02 - h * 0.7), control2: CGPoint(x: x + w * 0.98, y: low - h * 0.3))
                }
                ctx.addLine(to: CGPoint(x: 1.2, y: 1.2))
                ctx.closePath()
                ctx.fillPath()
            }
            for b in Self.embers {
                let t = at(b)
                var c = style.fill.mixed(with: white, 0.3)
                c.a = 1 - t
                ctx.setFillColor(c.cg)
                dot(b.x + 0.04 * sin(2 * .pi * (t + b.start)), 0.75 - t * 0.75, b.size)
            }
        case .snow:
            for b in Self.flakes {
                let t = at(b)
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
                dot(b.x + 0.035 * sin(2 * .pi * (t + b.start)), t * 1.12 - 0.06, b.size)
            }
        case .bubbles:
            for b in Self.foam {
                let t = at(b), x = b.x + 0.03 * sin(2 * .pi * (t * 2 + b.start)), y = 1.1 - t * 1.2, r = b.size * (0.6 + 0.5 * t)
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.3))
                dot(x, y, r)
                ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.85))
                ctx.setLineWidth(0.014)
                ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
                dot(x - r * 0.35, y - r * 0.35, r * 0.22)
            }
        case .confetti:
            for (i, b) in Self.paper.enumerated() {
                let t = at(b), tilt = 2 * .pi * (t * (i % 2 == 0 ? 1 : -1) + b.start)
                ctx.saveGState()
                ctx.translateBy(x: b.x + 0.04 * sin(2 * .pi * (t + b.start)), y: t * 1.16 - 0.08)
                ctx.rotate(by: tilt)
                ctx.setFillColor(Self.party[i % Self.party.count].cg)
                // It turns over while it falls.
                let h = b.size * (0.35 + 0.65 * abs(cos(tilt)))
                ctx.fill(CGRect(x: -b.size * 0.8, y: -h / 2, width: b.size * 1.6, height: h))
                ctx.restoreGState()
            }
        case .code:
            cover(style.fill2.mixed(with: RGBA(0x000A04), 0.82))
            let columns = 9, rows = 14, cell = 1.0 / Double(rows)
            for c in 0..<columns {
                let head = Double((c * 5) % rows) + phase * Double(rows) * (c % 3 == 0 ? 2 : 1)
                for r in 0..<rows {
                    let behind = (head - Double(r) + Double(rows)).truncatingRemainder(dividingBy: Double(rows)), t = behind / Double(rows)
                    var color = t < 0.1 ? style.fill.mixed(with: white, 0.7) : style.fill
                    color.a = pow(1 - t, 1.6)
                    ctx.setFillColor(color.cg)
                    // Some are narrow, like different letters.
                    ctx.fill(CGRect(x: (Double(c) + 0.14) / Double(columns), y: Double(r) * cell, width: ((c * 7 + r * 3) % 4 == 0 ? 0.36 : 0.7) / Double(columns), height: cell * 0.74))
                }
            }
        case .heartbeat:
            func beat(_ t: Double, _ width: Double) -> Double { exp(-pow((phase - t) / width, 2)) }
            let force = beat(0.2, 0.075) + 0.65 * beat(0.45, 0.09)
            glow(RGBA(0xFFFFFF, a: min(0.12 + 0.75 * force, 0.9)), 0.4, 0.42, 0.22 + 0.36 * force)
        }
    }
}
