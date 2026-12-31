import AppKit
import AVFoundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The user's own picture for an effect. It stays in the list, also while another one is in use.
struct EffectArt: Codable, Identifiable, Equatable {
    enum Place: String, Codable { case blur, trail, click }
    var id = UUID()
    var name: String
    var file: String
    var place: Place
}

/// Reads the pictures for effects: without empty edges and no larger than they are ever shown.
@MainActor
enum ArtFiles {
    struct Art { var frames: [CGImage], frameDuration: Double, size: CGSize
        /// Loops, for a trail.
        func frame(age: Double) -> CGImage { frames[Int(max(age, 0) / max(frameDuration, 0.01)) % frames.count] }
        /// Runs once from 0 to 1, for a click and along a blur.
        func frame(progress: Double) -> CGImage { frames[min(Int(max(progress, 0) * Double(frames.count)), frames.count - 1)] }
    }
    static let side = 256
    static let maxBytes = 20_000_000
    private static var loaded: [String: Art] = [:]

    static func load(_ file: String) -> Art? {
        if let hit = loaded[file] { return hit }
        guard !file.isEmpty else { return nil }
        let animation = ImageFiles.animation(file)
        guard let raw = animation?.frames ?? ImageFiles.load(file).map({ [$0] }), let first = raw.first else { return nil }
        // One box for all frames, so the picture does not jump.
        var box = CGRect.null
        for f in raw where f.width == first.width && f.height == first.height { if let b = filled(f) { box = box.union(b) } }
        if box.isNull { box = CGRect(x: 0, y: 0, width: first.width, height: first.height) }
        let k = min(Double(side) / max(box.width, box.height), 1), size = CGSize(width: max((box.width * k).rounded(), 1), height: max((box.height * k).rounded(), 1))
        let frames = raw.compactMap { f -> CGImage? in
            guard let cut = f.cropping(to: box), let c = context(Int(size.width), Int(size.height)) else { return nil }
            c.interpolationQuality = .high
            c.draw(cut, in: CGRect(origin: .zero, size: size))
            return c.makeImage()
        }
        guard !frames.isEmpty else { return nil }
        if loaded.count > 8 { loaded = [:] }
        let art = Art(frames: frames, frameDuration: animation?.frameDuration ?? 1, size: size)
        loaded[file] = art
        return art
    }

