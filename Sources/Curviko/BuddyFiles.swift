import AppKit
import UniformTypeIdentifiers

/// One buddy in one file, to keep or to give to somebody.
enum BuddyFile {
    static let ending = "curvikobuddy"
    static var type: UTType { UTType(filenameExtension: ending) ?? .data }
    private struct Content: Codable { var curvikoBuddy = 1, buddy: OwnBuddy, images: [String: Data] }

    static func write(_ b: OwnBuddy) throws -> Data {
        try JSONEncoder().encode(Content(buddy: b, images: ImageFiles.readAll(Set(b.files))))
    }

    /// The file may come from anybody, so every picture gets a new name and has to be a picture.
    static func read(_ data: Data) -> OwnBuddy? {
        guard data.count < 60_000_000, let c = try? JSONDecoder().decode(Content.self, from: data) else { return nil }
        var new = c.buddy, names: [String: String] = [:]
        for old in new.files where names[old] == nil {
            guard let d = c.images[old], ImageFiles.decode(d) != nil else { names.values.forEach(ImageFiles.delete); return nil }
            let name = UUID().uuidString + (old.lowercased().hasSuffix(".gif") ? ".gif" : ".png")
            guard (try? ImageFiles.write(d, name)) != nil else { names.values.forEach(ImageFiles.delete); return nil }
            names[old] = name
        }
        func renamed(_ d: CursorDesign) -> CursorDesign {
            var d = OwnBuddy.picture(d)
            switch d.source {
            case .image(let f): d.source = .image(names[f] ?? f)
            case .sticker(var s): if case .file(let f) = s.picture { s.picture = .file(names[f] ?? f); d.source = .sticker(s) }
            default: break
            }
            return d
        }
        new.id = UUID()
        new.name = new.name.limited(60)
        new.sit = renamed(new.sit)
        new.walk = new.walk.map(renamed)
        new.sleep = new.sleep.map(renamed)
        return new
    }
}

/// A picture with many small pictures in rows, as used in games.
struct SpriteSheet {
    let image: CGImage
    var columns: Int, rows: Int
    static let largest = 8192

