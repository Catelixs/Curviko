import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// One buddy on the screen. New fields need a line in `init(from:)`, so older settings stay readable.
struct Companion: Codable, Hashable, Identifiable {
    enum Behavior: String, Codable, CaseIterable, Identifiable {
        case follow, explore
        var id: String { rawValue }
        var title: String { self == .follow ? L("Volgt mij") : L("Gaat op ontdekking") }
    }
    var id = UUID()
    var kind = BuddyKind.cat
    /// Nil is the color that belongs to the buddy.
    var main: RGBA?
    var second: RGBA?
    /// The chosen buddy of the user, when `kind` is `own`.
    var pal: UUID?
    /// Turns the colors of a pixel buddy, in degrees.
    var hue = 0.0
    var size = 64.0
    /// How far it stays away from the cursor.
    var distance = 40.0
    var speed = 1.0
    var sleeps = true
    var sleepAfter = 10.0
    var jumps = true
    var behavior = Behavior.follow
    /// Sits and walks on windows while it explores.
    var climbs = true
    /// Can be picked up with the mouse while it explores.
    var grabs = true

    init(id: UUID = UUID()) { self.id = id }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = Companion()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        // A buddy from a newer version becomes a cat instead of breaking everything.
        kind = (try? c.decodeIfPresent(BuddyKind.self, forKey: .kind)) ?? d.kind
        main = try c.decodeIfPresent(RGBA.self, forKey: .main)
        second = try c.decodeIfPresent(RGBA.self, forKey: .second)
        pal = try c.decodeIfPresent(UUID.self, forKey: .pal)
        hue = try c.decodeIfPresent(Double.self, forKey: .hue) ?? d.hue
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? d.size
        distance = try c.decodeIfPresent(Double.self, forKey: .distance) ?? d.distance
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? d.speed
        sleeps = try c.decodeIfPresent(Bool.self, forKey: .sleeps) ?? d.sleeps
        sleepAfter = try c.decodeIfPresent(Double.self, forKey: .sleepAfter) ?? d.sleepAfter
        jumps = try c.decodeIfPresent(Bool.self, forKey: .jumps) ?? d.jumps
        behavior = (try? c.decodeIfPresent(Behavior.self, forKey: .behavior)) ?? d.behavior
        climbs = try c.decodeIfPresent(Bool.self, forKey: .climbs) ?? d.climbs
        grabs = try c.decodeIfPresent(Bool.self, forKey: .grabs) ?? d.grabs
        limit()
    }

    /// Every number within what the sliders allow, so a file from somebody else cannot crash the app or make it slow.
    mutating func limit() {
        func fit(_ v: inout Double, _ r: ClosedRange<Double>, _ d: Double) { v = v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : d }
        fit(&hue, -180...180, 0); fit(&size, 28...160, 64); fit(&distance, 0...200, 40); fit(&speed, 0.3...3, 1); fit(&sleepAfter, 3...60, 10)
    }
}

/// The buddies on the screen, and the ones the user made. The settings of the chosen one can be reached directly: `buddy.size`.
@dynamicMemberLookup
struct BuddySettings: Codable, Hashable {
    /// More would be too busy, for the eye and for the Mac.
    static let most = 6
    /// Own buddies you can keep. Far more than anyone makes; a file with thousands would make the page slow.
    static let mostPals = 200
    private static let first = UUID(uuidString: "C0000000-0000-4000-8000-0000000B0DD1")!

    var isOn = false
    /// Never empty.
    private(set) var crew = [Companion(id: BuddySettings.first)]
    var chosen = BuddySettings.first
    /// The buddies the user made or imported.
    var pals: [OwnBuddy] = []
    /// Until 1.1 there was one own picture. `upgrade` gives it a place among the others.
    private var own: CursorDesign?

    init() {}