    private static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// The colors of a picture, from the top row down.
    private static func bytes(_ image: CGImage) -> (CGContext, UnsafeMutableBufferPointer<UInt8>)? {
        guard let c = context(image.width, image.height), let data = c.data else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (c, UnsafeMutableBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4))
    }

    /// The part that is not see-through.
    private static func filled(_ image: CGImage) -> CGRect? {
        guard let (c, b) = bytes(image) else { return nil }
        let w = image.width, h = image.height
        return withExtendedLifetime(c) {
            var x0 = w, x1 = -1, y0 = h, y1 = -1
            for y in 0..<h { for x in 0..<w where b[(y * w + x) * 4 + 3] > 8 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = y } }
            return x1 < 0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
        }
    }

    // MARK: Color

    private static var colored: [ObjectIdentifier: (source: CGImage, color: RGBA, result: CGImage)] = [:]

    /// The shape of a picture in one color.
    static func tinted(_ image: CGImage, _ color: RGBA) -> CGImage {
        if let hit = colored[ObjectIdentifier(image)], hit.source === image, hit.color == color { return hit.result }
        guard let c = context(image.width, image.height) else { return image }
        let r = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        c.draw(image, in: r)
        c.setBlendMode(.sourceIn)
        c.setFillColor(color.cg)
        c.fill(r)
        guard let result = c.makeImage() else { return image }
        if colored.count > 48 { colored = [:] }
        colored[ObjectIdentifier(image)] = (image, color, result)
        return result
    }

    // MARK: Checking

    struct Check: Equatable { var isGood: Bool, text: String }

    private static var checked: [String: (list: [Check], canClean: Bool)] = [:]

    /// What is right about a picture, and what could be better. Kept, because the page asks again with every move of a slider.
    static func checks(_ file: String) -> (list: [Check], canClean: Bool) {
        let key = file + (Language.isEnglish ? "" : " nl")
        if let hit = checked[key] { return hit }
        let new = examine(file)
        if checked.count > 20 { checked = [:] }
        checked[key] = new
        return new
    }

    private static func examine(_ file: String) -> (list: [Check], canClean: Bool) {
        guard let image = ImageFiles.load(file), let (c, b) = bytes(image) else { return ([Check(isGood: false, text: L("Dit bestand is weg of kapot. Kies het opnieuw."))], false) }
        let w = image.width, h = image.height, frames = load(file)?.frames.count ?? 1
        let clear = withExtendedLifetime(c) { stride(from: 3, to: b.count, by: 4).contains { b[$0] < 128 } }
        var out = [max(w, h) >= 128 ? Check(isGood: true, text: L("Scherp genoeg") + " (\(w) × \(h))") : Check(isGood: false, text: L("Klein plaatje: het kan wazig worden") + " (\(w) × \(h))")]
        out.append(clear ? Check(isGood: true, text: L("Doorzichtige achtergrond")) : Check(isGood: false, text: L("Geen doorzichtige achtergrond: je ziet een blok om je plaatje.")))
        if frames > 1 { out.append(Check(isGood: true, text: "\(frames) " + L("beeldjes"))) }
        return (out, !clear && frames == 1)
    }

    /// Makes the even color around a picture see-through, from the edge inward. Gives the name of the new file.
    static func clean(_ file: String) -> String? {
        guard let image = ImageFiles.load(file), let (c, b) = bytes(image) else { return nil }
        let w = image.width, h = image.height
        return withExtendedLifetime(c) {
            func far(_ i: Int, _ r: Int, _ g: Int, _ bl: Int) -> Int { max(abs(Int(b[i]) - r), abs(Int(b[i + 1]) - g), abs(Int(b[i + 2]) - bl)) }
            let r = Int(b[0]), g = Int(b[1]), bl = Int(b[2]), limit = 34
            var seen = [Bool](repeating: false, count: w * h), todo: [Int] = []
            func visit(_ x: Int, _ y: Int) {
                guard x >= 0, y >= 0, x < w, y < h else { return }
                let n = y * w + x
                if !seen[n], far(n * 4, r, g, bl) <= limit { seen[n] = true; todo.append(n) }
            }
            for x in 0..<w { visit(x, 0); visit(x, h - 1) }
            for y in 0..<h { visit(0, y); visit(w - 1, y) }
            while let n = todo.popLast() { let x = n % w, y = n / w; visit(x + 1, y); visit(x - 1, y); visit(x, y + 1); visit(x, y - 1) }
            let gone = seen.lazy.filter { $0 }.count
            // Nothing, or everything: then this is not a picture on an even background.
            guard gone > w * h / 50, gone < w * h * 49 / 50 else { return nil }
            for n in seen.indices where seen[n] { for k in 0..<4 { b[n * 4 + k] = 0 } }
            guard let made = c.makeImage(), let data = NSBitmapImageRep(cgImage: made).representation(using: .png, properties: [:]) else { return nil }
            let name = UUID().uuidString + ".png"
            return (try? ImageFiles.write(data, name)) == nil ? nil : name
        }
    }

    // MARK: Example

    /// A picture that is exactly right, to open and draw over: a flame for the blur, a star for the trail, and a growing ring of 12 frames for the click.
    static func example(_ place: EffectArt.Place) -> Data? {
        let n = place == .click ? 12 : 1, out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, n, nil) else { return nil }
        for i in 0..<n {
            guard let c = context(side, side) else { return nil }
            let f = Double(i) / Double(max(n - 1, 1)), mid = CGPoint(x: 128, y: 128)
            switch place {
            case .blur:
                c.setFillColor(RGBA(0xFF9F0A).cg); c.fillEllipse(in: CGRect(x: 96, y: 58, width: 140, height: 140))
                c.move(to: CGPoint(x: 150, y: 196)); c.addLine(to: CGPoint(x: 16, y: 128)); c.addLine(to: CGPoint(x: 150, y: 60)); c.fillPath()
                c.setFillColor(RGBA(0xFFE066).cg); c.fillEllipse(in: CGRect(x: 134, y: 92, width: 72, height: 72))
            case .trail:
                for k in 0..<10 {
                    let r = k % 2 == 0 ? 116.0 : 50, a = Double(k) * .pi / 5 + .pi / 2, p = CGPoint(x: mid.x + cos(a) * r, y: mid.y + sin(a) * r)
                    if k == 0 { c.move(to: p) } else { c.addLine(to: p) }
                }
                c.closePath(); c.setFillColor(RGBA(0xFFD60A).cg); c.fillPath()
            case .click:
                let r = 16 + 96 * f, width = 14 * (1 - f) + 2
                c.setAlpha(1 - f * 0.8); c.setStrokeColor(RGBA(0x7C5CFF).cg); c.setLineWidth(width)
                c.strokeEllipse(in: CGRect(x: mid.x - r, y: mid.y - r, width: r * 2, height: r * 2))
            }
            guard let image = c.makeImage() else { return nil }
            CGImageDestinationAddImage(dest, image, n == 1 ? nil : [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 0.05, kCGImagePropertyAPNGUnclampedDelayTime: 0.05]] as CFDictionary)
        }
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}