    init?(_ data: Data) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(src, 0, nil),
              (8...Self.largest).contains(image.width), (8...Self.largest).contains(image.height) else { return nil }
        self.image = image
        (columns, rows) = (1, 1)
        (columns, rows) = guess()
    }

    var cell: (width: Int, height: Int) { (max(image.width / max(columns, 1), 1), max(image.height / max(rows, 1), 1)) }
    /// Drawings for the classic cat that runs after the cursor; many pets on the internet have this layout.
    var isOneko: Bool { image.width == image.height * 2 && image.width % 8 == 0 && (256...1024).contains(image.width) && columns == 8 && rows == 4 }

    /// Which pixels are drawn on, at most about four million: a huge sheet is looked at smaller, so guessing stays quick.
    private var mask: (m: [Bool], w: Int, h: Int)? {
        let k = min(1, (4_000_000 / Double(image.width * image.height)).squareRoot())
        let w = max(Int(Double(image.width) * k), 1), h = max(Int(Double(image.height) * k), 1)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let p = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (UnsafeBufferPointer(start: p, count: w * h).map { $0 > 100 }, w, h)
    }

    /// The finest grid with lines that cut through nothing, and with a drawing in most places.
    private func guess() -> (Int, Int) {
        let W = image.width, H = image.height
        guard let (m, w, h) = mask, m.contains(false) else { return W % H == 0 && W > H ? (W / H, 1) : (1, 1) }
        func isFree(x: Int) -> Bool { x < 1 || x >= w || !(0..<h).contains { m[$0 * w + x - 1] && m[$0 * w + x] } }
        func isFree(y: Int) -> Bool { y < 1 || y >= h || !(0..<w).contains { m[(y - 1) * w + $0] && m[y * w + $0] } }
        let across = (1...max(min(W / 8, 40), 1)).filter { n in W % n == 0 && (1..<n).allSatisfy { isFree(x: $0 * w / n) } }
        let down = (1...max(min(H / 8, 24), 1)).filter { n in H % n == 0 && (1..<n).allSatisfy { isFree(y: $0 * h / n) } }
        // Per number of rows, once: which columns have a drawing in each row. Then every grid is counted without looking at all pixels again.
        var bands: [Int: [Bool]] = [:]
        for r in down {
            var b = [Bool](repeating: false, count: r * w)
            for y in 0..<h { let j = min(y * r / h, r - 1) * w, row = y * w; for x in 0..<w where m[row + x] { b[j + x] = true } }
            bands[r] = b
        }
        func score(_ c: Int, _ r: Int) -> Double {
            let cw = W / c, ch = H / r, b = bands[r]!
            var full = 0
            for j in 0..<r { for i in 0..<c where (i * w / c..<max((i + 1) * w / c, i * w / c + 1)).contains(where: { b[j * w + min($0, w - 1)] }) { full += 1 } }
            let ratio = Double(max(cw, ch)) / Double(min(cw, ch))
            // Cells are usually square, or almost.
            return Double(full) / Double(c * r) >= 0.4 && ratio <= 2.6 ? Double(c * r) / (ratio * ratio) : 0
        }
        let best = across.flatMap { c in down.map { (c, $0, score(c, $0)) } }.max { $0.2 < $1.2 }
        return best.map { $0.2 > 0 ? ($0.0, $0.1) : (1, 1) } ?? (1, 1)
    }

    private func picture(_ column: Int, _ row: Int, side: Int) -> PixelArt? {
        let (w, h) = cell
        guard column < columns, row < rows, let part = image.cropping(to: CGRect(x: column * w, y: row * h, width: w, height: h)),
              let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Pixel for pixel when it fits, so nothing gets soft.
        let k = min(1, Double(side) / Double(max(w, h))), x = ((Double(side) - Double(w) * k) / 2).rounded(.down)
        ctx.interpolationQuality = k == 1 ? .none : .high
        ctx.draw(part, in: CGRect(x: x, y: 0, width: Double(w) * k, height: Double(h) * k))
        return ctx.makeImage().flatMap { PixelArt($0, side: side) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The moods, from places in the sheet. All get the same cut, so the buddy does not jump from one to the other.
    private func films(_ places: [[(Int, Int)]], _ speeds: [Double]) -> [PixelFrames?] {
        let side = min(max(cell.width, cell.height), 128)
        var all = places.map { list -> [PixelArt] in
            let found = list.compactMap { picture($0.0, $0.1, side: side) }, most = ImageFiles.maxFrames
            return found.count <= most ? found : (0..<most).map { found[$0 * found.count / most] }
        }
        let boxes = all.joined().compactMap(\.bounds)
        if let x0 = boxes.map(\.x.lowerBound).min(), let x1 = boxes.map(\.x.upperBound).max(), let y0 = boxes.map(\.y.lowerBound).min(), let y1 = boxes.map(\.y.upperBound).max() {
            let w = x1 - x0 + 1, n = max(w, y1 - y0 + 1), new = n + n % 2
            all = all.map { $0.map { $0.cut(x: x0 - (new - w) / 2, y: y1 + 1 - new, side: new) } }
        }
        return zip(all, speeds).map { $0.isEmpty ? nil : PixelFrames($0, perSecond: $1) }
    }

    /// `walk` and `sleep` are rows from 0; nil uses the row for sitting.
    func buddy(_ name: String, sit: Int, walk: Int?, sleep: Int?, facing: OwnBuddy.Facing, perSecond: Double = 8) -> OwnBuddy? {
        func row(_ r: Int?) -> [(Int, Int)] { r.map { r in (0..<columns).map { ($0, r) } } ?? [] }
        let f = films([row(sit), row(walk), row(sleep)], [perSecond, perSecond * 1.3, perSecond * 0.5])
        return f[0].map { OwnBuddy(name: name, sit: OwnBuddy.picture($0), walk: f[1].map(OwnBuddy.picture), sleep: f[2].map(OwnBuddy.picture), facing: facing) }
    }

    func oneko(_ name: String) -> OwnBuddy? {
        let f = films([[(3, 3)], [(3, 0), (3, 1)], [(2, 0), (2, 1)]], [1, 6, 1.5])
        return f[0].map { OwnBuddy(name: name, sit: OwnBuddy.picture($0), walk: f[1].map(OwnBuddy.picture), sleep: f[2].map(OwnBuddy.picture), facing: .right) }
    }
}

extension Store {
    /// Keeps a buddy and shows it.
    func keep(_ b: OwnBuddy) {
        var all = buddy
        var b = b
        b.name = b.name.limited(60).trimmingCharacters(in: .whitespacesAndNewlines)
        if b.name.isEmpty { b.name = L("Mijn buddy") }
        if let i = all.pals.firstIndex(where: { $0.id == b.id }) { all.pals[i] = b } else {
            guard all.pals.count < BuddySettings.mostPals else {
                message = String(format: L("Je hebt al %d eigen buddy's. Verwijder er eerst een."), BuddySettings.mostPals)
                // Pictures of an opened file are already on disk: take them away again.
                sweep()
                return
            }
            all.pals.append(b)
        }
        all.kind = .own
        all.pal = b.id
        all.isOn = true
        buddy = all
        sweep()
    }

    func delete(_ b: OwnBuddy) {
        var all = buddy
        all.forget(pal: b.id)
        buddy = all
        sweep()
    }

    func duplicate(_ b: OwnBuddy) {
        var new = b
        new.id = UUID()
        new.name += " " + L("kopie")
        keep(new)
    }

    /// A pixel buddy of the app as one of your own, to draw on.
    func ownCopy(of kind: BuddyKind) -> OwnBuddy? {
        func picture(_ mood: BuddyMood) -> CursorDesign? {
            BuddyStudio.sprite(kind, mood).map { f in
                var f = f
                if buddy.kind == kind, buddy.hue != 0 { f.frames = f.frames.map { $0.recolored { $0.turned(buddy.hue) } } }
                return OwnBuddy.picture(f)
            }
        }
        return picture(.sit).map { OwnBuddy(name: L("Mijn") + " " + kind.title, sit: $0, walk: picture(.walk), sleep: picture(.sleep), facing: .right) }
    }

    enum BuddyImport { case done, make(OwnBuddy), cut(SpriteSheet, String, URL), failed }

    /// Finds out by itself what somebody dropped: a buddy, a sheet with sprites, or just a picture.
    func openBuddy(_ url: URL) -> BuddyImport {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        let name = url.deletingPathExtension().lastPathComponent
        // A huge file would only fill the memory: a buddy or its pictures are far smaller.
        guard let data = SafeRead.data(url, max: 100_000_000 - 1) else { message = L("Niet gelukt om te lezen") + ": " + url.lastPathComponent; return .failed }
        if url.pathExtension.lowercased() == BuddyFile.ending {
            guard let b = BuddyFile.read(data) else { message = L("Dit bestand is geen buddy van Curviko."); return .failed }
            keep(b)
            return .done
        }
        let isMoving = CGImageSourceCreateWithData(data as CFData, nil).flatMap(ImageFiles.animation(from:)) != nil
        if !isMoving, let sheet = SpriteSheet(data), sheet.columns * sheet.rows > 1 {
            if sheet.isOneko, let b = sheet.oneko(name) { return .make(b) }
            return .cut(sheet, name, url)
        }
        return buddyPicture(url).map { .make(OwnBuddy(name: name, sit: $0)) } ?? .failed
    }

    func buddyPicture(_ url: URL) -> CursorDesign? { readFiles([url], for: nil).first.map(OwnBuddy.picture) }

    func export(_ b: OwnBuddy) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = b.name.replacingOccurrences(of: "/", with: "-") + "." + BuddyFile.ending
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try BuddyFile.write(b).write(to: url, options: .atomic) } catch { message = L("Opslaan mislukt") + ": " + error.localizedDescription }
    }
}
