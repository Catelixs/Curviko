import AppKit
import UniformTypeIdentifiers

/// One theme in one file, to give to somebody: its own cursors and pictures go along, built-in cursors by their number.
enum ThemeFile {
    static let ending = "curvikotheme"
    static var type: UTType { UTType(filenameExtension: ending) ?? .data }
    static let maxBytes = 60_000_000
    private struct Content: Codable { var curvikoTheme = 1, theme: Theme, designs: [CursorDesign], images: [String: Data] }

    /// What a file gives: the theme, the cursors it needs and the pictures for the effect lists.
    struct Opened { var theme: Theme, designs: [CursorDesign], art: [EffectArt] }

    static func write(_ theme: Theme, own: [CursorDesign]) throws -> Data {
        let used = Set(theme.cursors.values)
        let designs = own.filter { used.contains($0.id) }
        let files = Set(designs.flatMap(\.files) + theme.effects.files)
        return try JSONEncoder().encode(Content(theme: theme, designs: designs, images: ImageFiles.readAll(files)))
    }

    /// The file may come from anybody: every file gets a new name and has to be what it says, numbers stay
    /// within what the sliders allow, and unknown cursors are left out. Nothing is written when it fails.
    @MainActor
    static func read(_ data: Data, builtIn: [CursorDesign] = Catalog.designs) -> Opened? {
        guard data.count < maxBytes, let c = try? JSONDecoder().decode(Content.self, from: data) else { return nil }
        var names: [String: String] = [:]
        func fail() -> Opened? { names.values.forEach(ImageFiles.delete); return nil }
        let sound = c.theme.effects.clickSound.contains(".") ? c.theme.effects.clickSound : nil
        let wanted = Set(c.theme.cursors.values)
        let designs = c.designs.filter { wanted.contains($0.id) }
        for old in Set(designs.flatMap(\.files) + c.theme.effects.files) {
            guard let d = c.images[old] else { return fail() }
            let isSound = old == sound
            guard isSound ? d.count < 5_000_000 && NSSound(data: d) != nil : ImageFiles.decode(d) != nil else { return fail() }
            let ext = URL(fileURLWithPath: old).pathExtension.lowercased()
            let safe = isSound ? (["aif", "aiff", "wav", "mp3", "m4a", "caf", "snd"].contains(ext) ? ext : "snd") : (ext == "gif" ? "gif" : "png")
            let name = UUID().uuidString + "." + safe
            guard (try? ImageFiles.write(d, name)) != nil else { return fail() }
            names[old] = name
        }
        func renamed(_ s: CursorSource) -> CursorSource {
            switch s {
            case .image(let f): return .image(names[f] ?? f)
            case .sticker(var st):
                if case .file(let f) = st.picture { st.picture = .file(names[f] ?? f) }
                return .sticker(st)
            default: return s
            }
        }
        var ids: [UUID: UUID] = [:], own: [CursorDesign] = []
        for var d in designs {
            let new = UUID()
            ids[d.id] = new
            d.id = new
            d.name = d.name.limited(60)
            d.source = renamed(d.source)
            if var p = d.pressed { p.source = renamed(p.source); d.pressed = p }
            if var p = d.idle { p.source = renamed(p.source); d.idle = p }
            own.append(d.limited())
        }
        var t = c.theme
        t.id = UUID()
        t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines).limited(60)
        if t.name.isEmpty { t.name = L("Thema van een vriend") }
        let known = Set(builtIn.map(\.id))
        // Only the three roles, and only cursors that are in the file or in the app.
        t.cursors = c.theme.cursors.reduce(into: [:]) { r, pair in
            guard CursorRole(rawValue: pair.key) != nil else { return }
            if let new = ids[pair.value] { r[pair.key] = new } else if known.contains(pair.value) { r[pair.key] = pair.value }
        }
        var e = t.effects.limited()
        func file(_ f: String) -> String { f.isEmpty ? f : names[f] ?? "" }
        e.blurImage = file(e.blurImage)
        e.trailImage = file(e.trailImage)
        e.clickImage = file(e.clickImage)
        if let sound { e.clickSound = names[sound] ?? "" }
        t.effects = e
        let art = [(e.blurImage, EffectArt.Place.blur), (e.trailImage, .trail), (e.clickImage, .click)]
            .filter { !$0.0.isEmpty }.map { EffectArt(name: t.name, file: $0.0, place: $0.1) }
        return Opened(theme: t, designs: own, art: art)
    }
}

