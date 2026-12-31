import AppKit
import Compression
import SwiftUI
import UniformTypeIdentifiers

/// A square drawing. Row 0 is the top row.
struct PixelArt: Hashable {
    static let sizes = [16, 24, 32, 48, 64]
    let side: Int
    /// Red, green, blue and alpha in one number; 0 is transparent.
    private(set) var data: [UInt32]

    init(side: Int = 32) {
        self.side = side
        data = Array(repeating: 0, count: side * side)
    }

    init(side: Int, data: [UInt32]) {
        self.side = side
        self.data = data.count == side * side ? data : Array(repeating: 0, count: side * side)
    }

    /// Turns a picture into pixels. It keeps its proportions and stands in the middle.
    init?(_ image: CGImage, side: Int) {
        self.init(side: side)
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let w = Double(image.width), h = Double(image.height), k = Double(side) / max(w, h)
        ctx.draw(image, in: CGRect(x: (Double(side) - w * k) / 2, y: (Double(side) - h * k) / 2, width: w * k, height: h * k))
        guard let p = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for i in data.indices {
            let a = Int(p[i * 4 + 3])
            // Pixels are there or not; half transparent edges look dirty.
            guard a > 110 else { continue }
            func part(_ n: Int) -> UInt32 { UInt32(min(Int(p[i * 4 + n]) * 255 / a, 255)) }
            data[i] = part(0) << 24 | part(1) << 16 | part(2) << 8 | 255
        }
    }

    subscript(x: Int, y: Int) -> RGBA? {
        get { let v = data[y * side + x]; return v == 0 ? nil : RGBA(v >> 8, a: Double(v & 255) / 255) }
        set { data[y * side + x] = newValue.map(Self.number) ?? 0 }
    }
    private static func number(_ c: RGBA) -> UInt32 {
        func part(_ v: Double) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return part(c.r) << 24 | part(c.g) << 16 | part(c.b) << 8 | part(c.a)
    }

    func contains(_ x: Int, _ y: Int) -> Bool { (0..<side).contains(x) && (0..<side).contains(y) }
    var isEmpty: Bool { !data.contains { $0 & 255 != 0 } }

    mutating func fill(x: Int, y: Int, with color: RGBA?) {
        let target = data[y * side + x], new = color.map(Self.number) ?? 0
        guard target != new else { return }
        var stack = [(x, y)]
        while let (cx, cy) = stack.popLast() {
            guard contains(cx, cy), data[cy * side + cx] == target else { continue }
            data[cy * side + cx] = new
            stack += [(cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)]
        }
    }

    private func mapped(side new: Int, _ from: (Int, Int) -> (Int, Int)) -> PixelArt {
        var art = PixelArt(side: new)
        for y in 0..<new { for x in 0..<new { let (a, b) = from(x, y); if contains(a, b) { art.data[y * new + x] = data[b * side + a] } } }
        return art
    }
    func resized(to new: Int) -> PixelArt { mapped(side: new) { ((2 * $0 + 1) * side / (2 * new), (2 * $1 + 1) * side / (2 * new)) } }
    func shifted(_ dx: Int, _ dy: Int) -> PixelArt { mapped(side: side) { ($0 - dx, $1 - dy) } }
    func flipped() -> PixelArt { mapped(side: side) { (side - 1 - $0, $1) } }
    /// More room on all sides but the bottom, so something that stands keeps standing.
    func padded(to new: Int) -> PixelArt { mapped(side: new) { ($0 - (new - side) / 2, $1 - (new - side)) } }
    func cut(x: Int, y: Int, side new: Int) -> PixelArt { mapped(side: new) { ($0 + x, $1 + y) } }
    /// The part that is drawn on.
    var bounds: (x: ClosedRange<Int>, y: ClosedRange<Int>)? {
        var x0 = side, x1 = -1, y0 = side, y1 = -1
        for (i, v) in data.enumerated() where v & 255 != 0 { x0 = min(x0, i % side); x1 = max(x1, i % side); y0 = min(y0, i / side); y1 = max(y1, i / side) }
        return x1 < 0 ? nil : (x0...x1, y0...y1)
    }
    func recolored(_ change: (RGBA) -> RGBA) -> PixelArt {
        var known: [UInt32: UInt32] = [0: 0], art = self
        for (i, v) in data.enumerated() {
            if known[v] == nil { known[v] = Self.number(change(RGBA(v >> 8, a: Double(v & 255) / 255))) }
            art.data[i] = known[v]!
        }
        return art
    }
    func turned() -> PixelArt { mapped(side: side) { ($1, side - 1 - $0) } }

