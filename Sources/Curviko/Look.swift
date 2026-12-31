import AppKit
import SwiftUI

// The look of the window. The same themes, names and colours as Widiko and Velieko,
// so the apps feel like one family.

enum UITheme: String, Codable, CaseIterable, Identifiable {
    case standard, blur, frost, space, aurora, sunset, midnight, blue, green
    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return L("Standaard")
        case .blur: return L("Wazig glas")
        case .frost: return L("Vorst & sneeuw")
        case .space: return L("Ruimte")
        case .aurora: return L("Noorderlicht")
        case .sunset: return L("Zonsondergang")
        case .midnight: return L("Middernacht")
        case .blue: return L("Blauw")
        case .green: return L("Groen")
        }
    }
}

/// Moving things behind the window's content.
enum UIEffect: String, Codable, CaseIterable, Identifiable {
    case theme, none, snow, stars, rain, mist
    var id: String { rawValue }

    var title: String {
        switch self {
        case .theme: return L("Zoals het thema")
        case .none: return L("Geen")
        case .snow: return L("Sneeuw")
        case .stars: return L("Twinkelende sterren")
        case .rain: return L("Regen")
        case .mist: return L("Mist")
        }
    }
}

/// The theme and your own choices, worked out for light or dark.
struct UIStyle: Equatable {
    var dark = false
    var colours: [NSColor] = [.windowBackgroundColor]
    /// Nil keeps the accent colour of macOS.
    var accent: NSColor?
    var effect = UIEffect.none
    /// See-through, with what is behind the window blurred.
    var isTranslucent = false
    var tint = NSColor.clear
    var swatch: [NSColor] = []
    /// The window colour comes from macOS itself (`windowBackgroundColor`) instead of the theme.
    var isPlain = true

