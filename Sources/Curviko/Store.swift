import AppKit
import ImageIO
import ServiceManagement
import SwiftUI

extension Color {
    /// The color of the app itself. Set from the preferences, on the main thread.
    nonisolated(unsafe) static var accent = Color.accentColor
}

enum AppFolders {
    static let root: URL = {
        #if DEBUG
        // Tests use a folder of their own; a release always uses the real one.
        if let path = ProcessInfo.processInfo.environment["CURVIKO_DATA"] { return URL(fileURLWithPath: path, isDirectory: true) }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Curviko", isDirectory: true)
    }()
    static func folder(_ name: String) -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

/// Reads a file somebody chose or dropped, but never more than `max` bytes. The size of a link is not the size of what it
/// points to, so it follows links first; folders, devices and pipes are refused, and a file that grows meanwhile still stops at `max`.
enum SafeRead {
    static func data(_ url: URL, max: Int) -> Data? {
        let real = url.resolvingSymlinksInPath()
        guard let v = try? real.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true, (v.fileSize ?? 0) <= max,
              let handle = try? FileHandle(forReadingFrom: real) else { return nil }
        defer { try? handle.close() }
        // Nothing comes back for an empty file: there is nothing to use in it anyway.
        guard let data = try? handle.read(upToCount: max + 1), data.count <= max else { return nil }
        return data
    }
}

/// A file to share that misses a picture would be refused by Curviko itself, so it is not made at all.
struct MissingPicture: LocalizedError {
    var name: String
    var errorDescription: String? { L("Een plaatje ontbreekt op deze Mac") + ": " + name }
}

enum ImageFiles {
    /// Every picture, or an error naming the first that is gone.
    static func readAll<S: Sequence>(_ files: S) throws -> [String: Data] where S.Element == String {
        try files.reduce(into: [:]) { r, f in
            guard let d = read(f) else { throw MissingPicture(name: f) }
            r[f] = d
        }
    }

    private static let cache = NSCache<NSString, CGImage>()

    /// Evenly timed frames, because a macOS cursor has one duration for all of them.
    final class Animation {
        let frames: [CGImage], frameDuration: Double
        init(frames: [CGImage], frameDuration: Double) { self.frames = frames; self.frameDuration = frameDuration }
    }
    /// macOS refuses cursors with more frames.
    static let maxFrames = 24
    /// The largest cursor (128 points, three pixels per point, at the largest size) fits in this.
    static let maxSide = 1536
    private static var animations: [String: Animation?] = [:]

    private static func delay(_ src: CGImageSource, _ i: Int) -> Double? {
        guard let all = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any] else { return nil }
        for (dict, real, rounded) in [(kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
                                      (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
                                      (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime)] {
            guard let d = all[dict] as? [CFString: Any], let t = (d[real] ?? d[rounded]) as? Double else { continue }
            // Like browsers: no delay, or an extremely short one, means a tenth of a second.
            return t < 0.011 ? 0.1 : t
        }
        return nil
    }

    private static func isAnimated(_ src: CGImageSource) -> Bool { CGImageSourceGetCount(src) > 1 && delay(src, 0) != nil }

    static func animation(_ file: String) -> Animation? {
        if let hit = animations[file] { return hit }
        let made = CGImageSourceCreateWithURL(url(file) as CFURL, nil).flatMap(animation(from:))
        animations[file] = .some(made)
        return made
    }

    static func animation(from src: CGImageSource) -> Animation? {
        guard isAnimated(src) else { return nil }
        let delays = (0..<CGImageSourceGetCount(src)).map { delay(src, $0) ?? 0.1 }, total = delays.reduce(0, +)
        let even = delays.allSatisfy { abs($0 - delays[0]) < 0.001 }
        return spread(delays, total, even: even) { i in
            CGImageSourceCreateThumbnailAtIndex(src, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512] as CFDictionary)
        }
    }

    /// Takes frames at equal distances in time, at most as many as macOS allows.
    private static func spread(_ delays: [Double], _ total: Double, even: Bool, _ picture: (Int) -> CGImage?) -> Animation? {
        let count = even ? min(delays.count, maxFrames) : maxFrames
        var ends: [Double] = [], sum = 0.0
        for d in delays { sum += d; ends.append(sum) }
        let frames = (0..<count).compactMap { i -> CGImage? in
            let t = (Double(i) + 0.5) * total / Double(count)
            return picture(ends.firstIndex { $0 > t } ?? delays.count - 1)
        }
        return frames.count == count ? Animation(frames: frames, frameDuration: total / Double(count)) : nil
    }

    /// What a user may want to know about a chosen picture.
    static func advice(_ file: String) -> [String] {
        guard let src = CGImageSourceCreateWithURL(url(file) as CFURL, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any], let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return [] }
        var out: [String] = []
        if max(w, h) < 128 { out.append(L("Klein beeld: een grote cursor kan wazig worden.")) }
        if Double(max(w, h)) > Double(min(w, h)) * 1.15 { out.append(L("Niet vierkant: kies Vierkant of Rond om het vak te vullen.")) }
        let n = CGImageSourceGetCount(src)
        if isAnimated(src), n > maxFrames { out.append("\(n) " + L("beeldjes: macOS kan er 24 tonen, dus Curviko slaat er een paar over.")) }
        return out.isEmpty ? [L("Goede maat.")] : out
    }
    private static var folder: URL { AppFolders.folder("Images") }
    /// Names come from settings and backups, which anybody can make: only a plain name inside Images, never
    /// `../` or a path that reaches another folder.
    static func url(_ file: String) -> URL {
        let name = URL(fileURLWithPath: file).lastPathComponent
        return folder.appendingPathComponent(name.isEmpty || name.hasPrefix(".") || name.contains("/") ? "-" : name)
    }
    static var all: [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { !$0.hasPrefix(".") } ?? [] }
    static func read(_ file: String) -> Data? { try? Data(contentsOf: url(file)) }
    /// Atomic: a link someone put in the folder is replaced, never written through.
    static func write(_ data: Data, _ file: String) throws { try data.write(to: url(file), options: .atomic) }

