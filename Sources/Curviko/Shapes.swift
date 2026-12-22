import AppKit

enum ShapeKind: String, Codable, CaseIterable, Identifiable {
    case arrow, sharp, hand, beam, dot, ring, cross, star, heart
    case classic, kite, facet, wedge, stem, bold, corner, scifi, toon, finger, slimFinger, gauntlet, palm, sword, axe, pickaxe, hammer, bow, wand, bomb, wrench, brush, pencil, lens, target, scope, aim, hourglass, boot
    /// Drawn for Curviko itself: a round, friendly pointing hand.
    case pointer, pointerUp
    var id: String { rawValue }

    var title: String {
        switch self {
        case .arrow: return L("Pijl")
        case .sharp: return L("Strakke pijl")
        case .hand: return L("Handje")
        case .beam: return L("Tekst")
        case .dot: return L("Stip")
        case .ring: return L("Ring")
        case .cross: return L("Kruis")
        case .star: return L("Ster")
        case .heart: return L("Hart")
        case .pointer: return L("Wijzende hand")
        case .pointerUp: return L("Rechte wijshand")
        default: return L(ShapeArt.drawing(self)?.title ?? rawValue)
        }
    }

    /// Shapes leave a margin for their outline and glow.
    private static let inset = 0.1
    private static func place(_ p: CGPoint) -> CGPoint {
        CGPoint(x: inset + p.x * (1 - 2 * inset), y: inset + p.y * (1 - 2 * inset))
    }

    var hotspot: CGPoint {
        switch self {
        case .arrow, .sharp: return Self.place(CGPoint(x: 0.14, y: 0.02))
        case .hand: return Self.place(CGPoint(x: 0.42, y: 0.02))
        case .pointer: return Self.place(Self.roundHand(tilted: true).tip)
        case .pointerUp: return Self.place(Self.roundHand(tilted: false).tip)
        default: return ShapeArt.drawing(self)?.hotspot ?? CGPoint(x: 0.5, y: 0.5)
        }
    }

    /// Path in a unit square whose origin is the top left corner.
    var path: CGPath {
        if let art = ShapeArt.drawing(self) { return art.whole }
        let p = CGMutablePath()
        func poly(_ pts: [(Double, Double)]) {
            p.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
        func bar(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGPath {
            let r = min(w, h) / 2
            return CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
        }
        var result: CGPath = p
        switch self {
        case .arrow:
            poly([(0.14, 0.02), (0.14, 0.78), (0.32, 0.62), (0.45, 0.94), (0.60, 0.88), (0.47, 0.56), (0.70, 0.56)])
        case .sharp:
            poly([(0.14, 0.02), (0.36, 0.92), (0.50, 0.54), (0.88, 0.40)])
        case .hand:
            let palm = CGPath(roundedRect: CGRect(x: 0.34, y: 0.45, width: 0.50, height: 0.50), cornerWidth: 0.16, cornerHeight: 0.16, transform: nil)
            result = [bar(0.34, 0.02, 0.16, 0.65), bar(0.50, 0.34, 0.13, 0.3), bar(0.61, 0.37, 0.13, 0.3), bar(0.71, 0.41, 0.13, 0.3), bar(0.16, 0.50, 0.30, 0.16)]
                .reduce(palm) { $0.union($1) }
        case .beam:
            result = bar(0.46, 0.06, 0.08, 0.88).union(bar(0.32, 0.03, 0.36, 0.08)).union(bar(0.32, 0.89, 0.36, 0.08))
        case .dot:
            p.addEllipse(in: CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6))
        case .ring:
            let outer = CGPath(ellipseIn: CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9), transform: nil)
            result = outer.subtracting(CGPath(ellipseIn: CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6), transform: nil))
                .union(CGPath(ellipseIn: CGRect(x: 0.43, y: 0.43, width: 0.14, height: 0.14), transform: nil))
        case .cross:
            result = [bar(0.46, 0.02, 0.08, 0.34), bar(0.46, 0.64, 0.08, 0.34), bar(0.02, 0.46, 0.34, 0.08), bar(0.64, 0.46, 0.34, 0.08)]
                .reduce(bar(0.46, 0.46, 0.08, 0.08)) { $0.union($1) }
        case .star:
            poly((0..<10).map { i in
                let a = Double(i) * .pi / 5 - .pi / 2, r = i % 2 == 0 ? 0.48 : 0.21
                return (0.5 + cos(a) * r, 0.52 + sin(a) * r)
            })
        case .pointer: result = Self.roundHand(tilted: true).path
        case .pointerUp: result = Self.roundHand(tilted: false).path
        case .heart:
            p.move(to: CGPoint(x: 0.5, y: 0.92))
            p.addCurve(to: CGPoint(x: 0.5, y: 0.25), control1: CGPoint(x: -0.25, y: 0.42), control2: CGPoint(x: 0.22, y: -0.12))
            p.addCurve(to: CGPoint(x: 0.5, y: 0.92), control1: CGPoint(x: 0.78, y: -0.12), control2: CGPoint(x: 1.25, y: 0.42))
            p.closeSubpath()
        default: break
        }
        let k = 1 - 2 * Self.inset
        var t = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: Self.inset, ty: Self.inset)
        return result.copy(using: &t) ?? result
    }

    /// A chubby hand with the index finger up, the other fingers curled and the thumb to the side.
    /// Made from simple rounded parts, so it is our own drawing. Tilted, the fingertip leans to the top left.
    private static let hands = [false, true].map { tilted -> (path: CGPath, tip: CGPoint) in
        func round(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
            CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
        }
        let parts = [round(0.34, 0.04, 0.2, 0.56, 0.1), round(0.52, 0.36, 0.16, 0.24, 0.08), round(0.64, 0.40, 0.15, 0.22, 0.075),
                     round(0.72, 0.45, 0.13, 0.2, 0.065), round(0.12, 0.50, 0.32, 0.17, 0.085)]
        let hand = parts.reduce(round(0.28, 0.40, 0.56, 0.54, 0.2)) { $0.union($1) }
        var tip = CGPoint(x: 0.44, y: 0.04)
        var turn = tilted ? CGAffineTransform(translationX: 0.5, y: 0.5).rotated(by: -0.3).translatedBy(x: -0.5, y: -0.5) : .identity
        let turned = hand.copy(using: &turn) ?? hand
        tip = tip.applying(turn)
        // Fills the square, with the fingertip at the top.
        let box = turned.boundingBoxOfPath, k = 0.96 / max(box.width, box.height)
        var fit = CGAffineTransform(translationX: 0.5 - box.midX * k, y: 0.02 - box.minY * k).scaledBy(x: k, y: k)
        return (turned.copy(using: &fit) ?? turned, tip.applying(fit))
    }
    static func roundHand(tilted: Bool) -> (path: CGPath, tip: CGPoint) { hands[tilted ? 1 : 0] }
}

