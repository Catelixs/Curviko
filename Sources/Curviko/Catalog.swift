import AppKit

/// A cursor ready to show: size and hotspot are in points.
struct CursorFace {
    var image: CGImage, size: CGSize, hotspot: CGPoint
    /// More than one for an animated cursor.
    var frames: [CGImage] = []
    var frameDuration = 0.0
    var playsOnce = false
    @MainActor private static var cache: [CursorDesign: CursorFace] = [:]
    @MainActor static func purge() { cache = [:] }

    init(image: CGImage, size: CGSize, hotspot: CGPoint) { self.image = image; self.size = size; self.hotspot = hotspot }

    /// The editor makes a new version with every stroke, so it does not keep them.
    @MainActor init?(_ d: CursorDesign, keep: Bool = true) {
        if keep, let hit = Self.cache[d] { self = hit; return }
        let timeline = CursorRenderer.animation(of: d)
        guard let image = CursorRenderer.image(for: d, pixels: Int(d.size * 3), frame: timeline?.still ?? 0) else { return nil }
        self.init(image: image, size: CGSize(width: d.size, height: d.size), hotspot: CGPoint(x: d.hotspot.x * d.size, y: d.hotspot.y * d.size))
        if let a = timeline {
            playsOnce = d.play?.mode == .once
            frames = (0..<a.count).compactMap { CursorRenderer.image(for: d, pixels: Int(d.size * 2), frame: $0) }
            frameDuration = a.frameDuration
        }
        // Dragging a slider in the editor makes many versions.
        if Self.cache.count > 150 { Self.cache = [:] }
        if keep { Self.cache[d] = self }
    }
}

extension CursorDesign {
    static func shape(_ name: String, _ kind: ShapeKind, _ fill: UInt32, _ fill2: UInt32? = nil,
                      outline: UInt32 = 0xFFFFFF, glow: Bool = false, size: Double = 32, pattern: ShapePattern? = nil, role: CursorRole? = nil) -> CursorDesign {
        CursorDesign(name: name, source: .shape(ShapeStyle(kind: kind, fill: RGBA(fill), fill2: RGBA(fill2 ?? fill),
                                                           outline: RGBA(outline), glow: glow, pattern: pattern)),
                     size: size, hotspot: kind.hotspot, role: role)
    }
}

/// The built-in themes and cursors. They are not stored with the user's data.
enum Catalog {
    static let themes: [Theme] = built.themes
    static let designs: [CursorDesign] = built.designs

    /// The order on the page, by what somebody is looking for.
    static let groups: [(title: String, themes: [Theme])] = [
        ("Rustig", [1, 2, 36, 30, 8, 27, 10, 24]), ("Kleur", [3, 4, 5, 6, 9, 7, 25, 29, 28, 23, 34]),
        ("Natuur", [18, 19, 11]), ("Seizoenen", [14, 39, 32, 12, 37, 38, 31, 13]), ("Fantasie", [17, 20, 15, 21, 22, 26, 33, 16, 35]),
    ].map { title, list in (title, list.compactMap { n in themes.first { $0.id == id(n * 10) } }) }

    /// Every theme once, for "All". The colourful ones first; a page full of grey says little.
    static let colourfulFirst: [Theme] = ([1, 0] + Array(2..<groups.count)).flatMap { groups[$0].themes }

    /// Not part of a theme.
    static func isLoose(_ d: CursorDesign) -> Bool { !themes.contains { $0.cursors.values.contains(d.id) } }

    /// Fixed ids, because the user's settings refer to them. Never renumber; only add.
    /// The theme with this number, as written in `built` (`add(n, …)`).
    static func theme(_ n: Int) -> Theme? { themes.first { $0.id == id(n * 10) } }