    private enum Keys: String, CodingKey { case isOn, crew, chosen, pals, own, kind }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        isOn = try c.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        pals = try c.decodeIfPresent([OwnBuddy].self, forKey: .pals) ?? []
        own = try c.decodeIfPresent(CursorDesign.self, forKey: .own)
        // Until 1.2 there was one buddy, with its settings right here.
        if c.contains(.kind) { crew = [try Companion(from: decoder)] } else { crew = try c.decodeIfPresent([Companion].self, forKey: .crew) ?? crew }
        chosen = try c.decodeIfPresent(UUID.self, forKey: .chosen) ?? chosen
        // Never more than the app lets you add, whatever the file says.
        crew = Array(crew.prefix(Self.most))
        if crew.isEmpty { crew = [Companion()] }
        // The ones on the screen stay, the rest up to the limit.
        if pals.count > Self.mostPals {
            let used = Set(crew.compactMap(\.pal))
            pals = Array((pals.filter { used.contains($0.id) } + pals.filter { !used.contains($0.id) }).prefix(Self.mostPals))
        }
        if !crew.contains(where: { $0.id == chosen }) { chosen = crew[0].id }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(isOn, forKey: .isOn)
        try c.encode(crew, forKey: .crew)
        try c.encode(chosen, forKey: .chosen)
        try c.encode(pals, forKey: .pals)
        try c.encodeIfPresent(own, forKey: .own)
    }

    private var index: Int { crew.firstIndex { $0.id == chosen } ?? 0 }
    var one: Companion {
        get { crew[index] }
        set { crew[index] = newValue; chosen = newValue.id }
    }
    subscript<T>(dynamicMember key: WritableKeyPath<Companion, T>) -> T {
        get { crew[index][keyPath: key] }
        set { crew[index][keyPath: key] = newValue }
    }

    var isFull: Bool { crew.count >= Self.most }
    /// Another buddy on the screen. It starts exploring when somebody follows already.
    mutating func add(_ kind: BuddyKind, pal: UUID? = nil) {
        guard !isFull else { return }
        var c = Companion()
        (c.kind, c.pal) = (kind, pal)
        if crew.contains(where: { $0.behavior == .follow }) { c.behavior = .explore }
        crew.append(c)
        chosen = c.id
    }
    /// The last one cannot go: then the buddies are off.
    mutating func remove(_ id: UUID) {
        guard crew.count > 1 else { isOn = false; return }
        crew.removeAll { $0.id == id }
        if chosen == id { chosen = crew[0].id }
    }
    /// Nobody can show a picture that is gone.
    mutating func forget(pal id: UUID) {
        for i in crew.indices where crew[i].pal == id {
            crew[i].pal = nil
            if crew[i].kind == .own { crew[i].kind = .cat }
        }
        pals.removeAll { $0.id == id }
    }
    /// The same settings with only this buddy, for one that walks around or for a picture.
    func only(_ c: Companion) -> BuddySettings {
        var s = self
        (s.crew, s.chosen) = ([c], c.id)
        return s
    }

    var colors: (RGBA, RGBA) { (self.main ?? self.kind.colors.0, self.second ?? self.kind.colors.1) }
    var isComplete: Bool { self.kind != .own || friend != nil }
    var friend: OwnBuddy? { self.kind == .own ? pals.first { $0.id == self.pal } : nil }
    /// Whether it looks the other way when it walks to the left.
    var mirrors: Bool { friend.map { $0.facing != .none } ?? true }

    mutating func upgrade() {
        guard let old = own else { return }
        let new = OwnBuddy(name: L("Mijn buddy"), sit: old)
        pals.append(new)
        self.pal = new.id
        own = nil
    }

    /// Everything that changes the pictures and nothing else, to see whether they have to be made again.
    struct Look: Hashable { var kind: BuddyKind, main: RGBA?, second: RGBA?, hue: Double, friend: OwnBuddy?, size: Double }
    var look: Look { Look(kind: self.kind, main: self.main, second: self.second, hue: self.kind.isSprite ? self.hue : 0, friend: friend, size: self.size) }
}

/// A buddy of the user: a picture for every mood. Only the one for sitting has to be there.
struct OwnBuddy: Codable, Hashable, Identifiable {
    /// Where the pictures look; with `none` they are never mirrored.
    enum Facing: String, Codable, CaseIterable, Identifiable {
        case left, right, none
        var id: String { rawValue }
        var title: String {
            switch self {
            case .left: return L("Links")
            case .right: return L("Rechts")
            case .none: return L("Niet draaien")
            }
        }
    }
    var id = UUID()
    var name: String
    var sit: CursorDesign
    var walk: CursorDesign?
    var sleep: CursorDesign?
    var facing = Facing.none

    var files: [String] { [sit, walk, sleep].compactMap { $0 }.flatMap(\.files) }

    subscript(mood: BuddyMood) -> CursorDesign? {
        get { mood == .sit ? sit : mood == .walk ? walk : sleep }
        set {
            switch mood {
            case .sit: if let newValue { sit = newValue }
            case .walk: walk = newValue
            case .sleep: sleep = newValue
            }
        }
    }

    /// Pictures of a buddy do nothing but move: no click point, no small arrow.
    static func picture(_ design: CursorDesign) -> CursorDesign {
        var d = design
        d.id = UUID()
        d.pressed = nil
        d.idle = nil
        if case .sticker(var s) = d.source { s.hasPointer = false; d.source = .sticker(s); d.hotspot = s.hotspot }
        return d
    }
    static func picture(_ film: PixelFrames) -> CursorDesign { CursorDesign(name: "", source: film.source, hotspot: CGPoint(x: 0.5, y: 0.5)) }
}

