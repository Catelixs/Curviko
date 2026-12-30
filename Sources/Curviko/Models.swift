import AppKit
import SwiftUI

/// The system cursors that can be replaced.
enum CursorRole: String, Codable, CaseIterable, Identifiable {
    case arrow, hand, text
    var id: String { rawValue }
    var title: String {
        switch self {
        case .arrow: return L("Pijl")
        case .hand: return L("Handje")
        case .text: return L("Tekst")
        }
    }
}

struct RGBA: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double = 1

    init(_ hex: UInt32, a: Double = 1) {
        r = Double((hex >> 16) & 255) / 255
        g = Double((hex >> 8) & 255) / 255
        b = Double(hex & 255) / 255
        self.a = a
    }

    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .black
        r = c.redComponent; g = c.greenComponent; b = c.blueComponent; a = c.alphaComponent
    }

    init(r: Double, g: Double, b: Double, a: Double) { self.r = r; self.g = g; self.b = b; self.a = a }

    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    /// The same color on another place of the color wheel.
    func turned(_ degrees: Double) -> RGBA {
        let c = NSColor(srgbRed: r, green: g, blue: b, alpha: a), h = (c.hueComponent + degrees / 360).truncatingRemainder(dividingBy: 1)
        let n = NSColor(hue: h < 0 ? h + 1 : h, saturation: c.saturationComponent, brightness: c.brightnessComponent, alpha: a)
        return n.usingColorSpace(.sRGB).map { RGBA(r: $0.redComponent, g: $0.greenComponent, b: $0.blueComponent, a: a) } ?? self
    }

    func mixed(with o: RGBA, _ t: Double) -> RGBA {
        RGBA(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t, a: a + (o.a - a) * t)
    }
}

struct ShapeStyle: Codable, Hashable {
    var kind: ShapeKind
    var fill: RGBA
    var fill2: RGBA
    var outline: RGBA
    var glow = false
    /// Nil for the plain two colors.
    var pattern: ShapePattern?
}

/// An emoji, photo or GIF, usually with a small arrow that shows where you click.
struct Sticker: Codable, Hashable {
    enum Picture: Codable, Hashable {
        case emoji(String)
        /// File name inside the Images folder.
        case file(String)
    }
    enum Crop: String, Codable, CaseIterable, Identifiable {
        case whole, rounded, circle
        var id: String { rawValue }
        var title: String {
            switch self {
            case .whole: return L("Heel")
            case .rounded: return L("Vierkant")
            case .circle: return L("Rond")
            }
        }
    }
    var picture: Picture
    var crop = Crop.whole
    var hasPointer = true
    var pointer = ShapeStyle(kind: .arrow, fill: RGBA(0x111114), fill2: RGBA(0x111114), outline: RGBA(0xFFFFFF))

    /// The arrow takes this part of the cursor, from the top left corner.
    static let pointerScale = 0.5
    var hotspot: CGPoint {
        let h = pointer.kind.hotspot
        return hasPointer ? CGPoint(x: h.x * Self.pointerScale, y: h.y * Self.pointerScale) : CGPoint(x: 0.5, y: 0.5)
    }
}

enum CursorSource: Codable, Hashable {
    case sticker(Sticker)
    case shape(ShapeStyle)
    case pixels(PixelArt)
    /// Pixel art with more than one frame.
    case frames(PixelFrames)
    /// File name inside the Images folder.
    case image(String)

    var file: String? {
        switch self {
        case .image(let f): return f
        case .sticker(let s): if case .file(let f) = s.picture { return f } else { return nil }
        default: return nil
        }
    }
}