extension EffectSettings {
    /// The picture of the user that is in use, if any.
    func art(_ place: EffectArt.Place) -> String? {
        switch place {
        case .blur: return blur == .custom && !blurImage.isEmpty ? blurImage : nil
        case .trail: return trail == .image && !trailImage.isEmpty ? trailImage : nil
        case .click: return click == .image && !clickImage.isEmpty ? clickImage : nil
        }
    }

    mutating func use(_ file: String, for place: EffectArt.Place) {
        switch place {
        case .blur: tuneBlur(); blurImage = file
        case .trail: trail = .image; trailImage = file
        case .click: click = .image; clickImage = file
        }
    }

    /// The effect of only this place, for a tile.
    func only(_ place: EffectArt.Place) -> EffectSettings {
        var e = self
        if place != .blur { e.blur = .off }
        if place != .trail { e.trail = .none }
        if place != .click { e.click = .none }
        return e
    }
}

// MARK: Views

/// The last tiles of a list: the user's own pictures, and a plus for a new one.
struct ArtTiles: View {
    @ObservedObject var store: Store
    let place: EffectArt.Place
    let face: CursorFace?
    let add: () -> Void

    var body: some View {
        let e = store.effects
        ForEach(store.art(place)) { a in
            let look: EffectSettings = { var x = e; x.use(a.file, for: place); return x.only(place) }()
            EffectTile(title: a.name, effects: look, face: face, selected: e.art(place) == a.file) { store.effects.use(a.file, for: place) }
                .contextMenu { Button(L("Verwijderen"), role: .destructive) { store.deleteArt(a) } }
        }
        PlusTile(action: add)
    }
}

private struct PlusTile: View {
    let action: () -> Void
    @ViewState private var hovering = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "plus").font(.title2.weight(.semibold))
                Text(L("Eigen plaatje")).font(.callout.weight(.medium))
            }
            .foregroundStyle(Color.accent).frame(maxWidth: .infinity, minHeight: 100)
            .background(Color.accent.opacity(hovering ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }.explained(L("Voeg je eigen plaatje toe."))
        .buttonStyle(.plain).onHover { hovering = $0 }
        .explained(L("Kies een foto, tekening of GIF, of sleep hem hierheen."))
    }
}

/// Lets a panel take pictures: with the plus and by dropping a file on it.
struct TakesArt: ViewModifier {
    let store: Store
    let place: EffectArt.Place
    @Binding var isChoosing: Bool
    func body(content: Content) -> some View {
        content
            .dropDestination(for: URL.self) { urls, _ in store.addArt(urls, for: place) }
            .fileImporter(isPresented: $isChoosing, allowedContentTypes: UTType.pictures, allowsMultipleSelection: true) { if case .success(let urls) = $0 { store.addArt(urls, for: place) } }
    }
}

/// Tells whether the chosen picture is right, and helps when it is not.
struct ArtReport: View {
    @ObservedObject var store: Store
    let place: EffectArt.Place
    var body: some View {
        if let file = store.effects.art(place) {
            let r = ArtFiles.checks(file)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(r.list, id: \.text) { c in
                    Label { Text(c.text).foregroundStyle(Color.quiet) } icon: { Image(systemName: c.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(c.isGood ? .green : .orange) }
                }
                if r.canClean { Button(L("Maak de achtergrond doorzichtig")) { store.cleanArt(file) }.padding(.top, 2).explained(L("Haalt de effen achtergrond van je plaatje weg.")) }
            }
            .font(.callout)
        }
    }
}

/// Exactly what a picture needs, with an example to start from.
struct ArtInfoButton: View {
    let place: EffectArt.Place
    @ViewState private var isOpen = false
    var body: some View {
        Button { isOpen = true } label: { Label(L("Wat heb ik nodig?"), systemImage: "info.circle").font(.callout) }.explained(L("Uitleg over wat voor plaatje goed werkt."))
            .buttonStyle(.plain).foregroundStyle(Color.accent)
            .popover(isPresented: $isOpen, arrowEdge: .bottom) { ArtInfo(place: place).frame(width: 380) }
    }
}