/// Where the buddy is. Only arithmetic, so it can be tested without a screen.
struct BuddyModel {
    var position: CGPoint
    private(set) var velocity = CGVector.zero
    private(set) var isWalking = false
    private(set) var looksLeft = false
    var size = 64.0, distance = 40.0, speed = 1.0

    init(near p: CGPoint) { position = CGPoint(x: p.x + 70, y: p.y - 50) }

    /// Returns false once it has arrived and stands still.
    mutating func step(to cursor: CGPoint, _ dt: Double) -> Bool {
        let dt = min(max(dt, 0), 0.05), dx = cursor.x - position.x, dy = cursor.y - position.y, d = hypot(dx, dy), stop = distance + size * 0.5
        // It waits for a real distance before it gets up, so small movements do not make it fidget.
        if !isWalking, d > stop + 14 { isWalking = true }
        if isWalking, d <= stop + 1 { isWalking = false }
        let pace = isWalking ? min(max((d - stop) * 5, 40), 900) * speed : 0
        let wish = d > 0 ? CGVector(dx: dx / d * pace, dy: dy / d * pace) : .zero, k = 1 - exp(-dt * 12)
        velocity.dx += (wish.dx - velocity.dx) * k
        velocity.dy += (wish.dy - velocity.dy) * k
        if !isWalking, hypot(velocity.dx, velocity.dy) < 4 { velocity = .zero; return false }
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
        if abs(velocity.dx) > 25 { looksLeft = velocity.dx < 0 }
        return true
    }

    /// Into the direction it flies; the picture is already mirrored when it looks left.
    func lean(_ tilt: Double) -> Double {
        let v = hypot(velocity.dx, velocity.dy)
        guard v > 1, tilt > 0 else { return 0 }
        let a = atan2(velocity.dy, max(abs(velocity.dx), 1)) * tilt * min(v / 200, 1)
        return looksLeft ? -a : a
    }
}

/// The frames of one mood. The window server plays them, so a buddy that stands still costs nothing here.
struct BuddyFilm { var frames: [CGImage], frameDuration: Double }

@MainActor
enum BuddyStudio {
    /// The same loop for everything that sleeps on one picture.
    private static let rest = BuddyArt.length(.sleep)

    static func film(_ s: BuddySettings, _ mood: BuddyMood, left: Bool, scale: Double = 2) -> BuddyFilm? {
        let pixels = Int((s.size * scale).rounded())
        if let own = s.friend { return film(own, mood, left: left, pixels: pixels) }
        if s.kind.isSprite {
            guard var f = sprite(s.kind, mood) else { return nil }
            if s.hue != 0 { f.frames = f.frames.map { $0.recolored { $0.turned(s.hue) } } }
            return film(f, mood, flipped: left, headLeft: left, snores: mood == .sleep, pixels: pixels)
        }
        guard s.kind != .own else { return nil }
        let art = BuddyArt(kind: s.kind, mood: mood, main: s.colors.0, second: s.colors.1), l = BuddyArt.length(mood)
        let frames = (0..<l.count).compactMap { art.image(pixels: pixels, frame: $0, flipped: left) }
        return frames.isEmpty ? nil : BuddyFilm(frames: frames, frameDuration: l.frameDuration)
    }

    static func sprite(_ kind: BuddyKind, _ mood: BuddyMood) -> PixelFrames? {
        Sprite.read(kind.rawValue).flatMap { $0.count == 3 ? $0[mood == .walk ? 0 : mood == .sit ? 1 : 2] : nil }
    }