struct CursorDesign: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var source: CursorSource
    /// Width and height in points.
    var size: Double = 32
    /// The point that clicks, 0...1 from the top left corner.
    var hotspot: CGPoint
    /// Shown while a mouse button is down.
    var pressed: Pressed?
    struct Pressed: Codable, Hashable {
        var source: CursorSource, hotspot: CGPoint
        /// Size compared with the normal picture. Filled in from the click settings when the cursor is used.
        var scale: Double?
        var play: Playback?
    }
    /// Shown when the mouse has not moved for a while.
    var idle: Pressed?
    var idleAfter: Double?
    static let idleDelay = 3.0
    var play: Playback?
    /// Where the design is offered; nil means for every cursor.
    var role: CursorRole?

    static func sticker(_ name: String, _ picture: Sticker.Picture) -> CursorDesign {
        let s = Sticker(picture: picture)
        return CursorDesign(name: name, source: .sticker(s), size: 56, hotspot: s.hotspot)
    }

    /// What to show while a mouse button is down, as a design of its own.
    var whenPressed: CursorDesign? {
        pressed.map(showing)
    }
    var whenIdle: CursorDesign? { idle.map(showing) }

    private func showing(_ p: Pressed) -> CursorDesign {
        var d = self
        d.source = p.source
        d.hotspot = p.hotspot
        d.size = min(max((size * (p.scale ?? 1)).rounded(), 10), 200)
        d.play = p.play
        d.pressed = nil
        d.idle = nil
        return d
    }

    var isPixels: Bool { PixelFrames(source) != nil }

    /// The pictures this design needs on disk.
    var files: [String] { [source, pressed?.source, idle?.source].compactMap { $0?.file } }
}

enum TrailStyle: String, Codable, CaseIterable, Identifiable {
    case none, line, comet, dots, sparkles, stars, bubbles, emoji, ghosts, image
    /// Without the picture of the user, which has tiles of its own.
    static let drawn = allCases.filter { $0 != .image }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return L("Geen")
        case .line: return L("Lint")
        case .dots: return L("Stippen")
        case .ghosts: return L("Schaduw")
        case .emoji: return L("Emoji")
        case .sparkles: return L("Vonken")
        case .comet: return L("Komeet")
        case .stars: return L("Sterren")
        case .bubbles: return L("Bubbels")
        case .image: return L("Eigen plaatje")
        }
    }
}

enum ClickStyle: String, Codable, CaseIterable, Identifiable {
    case none, ring, echo, square, pulse, burst, rays, confetti, emoji, image
    static let drawn = allCases.filter { $0 != .image }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return L("Geen")
        case .ring: return L("Ring")
        case .pulse: return L("Golf")
        case .echo: return L("Echo")
        case .square: return L("Vierkant")
        case .rays: return L("Stralen")
        case .confetti: return L("Confetti")
        case .burst: return L("Spetter")
        case .emoji: return L("Emoji")
        case .image: return L("Eigen plaatje")
        }
    }
}

/// A color for everything at once: shaped cursors, trail and clicks.
struct Tint: Codable, Hashable {
    var first: RGBA, second: RGBA

    static let choices: [Tint] = [(0x7C5CFF, 0x21D4FD), (0x0A84FF, 0x5AC8FA), (0x00C7BE, 0x30D158), (0x34C759, 0xC6F24E), (0xFFD60A, 0xFF9F0A),
                                  (0xFF9F0A, 0xFF375F), (0xFF453A, 0xFF8A65), (0xFF2D92, 0xFF8AC6), (0xBF5AF2, 0xFF6BD6), (0x2C2C2E, 0x8E8E93)]
        .map { Tint(first: RGBA($0.0), second: RGBA($0.1)) }
}

enum BlurLevel: String, Codable, CaseIterable, Identifiable {
    case off, subtle, normal, strong, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return L("Uit")
        case .subtle: return L("Subtiel")
        case .normal: return L("Normaal")
        case .strong: return L("Sterk")
        case .custom: return L("Zelf instellen")
        }
    }
    /// Seconds of recent movement that are smeared.
    var shutter: Double {
        switch self {
        case .off: return 0
        case .subtle: return 0.025
        case .normal, .custom: return 0.045
        case .strong: return 0.09
        }
    }
    var opacity: Double {
        switch self {
        case .off: return 0
        case .subtle: return 0.45
        case .normal, .custom: return 0.6
        case .strong: return 0.8
        }
    }
}

struct EffectSettings: Codable, Equatable {
    var enabled = true
    var pauseInFullScreen = true