extension CursorDesign {
    /// Size, click point and waiting time within what the editor allows, wherever the design comes from (a shared theme, a backup, the settings).
    func limited() -> CursorDesign {
        func clamp(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x.isFinite ? min(max(p.x, 0), 1) : 0, y: p.y.isFinite ? min(max(p.y, 0), 1) : 0) }
        var d = self
        d.size = min(max(d.size.isFinite ? d.size : 32, 16), 128)
        d.hotspot = clamp(d.hotspot)
        if var p = d.pressed { p.hotspot = clamp(p.hotspot); d.pressed = p }
        if var p = d.idle { p.hotspot = clamp(p.hotspot); d.idle = p }
        if let a = d.idleAfter { d.idleAfter = min(max(a.isFinite ? a : CursorDesign.idleDelay, 1), 600) }
        return d
    }
}

extension ToolSettings {
    func limited() -> ToolSettings {
        var t = self
        func fit(_ k: WritableKeyPath<ToolSettings, Double>, _ r: ClosedRange<Double>) {
            let v = t[keyPath: k]
            t[keyPath: k] = v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : ToolSettings()[keyPath: k]
        }
        fit(\.highlightSize, 40...200); fit(\.highlightOpacity, 0.1...1); fit(\.spotlightSize, 120...700); fit(\.spotlightDarkness, 0.2...0.95)
        fit(\.spotlightSoftness, 0...0.9); fit(\.hideAfter, 2...30)
        return t
    }
}

extension EffectSettings {
    /// Every number within what the sliders allow, so a file from somebody else cannot make the app slow.
    func limited() -> EffectSettings {
        var e = self
        func fit(_ k: WritableKeyPath<EffectSettings, Double>, _ r: ClosedRange<Double>) {
            let v = e[keyPath: k]
            e[keyPath: k] = v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : EffectSettings()[keyPath: k]
        }
        fit(\.blurTime, 0.01...0.3); fit(\.blurStrength, 0.05...1); fit(\.blurGap, 1...40); fit(\.blurTail, 0...2); fit(\.blurFrom, 0...2000); fit(\.blurImageSize, 0.3...4)
        fit(\.trailLife, 0.1...2); fit(\.trailWidth, 2...48); fit(\.trailOpacity, 0.1...1); fit(\.trailTaper, 0...1.4); fit(\.trailGap, 0.3...5)
        fit(\.trailSpread, 0...4); fit(\.trailFall, -400...400); fit(\.trailTurn, 0...4)
        fit(\.clickSize, 0.3...4); fit(\.clickLife, 0.3...4); fit(\.clickOpacity, 0.1...1); fit(\.clickWidth, 1...14); fit(\.clickCount, 3...30)
        fit(\.clickEmojiCount, 1...10); fit(\.clickSpread, 0...3); fit(\.clickFall, -300...300); fit(\.clickSpin, -2...2)
        fit(\.pressScale, 0.5...1.5); fit(\.clickVolume, 0.05...1)
        e.trailEmoji = String(e.trailEmoji.prefix(4))
        e.clickEmoji = String(e.clickEmoji.prefix(4))
        return e
    }
}

extension Store {
    /// Saves a theme as a file, to send to somebody.
    /// Never a hidden file: no dot in front, no folders, and never without a name.
    static func fileName(_ title: String) -> String {
        var name = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while name.hasPrefix(".") || name.hasPrefix(" ") { name.removeFirst() }
        if name.isEmpty { name = L("Thema") }
        return name + "." + ThemeFile.ending
    }

    func export(_ theme: Theme) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Self.fileName(title(theme))
        panel.allowedContentTypes = [ThemeFile.type]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ThemeFile.write(theme, own: state.designs).write(to: url, options: .atomic) } catch { message = L("Opslaan mislukt") + ": " + error.localizedDescription }
    }

    /// Adds a theme from a file and uses it.
    @discardableResult
    func importTheme(_ url: URL) -> Bool {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let data = SafeRead.data(url, max: ThemeFile.maxBytes - 1) else { message = L("Niet gelukt om te lezen") + ": " + url.lastPathComponent; return false }
        guard let o = ThemeFile.read(data) else { message = L("Dit bestand is geen thema van Curviko."); return false }
        keep(o)
        return true
    }
}