enum CursorRenderer {
    /// The outermost visible point at the top left: where a pointer would point.
    static func tip(of design: CursorDesign) -> CGPoint? {
        let n = 64
        var design = design
        design.play = nil
        guard let image = image(for: design, pixels: n), let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let p = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var best: (Int, Int)?
        for y in 0..<n { for x in 0..<n where p[(y * n + x) * 4 + 3] > 127 && x + y < best.map({ $0.0 + $0.1 }) ?? .max { best = (x, y) } }
        return best.map { CGPoint(x: Double($0.0) / Double(n), y: Double($0.1) / Double(n)) }
    }

    /// Draws a design as a square of `pixels` by `pixels`.
    static func image(for design: CursorDesign, pixels: Int, frame: Int = 0) -> CGImage? {
        guard let ctx = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        let side = Double(pixels), timeline = animation(of: design)
        let frame = timeline.map { $0.order[min(frame, $0.count - 1)] } ?? 0
        func move(_ center: CGPoint, isFree: Bool) {
            guard timeline != nil, let motion = design.play?.motion, ownFrames(design.source) == nil else { return }
            pose(motion, frame: frame, pivot: CGPoint(x: design.hotspot.x * side, y: side - design.hotspot.y * side), center: center, isFree: isFree, side: side, ctx)
        }
        // A sticker moves its picture only, so the small arrow stays where you click.
        if case .sticker = design.source {} else { move(CGPoint(x: side / 2, y: side / 2), isFree: false) }
        switch design.source {
        case .image(let file):
            guard let image = ImageFiles.animation(file).map({ $0.frames[min(frame, $0.frames.count - 1)] }) ?? ImageFiles.load(file) else { return nil }
            let w = Double(image.width), h = Double(image.height), k = side / max(w, h)
            ctx.interpolationQuality = max(w, h) <= 64 ? .none : .high
            // Against the top left, so a small picture keeps its tip in the corner.
            ctx.draw(image, in: CGRect(x: 0, y: side - h * k, width: w * k, height: h * k))
        case .sticker(let sticker):
            ctx.interpolationQuality = .high
            let part = sticker.hasPointer ? 0.76 : 0.96, left = sticker.hasPointer ? 0.24 : 0.02
            // From the top left in the design, from the bottom left in the context.
            let box = CGRect(x: left * side, y: sticker.hasPointer ? 0 : 0.02 * side, width: part * side, height: part * side)
            ctx.saveGState()
            move(CGPoint(x: box.midX, y: box.midY), isFree: true)
            switch sticker.picture {
            case .emoji(let text): drawEmoji(text, in: box, ctx)
            case .file(let file):
                guard let image = ImageFiles.animation(file).map({ $0.frames[min(frame, $0.frames.count - 1)] }) ?? ImageFiles.load(file) else { return nil }
                drawPicture(image, crop: sticker.crop, in: box, ctx)
            }
            ctx.restoreGState()
            if sticker.hasPointer { draw(sticker.pointer, scale: Sticker.pointerScale, side: side, ctx) }
        case .pixels(let art): draw(art, side: side, ctx)
        case .frames(let f): draw(f.frames[min(frame, f.frames.count - 1)], side: side, ctx)
        case .shape(let style):
            draw(style, scale: 1, side: side, phase: Double(frame) / Double(ShapePattern.frames), ctx)
        }
        return ctx.makeImage()
    }