    private static func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
    }

    init() {}

    /// `solid` follows "Reduce transparency" of macOS: the see-through theme then gets a solid colour of its own.
    init(_ prefs: Preferences, dark: Bool, solid: Bool = false) {
        self.init(prefs.uiTheme, dark: dark)
        if prefs.uiEffect != .theme { effect = prefs.uiEffect }
        if solid { makeSolid() }
    }

    mutating func makeSolid() {
        guard isTranslucent else { return }
        isTranslucent = false
        isPlain = false
        // The colour the glass looks like most of the time, without what is behind it.
        colours = dark ? [Self.c(0.10, 0.12, 0.18), Self.c(0.13, 0.16, 0.24)] : [Self.c(0.90, 0.93, 0.98), Self.c(0.84, 0.89, 0.96)]
    }

    /// Every theme has a light and a dark version.
    init(_ theme: UITheme, dark: Bool) {
        func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { Self.c(r, g, b, a) }
        self.dark = dark
        isPlain = false
        switch theme {
        case .standard:
            // The calm family look: the same window and blue as Nuviko.
            colours = [dark ? c(0.082, 0.090, 0.129) : c(0.953, 0.961, 0.976)]
            accent = FamilyColour.fixed(FamilyColour.blue, dark: dark)
        case .blur:
            colours = [dark ? c(0.08, 0.10, 0.16) : c(0.92, 0.94, 0.98)]
            swatch = [c(0.54, 0.68, 0.86), c(0.24, 0.36, 0.54), c(0.86, 0.93, 1.0)]
            isTranslucent = true
            tint = dark ? c(0.05, 0.07, 0.13, 0.30) : c(1, 1, 1, 0.34)
            accent = dark ? c(0.62, 0.80, 1.00) : c(0.16, 0.42, 0.80)
        case .frost:
            colours = dark ? [c(0.05, 0.13, 0.26), c(0.08, 0.20, 0.36), c(0.13, 0.29, 0.47)]
                           : [c(0.68, 0.87, 1.00), c(0.52, 0.78, 0.97), c(0.74, 0.90, 1.00)]
            effect = .snow
            accent = dark ? c(0.52, 0.83, 1.00) : c(0.05, 0.40, 0.75)
        case .space:
            colours = dark ? [c(0.02, 0.02, 0.08), c(0.05, 0.03, 0.16), c(0.09, 0.04, 0.22)]
                           : [c(0.58, 0.50, 0.86), c(0.72, 0.60, 0.90), c(0.88, 0.72, 0.88)]
            effect = .stars
            accent = dark ? c(0.82, 0.47, 0.96) : c(0.45, 0.22, 0.72)
        case .aurora:
            colours = dark ? [c(0.02, 0.07, 0.15), c(0.03, 0.26, 0.28), c(0.20, 0.12, 0.36)]
                           : [c(0.66, 0.90, 0.86), c(0.72, 0.86, 0.94), c(0.84, 0.78, 0.95)]
            if dark { effect = .stars }
            accent = dark ? c(0.24, 0.88, 0.64) : c(0.00, 0.46, 0.36)
        case .sunset:
            colours = dark ? [c(0.13, 0.06, 0.20), c(0.34, 0.11, 0.26), c(0.52, 0.22, 0.20)]
                           : [c(0.99, 0.82, 0.70), c(0.98, 0.72, 0.70), c(0.86, 0.70, 0.88)]
            accent = dark ? c(1.00, 0.62, 0.38) : c(0.78, 0.22, 0.34)
        case .midnight:
            colours = [dark ? c(0.03, 0.03, 0.05) : c(0.90, 0.91, 0.94)]
            accent = dark ? c(0.70, 0.72, 0.82) : c(0.30, 0.32, 0.42)
        case .blue:
            colours = [dark ? c(0.05, 0.13, 0.25) : c(0.74, 0.85, 0.97)]
            accent = dark ? c(0.40, 0.68, 1.00) : c(0.08, 0.36, 0.78)
        case .green:
            colours = [dark ? c(0.05, 0.17, 0.12) : c(0.76, 0.90, 0.80)]
            accent = dark ? c(0.42, 0.85, 0.58) : c(0.08, 0.44, 0.26)
        }
    }

    func gradient(_ colours: [NSColor]? = nil) -> LinearGradient {
        LinearGradient(colors: (colours ?? self.colours).map { Color(nsColor: $0) }, startPoint: .top, endPoint: .bottom)
    }

    /// The colour of buttons and chosen things: your own, else the theme's, else the one of macOS.
    static func accent(_ prefs: Preferences) -> Color {
        if let own = prefs.accent { return own.color }
        guard prefs.uiTheme != .standard else { return Color(nsColor: FamilyColour.blue) }
        let theme = prefs.uiTheme
        return Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return UIStyle(theme, dark: dark).accent ?? .controlAccentColor
        })
    }
}

// MARK: - Behind the window's content

extension Color {
    /// A soft card without lines: white on a light window; on a dark one a calm dark layer, so grey text stays readable
    /// on the brighter dark themes too.
    static func box(hovering: Bool = false) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.16, alpha: hovering ? 0.72 : 0.6) : NSColor(white: 1, alpha: hovering ? 0.98 : 0.82) })
    }
}

extension FamilyLook {
    /// The colour of the main button follows the theme. The text on it is white or almost black, whichever reads
    /// better; when neither reaches 4.5, the button gets a touch darker (or lighter) until it does.
    static func curviko(_ accent: Color, dark: Bool) -> FamilyLook {
        // Always solid: a see-through colour from a hand-edited file would leave the text without a button behind it.
        var colour = (FamilyColour.fixed(NSColor(accent), dark: dark).usingColorSpace(.sRGB) ?? .systemBlue).withAlphaComponent(1)
        func lin(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        func lum(_ c: NSColor) -> CGFloat { 0.2126 * lin(c.redComponent) + 0.7152 * lin(c.greenComponent) + 0.0722 * lin(c.blueComponent) }
        let black: CGFloat = 0.0072 // the luminance of white 0.08, the dark text
        for _ in 0..<40 {
            let l = lum(colour), onWhite = 1.05 / (l + 0.05), onBlack = (l + 0.05) / (black + 0.05)
            if max(onWhite, onBlack) >= 4.6 { break }
            colour = colour.blended(withFraction: 0.04, of: NSColor(srgbRed: onWhite >= onBlack ? 0 : 1, green: onWhite >= onBlack ? 0 : 1, blue: onWhite >= onBlack ? 0 : 1, alpha: 1))?.usingColorSpace(.sRGB) ?? colour
        }
        let l = lum(colour)
        return FamilyLook(accent: Color(nsColor: colour), onAccent: 1.05 / (l + 0.05) >= (l + 0.05) / (black + 0.05) ? .white : Color(white: 0.08))
    }
}

struct ThemeBackground: View {
    let style: UIStyle