    static func film(_ own: OwnBuddy, _ mood: BuddyMood, left: Bool, pixels: Int) -> BuddyFilm? {
        var d = own[mood] ?? own.sit
        let isBorrowed = own[mood] == nil, flipped = own.facing == .none ? false : (own.facing == .left) != left, headLeft = own.facing != .none && left
        if let f = PixelFrames(d.source), d.play?.motion == nil, f.frames.count > 1 || mood != .walk {
            var f = f
            if isBorrowed { f.perSecond *= mood == .walk ? 1.6 : 0.4 }
            return film(f, mood, flipped: flipped, headLeft: headLeft, snores: mood == .sleep && isBorrowed, pixels: pixels)
        }
        // A still picture gets a movement that fits the mood; an animation just plays.
        if CursorRenderer.ownFrames(d.source) == nil {
            switch mood {
            case .walk: d.play = Playback(speed: 2, motion: .wiggle)
            case .sit: d.play = d.play ?? Playback(speed: 0.6, motion: .float)
            case .sleep: d.play = Playback(speed: 0.3, motion: .pulse)
            }
        } else if isBorrowed, mood == .sleep { d.play = Playback(speed: (d.play?.speed ?? 1) * 0.4, mode: d.play?.mode == .once ? .loop : d.play?.mode ?? .loop) }
        let t = CursorRenderer.animation(of: d), count = t?.count ?? 1
        let frames = (0..<count).compactMap { i in
            CursorRenderer.image(for: d, pixels: pixels, frame: i).flatMap { image in
                canvas(pixels) { ctx in
                    mirror(ctx, flipped, pixels) { ctx.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels)) }
                    if mood == .sleep, isBorrowed { snore(ctx, Double(i) / Double(count), top: 0.8, flipped: headLeft, pixels) }
                }
            }
        }
        return frames.isEmpty ? nil : BuddyFilm(frames: frames, frameDuration: t?.frameDuration ?? 1)
    }

    /// Pixel art on whole pixels, standing on the floor of the square. One still picture breathes.
    private static func film(_ f: PixelFrames, _ mood: BuddyMood, flipped: Bool, headLeft: Bool, snores: Bool, pixels: Int) -> BuddyFilm? {
        var images = f.frames.compactMap(\.image)
        let breathes = images.count == 1 && mood != .walk
        guard !images.isEmpty else { return nil }
        let count = snores || breathes ? rest.count : images.count, side = Double(pixels), exact = side / Double(f.side), whole = exact.rounded(.down)
        // Whole steps stay the sharpest. When they would make it much smaller, the blocks first grow too large and then shrink.
        let isWhole = whole >= 1 && whole / exact > 0.88, k = isWhole ? whole : exact
        if !isWhole, exact > 1 {
            let n = f.side * Int(exact.rounded(.up)) * 2
            images = images.compactMap { image in canvas(n) { $0.interpolationQuality = .none; $0.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n)) } }
        }
        let top = Double((f.frames[0].bounds?.y.lowerBound).map { f.side - $0 } ?? f.side) * k / side
        let frames = (0..<count).compactMap { i in
            canvas(pixels) { ctx in
                let p = Double(i) / Double(count), w = Double(f.side) * k, h = breathes ? w * (1 - 0.035 * (1 - cos(p * 2 * .pi))) : w
                ctx.interpolationQuality = isWhole ? .none : .high
                mirror(ctx, flipped, pixels) { ctx.draw(images[i * images.count / count], in: CGRect(x: ((side - w) / 2).rounded(), y: 0, width: w, height: h.rounded())) }
                if snores { snore(ctx, p, top: top, flipped: headLeft, pixels) }
            }
        }
        let duration = count == images.count && !breathes ? 1 / f.perSecond : images.count > 1 ? Double(images.count) / f.perSecond / Double(count) : rest.frameDuration
        return frames.count == count ? BuddyFilm(frames: frames, frameDuration: duration) : nil
    }

    private static func canvas(_ pixels: Int, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        draw(ctx)
        return ctx.makeImage()
    }
    private static func mirror(_ ctx: CGContext, _ flipped: Bool, _ pixels: Int, _ draw: () -> Void) {
        ctx.saveGState()
        if flipped { ctx.translateBy(x: Double(pixels), y: 0); ctx.scaleBy(x: -1, y: 1) }
        draw()
        ctx.restoreGState()
    }
    private static func snore(_ ctx: CGContext, _ p: Double, top: Double, flipped: Bool, _ pixels: Int) {
        ctx.saveGState()
        ctx.scaleBy(x: Double(pixels) / 100, y: Double(pixels) / 100)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let y = min(max(top * 100 - 4, 20), 70)
        BuddyArt.snore(ctx, p, from: CGPoint(x: flipped ? 24 : 76, y: y), rise: min(30, 90 - y), flipped: flipped)
        ctx.restoreGState()
    }

    /// Pictures for the page. Kept, because the page is built again with every move of a slider.
    private static var faces: [BuddySettings.Look: CursorFace] = [:]
    static func purge() { faces = [:] }

    static func face(_ s: BuddySettings) -> CursorFace? {
        let key = s.look
        if let hit = faces[key] { return hit }
        if faces.count > 60 { faces = [:] }
        faces[key] = make(s)
        return faces[key]
    }

    private static func make(_ s: BuddySettings) -> CursorFace? { film(s, .sit, left: s.friend?.facing == .left).map { face($0, s.size) } }

    static func face(_ f: BuddyFilm, _ size: Double) -> CursorFace {
        var face = CursorFace(image: f.frames[0], size: CGSize(width: size, height: size), hotspot: .zero)
        face.frames = f.frames
        face.frameDuration = f.frameDuration
        return face
    }
}