    static func load(_ file: String) -> CGImage? {
        if let hit = cache.object(forKey: file as NSString) { return hit }
        guard let src = CGImageSourceCreateWithURL(url(file) as CFURL, nil) else { return nil }
        // A large photo is never shown larger than this; whole, it could take hundreds of megabytes.
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let side = max(props?[kCGImagePropertyPixelWidth] as? Int ?? 0, props?[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let made = side > maxSide
            ? CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSide] as CFDictionary)
            : CGImageSourceCreateImageAtIndex(src, 0, nil)
        guard let image = made else { return nil }
        cache.setObject(image, forKey: file as NSString)
        return image
    }

    /// Frees decoded pictures; they are read again when needed.
    static func purge() {
        cache.removeAllObjects()
        animations = [:]
    }

    static func delete(_ file: String) {
        cache.removeObject(forKey: file as NSString)
        animations[file] = nil
        try? FileManager.default.removeItem(at: url(file))
    }

    /// An animated Windows cursor becomes a PNG with animation, which macOS can read by itself.
    private static func importAni(_ data: Data, name: String) -> CursorDesign? {
        guard let ani = AniFile.read(data) else { return nil }
        var pictures: [Int: CGImage] = [:]
        func picture(_ i: Int) -> CGImage? {
            let icon = ani.order[i]
            if pictures[icon] == nil { pictures[icon] = decode(ani.icons[icon]) }
            return pictures[icon]
        }
        let even = ani.delays.allSatisfy { abs($0 - ani.delays[0]) < 0.001 }, file = UUID().uuidString + ".png"
        guard let a = spread(ani.delays, ani.delays.reduce(0, +), even: even, picture),
              let dest = CGImageDestinationCreateWithURL(folder.appendingPathComponent(file) as CFURL, "public.png" as CFString, a.frames.count, nil) else { return nil }
        // The file keeps whole milliseconds, so spread the rounding or the whole animation runs too fast.
        func clock(_ i: Int) -> Double { (Double(i) * a.frameDuration * 1000).rounded() }
        for (i, f) in a.frames.enumerated() {
            let d = (clock(i + 1) - clock(i) + 0.01) / 1000
            CGImageDestinationAddImage(dest, f, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: d, kCGImagePropertyAPNGUnclampedDelayTime: d]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else { return nil }
        return CursorDesign(name: name, source: .image(file), hotspot: hotspot(ofCursor: ani.icons[ani.order[0]]))
    }

    private static func hotspot(ofCursor data: Data) -> CGPoint {
        let data = [UInt8](data)
        guard data.count > 14, data[2] == 2 else { return .zero }
        let x = Double(data[10]) + Double(data[11]) * 256, y = Double(data[12]) + Double(data[13]) * 256
        let w = Double(data[6] == 0 ? 256 : Int(data[6])), h = Double(data[7] == 0 ? 256 : Int(data[7])), side = max(w, h)
        return CGPoint(x: min(x / side, 1), y: min(y / side, 1))
    }

    /// Copies a picture into the app's folder: an animation as it is, anything else as PNG.
    /// A Windows .cur file is already a cursor and keeps its hotspot; other pictures become a sticker with an arrow.
    /// The biggest picture or cursor file we read; real cursors are far smaller.
    static let maxImportBytes = 50_000_000

    static func importDesign(from url: URL, max: Int = maxImportBytes) -> CursorDesign? {
        guard let data = SafeRead.data(url, max: max) else { return nil }
        let name = url.deletingPathExtension().lastPathComponent
        if data.starts(with: Data("RIFF".utf8)), let ani = importAni(data, name: name) { return ani }
        guard let image = decode(data) else { return nil }
        let isCursor = url.pathExtension.lowercased() == "cur"
        if let src = CGImageSourceCreateWithData(data as CFData, nil), isAnimated(src) {
            let file = UUID().uuidString + ".gif"
            guard (try? data.write(to: folder.appendingPathComponent(file), options: .atomic)) != nil else { return nil }
            return .sticker(name, .file(file))
        }
        let file = UUID().uuidString + ".png"
        guard let dest = CGImageDestinationCreateWithURL(folder.appendingPathComponent(file) as CFURL, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return isCursor ? CursorDesign(name: name, source: .image(file), hotspot: hotspot(ofCursor: data)) : .sticker(name, .file(file))
    }

    static func decode(_ data: Data) -> CGImage? {
        let limit = 512
        if let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0,
           let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [
               kCGImageSourceCreateThumbnailFromImageAlways: true,
               kCGImageSourceCreateThumbnailWithTransform: true,
               kCGImageSourceThumbnailMaxPixelSize: limit,
           ] as CFDictionary) { return image }
        // SVG and PDF.
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let k = Double(limit) / max(image.size.width, image.size.height)
        var rect = CGRect(x: 0, y: 0, width: image.size.width * k, height: image.size.height * k)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var state: AppState
    /// Everything the user is told goes into the log too, so a problem can be found later.
    @Published var message: String? { didSet { if let message, message != oldValue { Log.warning(message) } } }
    /// The settings could not be read, and the copy from an earlier start was used.
    private(set) var restoredFromBackup = false
    /// No settings file yet: Curviko starts here for the very first time.
    private(set) var isNew = false
    /// A newer version on GitHub, once a check found one.
    @Published var newVersion: Updater.Release?
    /// What the last update check or installation did, shown under the version in Settings.
    @Published var updateNote: String?
    @Published var isUpdating = false
    private var saveTimer: Timer?
    private var applyTimer: Timer?
    private static var file: URL { AppFolders.folder("").appendingPathComponent("instellingen.json") }

    var onEffects: (EffectSettings) -> Void = { _ in }

    init() {
        let previous = AppFolders.folder("").appendingPathComponent("instellingen-vorige.json")
        // A save cut off by a crash or power cut leaves a half file next to the real one: it is never used, so it goes.
        let root = AppFolders.folder(""), fm = FileManager.default
        for name in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] where name.hasPrefix("instellingen") && name.contains(".json.sb-") {
            try? fm.removeItem(at: root.appendingPathComponent(name))
        }
        if let data = try? Data(contentsOf: Self.file) {
            if let saved = try? AppState.decode(data) {
                state = Self.withoutOldStarters(saved)
                // A copy that is known to work, in case the file gets damaged later.
                try? data.write(to: previous, options: .atomic)
            } else {
                // Never overwrite settings we cannot read.
                try? data.write(to: AppFolders.folder("").appendingPathComponent("instellingen-onleesbaar.json"))
                if let copy = try? Data(contentsOf: previous), let saved = try? AppState.decode(copy) {
                    state = Self.withoutOldStarters(saved)
                    restoredFromBackup = true
                } else {
                    state = AppState()
                }
            }
        } else {
            state = AppState()
            isNew = true
        }
        // Until 0.5 a drawing clicked with the empty corner of its canvas.
        for i in state.designs.indices where state.designs[i].hotspot == .zero {
            if case .sticker = state.designs[i].source { continue }
            if let tip = CursorRenderer.tip(of: state.designs[i]) { state.designs[i].hotspot = tip }
        }
        Language.isEnglish = state.prefs.language.usesEnglish
        Color.accent = UIStyle.accent(state.prefs)
        _ = lastLook
    }

    // MARK: Preferences

    var onPreferences: () -> Void = {}
    var prefs: Preferences {
        get { state.prefs }
        set {
            Language.isEnglish = newValue.language.usesEnglish
            Color.accent = UIStyle.accent(newValue)
            state.prefs = newValue
            onPreferences()
            onEffects(activeEffects)
            save()
        }
    }

    /// Temporarily the normal cursor, by the shortcut or because of the app in front.
    @Published var isPaused = false {
        didSet { if isPaused != oldValue { refreshEffects(); applyCursors() } }
    }

    enum Mode { case normal, presentation, game }
    @Published var mode = Mode.normal { didSet { if mode != oldValue { refreshEffects() } } }
    @Published var spotlight = false { didSet { if spotlight != oldValue { onTools() } } }
    @Published var onBattery = false { didSet { if onBattery != oldValue { refreshEffects(); onPreferences() } } }
    /// Shortcuts that macOS did not accept.
    @Published var refusedKeys: Set<ShortcutAction> = []
    var onTools: () -> Void = {}
    var onFind: () -> Void = {}
    /// A text to read aloud, or nil for the copied one.
    var onSpeak: (String?) -> Void = { _ in }

    private func refreshEffects() {
        onEffects(activeEffects)
        onTools()
    }

    var tools: ToolEngine.State {
        ToolEngine.State(highlight: !isPaused && (mode == .presentation || (mode == .normal && prefs.tools.highlight)), spotlight: spotlight, settings: prefs.tools)
    }
    var hideAfter: Double? { prefs.tools.hideIdle && !isPaused && mode != .game ? prefs.tools.hideAfter : nil }
    var savesEnergy: Bool { prefs.saveEnergy || (onBattery && prefs.battery == .save) }

    func nextTheme() {
        let list = hasFavorites ? favorites : themes, i = list.firstIndex(where: isCurrent) ?? -1
        apply(list[(i + 1) % list.count])
    }

    // MARK: Settings that do nothing now

    /// Paused with the shortcut or the menu. Here and not in the app delegate, so the window can end it.
    @Published var pausedByKey = false { didSet { if pausedByKey != oldValue { onPause() } } }
    var onPause: () -> Void = {}

    /// Why a setting has no effect at this moment, and the button that solves it.
    struct Blocker {
        var text: String, button: String
        var solve: () -> Void
    }

    private var pauseBlocker: Blocker? {
        guard pausedByKey || isPaused else { return nil }
        return Blocker(text: L("Curviko is gepauzeerd, dus je ziet nu de gewone cursor."), button: L("Ga verder")) { [weak self] in
            self?.pausedByKey = false
            self?.prefs.pausedApps.removeAll { $0 == Bundle.main.bundleIdentifier }
        }
    }
    private var gameBlocker: Blocker? {
        mode == .game ? Blocker(text: L("De gamestand staat aan, dus effecten rusten."), button: L("Gamestand uit")) { [weak self] in self?.mode = .normal } : nil
    }

    /// For everything about blur, trails, clicks and sound.
    var effectsBlocker: Blocker? {
        if let b = pauseBlocker ?? gameBlocker { return b }
        if !state.effects.enabled { return Blocker(text: L("Effecten staan uit."), button: L("Zet aan")) { [weak self] in self?.effects.enabled = true } }
        if onBattery, prefs.battery == .off, mode != .presentation {
            return Blocker(text: L("Effecten staan uit op de batterij."), button: L("Toch aan")) { [weak self] in self?.prefs.battery = .same }
        }
        return nil
    }

    /// For everything that changes the cursor itself.
    var cursorBlocker: Blocker? {
        if let b = pauseBlocker { return b }
        if !state.cursorsEnabled { return Blocker(text: L("Eigen cursors staan uit."), button: L("Zet aan")) { [weak self] in self?.cursorsEnabled = true } }
        return nil
    }

    /// The size only works on a cursor of our own.
    var sizeReason: String? {
        if !state.cursorsEnabled { return L("Eigen cursors staan uit.") }
        return CursorRole.allCases.contains { design(for: $0) != nil } ? nil : L("Je gebruikt de macOS-cursor. Kies eerst een eigen cursor.")
    }

    /// One color for everything does not reach pictures and drawings.
    var colorReason: String? {
        let e = state.effects
        let recolors = state.cursorsEnabled && CursorRole.allCases.contains { role in
            guard let d = design(for: role) else { return false }
            return [d.source, d.pressed?.source, d.idle?.source].contains { if case .shape(let s)? = $0 { return s.pattern != .rainbow } else { return false } }
        }
        if recolors { return nil }
        return (e.trail == .none || e.trail == .emoji || e.trail == .ghosts) && (e.click == .none || e.click == .emoji) ? L("Deze cursor en effecten houden hun eigen kleuren.") : nil
    }

    /// Seconds after which the resting picture shows, when the cursor is hidden before that.
    var hiddenBeforeRest: Double? {
        guard prefs.tools.hideIdle, state.cursorsEnabled else { return nil }
        let rest = CursorRole.allCases.compactMap { design(for: $0) }.filter { $0.idle != nil }.map { $0.idleAfter ?? CursorDesign.idleDelay }.max()
        return rest.flatMap { $0 + 1 > prefs.tools.hideAfter ? $0 : nil }
    }
    func hideAfterRest() {
        guard let rest = hiddenBeforeRest else { return }
        if rest + 5 > 30 { prefs.tools.hideIdle = false } else { prefs.tools.hideAfter = rest + 5 }
    }

    // MARK: Buddy

    var buddy: BuddySettings {
        get { state.buddy }
        set { state.buddy = newValue; onTools(); save() }
    }
    /// Why a buddy that is on cannot be seen now.
    var buddyBlocker: Blocker? {
        if !state.buddy.crew.contains(where: { state.buddy.only($0).isComplete }) { return Blocker(text: L("Kies eerst een buddy."), button: "") {} }
        if let b = pauseBlocker ?? gameBlocker { return b }
        if mode == .presentation { return Blocker(text: L("De presentatiestand staat aan, dus je buddy rust even."), button: L("Presentatiestand uit")) { [weak self] in self?.mode = .normal } }
        if onBattery, prefs.battery == .off { return Blocker(text: L("Effecten staan uit op de batterij, dus je buddy rust even."), button: L("Toch aan")) { [weak self] in self?.prefs.battery = .same } }
        return nil
    }
    var buddyReason: String? { buddyBlocker?.text }
    var activeBuddy: BuddySettings? { state.buddy.isOn && buddyReason == nil ? state.buddy : nil }

    // MARK: Automatic themes

    var onAutomation: () -> Void = {}
    var automation: Automation {
        get { state.auto }
        set {
            guard newValue != state.auto else { return }
            let before = appTheme
            state.auto = newValue
            onAutomation()
            if appTheme != before { refreshEffects(); applyCursors() }
            save()
        }
    }

    var favorites: [Theme] { themes.filter { state.auto.favorites.contains($0.id) } }
    /// With a single one there is nothing to switch between.
    var hasFavorites: Bool { favorites.count > 1 }
    func toggleFavorite(_ t: Theme) {
        if let i = state.auto.favorites.firstIndex(of: t.id) { state.auto.favorites.remove(at: i) } else { state.auto.favorites.append(t.id) }
        save()
    }

    /// The app in front. Its theme is only shown, never stored, so the user's own choice comes back by itself.
    private(set) var frontApp = ""
    /// Picking a theme by hand wins until another app comes to the front.
    private var ignoresApp = false
    var appTheme: Theme? {
        guard !ignoresApp, !state.auto.apps.isEmpty, let id = state.auto.apps.first(where: { $0.app == frontApp })?.theme else { return nil }
        return themes.first { $0.id == id }
    }
    func setFront(_ app: String) {
        guard app != frontApp else { return }
        let before = appTheme
        frontApp = app
        ignoresApp = false
        if appTheme != before { refreshEffects(); applyCursors() }
    }

    /// What the real cursor shows: the user's choice, or the theme of the app in front.
    private var live: (cursors: [String: UUID], effects: EffectSettings, tint: Tint?) {
        appTheme.map { ($0.cursors, $0.effects, $0.tint) } ?? (state.assigned, state.effects, state.tint)
    }

    private static let mixID = UUID(uuidString: "C0000000-0000-4000-8000-0000000A0001")!
    private func matches(_ t: Theme) -> Bool { t.tint == state.tint && t.cursors == state.assigned && t.effects.sameLook(as: state.effects) }

    /// A new moment of the automatic switching. The switches for cursors and effects stay as the user left them.
    func handle(_ moment: Automation.Moment) {
        guard moment.key != state.auto.handled else { return }
        state.auto.handled = moment.key
        let theme: Theme?
        switch moment.choice {
        case .none: theme = nil
        case .theme(let id): theme = themes.first { $0.id == id }
        case .random:
            let list = hasFavorites ? favorites : themes
            theme = list.filter { !matches($0) }.randomElement()
        }
        if let theme, !matches(theme) {
            // Never lose a mix the user made but did not save.
            if !themes.contains(where: matches) {
                var mix = current
                mix.id = Self.mixID
                if let i = state.themes.firstIndex(where: { $0.id == Self.mixID }) { state.themes[i] = mix } else { state.themes.append(mix) }
            }
            var e = theme.effects
            e.enabled = state.effects.enabled
            e.pauseInFullScreen = state.effects.pauseInFullScreen
            state.assigned = theme.cursors
            state.tint = theme.tint
            state.effects = e
            onEffects(activeEffects)
            applyCursors()
        }
        save()
    }
    var activeEffects: EffectSettings {
        var e = live.effects
        // These two belong to the user, not to the theme of an app.
        e.enabled = state.effects.enabled
        e.pauseInFullScreen = state.effects.pauseInFullScreen
        if mode == .presentation {
            // Clicks must be clear, even for somebody who normally has no effects.
            if !e.enabled { e.enabled = true; e.blur = .off; e.trail = .none }
            if !e.clickRing { e.click = .ring }
            e.pauseInFullScreen = false
            e.clickSize = max(e.clickSize, 1.4)
            e.clickLife = max(e.clickLife, 1.3)
            e.clickOpacity = 1
        }
        if isPaused || mode == .game || (onBattery && prefs.battery == .off && mode != .presentation) { e.enabled = false }
        return e
    }

    /// Built-in names follow the language; the user's own names never change.
    func title(_ design: CursorDesign) -> String { isOwn(design) ? design.name : L(design.name) }
    func title(_ theme: Theme) -> String { Catalog.themes.contains { $0.id == theme.id } ? L(theme.name) : theme.name }

    // MARK: Backup

    private struct Archive: Codable { var curviko = 1, state: AppState, images: [String: Data] }

    func export() throws -> Data {
        // A backup with what is still there is better than none, but say so.
        let images = usedFiles.reduce(into: [String: Data]()) { $0[$1] = ImageFiles.read($1) }
        if images.count < usedFiles.count { message = L("Een paar plaatjes ontbreken op deze Mac en zitten niet in de reservekopie.") }
        return try JSONEncoder().encode(Archive(state: state, images: images))
    }

    func restore(from data: Data) {
        guard data.count < 500_000_000, let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any], all["curviko"] != nil, let old = all["state"],
              let raw = try? JSONSerialization.data(withJSONObject: old), let new = try? AppState.decode(raw) else {
            message = L("Dit bestand is geen reservekopie van Curviko.")
            return
        }
        // Only pictures and sounds that really are one; `ImageFiles` keeps every name inside its own folder.
        for (name, text) in all["images"] as? [String: String] ?? [:] {
            guard let d = Data(base64Encoded: text), d.count < ThemeFile.maxBytes, ImageFiles.decode(d) != nil || NSSound(data: d) != nil else { continue }
            try? ImageFiles.write(d, name)
        }
        replace(with: new)
    }