    var image: CGImage? {
        let bytes = data.flatMap { [UInt8($0 >> 24), UInt8($0 >> 16 & 255), UInt8($0 >> 8 & 255), UInt8($0 & 255)] }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

extension PixelArt: Codable {
    private enum Key: String, CodingKey { case side, zip, cells }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        // Until 0.5 every pixel was stored as four numbers.
        if let cells = try c.decodeIfPresent([RGBA?].self, forKey: .cells) {
            self.init(side: 32)
            for (i, color) in cells.prefix(data.count).enumerated() { data[i] = color.map(Self.number) ?? 0 }
            return
        }
        let side = try c.decode(Int.self, forKey: .side)
        guard (1...256).contains(side) else { throw CocoaError(.coderInvalidValue) }
        self.init(side: side)
        // Unpacked into room for exactly one drawing: a small file that unpacks to gigabytes stops there.
        let zip = try c.decode(Data.self, forKey: .zip), want = data.count * 4
        var raw = Data(count: want + 1)
        let got = raw.withUnsafeMutableBytes { out in
            zip.withUnsafeBytes { inp in
                compression_decode_buffer(out.bindMemory(to: UInt8.self).baseAddress!, want + 1, inp.bindMemory(to: UInt8.self).baseAddress!, zip.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard !zip.isEmpty, got == want else { throw CocoaError(.coderInvalidValue) }
        for i in data.indices { data[i] = (0..<4).reduce(0) { $0 << 8 | UInt32(raw[i * 4 + $1]) } }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(side, forKey: .side)
        let raw = Data(data.flatMap { [UInt8($0 >> 24), UInt8($0 >> 16 & 255), UInt8($0 >> 8 & 255), UInt8($0 & 255)] })
        try c.encode((raw as NSData).compressed(using: .zlib) as Data, forKey: .zip)
    }
}

/// One drawing, or several that play as an animation.
struct PixelFrames: Codable, Hashable {
    var frames: [PixelArt]
    var perSecond = 8.0
    var side: Int { frames.first?.side ?? 32 }

    init(_ frames: [PixelArt], perSecond: Double = 8) { self.frames = frames; self.perSecond = perSecond }

    /// Files from somebody else may hold anything, and no frames at all would stop the app.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // One by one, and never more than the studio can make: many small frames would add up to gigabytes.
        var list = try c.nestedUnkeyedContainer(forKey: .frames), all: [PixelArt] = []
        while !list.isAtEnd {
            guard all.count < ImageFiles.maxFrames else { throw CocoaError(.coderInvalidValue) }
            all.append(try list.decode(PixelArt.self))
        }
        frames = all
        perSecond = try min(max(c.decodeIfPresent(Double.self, forKey: .perSecond) ?? 8, 0.1), 60)
        guard let first = frames.first, frames.allSatisfy({ $0.side == first.side }) else { throw CocoaError(.coderInvalidValue) }
    }

    /// The same for all frames, with a size the studio knows.
    var editable: PixelFrames {
        if PixelArt.sizes.contains(side) { return self }
        var f = self
        f.frames = PixelArt.sizes.first { $0 > side }.map { n in frames.map { $0.padded(to: n) } } ?? frames.map { $0.resized(to: PixelArt.sizes.last!) }
        return f
    }

    @MainActor init?(url: URL, side: Int) {
        guard let data = SafeRead.data(url, max: ImageFiles.maxImportBytes), let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        if let a = ImageFiles.animation(from: src) {
            self.init(a.frames.compactMap { PixelArt($0, side: side) }, perSecond: min(max(1 / a.frameDuration, 1), 24))
        } else {
            guard let image = ImageFiles.decode(data), let art = PixelArt(image, side: side) else { return nil }
            self.init([art])
        }
        if frames.isEmpty { return nil }
    }

    init?(_ source: CursorSource) {
        switch source {
        case .pixels(let art): self.init([art])
        case .frames(let f): self = f
        default: return nil
        }
    }
    var source: CursorSource { frames.count == 1 ? .pixels(frames[0]) : .frames(self) }
}

// MARK: Export

@MainActor
enum Exporter {
    /// Pixel art grows by whole steps, so its pixels stay sharp.
    private static func size(_ d: CursorDesign) -> Int { PixelFrames(d.source).map { $0.side * max(512 / $0.side, 1) } ?? 512 }

    static func picture(_ d: CursorDesign, frame: Int = 0) -> Data? {
        var d = d
        // The frame on screen in the editor, not the one at that moment of the animation.
        d.play = nil
        return CursorRenderer.image(for: d, pixels: size(d), frame: frame).flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }

    static func animation(_ d: CursorDesign, as type: UTType) -> Data? {
        guard let a = CursorRenderer.animation(of: d) else { return nil }
        let out = NSMutableData(), isGIF = type == .gif
        guard let dest = CGImageDestinationCreateWithData(out, type.identifier as CFString, a.count, nil) else { return nil }
        let dict = isGIF ? kCGImagePropertyGIFDictionary : kCGImagePropertyPNGDictionary
        let once = d.play?.mode == .once
        // A GIF plays once when it does not say how often.
        if !(isGIF && once) { CGImageDestinationSetProperties(dest, [dict: [isGIF ? kCGImagePropertyGIFLoopCount : kCGImagePropertyAPNGLoopCount: once ? 1 : 0]] as CFDictionary) }
        for i in 0..<a.count {
            guard let image = CursorRenderer.image(for: d, pixels: size(d), frame: i) else { return nil }
            CGImageDestinationAddImage(dest, image, [dict: isGIF ? [kCGImagePropertyGIFDelayTime: a.frameDuration, kCGImagePropertyGIFUnclampedDelayTime: a.frameDuration]
                                                              : [kCGImagePropertyAPNGDelayTime: a.frameDuration, kCGImagePropertyAPNGUnclampedDelayTime: a.frameDuration]] as CFDictionary)
        }
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    static func save(_ data: Data?, name: String, type: UTType) {
        guard let data else { return failed(nil) }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = clean(name) + "." + (type == .gif ? "gif" : "png")
        panel.allowedContentTypes = [type]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url, options: .atomic) } catch { failed(error) }
    }

    /// The moving and the clicking picture, next to each other in a folder.
    static func saveBoth(_ d: CursorDesign) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L("Bewaar hier")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do { try writeBoth(d, to: folder) } catch { failed(error) }
    }

    static func writeBoth(_ d: CursorDesign, to folder: URL) throws {
        for (part, suffix) in [(d, "A"), (d.whenPressed, "B")] {
            guard let part else { continue }
            let moves = CursorRenderer.animation(of: part) != nil
            guard let data = moves ? animation(part, as: .gif) : picture(part) else { throw CocoaError(.fileWriteUnknown) }
            // Never replace a file that is already there.
            let base = clean(d.name) + " " + suffix, ext = moves ? "gif" : "png"
            var url = folder.appendingPathComponent("\(base).\(ext)"), n = 2
            while FileManager.default.fileExists(atPath: url.path) { url = folder.appendingPathComponent("\(base) \(n).\(ext)"); n += 1 }
            try data.write(to: url)
        }
    }

    private static func clean(_ name: String) -> String {
        let s = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? "Cursor" : s
    }
    private static func failed(_ error: Error?) {
        let alert = NSAlert()
        alert.messageText = L("Exporteren mislukt")
        alert.informativeText = error?.localizedDescription ?? ""
        alert.runModal()
    }
}

/// The choices that fit a cursor.
struct ExportItems: View {
    let design: CursorDesign
    /// The picture on screen, when the editor shows the clicking one.
    var part: CursorDesign?
    var frame = 0