    private static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "C0000000-0000-4000-8000-%012d", n))! }

    private static let built: (themes: [Theme], designs: [CursorDesign]) = {
        var themes: [Theme] = [], designs: [CursorDesign] = []

        func add(_ n: Int, _ name: String, _ cursors: [CursorDesign] = [], _ edit: (inout EffectSettings) -> Void) {
            var e = EffectSettings()
            edit(&e)
            var t = Theme(id: id(n * 10), name: name, effects: e)
            for (role, cursor) in zip([CursorRole.arrow, .hand, .text], cursors) {
                var d = cursor
                d.id = id(n * 10 + 1 + CursorRole.allCases.firstIndex(of: role)!)
                d.name = name
                d.role = role
                designs.append(d)
                t.cursors[role.rawValue] = d.id
            }
            themes.append(t)
        }
        func set(_ arrow: ShapeKind, _ a: UInt32, _ b: UInt32, outline: UInt32 = 0xFFFFFF, glow: Bool = false, size: Double = 32, hand: ShapeKind = .hand, pattern: ShapePattern? = nil) -> [CursorDesign] {
            [arrow, hand, .beam].map { .shape("", $0, a, b, outline: outline, glow: glow, size: $0 == arrow ? size : min(size, 36), pattern: $0 == .beam ? nil : pattern) }
        }
        func moving(_ emoji: String, _ motion: Playback.Motion) -> CursorDesign {
            var d = CursorDesign.sticker("", .emoji(emoji))
            d.play = Playback(speed: 0.7, motion: motion)
            return d
        }
        func trail(_ e: inout EffectSettings, _ style: TrailStyle, _ a: UInt32, _ b: UInt32, width: Double = 10, life: Double = 0.35) {
            e.trail = style
            e.trailStart = RGBA(a)
            e.trailEnd = RGBA(b)
            e.clickColor = RGBA(a)
            e.trailWidth = width
            e.trailLife = life
        }

        add(1, "macOS") { $0.blur = .off }
        add(2, "Motion") { $0.blur = .normal }
        add(3, "Curviko", set(.arrow, 0x7C5CFF, 0x21D4FD, pattern: .flow)) { trail(&$0, .line, 0x7C5CFF, 0x21D4FD) }
        add(4, "Neon", set(.sharp, 0x00FFC6, 0x00B3FF, outline: 0x06121F, glow: true, pattern: .flow)) {
            trail(&$0, .line, 0x00FFC6, 0x00B3FF, width: 5, life: 0.5)
            $0.clickRing = true
        }
        add(5, "Zonsondergang", set(.arrow, 0xFFB347, 0xFF3D77, pattern: .flow)) { trail(&$0, .dots, 0xFFB347, 0xFF3D77, width: 9, life: 0.4) }
        add(6, "Snoep", set(.arrow, 0xFF8AC6, 0xFF3D8B, pattern: .bubbles)) {
            trail(&$0, .sparkles, 0xFF8AC6, 0xFF3D8B, width: 13, life: 0.45)
            $0.blur = .subtle
            $0.clickRing = true
        }
        add(7, "Goud", set(.sharp, 0xFFE27A, 0xF0A500, outline: 0x5A3A00, pattern: .shine)) {
            trail(&$0, .sparkles, 0xFFE27A, 0xF0A500, width: 9, life: 0.5)
            $0.blur = .subtle
        }
        add(8, "Schaduw", set(.arrow, 0x3A3A40, 0x111114)) {
            trail(&$0, .ghosts, 0x3A3A40, 0x111114, life: 0.3)
            $0.blur = .off
        }
        add(9, "Regenboog", set(.arrow, 0xFFFFFF, 0xFFFFFF, outline: 0x1B1B1F, pattern: .rainbow)) {
            trail(&$0, .line, 0xFF375F, 0xFF375F, width: 14, life: 0.45)
            $0.rainbow = true
            $0.blur = .subtle
        }
        add(10, "Presentatie", set(.arrow, 0xFFD60A, 0xFFB800, outline: 0x1B1B1F, size: 52)) {
            trail(&$0, .none, 0xFFD60A, 0xFF9F0A)
            $0.blur = .subtle
            $0.clickRing = true
        }

        func emojiTrail(_ e: inout EffectSettings, _ emoji: String, _ a: UInt32, _ b: UInt32, width: Double = 13, life: Double = 0.6) {
            trail(&e, .emoji, a, b, width: width, life: life)
            e.trailEmoji = emoji
            e.blur = .subtle
        }
        add(11, "Vuur", set(.sharp, 0xFFD60A, 0xFF453A, outline: 0x3A0A00, pattern: .flames)) { emojiTrail(&$0, "🔥", 0xFF9F0A, 0xFF453A); $0.click = .burst }
        add(12, "Winter", set(.arrow, 0x8FD0FF, 0x2F86F0, pattern: .snow)) { emojiTrail(&$0, "❄️", 0x9BDCFF, 0x4AA8FF); $0.click = .pulse }
        add(13, "Liefde", set(.arrow, 0xFF6F8A, 0xFF2D55, pattern: .heartbeat)) { emojiTrail(&$0, "💗", 0xFF8FA3, 0xFF2D55, width: 11); $0.click = .emoji; $0.clickEmoji = "❤️" }
        add(14, "Lente", set(.arrow, 0xFFC1DD, 0x7BD88F, pattern: .flow)) { emojiTrail(&$0, "🌸", 0xFFC1DD, 0x7BD88F); $0.click = .emoji; $0.clickEmoji = "🦋" }
        add(15, "Ruimte", [moving("🚀", .float)] + set(.arrow, 0x5E5CE6, 0xBF5AF2).dropFirst()) { emojiTrail(&$0, "✨", 0x5E5CE6, 0xBF5AF2); $0.click = .burst }
        add(16, "Feest", set(.arrow, 0xFF2D92, 0x7C2BFF, outline: 0x1B1B1F, pattern: .confetti)) {
            trail(&$0, .sparkles, 0xFF2D92, 0xFFD60A, width: 15, life: 0.7)
            $0.rainbow = true
            $0.blur = .subtle
            $0.click = .emoji
            $0.clickEmoji = "🎉"
        }

        add(17, "Galaxy", set(.sharp, 0x2B1A7A, 0x8A3FFC, glow: true, size: 38, pattern: .stars)) {
            trail(&$0, .stars, 0x9D8CFF, 0xFF7AE0, width: 11, life: 0.6)
            $0.blur = .subtle
            $0.click = .burst
        }
        add(18, "Noorderlicht", set(.facet, 0x2AF5A0, 0x8B5CFF, outline: 0x0B1B2B, glow: true, pattern: .aurora)) {
            trail(&$0, .line, 0x2AF5A0, 0x8B5CFF, width: 16, life: 0.7)
            $0.trailOpacity = 0.5
            $0.blur = .off
            $0.click = .echo
        }
        add(19, "Oceaan", set(.toon, 0x2FD9FF, 0x1467E8, hand: .finger, pattern: .waves)) {
            trail(&$0, .bubbles, 0x2FA8FF, 0x2FE0D0, width: 13, life: 0.8)
            $0.blur = .subtle
            $0.click = .pulse
        }
        add(20, "Komeet", set(.scifi, 0xFFD27A, 0xFF5A1F, outline: 0x2A0E05, pattern: .flames)) {
            trail(&$0, .comet, 0xFFC247, 0xFF3D1F, width: 15, life: 0.5)
            $0.blur = .off
            $0.click = .burst
        }
        add(21, "Toverstaf", set(.wand, 0xFFE27A, 0xB45CFF, outline: 0x2B1440, size: 40, pattern: .shine)) {
            trail(&$0, .stars, 0xFFD23F, 0xC77DFF, width: 13, life: 0.7)
            $0.blur = .off
            $0.click = .rays
        }
        add(22, "Ridder", set(.sword, 0xF4F7FB, 0x9FB0C6, outline: 0x1C2430, size: 42, hand: .gauntlet, pattern: .shine)) {
            trail(&$0, .sparkles, 0xDCE6F2, 0x9FB0C6, width: 8, life: 0.35)
            $0.click = .rays
            $0.clickColor = RGBA(0xFFB020)
        }
        add(23, "Kunstenaar", set(.brush, 0xFF5C8A, 0xFFB03A, outline: 0x2B1A12, size: 42, pattern: .flow)) {
            trail(&$0, .line, 0xFF5C8A, 0x5AC8FA, width: 18, life: 1.0)
            $0.rainbow = true
            $0.blur = .off
            $0.click = .confetti
        }
        add(24, "Vizier", set(.scope, 0xFF453A, 0xFF453A, outline: 0x1B1B1F, size: 40)) {
            trail(&$0, .none, 0xFF453A, 0xFF453A)
            $0.blur = .off
            $0.clickRing = true
        }
        add(25, "Zuurstok", set(.bold, 0xFF3B5C, 0xFFFFFF, outline: 0x7A1024, pattern: .stripes)) {
            trail(&$0, .dots, 0xFF3B5C, 0xFFB3C0, width: 10, life: 0.5)
            $0.blur = .subtle
            $0.click = .confetti
        }
        add(26, "Hacker", set(.corner, 0x36FF7A, 0x0FBF4F, outline: 0x04140A, glow: true, pattern: .code)) {
            trail(&$0, .dots, 0x36FF7A, 0x0B7A35, width: 6, life: 0.6)
            $0.blur = .off
            $0.click = .square
        }
        add(27, "Chroom", set(.kite, 0xFDFDFF, 0x8F98A8, outline: 0x22262E, pattern: .shine)) { $0.blur = .normal; $0.clickColor = RGBA(0x8F98A8); $0.trailStart = RGBA(0xC9D0DB); $0.trailEnd = RGBA(0x8F98A8) }
        add(28, "Disco", set(.facet, 0xFF2D92, 0x21D4FD, outline: 0x1B1B1F, size: 36, pattern: .rainbow)) {
            trail(&$0, .comet, 0xFF2D92, 0x21D4FD, width: 12, life: 0.6)
            $0.rainbow = true
            $0.blur = .off
            $0.click = .confetti
            $0.clickRainbow = true
        }
        add(29, "Pastel", set(.toon, 0xA9E8CE, 0xC3AEFF, outline: 0x6B5B95, hand: .finger, pattern: .bubbles)) {
            trail(&$0, .bubbles, 0xB9A7F0, 0x9FE3C8, width: 12, life: 0.7)
            $0.blur = .subtle
            $0.click = .pulse
        }
        add(30, "Minimaal", set(.wedge, 0x1B1B1F, 0x1B1B1F, size: 26)) { $0.blur = .subtle; $0.trailStart = RGBA(0x8E8E93); $0.trailEnd = RGBA(0x8E8E93); $0.clickColor = RGBA(0x8E8E93) }
        add(31, "Spook", [moving("👻", .float)] + set(.arrow, 0x3A3A40, 0x111114).dropFirst()) {
            trail(&$0, .ghosts, 0xB7B4D8, 0x5B5780, life: 0.5)
            $0.blur = .off
            $0.click = .emoji
            $0.clickEmoji = "🦇"
        }
        add(32, "Herfst", set(.toon, 0xFFB347, 0xB5451B, outline: 0x3B1A0A, hand: .finger, pattern: .flow)) { emojiTrail(&$0, "🍂", 0xFFB347, 0xB5451B); $0.click = .emoji; $0.clickEmoji = "🍁" }
        add(33, "Eenhoorn", [moving("🦄", .wiggle)] + set(.arrow, 0xFF8AC6, 0xB18CFF).dropFirst()) {
            trail(&$0, .line, 0xFF8AC6, 0xB18CFF, width: 14, life: 0.6)
            $0.rainbow = true
            $0.blur = .off
            $0.click = .emoji
            $0.clickEmoji = "🌈"
        }

        add(34, "Retro", [PixelCursors.arrow, PixelCursors.hand]) {
            trail(&$0, .dots, 0x7CFC9A, 0x21B8FD, width: 6, life: 0.5)
            $0.blur = .off
            $0.click = .square
        }
        add(35, "Pizza", [PixelCursors.pizza, PixelCursors.hand]) { emojiTrail(&$0, "🍕", 0xFFC247, 0xE5484D, width: 12); $0.click = .emoji; $0.clickEmoji = "🧀" }

        // Our own round hand: white with a soft glow, nothing taken from a game.
        add(36, "Zachte hand", set(.pointer, 0xFFFFFF, 0xE6EAFF, outline: 0x30344A, glow: true, size: 40, hand: .pointerUp)) {
            trail(&$0, .dots, 0xFFFFFF, 0xB9C2FF, width: 7, life: 0.35)
            $0.blur = .off
            $0.click = .pulse
            $0.clickColor = RGBA(0x8FA2FF)
        }

        // The seasons and holidays that were still missing. Spring, autumn, winter, Halloween and Valentine already had one.
        add(37, "Kerst", set(.arrow, 0xE8343F, 0xA5121F, outline: 0xFFFFFF, pattern: .snow)) {
            trail(&$0, .stars, 0xFFD54A, 0x1E9E5A, width: 11, life: 0.5)
            $0.blur = .subtle
            $0.click = .emoji
            $0.clickEmoji = "🎁"
        }
        add(38, "Vuurwerk", set(.sharp, 0x2A1F6B, 0x0B0A24, outline: 0xFFD54A, glow: true, pattern: .stars)) {
            trail(&$0, .sparkles, 0xFFD54A, 0xFF2D92, width: 13, life: 0.6)
            $0.rainbow = true
            $0.blur = .subtle
            $0.click = .rays
        }
        add(39, "Zomer", set(.toon, 0xFFD43B, 0xFF8A3D, outline: 0x6B3300, hand: .finger, pattern: .waves)) {
            trail(&$0, .bubbles, 0x4FD8FF, 0x1E90FF, width: 12, life: 0.5)
            $0.blur = .off
            $0.click = .emoji
            $0.clickEmoji = "🍉"
        }

        var waving = CursorDesign.shape("Zwaaiende hand", .palm, 0xFFFFFF, 0xE6EAFF, outline: 0x30344A, glow: true, size: 38)
        waving.play = Playback(speed: 0.7, motion: .wiggle)

        for (n, d) in ([
            CursorDesign.shape("Hart", .heart, 0xFF8AC6, 0xFF3D8B), .shape("Ster", .star, 0xFFE27A, 0xF0A500, outline: 0x5A3A00),
            .shape("Stip", .dot, 0xFF375F), .shape("Ring", .ring, 0x7C5CFF, 0x21D4FD), .shape("Richtkruis", .cross, 0x34E36B, outline: 0x0B2614),
            // The name of these is the name of the shape.
            .shape("", .classic, 0xFFFFFF, 0xE6E9F2, outline: 0x1B1B1F), .shape("", .stem, 0x5AC8FA, 0x0A84FF), .shape("", .finger, 0xFFD9B3, 0xF2A66B, outline: 0x4A2A12),
            .shape("", .slimFinger, 0xFFFFFF, outline: 0x1B1B1F), .shape("", .palm, 0xFFD9B3, 0xF2A66B, outline: 0x4A2A12, size: 36),
            .shape("", .gauntlet, 0xF4F7FB, 0x9FB0C6, outline: 0x1C2430, size: 40), .shape("", .axe, 0xD9E1EC, 0x9A6B3F, outline: 0x24180E, size: 42),
            .shape("", .pickaxe, 0x8FE3F2, 0x9A6B3F, outline: 0x24180E, size: 42), .shape("", .hammer, 0xC7CDD8, 0xB5803F, outline: 0x24180E, size: 40),
            .shape("", .bow, 0xC58A4A, 0x7A4A20, outline: 0x24180E, size: 40), .shape("", .bomb, 0x4A4A55, 0x17171C, size: 38),
            .shape("", .wrench, 0xE7EBF2, 0x8F98A8, outline: 0x22262E, size: 38), .shape("", .pencil, 0xFFE27A, 0xFF9F0A, outline: 0x3A2A08, size: 40),
            .shape("", .lens, 0x5AC8FA, 0x0A84FF, size: 38), .shape("", .target, 0xFF2D92, 0xFF8AC6, outline: 0x1B1B1F, size: 36), .shape("", .aim, 0xFF453A, 0xFF8A65, outline: 0x1B1B1F, size: 38),
            .shape("", .hourglass, 0xFFE27A, 0xC98A2B, outline: 0x3A2A08, size: 36), .shape("", .boot, 0xC58A4A, 0x7A4A20, outline: 0x24180E, size: 38),
        ] + PixelCursors.loose + [
            // Only added at the end, so the numbers of the others stay the same.
            .shape("Wijzende hand", .pointer, 0xFFFFFF, 0xE6EAFF, outline: 0x30344A, glow: true, size: 40), waving,
        ]).enumerated() {
            var d = d
            d.id = id(1001 + n)
            if case .shape(let s) = d.source, d.name.isEmpty { d.name = ShapeArt.drawing(s.kind)?.title ?? "" }
            d.role = .arrow
            designs.append(d)
        }
        return (themes, designs)
    }()

    static let oldStarters: [CursorDesign] = [
        .shape("Curviko", .arrow, 0x7C5CFF, 0x21D4FD),
        .shape("Neon", .sharp, 0x00FFC6, 0x00B3FF, outline: 0x06121F, glow: true),
        .shape("Zonsondergang", .arrow, 0xFFB347, 0xFF3D77),
        .shape("Wit", .arrow, 0xFFFFFF, outline: 0x1B1B1F),
        .shape("Snoep", .heart, 0xFF8AC6, 0xFF3D8B),
        .shape("Goud", .star, 0xFFE27A, 0xF0A500, outline: 0x5A3A00),
        .shape("Stip", .dot, 0xFF375F),
        .shape("Richtkruis", .cross, 0x34E36B, outline: 0x0B2614),
        .shape("Curviko-hand", .hand, 0x7C5CFF, 0x21D4FD),
        .shape("Neontekst", .beam, 0x00FFC6, 0x00B3FF, outline: 0x06121F, glow: true, size: 28),
    ]
}