    func reset() { replace(with: AppState()) }

    private func replace(with new: AppState) {
        mode = .normal
        spotlight = false
        ignoresApp = false
        state = new
        onAutomation()
        history = []
        lastLook = look
        Self.purge()
        prefs = new.prefs
        onEffects(activeEffects)
        applyCursors()
        sweep()
        saveNow()
    }

    /// Version 0.1 stored its examples as the user's own. They are built in now, so drop the untouched, unused ones.
    private static func withoutOldStarters(_ old: AppState) -> AppState {
        var new = old
        new.designs.removeAll { d in
            !old.assigned.values.contains(d.id) && Catalog.oldStarters.contains { $0.name == d.name && $0.source == d.source && $0.size == d.size && $0.hotspot == d.hotspot }
        }
        return new
    }

    // MARK: Themes

    var themes: [Theme] { Catalog.themes + state.themes }

    func isCurrent(_ theme: Theme) -> Bool {
        state.cursorsEnabled && state.effects.enabled && theme.tint == state.tint && theme.cursors == state.assigned && theme.effects.sameLook(as: state.effects)
    }

    func apply(_ theme: Theme) {
        var e = theme.effects
        e.enabled = true
        e.pauseInFullScreen = state.effects.pauseInFullScreen
        ignoresApp = true
        base = theme.id
        state.assigned = theme.cursors
        state.tint = theme.tint
        state.cursorsEnabled = true
        effects = e
        applyCursors()
    }