struct ArtInfo: View {
    let place: EffectArt.Place

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Zo maak je je eigen plaatje")).familyHeading(15)
            Text(purpose).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 8) {
                row(L("Bestand"), L("PNG is het beste. GIF, WebP, SVG, JPEG, HEIC en PDF werken ook. Hooguit 20 MB."))
                row(L("Maat"), L("256 × 256 pixels, vierkant. Een andere maat mag; onder 128 pixels wordt het wazig."))
                row(L("Achtergrond"), L("Doorzichtig. Is hij één effen kleur? Dan kan Curviko hem weghalen."))
                row(L("Lege rand"), L("Lege randen knipt Curviko zelf weg."))
                row(L("Animatie"), animation)
                if place != .click { row(L("Richting"), L("Teken een plaatje met een voorkant naar rechts.")) }
            }
            Divider()
            HStack {
                Text(L("Open het voorbeeld in een tekenapp en teken eroverheen.")).font(.callout).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(L("Bewaar voorbeeld…"), action: save).explained(L("Bewaar een voorbeeldplaatje om mee te beginnen."))
            }
        }
        .padding(18)
    }

    private var purpose: String {
        switch place {
        case .blur: return L("Je plaatje komt achter je cursor als je snel beweegt, in plaats van de vage cursor. Denk aan een vlam of strepen.")
        case .trail: return L("Je plaatje wordt steeds opnieuw neergezet achter je cursor, zoals sterretjes of pootafdrukken.")
        case .click: return L("Je plaatje verschijnt op de plek waar je klikt, één keer per klik.")
        }
    }
    private var animation: String {
        switch place {
        case .blur: return L("Mag, met hooguit 24 beeldjes. Het eerste beeldje staat bij je cursor, het laatste aan het eind.")
        case .trail: return L("Mag, met hooguit 24 beeldjes. Hij blijft herhalen.")
        case .click: return L("Mag, met hooguit 24 beeldjes. Hij speelt één keer af; hoe lang dat duurt, kies je met Duur.")
        }
    }

    private func row(_ title: String, _ text: String) -> some View {
        GridRow { Text(title).fontWeight(.semibold); Text(text).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Curviko \(place == .blur ? "effect" : place == .trail ? "trail" : "click").png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? ArtFiles.example(place)?.write(to: url, options: .atomic)
    }
}

/// The wallpaper of the user, small enough for the stage. Only read when it is asked for, and never kept or sent.
enum Wallpaper {
    private static let side = 1800

    @MainActor static func load() async -> CGImage? {
        guard let screen = NSScreen.main else { return nil }
        let url = NSWorkspace.shared.desktopImageURL(for: screen), display = uuid(screen)
        return await Task.detached(priority: .userInitiated) {
            // For a moving wallpaper macOS only names its standard picture, so look for the film first.
            if let moving = await aerial(display) { return moving }
            return url.flatMap(picture)
        }.value
    }

    private static func picture(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary)
    }

    @MainActor private static func uuid(_ screen: NSScreen) -> String? {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, u) as String?
    }

    /// One picture from the film that macOS plays, or its small preview.
    private static func aerial(_ display: String?) async -> CGImage? {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/com.apple.wallpaper")
        guard let data = try? Data(contentsOf: root.appendingPathComponent("Store/Index.plist")), let all = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let asset = asset(in: all, display: display) else { return nil }
        let film = root.appendingPathComponent("aerials/videos/\(asset).mov")
        if FileManager.default.fileExists(atPath: film.path) {
            let maker = AVAssetImageGenerator(asset: AVURLAsset(url: film))
            maker.maximumSize = CGSize(width: side, height: side)
            if let frame = try? await maker.image(at: .zero).image { return frame }
        }
        return picture(root.appendingPathComponent("aerials/thumbnails/\(asset).png"))
    }

    /// The film of the desktop that was used last on this display. The file is not documented, so anything unexpected means: no film.
    static func asset(in all: Any, display: String?) -> String? {
        var best: (date: Date, asset: String?)?
        func walk(_ x: Any, _ path: [String]) {
            guard let d = x as? [String: Any] else { return }
            if path.last == "Desktop", let content = d["Content"] as? [String: Any], let choice = (content["Choices"] as? [[String: Any]])?.first {
                if let i = path.lastIndex(of: "Displays"), i + 1 < path.count, let display, path[i + 1] != display { return }
                let isFilm = (choice["Provider"] as? String)?.hasSuffix(".aerials") == true
                let settings = (choice["Configuration"] as? Data).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: Any]
                // Only letters, digits and dashes: it becomes part of a file name.
                let asset = (settings?["assetID"] as? String).flatMap { UUID(uuidString: $0)?.uuidString }
                let date = [d["LastUse"], d["LastSet"]].compactMap { $0 as? Date }.max() ?? .distantPast
                if best == nil || date > best!.date { best = (date, isFilm ? asset : nil) }
                return
            }
            for (k, v) in d { walk(v, path + [k]) }
        }
        walk(all, [])
        return best?.asset
    }
}