    var body: some View {
        let d = part ?? design
        if CursorRenderer.animation(of: d) != nil {
            Button(L("Animatie als GIF…")) { Exporter.save(Exporter.animation(d, as: .gif), name: d.name, type: .gif) }
            Button(L("Animatie als PNG (mooiste randen)…")) { Exporter.save(Exporter.animation(d, as: .png), name: d.name, type: .png) }
            Button(L("Alleen dit beeldje…")) { Exporter.save(Exporter.picture(d, frame: frame), name: d.name, type: .png) }
        } else {
            Button(L("Afbeelding (PNG)…")) { Exporter.save(Exporter.picture(d), name: d.name, type: .png) }
        }
        if design.pressed != nil { Button(L("Beeld A en B in een map…")) { Exporter.saveBoth(design) } }
    }
}

// MARK: Studio

enum PixelTool: String, CaseIterable, Identifiable {
    case pen, eraser, fill, picker, line, box, oval, move, hotspot
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pen: return L("Pen")
        case .eraser: return L("Gum")
        case .fill: return L("Vullen")
        case .picker: return L("Kleur oppakken")
        case .line: return L("Lijn")
        case .box: return L("Rechthoek")
        case .oval: return L("Cirkel")
        case .move: return L("Verschuiven")
        case .hotspot: return L("Klikpunt")
        }
    }
    var symbol: String {
        switch self {
        case .pen: return "pencil"
        case .eraser: return "eraser"
        case .fill: return "drop.fill"
        case .picker: return "eyedropper"
        case .line: return "line.diagonal"
        case .box: return "square"
        case .oval: return "circle"
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .hotspot: return "scope"
        }
    }
}