    private static func draw(_ art: PixelArt, side: Double, _ ctx: CGContext) {
        guard let image = art.image else { return }
        // Sharp blocks; only a size that does not fit the grid gets soft edges.
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    }

    /// Draws a shape from the top left corner, in a part of the cursor.
    private static func draw(_ style: ShapeStyle, scale: Double, side: Double, phase: Double = 0, _ ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: 0, y: side)
        ctx.scaleBy(x: side * scale, y: -side * scale)
        let path = style.kind.path
        ctx.setLineJoin(.round)
        ctx.setLineWidth(0.1)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: style.glow ? 0 : -side * scale * 0.02),
                      blur: side * scale * (style.glow ? 0.1 : 0.05),
                      color: style.glow ? style.fill.cg : CGColor(gray: 0, alpha: 0.4))
        ctx.setStrokeColor(style.outline.cg)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: nil, colors: [style.fill.cg, style.fill2.cg] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0.2, y: 0.1), end: CGPoint(x: 0.75, y: 0.9),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        style.pattern?.draw(style, phase: phase, ctx)
        for part in ShapeArt.drawing(style.kind)?.parts ?? [] where part.shade > 0 {
            ctx.setFillColor(CGColor(gray: 0, alpha: part.shade))
            ctx.addPath(part.path)
            ctx.fillPath()
        }
    }

    /// An emoji as a picture, for trails and clicks.
    @MainActor private static var stamps: [String: CGImage] = [:]
    @MainActor static func stamp(_ text: String) -> CGImage? {
        if let hit = stamps[text] { return hit }
        guard let ctx = CGContext(data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        drawEmoji(text, in: CGRect(x: 3, y: 3, width: 90, height: 90), ctx)
        if stamps.count > 12 { stamps = [:] }
        stamps[text] = ctx.makeImage()
        return stamps[text]
    }

    private static func drawEmoji(_ text: String, in box: CGRect, _ ctx: CGContext) {
        func line(_ size: Double) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont(name: "AppleColorEmoji", size: size) ?? .systemFont(ofSize: size)]))
        }
        // Emoji have uneven margins, so measure the picture itself.
        ctx.textPosition = .zero
        let size = 100.0, measured = CTLineGetImageBounds(line(size), ctx)
        guard measured.width > 0, measured.height > 0 else { return }
        let k = box.width / max(measured.width, measured.height)
        ctx.textPosition = CGPoint(x: box.midX - measured.midX * k, y: box.midY - measured.midY * k)
        CTLineDraw(line(size * k), ctx)
    }

    private static func drawPicture(_ image: CGImage, crop: Sticker.Crop, in box: CGRect, _ ctx: CGContext) {
        let w = Double(image.width), h = Double(image.height)
        let k = box.width / (crop == .whole ? max(w, h) : min(w, h))
        let rect = CGRect(x: box.midX - w * k / 2, y: box.midY - h * k / 2, width: w * k, height: h * k)
        guard crop != .whole else { ctx.draw(image, in: rect); return }
        let line = box.width * 0.05, edge = box.insetBy(dx: line / 2, dy: line / 2), r = box.width * 0.2
        let path = crop == .circle ? CGPath(ellipseIn: edge, transform: nil) : CGPath(roundedRect: edge, cornerWidth: r, cornerHeight: r, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.draw(image, in: rect)
        ctx.restoreGState()
        // A white edge keeps the picture visible on any background.
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineWidth(line)
        ctx.addPath(path)
        ctx.strokePath()
    }
}