    var body: some View {
        ZStack {
            if !style.isPlain && !style.isTranslucent { style.gradient() }
            UIEffectView(effect: style.effect, dark: style.dark)
        }
        .background(WindowLook(style: style))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Snow, stars, rain or mist. Core Animation moves them outside the app, so Curviko itself does no work
/// for it; drawing them in SwiftUI 30 times a second cost a whole processor core. Stands still when the
/// window is not in use, or when the Mac asks for less motion.
struct UIEffectView: NSViewRepresentable {
    let effect: UIEffect
    let dark: Bool
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> EffectLayers { EffectLayers() }
    func updateNSView(_ view: EffectLayers, context: Context) {
        view.show(effect == .theme ? .none : effect, dark: dark, moving: activeState != .inactive && !reduceMotion)
    }
}

final class EffectLayers: NSView {
    private let holder = CALayer()
    private(set) var effect = UIEffect.none
    private var dark = false
    private(set) var isMoving = true
    private var builtFor = CGSize.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(holder)
    }
    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ effect: UIEffect, dark: Bool, moving: Bool) {
        if effect != self.effect || dark != self.dark {
            (self.effect, self.dark) = (effect, dark)
            build()
        }
        if moving != isMoving {
            isMoving = moving
            moving ? Self.resume(holder) : Self.pause(holder)
        }
    }

    override func layout() {
        super.layout()
        // Only a real change of size builds again; that keeps the flakes where they are while scrolling.
        if abs(bounds.width - builtFor.width) > 1 || abs(bounds.height - builtFor.height) > 1 { build() }
    }

    private static func pause(_ layer: CALayer) {
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.speed = 0
        layer.timeOffset = now
    }

    private static func resume(_ layer: CALayer) {
        let stopped = layer.timeOffset
        (layer.speed, layer.timeOffset, layer.beginTime) = (1, 0, 0)
        layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - stopped
    }