/// Everything the studio remembers while drawing. Apart from the views, so it can be tested.
struct PixelPen {
    var tool = PixelTool.pen
    var ink = RGBA(0x7C5CFF)
    var brush = 1
    var mirror = false
    var grid = true
    var ghost = true
    var index = 0
    private(set) var undo: [PixelFrames] = [], redo: [PixelFrames] = []
    private var base: PixelArt?
    private var first = (0, 0), last = (0, 0)

    static let colors: [RGBA] = [0x000000, 0x5F5F6B, 0xB8B8C4, 0xFFFFFF, 0xFF3B30, 0xFF9500, 0xFFCC00, 0x34C759,
                                 0x00C7BE, 0x32ADE6, 0x007AFF, 0x5856D6, 0xAF52DE, 0xFF2D92, 0xA2684A, 0xFFD2B0].map { RGBA($0) }

    mutating func remember(_ f: PixelFrames) {
        undo.append(f)
        if undo.count > 100 { undo.removeFirst() }
        redo = []
    }
    mutating func stepBack(_ f: inout PixelFrames) {
        guard let old = undo.popLast() else { return }
        redo.append(f)
        f = old
        index = min(index, f.frames.count - 1)
    }
    mutating func stepForward(_ f: inout PixelFrames) {
        guard let new = redo.popLast() else { return }
        undo.append(f)
        f = new
        index = min(index, f.frames.count - 1)
    }
    mutating func change(_ f: inout PixelFrames, _ body: (inout PixelFrames) -> Void) {
        let old = f
        body(&f)
        if f != old { remember(old) }
        index = min(index, f.frames.count - 1)
    }

    mutating func addFrame(_ f: inout PixelFrames, copy: Bool) {
        guard f.frames.count < ImageFiles.maxFrames else { return }
        let at = index
        change(&f) { $0.frames.insert(copy ? $0.frames[at] : PixelArt(side: $0.side), at: at + 1) }
        index = at + 1
    }
    mutating func moveFrame(_ f: inout PixelFrames, by step: Int) {
        let to = index + step, at = index
        guard f.frames.indices.contains(to) else { return }
        change(&f) { $0.frames.swapAt(at, to) }
        index = to
    }