    var blur = BlurLevel.normal
    // The rest of the blur only counts for `.custom`.
    /// Seconds of recent movement that are smeared.
    var blurTime = 0.045
    var blurStrength = 0.6
    /// Points between two copies. Far apart they show as separate pictures.
    var blurGap = 2.5
    /// Size of the last copy, compared to the first.
    var blurTail = 1.0
    /// Points per second from where the blur begins to show.
    var blurFrom = 250.0
    var blurTinted = false
    var blurColor = RGBA(0x7C5CFF)
    /// A picture in the Images folder instead of the cursor.
    var blurImage = ""
    var blurImageSize = 1.0

    var trail = TrailStyle.none
    /// Seconds a piece of the trail stays visible.
    var trailLife = 0.35
    var trailWidth = 10.0
    var trailOpacity = 0.8
    var trailStart = RGBA(0x7C5CFF)
    var trailEnd = RGBA(0x21D4FD)
    var rainbow = false

    var trailEmoji = "✨"
    var trailImage = ""
    // Details, multiplied with what the style does by itself; 1 is normal.
    var trailGap = 1.0
    var trailSpread = 1.0
    var trailTaper = 1.0
    var trailTurn = 1.0
    /// Extra push up or down, in points per second squared.
    var trailFall = 0.0
    /// Pictures point where the mouse goes.
    var trailAims = false

    var click = ClickStyle.none
    var clickColor = RGBA(0x7C5CFF)
    var clickSize = 1.0
    var clickEmoji = "❤️"
    var clickEmojiCount = 1.0
    /// How long the effect lasts; 1 is normal.
    var clickLife = 1.0
    var clickOpacity = 1.0
    var clickWidth = 3.0
    var clickCount = 10.0
    var clickImage = ""
    var clickSpread = 1.0
    var clickFall = 0.0
    /// Turns during the effect.
    var clickSpin = 0.0
    /// Every click another color.
    var clickRainbow = false
    var clickRightOwn = false
    var clickRightColor = RGBA(0xFF9F0A)
    /// Size of the cursor itself while clicking.
    var pressScale = 1.0
    /// Empty, the name of a macOS sound, or a file in the Images folder.
    var clickSound = ""
    var clickVolume = 0.5

    var clickRing: Bool {
        get { click != .none }
        set { if newValue != clickRing { click = newValue ? .ring : .none } }
    }

    var isActive: Bool { enabled && (blur != .off || trail != .none || clickRing) }

    /// Names of the user's own files.
    var files: [String] { [blurImage, trailImage, clickImage, clickSound.contains(".") ? clickSound : ""].filter { !$0.isEmpty } }

    /// From a ready-made blur to sliders that start at the same look.
    mutating func tuneBlur() {
        guard blur != .custom else { return }
        let d = EffectSettings(), from = blur == .off ? .normal : blur
        blurTime = from.shutter; blurStrength = from.opacity
        (blurGap, blurTail, blurFrom, blurTinted, blurImage, blurImageSize) = (d.blurGap, d.blurTail, d.blurFrom, d.blurTinted, d.blurImage, d.blurImageSize)
        blur = .custom
    }

    /// The part a theme decides. The two switches belong to the user.
    func sameLook(as o: EffectSettings) -> Bool {
        var a = self
        a.enabled = o.enabled
        a.pauseInFullScreen = o.pauseInFullScreen
        return a == o
    }
}

/// Cursors and effects that belong together.
struct Theme: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// Design per `CursorRole`; a missing one is the macOS cursor.
    var cursors: [String: UUID] = [:]
    var effects: EffectSettings
    var tint: Tint?
}

/// How the app itself looks and behaves.
struct Preferences: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var title: String { self == .system ? L("Zelfde als macOS") : self == .light ? L("Licht") : L("Donker") }
        var appearance: NSAppearance? { self == .system ? nil : NSAppearance(named: self == .light ? .aqua : .darkAqua) }
    }
    var language = Language.english
    var mode = Mode.system
    /// How the window itself looks; the cursors do not change along.
    var uiTheme = UITheme.standard
    var uiEffect = UIEffect.theme
    /// Nil follows the theme, and with the standard theme the accent color of macOS.
    var accent: RGBA?
    var menuIcon = true
    var windowAtLaunch = false
    /// Asks GitHub once a day whether there is a newer version. Nothing else is sent.
    var checkForUpdates = true
    var saveEnergy = false
    var battery = BatteryMode.same
    /// Effects only on the screen with the menu bar.
    var mainScreenOnly = false
    var tools = ToolSettings()
    var speech = SpeechSettings()
    /// Changed shortcuts, per `ShortcutAction`. A missing one is the standard shortcut.
    var keys: [String: KeyCombo] = [:]
    /// Bundle identifiers of apps that get the normal cursor.
    var pausedApps: [String] = []

    static let accents: [RGBA] = [0x7C5CFF, 0x0A84FF, 0x00B8A9, 0x30B350, 0xFF9F0A, 0xFF453A, 0xFF2D92].map { RGBA($0) }
}