@MainActor
private final class BuddyOverlay: Overlay {
    init(screen: NSScreen, onTick: @escaping () -> Void) { super.init(screen: screen, level: -3, onTick: onTick) }
}

/// One buddy on the screen: where it is, how it feels and its layers, one on every screen.
@MainActor
private final class Walker {
    struct Pose: Hashable { var mood: BuddyMood, left: Bool }
    var settings: BuddySettings
    var model: BuddyModel
    var explorer: Explorer?
    var mood = BuddyMood.sit
    var layers: [CALayer] = []
    var films: [Pose: BuddyFilm] = [:]
    var shown: Pose?
    var bedtime: Timer?
    /// The empty part under its feet, so it does not float above a window.
    var gap = 0.0

    init(_ s: BuddySettings, near p: CGPoint) {
        settings = s
        model = BuddyModel(near: p)
    }
    func close() {
        layers.forEach { $0.removeFromSuperlayer() }
        layers = []
        bedtime?.invalidate()
        bedtime = nil
    }
}

/// Catches the mouse, only while it is on a buddy that can be picked up. Everywhere else a click goes to the app under it.
@MainActor
private final class Hand: NSPanel {
    var onGrab: (NSEvent.EventType) -> Void = { _ in }
    private final class Pad: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { (window as? Hand)?.onGrab(.leftMouseDown) }
        override func mouseDragged(with event: NSEvent) { (window as? Hand)?.onGrab(.leftMouseDragged) }
        override func mouseUp(with event: NSEvent) { (window as? Hand)?.onGrab(.leftMouseUp) }
    }
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        level = NSWindow.Level(Int(CGWindowLevelForKey(.cursorWindow)) - 4)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        contentView = Pad()
        // An invisible window only gets clicks when it says so.
        ignoresMouseEvents = false
    }
    override var canBecomeKey: Bool { false }
}

/// Lets the buddies walk. One that follows works while the mouse or the buddy moves; one that explores only at the start of every step.
@MainActor
final class BuddyEngine {
    private(set) var settings: BuddySettings?
    private var walkers: [Walker] = []
    private var overlays: [BuddyOverlay] = []
    private var monitors: [Any] = []
    private var lastTick = 0.0
    private var observers: [Any] = []
    private var stepTimer: Timer?
    private var watchTimer: Timer?
    private var hand: Hand?
    private var held: (walker: Walker, offset: CGVector, trail: [(CGPoint, Double)], moved: Bool)?
    private var hovered: Walker?
    private var isAsleep = false
    private var random = SystemRandomNumberGenerator()
    /// True in full-screen apps and other places where effects wait as well.
    var isQuiet: () -> Bool = { false }
    /// Where the mouse is and which windows there are. Replaceable for tests.
    var cursor: () -> CGPoint = { NSEvent.mouseLocation }
    var windows: () -> [(id: Int, frame: CGRect)] = { Ground.windows() }

    var windowCount: Int { overlays.count }
    var isRunning: Bool { overlays.contains(where: \.isRunning) }
    /// Of the first one.
    var mood: BuddyMood { walkers.first?.mood ?? .sit }
    var position: CGPoint? { places.first }
    var places: [CGPoint] { let now = CACurrentMediaTime(); return walkers.map { w in w.explorer.map { center($0, now) } ?? w.model.position } }
    var deeds: [Explorer.Deed?] { walkers.map { $0.explorer?.leg.deed } }

