import AppKit

/// Pixel art that comes with the app: groups of frames with a speed.
enum Sprite {
    static func read(_ name: String) -> [PixelFrames]? {
        guard let text = SpriteData.all[name], let zip = Data(base64Encoded: text), let raw = try? (zip as NSData).decompressed(using: .zlib) as Data else { return nil }
        let d = [UInt8](raw), side = Int(d[0]), colors = Int(d[1])
        let palette = (0..<colors).map { i in (0..<4).reduce(UInt32(0)) { $0 << 8 | UInt32(d[2 + i * 4 + $1]) } }
        var at = 2 + colors * 4
        let groups = (0..<Int(d[at])).map { (count: Int(d[at + 1 + $0 * 2]), perSecond: Double(d[at + 2 + $0 * 2]) / 10) }
        at += 1 + groups.count * 2
        return groups.map { g in
            PixelFrames((0..<g.count).map { _ in
                defer { at += side * side }
                return PixelArt(side: side, data: d[at..<at + side * side].map { palette[Int($0)] })
            }, perSecond: g.perSecond)
        }
    }
}

/// Ready-made pixel cursors. The drawings are black and white; they get their colors here.
enum PixelCursors {
    /// `colors` run from the tip to the far corner; `inside` is for the lines that do not touch the edge.
    private static func make(_ name: String, _ drawing: String, _ colors: [UInt32], line: UInt32 = 0x1B1B1F, inside: UInt32? = nil, size: Double = 32, tip: CGPoint? = nil, play: Playback? = nil) -> CursorDesign {
        guard var film = Sprite.read(drawing)?.first else { preconditionFailure(drawing) }
        let n = film.side, stops = colors.map { RGBA($0) }
        film.frames = film.frames.map { art in
            var new = art
            for y in 0..<n { for x in 0..<n {
                guard let c = art[x, y] else { continue }
                if c.r > 0.5 {
                    // Clear steps look more like pixel art than a smooth transition.
                    let t = (Double(x + y) / Double(2 * n - 2) * 8).rounded() / 8 * Double(stops.count - 1), i = min(Int(t), max(stops.count - 2, 0))
                    var fill = stops.count == 1 ? stops[0] : stops[i].mixed(with: stops[i + 1], t - Double(i))
                    fill.a = c.a
                    new[x, y] = fill
                } else if let inside, (-1...1).allSatisfy({ dy in (-1...1).allSatisfy { art.contains(x + $0, y + dy) && art[x + $0, y + dy] != nil } }) {
                    new[x, y] = RGBA(inside)
                } else { new[x, y] = RGBA(line) }
            } }
            return new
        }
        var d = CursorDesign(name: name, source: film.source, size: size, hotspot: tip ?? CGPoint(x: 0.04, y: 0.04))
        d.play = play
        return d
    }
    private static let middle = CGPoint(x: 0.5, y: 0.5)
    private static let back = Playback(mode: .bounce)

    static let arrow = make("Pixelpijl", "mega3", [0x7CFC9A, 0x21B8FD])
    static let hand = make("Pixelhand", "mega18", [0xFFE3C2, 0xF2A66B], line: 0x4A2A12, tip: CGPoint(x: 0.13, y: 0.04))
    static let pizza = make("Pizzapunt", "mega31", [0xFFE27A, 0xFFC247, 0xD98A3A], line: 0x5A2A0E, inside: 0xE5484D, size: 40)

    /// Only add at the end: their place decides their id.
    static let loose: [CursorDesign] = [
        arrow, make("Echopijl", "mega11", [0xFF2D92, 0xBF5AF2, 0x21D4FD], size: 40), make("Geruite pijl", "mega21", [0xFFFFFF, 0xFFD60A], size: 40), hand,
        make("Pixelzwaard", "mega30", [0xFFFFFF, 0xC9D6E6, 0xFFC247, 0x9A6B3F], line: 0x1C2430, inside: 0x6C7C92, size: 40),
        make("Bot", "mega5", [0xFFFFFF, 0xEADFC8], line: 0x4A3B2A, size: 40), pizza,
        make("Visje", "mega33", [0xFFB347, 0xFF6B3D, 0xFFD27A], line: 0x3B1A0A, inside: 0xFFFFFF, size: 40),
        make("Aardbei", "mega34", [0xFF6B7A, 0xE5263B], line: 0x4A0E18, inside: 0xFFE27A, size: 40), make("Schelp", "mega36", [0xFFE3EE, 0xFF9EC4, 0xC77DFF], line: 0x4A2350, size: 40),
        make("Rups", "mega32", [0xC6F24E, 0x34C759], line: 0x12381C, size: 40), make("Boor", "mega4", [0xF4F7FB, 0x9FB0C6, 0xFFB020], line: 0x22262E, size: 40),
        make("Dartpijl", "mega17", [0xFF453A, 0xFFFFFF], size: 40),
        make("Klok", "clock", [0xFFFFFF, 0xDDE6F5], tip: middle), make("Pixelzandloper", "sand", [0xFFF4D6, 0xFFE3A6], line: 0x6B4A1E, inside: 0xE0A030, tip: middle),
        make("Slinger", "pendulum", [0xFFE27A, 0xF0A500], tip: CGPoint(x: 0.47, y: 0.12), play: back), make("Metronoom", "metronome", [0xE2A868, 0xB5713A], line: 0x3A2010, tip: middle, play: back),
        make("Plusje", "aim003", [0x36FF7A], tip: middle, play: back), make("Groot kruis", "aim007", [0x21D4FD], tip: middle, play: back),
        make("Vijf punten", "aim008", [0xFFD60A], tip: middle, play: back), make("Doelring", "aim031", [0xFF453A], size: 48, tip: middle, play: back),
        make("Sluiter", "aim038", [0xFF2D92], size: 48, tip: middle, play: back), make("Kruisje", "aim046", [0xFF9F0A], tip: middle, play: back),
        make("Haakjes", "aim060", [0xBF5AF2], tip: middle, play: back),
    ]
}