struct AppState: Codable {
    var designs: [CursorDesign] = []
    /// Own pictures for effects.
    var art: [EffectArt] = []
    var themes: [Theme] = []
    var assigned: [String: UUID] = [:]
    var cursorsEnabled = true
    /// Use the arrow design wherever macOS would show a cursor of its own.
    var everywhere = true
    var effects = EffectSettings()
    var tint: Tint?
    /// Multiplies the size of every cursor.
    var scale = 1.0
    var prefs = Preferences()
    var auto = Automation()
    var buddy = BuddySettings()

    /// Reads a saved file. Missing settings get their default, so files from older versions keep working.
    static func decode(_ data: Data) throws -> AppState {
        guard var saved = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppState())) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Until 0.5 the app was only in Dutch. Do not switch the language of somebody who is used to that.
        if saved["prefs"] == nil { saved["prefs"] = ["language": Language.dutch.rawValue] }
        // Until 0.6 there was one shortcut, with a switch.
        if var p = saved["prefs"] as? [String: Any], p["hotKey"] as? Bool == false, p["keys"] == nil {
            p["keys"] = [ShortcutAction.pause.rawValue: ["code": KeyCombo.off.code, "modifiers": 0]]
            saved["prefs"] = p
        }
        func upgrade(_ effects: Any?) -> [String: Any]? {
            guard var e = effects as? [String: Any] else { return nil }
            // 0.1 had a switch with separate sliders.
            if let on = e["blur"] as? Bool { e["blur"] = (on ? BlurLevel.normal : .off).rawValue }
            // Until 0.4 a click could only show a ring.
            if let on = e["clickRing"] as? Bool, e["click"] == nil { e["click"] = (on ? ClickStyle.ring : .none).rawValue }
            return e
        }
        func merge(_ a: [String: Any], _ b: [String: Any]) -> [String: Any] {
            a.merging(b) { old, new in
                if let o = old as? [String: Any], let n = new as? [String: Any] { return merge(o, n) }
                return new
            }
        }
        let defaults = base["effects"] as? [String: Any] ?? [:]
        saved["effects"] = upgrade(saved["effects"]) ?? defaults
        saved["themes"] = (saved["themes"] as? [[String: Any]] ?? []).map { t -> [String: Any] in
            var t = t
            t["effects"] = merge(defaults, upgrade(t["effects"]) ?? [:])
            return t
        }
        var state = try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: merge(base, saved)))
        state.buddy.upgrade()
        // Settings and backups can come from anywhere: every number within what the sliders allow.
        state.effects = state.effects.limited()
        for i in state.themes.indices { state.themes[i].effects = state.themes[i].effects.limited() }
        state.scale = state.scale.isFinite ? min(max(state.scale, 0.5), 2.5) : 1
        state.designs = state.designs.map { $0.limited() }
        // Names as long as the app itself allows: a backup with a name of megabytes would make search and every list slow.
        for i in state.themes.indices {
            state.themes[i].name = state.themes[i].name.limited(60)
            // An empty name would be shared as a hidden file.
            if state.themes[i].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { state.themes[i].name = L("Thema") }
        }
        for i in state.designs.indices { state.designs[i].name = state.designs[i].name.limited(60) }
        for i in state.buddy.pals.indices { state.buddy.pals[i].name = state.buddy.pals[i].name.limited(60) }
        state.prefs.tools = state.prefs.tools.limited()
        func fit(_ v: Double, _ r: ClosedRange<Double>) -> Double { v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : 1 }
        state.prefs.speech.speed = fit(state.prefs.speech.speed, 0.5...2)
        state.prefs.speech.volume = fit(state.prefs.speech.volume, 0.1...1)
        return state
    }
}
