import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a)
}
func draw(_ px: Int) -> CGImage {
    let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: Double(px)); g.scaleBy(x: Double(px) / 1024, y: -Double(px) / 1024)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    g.saveGState(); g.addPath(tile); g.clip()
    g.drawLinearGradient(CGGradient(colorsSpace: space, colors: [c(0x2A1B6B), c(0x0C1030)] as CFArray, locations: nil)!,
                         start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: [])
    g.setLineJoin(.round)
    let pts = [(0.14, 0.02), (0.14, 0.78), (0.32, 0.62), (0.45, 0.94), (0.60, 0.88), (0.47, 0.56), (0.70, 0.56)]
    let arrow = CGMutablePath()
    arrow.addLines(between: pts.map { CGPoint(x: $0.0 * 520, y: $0.1 * 520) }); arrow.closeSubpath()
    // Smear along a curve, then the sharp arrow at its end.
    for i in 0..<60 {
        let f = Double(i) / 60
        g.saveGState()
        g.translateBy(x: 345 + 330 * f, y: 275 + 300 * f + 60 * f * f)
        g.scaleBy(x: 1 - f * 0.3, y: 1 - f * 0.3)
        g.setFillColor(c(f < 0.45 ? 0x3DE0FF : 0x8A6BFF, 0.2 * (1 - f)))
        g.addPath(arrow); g.fillPath(); g.restoreGState()
    }
    g.translateBy(x: 270, y: 215)
    g.setShadow(offset: CGSize(width: 0, height: -Double(px) * 0.01), blur: Double(px) * 0.03, color: c(0, 0.5))
    g.setStrokeColor(c(0xFFFFFF)); g.setLineWidth(56); g.addPath(arrow); g.strokePath()
    g.setShadow(offset: .zero, blur: 0, color: nil)
    g.addPath(arrow); g.clip()
    g.drawLinearGradient(CGGradient(colorsSpace: space, colors: [c(0x7C5CFF), c(0x21D4FD)] as CFArray, locations: nil)!,
                         start: CGPoint(x: 70, y: 20), end: CGPoint(x: 330, y: 480), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.restoreGState()
    return g.makeImage()!
}
for s in [16, 32, 128, 256, 512] {
    for k in [1, 2] {
        let data = NSBitmapImageRep(cgImage: draw(s * k)).representation(using: .png, properties: [:])!
        try data.write(to: out.appendingPathComponent("icon_\(s)x\(s)\(k == 2 ? "@2x" : "").png"))
    }
}