    /// Always the same "random" number from 0 to 1 for a particle.
    private static func chance(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index * 127 + salt * 311) + 0.5) * 43758.5453
        return value - floor(value)
    }

    /// A square of `side` points with a few particles in it, drawn once at the screen's sharpness.
    /// Particles stay clear of the edges, so the squares fit together without a seam.
    private func tile(_ side: CGFloat, _ count: Int, salt: Int, ink: CGColor, _ draw: (CGContext, CGPoint, Int) -> Void) -> CALayer {
        let scale = window?.backingScaleFactor ?? 2, px = Int(side * scale), layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: side, height: side)
        guard let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return layer }
        c.scaleBy(x: scale, y: scale)
        c.setFillColor(ink)
        c.setStrokeColor(ink)
        for i in 0..<count {
            let at = CGPoint(x: 18 + Self.chance(i, salt) * (side - 36), y: 18 + Self.chance(i, salt + 1) * (side - 36))
            draw(c, at, i)
        }
        layer.contents = c.makeImage()
        layer.contentsScale = scale
        return layer
    }

    /// The tile repeated over the whole window plus one extra row, so it can slide down without a gap.
    private func sheet(_ tile: CALayer, extra: Int = 1) -> CALayer {
        let side = tile.bounds.width, size = holder.bounds.size
        let across = CAReplicatorLayer(), down = CAReplicatorLayer()
        down.instanceCount = Int(ceil(size.height / side)) + extra
        down.instanceTransform = CATransform3DMakeTranslation(0, side, 0)
        down.addSublayer(tile)
        across.instanceCount = Int(ceil(size.width / side)) + 1
        across.instanceTransform = CATransform3DMakeTranslation(side, 0, 0)
        across.addSublayer(down)
        across.frame = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        return across
    }

    private static func rate(_ animation: CAAnimation, _ fps: Float) {
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: fps / 2, maximum: fps, preferred: fps)
    }

    /// Slides a sheet down by one tile, again and again; `sway` moves it a little to the sides as well.
    private func fall(_ sheet: CALayer, side: CGFloat, speed: CGFloat, sway: CGFloat = 0, fps: Float) {
        let down = CABasicAnimation(keyPath: "position.y")
        (down.byValue, down.duration, down.repeatCount) = (-side, Double(side / speed), .infinity)
        Self.rate(down, fps)
        sheet.add(down, forKey: "fall")
        if sway > 0 {
            let side = CABasicAnimation(keyPath: "position.x")
            (side.byValue, side.duration, side.autoreverses, side.repeatCount) = (sway, 3.4, true, .infinity)
            side.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            Self.rate(side, fps)
            sheet.add(side, forKey: "sway")
        }
        holder.addSublayer(sheet)
    }

    private static let cloud: CGImage? = {
        guard let c = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let g = CGGradient(colorsSpace: nil, colors: [CGColor.white, CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        return c.makeImage()
    }()

    private func build() {
        let size = bounds.size
        builtFor = size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        holder.sublayers?.forEach { $0.removeFromSuperlayer() }
        holder.frame = bounds
        guard size.width > 10, size.height > 10 else { return }
        let ink = dark || effect == .snow || effect == .mist ? CGColor.white : CGColor(srgbRed: 0.25, green: 0.3, blue: 0.5, alpha: 1)
        func flake(_ alpha: ClosedRange<Double>, _ radius: ClosedRange<Double>) -> (CGContext, CGPoint, Int) -> Void {
            { c, at, i in
                let r = radius.lowerBound + (radius.upperBound - radius.lowerBound) * Self.chance(i, 7)
                c.setAlpha(alpha.lowerBound + (alpha.upperBound - alpha.lowerBound) * Self.chance(i, 9))
                c.fillEllipse(in: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2))
            }
        }
        switch effect {
        case .snow:
            // Far away small and slow, close by larger and faster.
            fall(sheet(tile(220, 4, salt: 1, ink: ink, flake(0.35...0.55, 1...1.8))), side: 220, speed: 18, sway: 8, fps: 30)
            fall(sheet(tile(290, 4, salt: 3, ink: ink, flake(0.55...0.8, 1.8...3.2))), side: 290, speed: 34, sway: 14, fps: 30)
        case .rain:
            let drops = tile(240, 7, salt: 5, ink: ink) { c, at, i in
                c.setAlpha(0.12 + 0.16 * Self.chance(i, 4))
                c.setLineWidth(1)
                c.move(to: at)
                c.addLine(to: CGPoint(x: at.x + 1.5, y: at.y + 14))
                c.strokePath()
            }
            fall(sheet(drops), side: 240, speed: 480, fps: 30)
        case .stars:
            // Two skies that fade in turn: it twinkles, and nothing moves.
            for part in 0..<2 {
                let sky = sheet(tile(part == 0 ? 260 : 330, 12, salt: 11 + part * 4, ink: ink, flake(0.35...0.85, 0.5...1.4)), extra: 0)
                let twinkle = CABasicAnimation(keyPath: "opacity")
                (twinkle.fromValue, twinkle.toValue) = (1.0, 0.2)
                twinkle.duration = part == 0 ? 2.3 : 3.1
                (twinkle.autoreverses, twinkle.repeatCount) = (true, .infinity)
                twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                twinkle.timeOffset = Double(part) * 1.2
                Self.rate(twinkle, 10)
                sky.add(twinkle, forKey: "twinkle")
                holder.addSublayer(sky)
            }
        case .mist:
            for i in 0..<6 {
                let radius = size.width * (0.22 + 0.16 * Self.chance(i, 1)), blob = CALayer()
                blob.contents = Self.cloud
                blob.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
                blob.opacity = Float(dark ? 0.10 : 0.35)
                blob.position = CGPoint(x: -radius, y: size.height * (0.75 - 0.7 * Self.chance(i, 4)))
                let drift = CABasicAnimation(keyPath: "position.x")
                (drift.fromValue, drift.toValue) = (-radius, size.width + radius)
                drift.duration = 1 / (0.006 * (0.5 + Self.chance(i, 3)))
                drift.repeatCount = .infinity
                // Somewhere on its way already.
                drift.timeOffset = Self.chance(i, 2) * drift.duration
                Self.rate(drift, 10)
                blob.add(drift, forKey: "drift")
                holder.addSublayer(blob)
            }
        case .none, .theme: break
        }
    }
}