    /// `p` in pixels of the drawing. Called for every mouse position of a stroke.
    mutating func drag(_ f: inout PixelFrames, to p: (Int, Int)) {
        guard f.frames.indices.contains(index) else { return }
        let starts = base == nil
        if starts {
            base = f.frames[index]
            first = p
            last = p
            if tool != .picker { remember(f) }
        }
        guard let base else { return }
        var art = f.frames[index]
        switch tool {
        case .hotspot: return
        case .picker:
            if art.contains(p.0, p.1), let c = art[p.0, p.1] { ink = c }
            return
        case .fill:
            guard starts, art.contains(p.0, p.1) else { return }
            art.fill(x: p.0, y: p.1, with: ink)
            if mirror, art.contains(art.side - 1 - p.0, p.1), art[art.side - 1 - p.0, p.1] != ink { art.fill(x: art.side - 1 - p.0, y: p.1, with: ink) }
        case .move: art = base.shifted(p.0 - first.0, p.1 - first.1)
        case .pen, .eraser: stroke(&art, last, p)
        case .line:
            art = base
            stroke(&art, first, p)
        case .box, .oval:
            art = base
            let (x0, x1, y0, y1) = (min(first.0, p.0), max(first.0, p.0), min(first.1, p.1), max(first.1, p.1))
            if tool == .box {
                for (a, b) in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))] { stroke(&art, a, b) }
            } else {
                let rx = Double(x1 - x0) / 2, ry = Double(y1 - y0) / 2, steps = max(8, (x1 - x0 + y1 - y0) * 4)
                for i in 0..<steps {
                    let a = Double(i) / Double(steps) * 2 * .pi
                    let q = (Int((Double(x0) + rx + cos(a) * rx).rounded()), Int((Double(y0) + ry + sin(a) * ry).rounded()))
                    stroke(&art, q, q)
                }
            }
        }
        last = p
        f.frames[index] = art
    }

    mutating func lift(_ f: PixelFrames) {
        base = nil
        // A stroke that changed nothing should not cost an undo.
        if undo.last == f { undo.removeLast() }
    }

    /// Joins two points, so a fast stroke has no holes.
    private func stroke(_ art: inout PixelArt, _ a: (Int, Int), _ b: (Int, Int)) {
        let steps = max(abs(b.0 - a.0), abs(b.1 - a.1), 1), color = tool == .eraser ? nil : ink
        for i in 0...steps {
            let x = a.0 + Int((Double((b.0 - a.0) * i) / Double(steps)).rounded()), y = a.1 + Int((Double((b.1 - a.1) * i) / Double(steps)).rounded())
            for dy in 0..<brush { for dx in 0..<brush {
                let q = (x + dx - (brush - 1) / 2, y + dy - (brush - 1) / 2)
                if art.contains(q.0, q.1) { art[q.0, q.1] = color }
                if mirror, art.contains(art.side - 1 - q.0, q.1) { art[art.side - 1 - q.0, q.1] = color }
            } }
        }
    }
}

private struct PixelImage: View {
    let art: PixelArt
    let side: Double
    var body: some View {
        // Drawn at the exact size of the screen: letting SwiftUI enlarge it makes the edges soft.
        let pixels = max(Int(side * 2) / art.side, 1) * art.side
        if let image = CursorRenderer.image(for: CursorDesign(name: "", source: .pixels(art), hotspot: .zero), pixels: pixels) {
            Image(decorative: image, scale: 1).resizable().frame(width: side, height: side)
        }
    }
}