    /// The present cursors and effects, whether or not they are a saved theme.
    var current: Theme { Theme(name: L("Jouw mix"), cursors: state.assigned, effects: state.effects, tint: state.tint) }

    /// The theme the user started from, to give changes a place.
    @Published private(set) var base: UUID?
    /// The user's own theme that would take the changes.
    var ownBase: Theme? { state.themes.first { $0.id == base } }

    func saveTheme(named name: String) {
        var t = current
        let trimmed = Self.themeName(name)
        t.name = trimmed.isEmpty ? L("Mijn thema") : trimmed
        state.themes.append(t)
        base = t.id
        save()
    }

    /// Puts the changes in the user's own theme. Its name, star and rules stay.
    func updateTheme(_ theme: Theme) {
        guard let i = state.themes.firstIndex(where: { $0.id == theme.id }) else { return }
        var t = current
        t.id = theme.id
        t.name = theme.name
        state.themes[i] = t
        save()
    }

    /// The same limit as a theme from a file: a pasted page of text stays a name that fits in a tile and the menu.
    static func themeName(_ name: String) -> String {
        String(name.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)).trimmingCharacters(in: .whitespaces)
    }

    func rename(_ theme: Theme, to name: String) {
        let trimmed = Self.themeName(name)
        guard !trimmed.isEmpty, let i = state.themes.firstIndex(where: { $0.id == theme.id }) else { return }
        state.themes[i].name = trimmed
        save()
    }

    /// A theme from a file, with the cursors and pictures it needs. Used straight away.
    func keep(_ opened: ThemeFile.Opened) {
        state.designs += opened.designs
        state.art += opened.art
        state.themes.append(opened.theme)
        apply(opened.theme)
        save()
    }

    func duplicate(_ theme: Theme) {
        var t = theme
        t.id = UUID()
        t.name = title(theme) + " " + L("kopie")
        state.themes.append(t)
        save()
    }

    // MARK: Parts of a theme

    /// The pieces that together make the present look. Each can be taken out.
    enum Piece: String, CaseIterable, Identifiable {
        case cursor, blur, trail, click, sound
        var id: String { rawValue }
    }

    func isUsed(_ p: Piece) -> Bool {
        switch p {
        case .cursor: return state.cursorsEnabled && CursorRole.allCases.contains { design(for: $0) != nil }
        case .blur: return state.effects.blur != .off
        case .trail: return state.effects.trail != .none
        case .click: return state.effects.click != .none
        case .sound: return !state.effects.clickSound.isEmpty
        }
    }

    func remove(_ p: Piece) {
        switch p {
        case .cursor:
            state.assigned = [:]
            applyCursors()
            save()
        case .blur: effects.blur = .off
        case .trail: effects.trail = .none
        case .click: effects.click = .none
        case .sound: effects.clickSound = ""
        }
    }

    func delete(_ theme: Theme) {
        state.themes.removeAll { $0.id == theme.id }
        // Rules for this theme stay, and then change nothing.
        state.auto.favorites.removeAll { $0 == theme.id }
        if state.auto.light == theme.id { state.auto.light = nil }
        if state.auto.dark == theme.id { state.auto.dark = nil }
        for i in state.auto.times.indices where state.auto.times[i].theme == theme.id { state.auto.times[i].theme = nil }
        for i in state.auto.apps.indices where state.auto.apps[i].theme == theme.id { state.auto.apps[i].theme = nil }
        save()
    }

    // MARK: Cursors

    var designs: [CursorDesign] { state.designs + Catalog.designs }
    func design(_ id: UUID?) -> CursorDesign? { id.flatMap { id in designs.first { $0.id == id } } }
    func isOwn(_ design: CursorDesign) -> Bool { state.designs.contains { $0.id == design.id } }

    var everywhere: Bool {
        get { state.everywhere }
        set { state.everywhere = newValue; applyCursors(); save() }
    }

    /// What is shown for a cursor without a design of its own; nil is the macOS cursor.
    func standIn(for role: CursorRole) -> CursorDesign? { role != .arrow && state.everywhere ? design(for: .arrow) : nil }
    func shown(for role: CursorRole) -> CursorDesign? {
        let live = live, scale = live.effects.pressScale
        let own = design(live.cursors[role.rawValue]), arrow = state.everywhere ? design(live.cursors[CursorRole.arrow.rawValue]) : nil
        guard var d = Self.tinted(own ?? arrow, live.tint) else { return nil }
        d.size = min(max((d.size * state.scale).rounded(), 12), 160)
        if scale != 1 { d.pressed = .init(source: d.pressed?.source ?? d.source, hotspot: d.pressed?.hotspot ?? d.hotspot, scale: scale, play: d.pressed == nil ? d.play : d.pressed?.play) }
        return d
    }

    /// Only shapes have colors of their own; pictures and drawings stay as they are.
    static func tinted(_ design: CursorDesign?, _ tint: Tint?) -> CursorDesign? {
        guard var d = design, let tint else { return design }
        func colored(_ source: CursorSource) -> CursorSource {
            guard case .shape(var s) = source else { return source }
            s.fill = tint.first
            s.fill2 = tint.second
            return .shape(s)
        }
        d.source = colored(d.source)
        if let p = d.pressed { d.pressed?.source = colored(p.source) }
        if let p = d.idle { d.idle?.source = colored(p.source) }
        return d
    }

    var scale: Double {
        get { state.scale }
        set { state.scale = newValue; applySoon(); save() }
    }

    /// The arrow as it looks now. Scales the finished picture, so moving the size slider does not draw new ones.
    var previewFace: CursorFace? { previewFace(of: design(for: .arrow)) }
    var pressedFace: CursorFace? {
        let k = state.effects.pressScale
        guard state.cursorsEnabled, let d = design(for: .arrow), d.pressed != nil || k != 1, var f = previewFace(of: d.whenPressed ?? d) else { return nil }
        f.size = CGSize(width: f.size.width * k, height: f.size.height * k)
        f.hotspot = CGPoint(x: f.hotspot.x * k, y: f.hotspot.y * k)
        return f
    }

    private func previewFace(of design: CursorDesign?) -> CursorFace? {
        guard state.cursorsEnabled, let d = design else { return SystemCursor.shared.originalFace(.arrow) }
        guard var f = face(.arrow, Self.tinted(d, state.tint)) else { return nil }
        let k = min(max((d.size * state.scale).rounded(), 12), 160) / d.size
        f.size = CGSize(width: f.size.width * k, height: f.size.height * k)
        f.hotspot = CGPoint(x: f.hotspot.x * k, y: f.hotspot.y * k)
        return f
    }

    /// The same, small enough for a tile.
    var tileFace: CursorFace? {
        guard var f = previewFace else { return nil }
        let k = min(26 / max(f.size.width, f.size.height), 1)
        f.size = CGSize(width: f.size.width * k, height: f.size.height * k)
        f.hotspot = CGPoint(x: f.hotspot.x * k, y: f.hotspot.y * k)
        return f
    }

    /// Picks a cursor from the list. The list shows arrows in their own colors, so that is what you get.
    func choose(_ design: CursorDesign, for role: CursorRole) {
        if role == .arrow, case .shape = design.source { state.tint = nil }
        assign(design.id, to: role)
    }

    func clearTint() {
        state.tint = nil
        applyCursors()
        save()
    }

    func recolor(_ tint: Tint) {
        state.tint = tint
        var e = effects
        e.trailStart = tint.first
        e.trailEnd = tint.second
        e.clickColor = tint.first
        e.blurColor = tint.first
        e.rainbow = false
        effects = e
        applySoon()
    }

    /// A mix that always fits together, because it starts from one theme and one color.
    func surprise() {
        guard let base = Catalog.themes.dropFirst(2).randomElement(), let tint = Tint.choices.randomElement() else { return }
        ignoresApp = true
        state.assigned = base.cursors
        state.cursorsEnabled = true
        var e = base.effects
        e.enabled = true
        e.pauseInFullScreen = effects.pauseInFullScreen
        e.trail = TrailStyle.drawn.filter { $0 != .none }.randomElement() ?? .line
        e.trailEmoji = Self.trailEmoji.randomElement() ?? "✨"
        e.trailWidth = .random(in: 7...15)
        e.trailLife = .random(in: 0.3...0.6)
        e.click = ClickStyle.drawn.filter { $0 != .none }.randomElement() ?? .ring
        e.clickEmoji = Self.clickEmoji.randomElement() ?? "❤️"
        e.clickRainbow = false
        e.blur = [.subtle, .normal].randomElement() ?? .subtle
        state.effects = e
        recolor(tint)
    }
    static let trailEmoji = ["✨", "❤️", "⭐️", "🔥", "❄️", "🌸", "🍀", "🫧"]
    static let clickEmoji = ["❤️", "💥", "⭐️", "🎉", "👍", "😂", "🦋", "💸"]

    // MARK: Own pictures for effects

    func art(_ place: EffectArt.Place) -> [EffectArt] { state.art.filter { $0.place == place } }

    /// Copies pictures into the app and uses the last one.
    @discardableResult
    func addArt(_ urls: [URL], for place: EffectArt.Place) -> Bool {
        var failed: [String] = [], added: EffectArt?
        for url in urls {
            guard let d = ImageFiles.importDesign(from: url, max: ArtFiles.maxBytes), let file = d.files.first else { failed.append(url.lastPathComponent); continue }
            guard ArtFiles.load(file) != nil else { ImageFiles.delete(file); failed.append(url.lastPathComponent); continue }
            let new = EffectArt(name: d.name, file: file, place: place)
            state.art.append(new)
            added = new
        }
        if !failed.isEmpty { message = L("Niet gelukt om te lezen") + ": " + failed.joined(separator: ", ") + ". " + L("Kies een plaatje van hooguit 20 MB.") }
        guard let added else { return false }
        var e = effects
        e.enabled = true
        e.use(added.file, for: place)
        effects = e
        save()
        return true
    }

    /// Off the list. The file stays as long as a theme or an undo step needs it.
    func deleteArt(_ art: EffectArt) {
        state.art.removeAll { $0.id == art.id }
        var e = effects
        if e.art(art.place) == art.file {
            switch art.place {
            case .blur: e.blurImage = ""
            case .trail: e.trail = .none; e.trailImage = ""
            case .click: e.click = .none; e.clickImage = ""
            }
            effects = e
        }
        save()
    }

    /// Takes the even background out of a picture, wherever it is used now.
    func cleanArt(_ file: String) {
        guard let new = ArtFiles.clean(file) else { message = L("De achtergrond is niet effen genoeg om weg te halen. Bewaar je plaatje als PNG met een doorzichtige achtergrond."); return }
        for i in state.art.indices where state.art[i].file == file { state.art[i].file = new }
        var e = effects
        if e.blurImage == file { e.blurImage = new }
        if e.trailImage == file { e.trailImage = new }
        if e.clickImage == file { e.clickImage = new }
        effects = e
        save()
    }

    /// Back to the standard details; the chosen style and picture stay.
    func resetDetails(_ place: EffectArt.Place) {
        let d = EffectSettings()
        var e = effects
        switch place {
        case .blur: (e.blurTime, e.blurStrength, e.blurGap, e.blurTail, e.blurFrom, e.blurTinted, e.blurImageSize) = (d.blurTime, d.blurStrength, d.blurGap, d.blurTail, d.blurFrom, false, 1)
        case .trail:
            (e.trailLife, e.trailWidth, e.trailOpacity) = (d.trailLife, d.trailWidth, d.trailOpacity)
            (e.trailGap, e.trailSpread, e.trailTaper, e.trailTurn, e.trailFall, e.trailAims) = (1, 1, 1, 1, 0, false)
        case .click:
            (e.clickSize, e.clickLife, e.clickOpacity, e.clickWidth, e.clickCount, e.clickEmojiCount) = (d.clickSize, d.clickLife, d.clickOpacity, d.clickWidth, d.clickCount, d.clickEmojiCount)
            (e.clickSpread, e.clickFall, e.clickSpin) = (1, 0, 0)
        }
        effects = e
    }

    // MARK: Undo

    private struct Look: Equatable { var assigned: [String: UUID], cursorsEnabled: Bool, everywhere: Bool, effects: EffectSettings, tint: Tint?, scale: Double }
    private var look: Look { Look(assigned: state.assigned, cursorsEnabled: state.cursorsEnabled, everywhere: state.everywhere, effects: state.effects, tint: state.tint, scale: state.scale) }
    private lazy var lastLook = look
    private var lastChange = 0.0
    @Published private var history: [Look] = []
    var canUndo: Bool { !history.isEmpty }

    /// Called after every change. Dragging a slider counts as one step.
    private func remember() {
        let now = ProcessInfo.processInfo.systemUptime, new = look
        guard new != lastLook else { return }
        if now - lastChange > 0.7 || history.isEmpty {
            history.append(lastLook)
            if history.count > 50 { history.removeFirst() }
        }
        lastChange = now
        lastLook = new
    }

    func undo() {
        guard let l = history.popLast() else { return }
        // A cursor that was deleted since then stays gone: its picture is gone too.
        state.assigned = l.assigned.filter { design($0.value) != nil }
        state.cursorsEnabled = l.cursorsEnabled
        state.everywhere = l.everywhere
        state.effects = l.effects
        state.tint = l.tint
        state.scale = l.scale
        lastLook = look
        lastChange = 0
        onEffects(activeEffects)
        applyCursors()
        save()
    }

    /// Frees everything that is only needed while the window is open.
    static func purge() {
        ImageFiles.purge()
        CursorFace.purge()
        BuddyStudio.purge()
        EmojiCatalog.purge()
        malloc_zone_pressure_relief(nil, 0)
    }

    func designs(for role: CursorRole) -> [CursorDesign] {
        designs.filter { $0.role == nil || $0.role == role || $0.id == state.assigned[role.rawValue] }
    }

    /// How a cursor looks: the design, or the macOS cursor when there is none.
    func face(_ role: CursorRole, _ design: CursorDesign?) -> CursorFace? {
        design.flatMap { CursorFace($0) } ?? SystemCursor.shared.originalFace(role)
    }

    var effects: EffectSettings {
        get { state.effects }
        set {
            let resized = newValue.pressScale != state.effects.pressScale
            state.effects = newValue
            onEffects(activeEffects)
            if resized { applySoon() }
            save()
        }
    }

    var cursorsEnabled: Bool {
        get { state.cursorsEnabled }
        set { state.cursorsEnabled = newValue; applyCursors(); save() }
    }

    func design(for role: CursorRole) -> CursorDesign? { design(state.assigned[role.rawValue]) }

    func assign(_ id: UUID?, to role: CursorRole) {
        state.assigned[role.rawValue] = id
        if id != nil { state.cursorsEnabled = true }
        applyCursors()
        save()
    }

    /// Built-in cursors stay as they are: changing one makes your own copy.
    func editable(_ design: CursorDesign) -> CursorDesign {
        guard !isOwn(design) else { return design }
        var d = design
        d.id = UUID()
        d.name = L("Mijn") + " " + title(design)
        return d
    }

    func removePressed(_ design: CursorDesign) {
        var d = design
        d.pressed = nil
        put(d)
        sweep()
    }

    func removeIdle(_ design: CursorDesign) {
        var d = design
        d.idle = nil
        put(d)
        sweep()
    }

    /// For the controls next to the cursors: a built-in cursor becomes the user's own, and the real cursor follows when you pause.
    func adjust(_ design: CursorDesign, for role: CursorRole, _ change: (inout CursorDesign) -> Void) {
        var d = editable(design)
        change(&d)
        if let i = state.designs.firstIndex(where: { $0.id == d.id }) { state.designs[i] = d } else { state.designs.append(d) }
        state.assigned[role.rawValue] = d.id
        applySoon()
        save()
    }

    func put(_ design: CursorDesign) {
        if let i = state.designs.firstIndex(where: { $0.id == design.id }) { state.designs[i] = design } else { state.designs.append(design) }
        if state.assigned.values.contains(design.id) { applyCursors() }
        save()
    }

    func duplicate(_ design: CursorDesign) {
        var copy = design
        copy.id = UUID()
        copy.name = title(design) + " " + L("kopie")
        put(copy)
    }

    func delete(_ design: CursorDesign) {
        state.designs.removeAll { $0.id == design.id }
        state.assigned = state.assigned.filter { $0.value != design.id }
        for i in state.themes.indices { state.themes[i].cursors = state.themes[i].cursors.filter { $0.value != design.id } }
        discard(design)
        applyCursors()
        save()
    }

    /// Removes the picture of a design that is not kept, unless another design uses it too.
    func discard(_ design: CursorDesign) {
        for file in design.files where !usedFiles.contains(file) { ImageFiles.delete(file) }
    }

    private var usedFiles: Set<String> {
        Set(state.designs.flatMap(\.files) + state.buddy.pals.flatMap(\.files) + state.art.map(\.file)
            + ([state.effects] + state.themes.map(\.effects) + history.map(\.effects)).flatMap(\.files))
    }

    /// Removes pictures that were tried in the editor but not kept.
    func sweep() {
        let used = usedFiles
        for file in ImageFiles.all where !used.contains(file) { ImageFiles.delete(file) }
    }

    /// Saves a design from the editor and uses it.
    func finish(_ design: CursorDesign, as role: CursorRole) {
        // Colors chosen in the editor win from the one color for everything.
        if case .shape = design.source { state.tint = nil }
        put(design)
        assign(design.id, to: role)
        sweep()
    }

    /// Reads files without keeping them as a design yet.
    func readFiles(_ urls: [URL], for role: CursorRole?) -> [CursorDesign] {
        var failed: [String] = []
        let designs = urls.compactMap { url -> CursorDesign? in
            guard var d = ImageFiles.importDesign(from: url) else { failed.append(url.lastPathComponent); return nil }
            d.role = role
            return d
        }
        if !failed.isEmpty { message = L("Niet gelukt om te lezen") + ": " + failed.joined(separator: ", ") }
        return designs
    }

    @discardableResult
    func importFiles(_ urls: [URL], for role: CursorRole? = nil) -> Bool {
        let designs = readFiles(urls, for: role)
        designs.forEach(put)
        return !designs.isEmpty
    }

    /// For sliders: the preview follows at once, the real cursor when you pause.
    var onCursors: () -> Void = {}

    private func applySoon() {
        applyTimer?.invalidate()
        applyTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.applyCursors() } }
    }

    func applyCursors() {
        applyTimer?.invalidate()
        for role in CursorRole.allCases {
            let ok: Bool
            if state.cursorsEnabled, !isPaused, let d = shown(for: role) { ok = SystemCursor.shared.apply(d, to: role) } else { ok = SystemCursor.shared.restore(role) }
            if !ok { message = L("macOS accepteerde deze cursor niet") + ": " + role.title }
        }
        if SystemCursor.shared.missingOriginal {
            SystemCursor.shared.missingOriginal = false
            message = L("De gewone macOS-cursor komt terug als je uitlogt en weer inlogt. Curviko had er geen reservekopie meer van.")
        }
        if state.cursorsEnabled, !isPaused, state.everywhere, var d = shown(for: .arrow) { d.pressed = nil; d.idle = nil; SystemCursor.shared.applyToOthers(d) } else { SystemCursor.shared.restoreOthers() }
        onCursors()
    }

    private func save() {
        remember()
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNow() }
        }
    }

    /// Forgets what was put in place and does it all again.
    func repairCursors() {
        SystemCursor.shared.forget()
        applyCursors()
        Notice.show(L("Cursor hersteld"), "checkmark.circle")
    }

    func saveNow() {
        saveTimer?.invalidate()
        do { try JSONEncoder().encode(state).write(to: Self.file, options: .atomic) } catch {
            message = L("Opslaan mislukt") + ": " + error.localizedDescription
        }
    }

    /// macOS ties a login item to the place the app was first registered from. When that copy is gone (an older build,
    /// the dmg, Downloads), `register()` fails with "Operation not permitted" for an app without a Developer ID.
    /// Then Curviko falls back to a small launch agent that opens it at login, which works from any place.
    static var loginAgent: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/io.github.catelixs.curviko.login.plist")
    }

    static func writeLoginAgent() throws {
        let plist: [String: Any] = [
            "Label": "io.github.catelixs.curviko.login",
            "ProgramArguments": ["/usr/bin/open", "-b", Bundle.main.bundleIdentifier ?? "io.github.catelixs.curviko"],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua",
        ]
        try FileManager.default.createDirectory(at: loginAgent.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: loginAgent, options: .atomic)
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled || FileManager.default.fileExists(atPath: Self.loginAgent.path) }
        set {
            defer { objectWillChange.send() }
            if !newValue {
                try? FileManager.default.removeItem(at: Self.loginAgent)
                if SMAppService.mainApp.status != .notRegistered { try? SMAppService.mainApp.unregister() }
                return
            }
            // Switched off by the user in System Settings: only they can switch it on there again.
            if SMAppService.mainApp.status == .requiresApproval { return SMAppService.openSystemSettingsLoginItems() }
            if (try? SMAppService.mainApp.register()) != nil { try? FileManager.default.removeItem(at: Self.loginAgent); return }
            Log.info("macOS refused the login item; using the launch agent instead")
            do { try Self.writeLoginAgent() } catch {
                message = L("Automatisch starten aanpassen mislukt") + ": " + error.localizedDescription
            }
        }
    }
}