/// Gives the window itself the colour of the theme, or makes it see-through.
private struct WindowLook: NSViewRepresentable {
    let style: UIStyle

    final class Probe: NSView {
        var style = UIStyle() { didSet { if style != oldValue { apply() } } }
        override func viewDidMoveToWindow() { apply() }

        private func apply() {
            guard let window else { return }
            window.isOpaque = !style.isTranslucent
            window.backgroundColor = style.isPlain ? .windowBackgroundColor
                : style.isTranslucent ? style.tint : style.colours[style.colours.count / 2]
            window.setBlur(style.isTranslucent)
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.style = style }
}

private extension NSWindow {
    /// The same as in Widiko: `NSVisualEffectView` adds an almost opaque tint, this only blurs. The
    /// function is undocumented, so it is looked up; without it the window gets an almost solid colour.
    func setBlur(_ on: Bool) {
        typealias Connection = @convention(c) () -> Int32
        typealias Blur = @convention(c) (Int32, Int32, Int32) -> Int32
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        if windowNumber > 0, let connection = dlsym(all, "CGSMainConnectionID"), let blur = dlsym(all, "CGSSetWindowBackgroundBlurRadius"),
           unsafeBitCast(blur, to: Blur.self)(unsafeBitCast(connection, to: Connection.self)(), Int32(windowNumber), on ? 20 : 0) == 0 { return }
        if on { backgroundColor = backgroundColor.withAlphaComponent(0.92) }
    }
}

// MARK: - Choosing

/// A theme as a small window.
struct UIThemeCard: View {
    let theme: UITheme
    let dark: Bool

    var body: some View {
        let style = UIStyle(theme, dark: dark), ink = dark ? Color.white : Color.black
        let accent = Color(nsColor: style.accent ?? .controlAccentColor)
        style.gradient(style.isTranslucent ? style.swatch : nil).overlay(
            Canvas { context, size in
                if style.effect == .stars || style.effect == .snow {
                    for index in 0..<16 {
                        let x = Double((index * 61) % 100) / 100, y = Double((index * 37 + 11) % 100) / 100, d = (style.effect == .snow ? 2 : 1) + Double(index % 3) * 0.5
                        context.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height, width: d, height: d)), with: .color(.white.opacity(0.85)))
                    }
                }
                func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: 3), with: .color(colour))
                }
                let inside = size.width - 18, wide = floor(inside * 0.66), top = size.height - 39
                block(9, 10, wide, top, ink.opacity(0.20))
                block(9 + wide + 5, 10, inside - wide - 5, top, ink.opacity(0.11))
                let small = (inside - 15) / 4
                for index in 0..<4 { block(9 + Double(index) * (small + 5), size.height - 24, small, 15, index == 0 ? accent : ink.opacity(0.15)) }
            }
        )
    }
}

/// The part of Settings where you choose how Curviko itself looks. Cursors and effects do not change along.
struct AppStylePicker: View {
    @ObservedObject var store: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        let now = store.prefs.uiTheme
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(UITheme.allCases) { theme in
                let on = theme == now
                Button {
                    var p = store.prefs
                    p.uiTheme = theme
                    // Another theme shows its own colours.
                    (p.accent, p.uiEffect) = (nil, .theme)
                    store.prefs = p
                } label: {
                    VStack(spacing: 4) {
                        UIThemeCard(theme: theme, dark: scheme == .dark).frame(height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? Color.accent : .primary.opacity(0.15), lineWidth: on ? 3 : 1))
                        Text(theme.title).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(theme.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        if solid && now == .blur {
            Text(L("macOS staat op ‘Verminder transparantie’, dus Wazig glas krijgt een vaste kleur.")).font(.caption).foregroundStyle(Color.quiet)
        }
    }
}

extension Preferences {
    /// Only the theme, for showing its own colour.
    init(theme: UITheme) {
        self.init()
        uiTheme = theme
    }
}