    func start() {
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        })
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            })
        }
        for (name, off) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isAsleep = off; self?.refresh() }
            })
        }
    }

    /// Nil takes the buddies away.
    func apply(_ new: BuddySettings?) {
        guard new != settings else { return }
        settings = new
        let wanted = new.map { s in s.crew.map(s.only).filter(\.isComplete) } ?? []
        guard !wanted.isEmpty else { return close() }
        var old = Dictionary(uniqueKeysWithValues: walkers.map { ($0.settings.one.id, $0) })
        let now = CACurrentMediaTime()
        walkers = wanted.map { s in
            let w = old.removeValue(forKey: s.one.id) ?? Walker(s, near: cursor())
            if w.settings.look != s.look { w.films = [:]; w.shown = nil }
            w.settings = s
            if s.behavior == .explore {
                if w.explorer == nil {
                    // From where it is, down to the first thing under it.
                    w.explorer = Explorer(at: CGPoint(x: w.model.position.x, y: w.model.position.y - s.size / 2), now: now)
                    w.bedtime?.invalidate()
                    w.bedtime = nil
                }
                w.explorer?.size = s.size
                w.explorer?.speed = s.speed
                w.explorer?.flies = s.kind.flies
                w.explorer?.climbs = s.climbs
                w.explorer?.sleeps = s.sleeps
            } else if let e = w.explorer {
                w.model.position = center(e, now)
                w.explorer = nil
                w.mood = .sit
                w.shown = nil
            }
            return w
        }
        old.values.forEach { w in
            if hovered === w || held?.walker === w { dropHand() }
            w.close()
        }
        // Those that follow stand behind each other instead of on top of each other.
        var room = 0.0
        for w in walkers where w.explorer == nil {
            w.model.size = w.settings.size
            w.model.distance = w.settings.distance + room
            w.model.speed = w.settings.speed
            room += w.settings.size * 0.85
        }
        if overlays.isEmpty { rebuild() } else { layOut(); refresh() }
    }

    private func close() {
        dropHand()
        stepTimer?.invalidate()
        stepTimer = nil
        watchTimer?.invalidate()
        watchTimer = nil
        walkers.forEach { $0.close() }
        walkers = []
        overlays.forEach { $0.close() }
        overlays = []
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }

    private func rebuild() {
        guard !walkers.isEmpty else { return }
        dropHand()
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { BuddyOverlay(screen: $0) { [weak self] in self?.tick() } }
        for w in walkers {
            w.layers.forEach { $0.removeFromSuperlayer() }
            w.layers = []
        }
        layOut()
        if monitors.isEmpty {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown, .leftMouseUp]
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e.type) } }) { monitors.append(m) }
            if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e.type) }; return e }) { monitors.append(m) }
        }
        refresh()
    }

    /// Every buddy gets a layer on every screen.
    private func layOut() {
        for w in walkers where w.layers.count != overlays.count {
            w.layers.forEach { $0.removeFromSuperlayer() }
            w.layers = overlays.map { o in
                let l = CALayer()
                l.isHidden = true
                o.host.addSublayer(l)
                return l
            }
            w.shown = nil
        }
    }

    private func handle(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown, .rightMouseDown: if hovered == nil { jump() }
        case .leftMouseUp: watch()
        default:
            hover()
            if type == .leftMouseDragged { watchSoon() }
            if !isRunning, walkers.contains(where: { $0.explorer == nil }) { tick(fresh: true) }
        }
    }

    func refresh() {
        guard !walkers.isEmpty, !overlays.isEmpty else { return }
        if !isRunning { tick(fresh: true) }
        explore()
    }

    /// The window server moves it up and down; the buddy itself stays where it is.
    func jump() {
        guard !isQuiet() else { return }
        for w in walkers where w.settings.jumps { jump(w) }
    }
    private func jump(_ w: Walker) {
        if w.explorer == nil, w.mood == .sleep { wake(w) }
        if let e = w.explorer, e.leg.moves { return }
        let s = w.settings.size, a = CAKeyframeAnimation(keyPath: "position.y")
        a.values = [0, s * 0.38, 0, s * 0.1, 0]
        a.keyTimes = [0, 0.35, 0.7, 0.85, 1]
        a.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        a.duration = 0.5
        a.isAdditive = true
        for l in w.layers { l.add(a, forKey: "jump") }
    }

    // MARK: Following

    private func wake(_ w: Walker) {
        w.mood = .sit
        draw(w, hidden: false)
        waitForBed(w)
    }

    private func tick(fresh: Bool = false) {
        let now = CACurrentMediaTime(), quiet = isQuiet() || isAsleep, dt = fresh ? 1.0 / 60 : now - lastTick
        lastTick = now
        var active: BuddyOverlay?
        for w in walkers where w.explorer == nil {
            let moves = w.model.step(to: cursor(), dt), before = w.mood
            w.mood = w.model.isWalking || (moves && before == .walk) ? .walk : before == .sleep ? .sleep : .sit
            draw(w, hidden: quiet)
            // The screen under the buddy sets the pace; without one, the first.
            if moves, active == nil { active = overlays.first { NSMouseInRect(w.model.position, $0.screen.frame, false) } ?? overlays.first }
            if moves { w.bedtime?.invalidate(); w.bedtime = nil } else if w.mood == .sit, w.bedtime == nil || before != .sit { waitForBed(w) }
            if !w.settings.sleeps, w.mood == .sleep { wake(w) }
        }
        for o in overlays { let on = !quiet && o === active; if o.isRunning != on { o.isRunning = on } }
    }

    private func waitForBed(_ w: Walker) {
        w.bedtime?.invalidate()
        w.bedtime = nil
        guard w.settings.sleeps else { return }
        let t = Timer(timeInterval: w.settings.sleepAfter, repeats: false) { [weak self, weak w] _ in
            MainActor.assumeIsolated {
                guard let self, let w, w.explorer == nil, w.mood == .sit, !w.model.isWalking else { return }
                w.mood = .sleep
                self.draw(w, hidden: self.isQuiet())
            }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        w.bedtime = t
    }

    /// Puts the right pictures on the layers.
    private func dress(_ w: Walker, left: Bool) {
        let s = w.settings, pose = Walker.Pose(mood: w.mood, left: s.mirrors && left)
        guard pose != w.shown else { return }
        if w.films[pose] == nil { w.films[pose] = BuddyStudio.film(s, pose.mood, left: pose.left, scale: Double(overlays.map(\.screen.backingScaleFactor).max() ?? 2)) }
        guard let f = w.films[pose] else { return }
        if w.shown == nil { w.gap = f.frames[0].emptyBelow }
        w.shown = pose
        var face = CursorFace(image: f.frames[0], size: .zero, hotspot: .zero)
        // Saving energy: only move when it walks.
        face.frames = EffectEngine.saveEnergy && w.mood != .walk ? [] : f.frames
        face.frameDuration = f.frameDuration
        for l in w.layers { l.show(face) }
    }

    private func draw(_ w: Walker, hidden: Bool) {
        let m = w.model, s = w.settings
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dress(w, left: m.looksLeft)
        let angle = m.lean(s.kind.tilt)
        for (o, l) in zip(overlays, w.layers) {
            l.removeAnimation(forKey: "step")
            l.isHidden = hidden
            l.bounds = CGRect(x: 0, y: 0, width: s.size, height: s.size)
            l.position = CGPoint(x: m.position.x - o.screen.frame.minX, y: m.position.y - o.screen.frame.minY)
            l.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        }
        CATransaction.commit()
    }

    // MARK: Exploring

    private func center(_ e: Explorer, _ now: Double) -> CGPoint { let p = e.place(now); return CGPoint(x: p.x, y: p.y + e.size / 2) }

    private func ground(_ p: CGPoint, _ e: Explorer, _ windows: [(id: Int, frame: CGRect)]) -> Ground? {
        let screens = overlays.map(\.screen)
        guard let s = screens.first(where: { NSMouseInRect(p, $0.frame, false) }) ?? screens.first else { return nil }
        return Ground(area: s.visibleFrame, windows: windows, room: e.size)
    }

    /// Starts the next step of everybody who is ready, and sleeps until the next one.
    private func explore() {
        stepTimer?.invalidate()
        stepTimer = nil
        let mine = walkers.filter { $0.explorer != nil }
        guard !mine.isEmpty else { return watch() }
        guard !isQuiet(), !isAsleep else {
            mine.forEach { $0.layers.forEach { $0.isHidden = true } }
            dropHand()
            return
        }
        let now = CACurrentMediaTime(), list = mine.contains { $0.settings.climbs } ? windows() : []
        for w in mine {
            guard var e = w.explorer, e.leg.deed != .held else { continue }
            let isDue = e.leg.end <= now + 0.02
            if let g = ground(center(e, now), e, w.settings.climbs ? list : []) {
                if isDue {
                    e.next(g, now, using: &random)
                    e.look(at: cursor().x, now)
                } else if !e.check(g, now), w.shown != nil, w.layers.contains(where: { !$0.isHidden }) { continue }
            }
            w.explorer = e
            play(w, now)
        }
        schedule(now)
        watch()
    }

    private func schedule(_ now: Double) {
        stepTimer?.invalidate()
        stepTimer = nil
        guard let end = walkers.compactMap({ $0.explorer?.leg.end }).filter(\.isFinite).min() else { return }
        let t = Timer(timeInterval: max(end - now, 0.02), repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.explore() } }
        t.tolerance = end - now > 2 ? 0.3 : 0.01
        RunLoop.main.add(t, forMode: .common)
        stepTimer = t
    }

    /// Hands the whole step to the window server.
    private func play(_ w: Walker, _ now: Double) {
        guard let e = w.explorer else { return }
        let s = w.settings, leg = e.leg
        w.mood = leg.deed == .nap ? .sleep : leg.deed == .rest ? .sit : .walk
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dress(w, left: e.looksLeft)
        // Its feet on the edge, whatever its picture looks like.
        let up = s.size / 2 - (s.kind.flies ? 0 : w.gap * s.size)
        for (o, l) in zip(overlays, w.layers) {
            func here(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - o.screen.frame.minX, y: p.y + up - o.screen.frame.minY) }
            l.isHidden = false
            l.setAffineTransform(.identity)
            l.bounds = CGRect(x: 0, y: 0, width: s.size, height: s.size)
            l.position = here(leg.to)
            l.removeAnimation(forKey: "step")
            let left = leg.end - now
            if leg.moves, left > 0.01 {
                let a = CAKeyframeAnimation(keyPath: "position"), n = leg.deed == .walk ? 1 : 24
                a.values = (0...n).map { NSValue(point: here(leg.place(now + left * Double($0) / Double(n)))) }
                a.calculationMode = .linear
                a.duration = left
                // A calm walk looks the same at 30 a second; falling and flying need a little more.
                a.preferredFrameRateRange = EffectEngine.saveEnergy || leg.deed == .walk ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
                l.add(a, forKey: "step")
            }
        }
        CATransaction.commit()
    }

    private var isPerched: Bool { walkers.contains { w in w.explorer.map { !$0.flies && $0.perch?.isFloor == false } ?? false } }

    /// Looks now and then whether the window under a buddy is still there. Without a buddy on a window there is nothing to look at.
    private func watch() {
        watchTimer?.invalidate()
        watchTimer = nil
        guard isPerched, !isQuiet(), !isAsleep else { return }
        let t = Timer(timeInterval: 1, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        watchTimer = t
    }
    /// While a window is being dragged, a second is far too long.
    private func watchSoon() {
        guard isPerched, held == nil, CACurrentMediaTime() - lastLook > 0.03 else { return }
        look()
    }
    private var lastLook = 0.0
    private func look() {
        lastLook = CACurrentMediaTime()
        let now = lastLook, list = windows()
        for w in walkers {
            guard var e = w.explorer, let g = ground(center(e, now), e, w.settings.climbs ? list : []), e.check(g, now) else { continue }
            w.explorer = e
            play(w, now)
        }
        schedule(now)
        watch()
    }

    // MARK: Your hand

    /// A buddy under the mouse waits, so you can pick it up.
    private func hover() {
        guard held == nil else { return }
        let p = cursor(), now = CACurrentMediaTime()
        let hit = NSEvent.pressedMouseButtons == 0 && !isQuiet() ? walkers.last { w in w.settings.grabs && (w.explorer.map { $0.body(now).insetBy(dx: w.settings.size * 0.15, dy: 0).contains(p) } ?? false) } : nil
        guard hit !== hovered else { return }
        guard let w = hit else { return dropHand() }
        hovered = w
        w.explorer?.wait(now)
        w.explorer?.look(at: p.x, now)
        play(w, now)
        schedule(now)
        let h = hand ?? Hand()
        hand = h
        h.onGrab = { [weak self] in self?.grab($0) }
        if let e = w.explorer { h.setFrame(e.body(now).insetBy(dx: w.settings.size * 0.1, dy: 0), display: false) }
        h.orderFrontRegardless()
    }

    private func dropHand() {
        hovered = nil
        hand?.orderOut(nil)
        if let w = held?.walker { held = nil; release(w, .zero) }
    }

    /// The mouse on the buddy itself: a click makes it jump, dragging picks it up.
    func grab(_ type: NSEvent.EventType) {
        let p = cursor(), now = CACurrentMediaTime()
        switch type {
        case .leftMouseDown:
            guard let w = hovered, let e = w.explorer else { return }
            let at = e.place(now)
            held = (w, CGVector(dx: at.x - p.x, dy: at.y - p.y), [(p, now)], false)
        case .leftMouseDragged:
            guard var h = held else { return }
            if !h.moved, hypot(p.x - h.trail[0].0.x, p.y - h.trail[0].0.y) < 4 { return }
            h.moved = true
            h.trail = h.trail.filter { now - $0.1 < 0.12 } + [(p, now)]
            held = h
            h.walker.explorer?.hold(at: CGPoint(x: p.x + h.offset.dx, y: p.y + h.offset.dy), now)
            play(h.walker, now)
        case .leftMouseUp:
            guard let h = held else { return }
            held = nil
            hand?.orderOut(nil)
            hovered = nil
            guard h.moved else { return jump(h.walker) }
            let a = h.trail.first!, t = max(now - a.1, 0.02)
            release(h.walker, now - h.trail.last!.1 > 0.1 ? .zero : CGVector(dx: (p.x - a.0.x) / t, dy: (p.y - a.0.y) / t))
        default: break
        }
    }

    private func release(_ w: Walker, _ velocity: CGVector) {
        let now = CACurrentMediaTime()
        guard var e = w.explorer, e.leg.deed == .held, let g = ground(center(e, now), e, w.settings.climbs ? windows() : []) else { return }
        e.letGo(g, now, velocity: velocity)
        w.explorer = e
        play(w, now)
        schedule(now)
    }
}

private extension CGImage {
    /// The empty part at the bottom, as a fraction of the height.
    var emptyBelow: Double {
        let n = 64
        var data = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &data, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: n, height: n))
        let last = (0..<n).last { y in (0..<n).contains { data[(y * n + $0) * 4 + 3] > 90 } }
        return last.map { Double(n - 1 - $0) / Double(n) } ?? 0
    }
}