/// Tools, canvas and the row of frames.
struct PixelBoard: View {
    @Binding var pen: PixelPen
    @Binding var film: PixelFrames
    @Binding var hotspot: CGPoint
    let changed: () -> Void
    /// A buddy is not clicked with, so it has no click point.
    var hasHotspot = true
    static let side = 384.0

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 3) {
                    ForEach(PixelTool.allCases.filter { hasHotspot || $0 != .hotspot }) { t in
                        icon(t.symbol, t.title, on: pen.tool == t) { pen.tool = t }
                    }
                    Divider().frame(width: 28).padding(.vertical, 3)
                    icon("arrow.uturn.backward", L("Maak ongedaan")) { pen.stepBack(&film); changed() }.keyboardShortcut("z").disabled(pen.undo.isEmpty)
                    icon("arrow.uturn.forward", L("Opnieuw")) { pen.stepForward(&film); changed() }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(pen.redo.isEmpty)
                }
                canvas
            }
            timeline
        }
    }

    private func icon(_ symbol: String, _ title: String, on: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 34, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(on ? AnyShapeStyle(Color.accent.opacity(0.25)) : AnyShapeStyle(.clear)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).explained(title).accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var canvas: some View {
        let n = film.side, cell = Self.side / Double(n), hot = CGPoint(x: hotspot.x * Self.side, y: hotspot.y * Self.side), index = min(pen.index, film.frames.count - 1)
        return ZStack {
            Canvas { ctx, size in
                let c = size.width / 32
                for y in 0..<32 { for x in 0..<32 where (x + y) % 2 == 0 { ctx.fill(Path(CGRect(x: Double(x) * c, y: Double(y) * c, width: c, height: c)), with: .color(.gray.opacity(0.14))) } }
            }
            if pen.ghost, index > 0 { PixelImage(art: film.frames[index - 1], side: Self.side).opacity(0.25) }
            PixelImage(art: film.frames[index], side: Self.side)
            if pen.grid {
                Path { p in
                    for i in 1..<n {
                        let v = Double(i) * cell
                        p.move(to: CGPoint(x: v, y: 0)); p.addLine(to: CGPoint(x: v, y: Self.side))
                        p.move(to: CGPoint(x: 0, y: v)); p.addLine(to: CGPoint(x: Self.side, y: v))
                    }
                }
                .stroke(.gray.opacity(0.28), lineWidth: 0.5)
            }
            if pen.mirror { Rectangle().fill(Color.accent.opacity(0.6)).frame(width: 1.5) }
            if hasHotspot { Path { p in
                p.move(to: CGPoint(x: hot.x - 9, y: hot.y)); p.addLine(to: CGPoint(x: hot.x + 9, y: hot.y))
                p.move(to: CGPoint(x: hot.x, y: hot.y - 9)); p.addLine(to: CGPoint(x: hot.x, y: hot.y + 9))
            }
            .stroke(.red, lineWidth: 2) }
        }
        .frame(width: Self.side, height: Self.side)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                if pen.tool == .hotspot {
                    hotspot = CGPoint(x: min(max(g.location.x / Self.side, 0), 1), y: min(max(g.location.y / Self.side, 0), 1))
                } else {
                    pen.drag(&film, to: (Int((g.location.x / cell).rounded(.down)), Int((g.location.y / cell).rounded(.down))))
                }
            }
            .onEnded { _ in
                if pen.tool != .hotspot { pen.lift(film); changed() }
            })
        .accessibilityLabel(L("Tekenvlak"))
    }

    private var timeline: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(film.frames.enumerated()), id: \.offset) { i, art in
                        Button { pen.index = i } label: {
                            PixelImage(art: art, side: 44)
                                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                                .overlay(alignment: .bottomTrailing) { Text("\(i + 1)").font(.system(size: 9)).foregroundStyle(Color.quiet).padding(2) }
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(pen.index == i ? Color.accent : .primary.opacity(0.12), lineWidth: pen.index == i ? 2 : 1))
                        }.explained(L("Ga naar dit beeldje."))
                        .buttonStyle(.plain).accessibilityLabel(L("Beeldje") + " \(i + 1)").accessibilityAddTraits(pen.index == i ? .isSelected : [])
                    }
                }
                .padding(1)
            }
            .frame(height: 50)
            HStack(spacing: 0) {
                icon("plus", L("Nieuw beeldje")) { pen.addFrame(&film, copy: false) }.disabled(film.frames.count >= ImageFiles.maxFrames)
                icon("plus.square.on.square", L("Kopieer dit beeldje")) { pen.addFrame(&film, copy: true) }.disabled(film.frames.count >= ImageFiles.maxFrames)
                icon("arrow.left", L("Beeldje naar voren")) { pen.moveFrame(&film, by: -1); changed() }.disabled(pen.index == 0)
                icon("arrow.right", L("Beeldje naar achteren")) { pen.moveFrame(&film, by: 1); changed() }.disabled(pen.index >= film.frames.count - 1)
                icon("trash", L("Verwijder beeldje")) { let i = pen.index; pen.change(&film) { $0.frames.remove(at: i) }; changed() }.disabled(film.frames.count == 1)
            }
        }
        .frame(width: Self.side + 44)
    }
}

/// Colors, brush and the other settings next to the canvas.
struct PixelControls: View {
    @Binding var pen: PixelPen
    @Binding var film: PixelFrames
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 8), spacing: 5) {
                ForEach(Array(PixelPen.colors.enumerated()), id: \.offset) { i, c in
                    Button { pen.ink = c; if pen.tool == .eraser || pen.tool == .picker { pen.tool = .pen } } label: {
                        RoundedRectangle(cornerRadius: 5).fill(c.color).frame(height: 24)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(pen.ink == c ? Color.accent : .primary.opacity(0.2), lineWidth: pen.ink == c ? 2.5 : 1))
                    }.explained(L("Teken met deze kleur."))
                    .buttonStyle(.plain).accessibilityLabel(L("Kleur") + " \(i + 1)")
                }
            }
            row(L("Eigen kleur")) { ColorPicker(L("Eigen kleur"), selection: Binding(get: { pen.ink.color }, set: { pen.ink = RGBA($0) }), supportsOpacity: false) }.explained(L("Kies zelf een kleur om mee te tekenen."))
            row(L("Penseel")) { Picker(L("Penseel"), selection: $pen.brush) { ForEach(1...4, id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented).frame(width: 130) }.explained(L("Hoe dik je tekent."))
            row(L("Raster")) {
                Picker(L("Raster"), selection: Binding(get: { film.side }, set: { n in pen.change(&film) { $0.frames = $0.frames.map { $0.resized(to: n) } }; changed() })) {
                    ForEach(PixelArt.sizes, id: \.self) { Text("\($0) × \($0)").tag($0) }
                }.explained(L("Hoeveel pixels je tekening breed is."))
                .fixedSize()
            }
            HStack(spacing: 14) {
                Toggle(L("Spiegel"), isOn: $pen.mirror).explained(L("Wat je links tekent, verschijnt ook rechts."))
                Toggle(L("Lijnen"), isOn: $pen.grid).explained(L("Toont lijnen tussen de pixels."))
                if film.frames.count > 1 { Toggle(L("Vorig"), isOn: $pen.ghost).explained(L("Toont het vorige beeldje licht erachter.")) }
            }
            .toggleStyle(.checkbox)
            HStack {
                Menu(L("Begin met…")) {
                    Button(L("Foto of GIF omzetten…"), action: convert)
                    Divider()
                    ForEach(ShapeKind.allCases) { k in Button(k.title) { start(k) } }
                }.explained(L("Begin met een foto of een vorm in plaats van leeg."))
                Menu(L("Bewerk")) {
                    Button(L("Spiegel dit beeldje")) { edit { $0.flipped() } }
                    Button(L("Draai een kwartslag")) { edit { $0.turned() } }
                    Button(L("Wis dit beeldje")) { edit { PixelArt(side: $0.side) } }
                }.explained(L("Spiegel, draai of wis dit beeldje."))
            }
            if film.frames.count > 1 {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Snelheid") + ": \(Int(film.perSecond)) " + L("per seconde"))
                    Slider(value: Binding(get: { film.perSecond }, set: { film.perSecond = $0.rounded() }), in: 1...24).accessibilityLabel(L("Snelheid")).explained(L("Hoeveel beeldjes per seconde je animatie speelt."))
                }
            }
        }
    }

    private func row<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        HStack { Text(title); Spacer(); content().labelsHidden() }
    }

    private func edit(_ body: (PixelArt) -> PixelArt) {
        let i = pen.index
        pen.change(&film) { $0.frames[i] = body($0.frames[i]) }
        changed()
    }

    private func start(_ kind: ShapeKind) {
        let d = CursorDesign(name: "", source: .shape(ShapeStyle(kind: kind, fill: pen.ink, fill2: pen.ink, outline: RGBA(kind == .arrow || kind == .sharp ? 0x000000 : 0xFFFFFF))), hotspot: .zero)
        guard let image = CursorRenderer.image(for: d, pixels: film.side * 8), let art = PixelArt(image, side: film.side) else { return }
        edit { _ in art }
    }

    private func convert() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url, let new = PixelFrames(url: url, side: film.side) else { return }
        if new.frames.count == 1 { edit { _ in new.frames[0] } } else { pen.change(&film) { $0 = new }; pen.index = 0; changed() }
    }
}
