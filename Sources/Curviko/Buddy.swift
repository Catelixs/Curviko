import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BuddySettings: Codable, Hashable {
    var isOn = false
    var kind = BuddyKind.cat
    /// Nil is the color that belongs to the buddy.
    var main: RGBA?
    var second: RGBA?
    /// Until 1.1 there was one own picture. `upgrade` gives it a place among the others.
    private var own: CursorDesign?
    /// The buddies the user made or imported, and the chosen one.
    var pals: [OwnBuddy] = []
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

    var colors: (RGBA, RGBA) { (main ?? kind.colors.0, second ?? kind.colors.1) }
    var isComplete: Bool { kind != .own || friend != nil }
    var friend: OwnBuddy? { kind == .own ? pals.first { $0.id == pal } : nil }
    /// Whether it looks the other way when it walks to the left.
    var mirrors: Bool { friend.map { $0.facing != .none } ?? true }

    mutating func upgrade() {
        guard let old = own else { return }
        let new = OwnBuddy(name: L("Mijn buddy"), sit: old)
        pals.append(new)
        pal = new.id
        own = nil
    }

    /// Everything that changes the pictures and nothing else, to see whether they have to be made again.
    struct Look: Hashable { var kind: BuddyKind, main: RGBA?, second: RGBA?, hue: Double, friend: OwnBuddy?, size: Double }
    var look: Look { Look(kind: kind, main: main, second: second, hue: kind.isSprite ? hue : 0, friend: friend, size: size) }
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
    let layer = CALayer()
    init(screen: NSScreen, onTick: @escaping () -> Void) {
        super.init(screen: screen, level: -3, onTick: onTick)
        host.addSublayer(layer)
        layer.isHidden = true
    }
}

/// Lets the buddy walk. Works while the mouse or the buddy moves; after that only a timer waits for bedtime.
@MainActor
final class BuddyEngine {
    private struct Pose: Hashable { var mood: BuddyMood, left: Bool }
    private(set) var settings: BuddySettings?
    private(set) var mood = BuddyMood.sit
    private var model: BuddyModel?
    private var overlays: [BuddyOverlay] = []
    private var monitors: [Any] = []
    private var films: [Pose: BuddyFilm] = [:]
    private var shown: Pose?
    private var lastTick = 0.0
    private var bedtime: Timer?
    private var observers: [Any] = []
    /// True in full-screen apps and other places where effects wait as well.
    var isQuiet: () -> Bool = { false }
    /// Where the mouse is. Replaceable for tests.
    var cursor: () -> CGPoint = { NSEvent.mouseLocation }
    var windowCount: Int { overlays.count }
    var isRunning: Bool { overlays.contains(where: \.isRunning) }
    var position: CGPoint? { model?.position }

    func start() {
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        })
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            })
        }
    }

    /// Nil takes the buddy away.
    func apply(_ new: BuddySettings?) {
        let new = new?.isComplete == true ? new : nil
        guard new != settings else { return }
        let old = settings
        settings = new
        guard let new else { return close() }
        if old?.look != new.look { films = [:]; shown = nil }
        if model == nil { model = BuddyModel(near: cursor()) }
        model?.size = new.size
        model?.distance = new.distance
        model?.speed = new.speed
        if overlays.isEmpty { rebuild() } else { refresh() }
    }

    private func close() {
        overlays.forEach { $0.close() }
        overlays = []
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        bedtime?.invalidate()
        bedtime = nil
        films = [:]
        shown = nil
        model = nil
        mood = .sit
    }

    private func rebuild() {
        guard settings != nil else { return }
        overlays.forEach { $0.close() }
        overlays = NSScreen.screens.map { BuddyOverlay(screen: $0) { [weak self] in self?.tick() } }
        shown = nil
        if monitors.isEmpty {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown]
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e.type) } }) { monitors.append(m) }
            if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.handle(e.type) }; return e }) { monitors.append(m) }
        }
        refresh()
    }

    private func handle(_ type: NSEvent.EventType) {
        if type == .leftMouseDown || type == .rightMouseDown { jump() } else if !isRunning { refresh() }
    }

    func refresh() {
        guard settings != nil, !overlays.isEmpty, !isRunning else { return }
        lastTick = CACurrentMediaTime() - 1.0 / 60
        tick()
    }

    /// The window server moves it up and down; the buddy itself stays where it is.
    func jump() {
        guard let s = settings, s.jumps, !isQuiet() else { return }
        if mood == .sleep { wake() }
        let a = CAKeyframeAnimation(keyPath: "position.y")
        a.values = [0, s.size * 0.38, 0, s.size * 0.1, 0]
        a.keyTimes = [0, 0.35, 0.7, 0.85, 1]
        a.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        a.duration = 0.5
        a.isAdditive = true
        for o in overlays { o.layer.add(a, forKey: "jump") }
    }

    private func wake() {
        mood = .sit
        draw(hidden: false)
        waitForBed()
    }

    private func tick() {
        guard var m = model, let s = settings else { return }
        let now = CACurrentMediaTime(), quiet = isQuiet(), moves = m.step(to: cursor(), now - lastTick)
        lastTick = now
        model = m
        let before = mood
        mood = m.isWalking || (moves && before == .walk) ? .walk : before == .sleep ? .sleep : .sit
        draw(hidden: quiet)
        // The screen under the buddy sets the pace; without one, the first.
        let active = overlays.first { NSMouseInRect(m.position, $0.screen.frame, false) } ?? overlays.first
        for o in overlays { let on = moves && !quiet && o === active; if o.isRunning != on { o.isRunning = on } }
        if moves { bedtime?.invalidate(); bedtime = nil } else if mood == .sit, bedtime == nil || before != .sit { waitForBed() }
        if !s.sleeps, mood == .sleep { wake() }
    }

    private func waitForBed() {
        bedtime?.invalidate()
        bedtime = nil
        guard let s = settings, s.sleeps else { return }
        let t = Timer(timeInterval: s.sleepAfter, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.mood == .sit, !self.isRunning else { return }
                self.mood = .sleep
                self.draw(hidden: self.isQuiet())
            }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        bedtime = t
    }

    private func draw(hidden: Bool) {
        guard let m = model, let s = settings else { return }
        let pose = Pose(mood: mood, left: s.mirrors && m.looksLeft)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if pose != shown {
            if films[pose] == nil { films[pose] = BuddyStudio.film(s, pose.mood, left: pose.left, scale: Double(overlays.map(\.screen.backingScaleFactor).max() ?? 2)) }
            if let f = films[pose] {
                shown = pose
                var face = CursorFace(image: f.frames[0], size: .zero, hotspot: .zero)
                // Saving energy: only move when it walks.
                face.frames = EffectEngine.saveEnergy && mood != .walk ? [] : f.frames
                face.frameDuration = f.frameDuration
                for o in overlays { o.layer.show(face) }
            }
        }
        let angle = m.lean(s.kind.tilt)
        for o in overlays {
            o.layer.isHidden = hidden
            o.layer.bounds = CGRect(x: 0, y: 0, width: s.size, height: s.size)
            o.layer.position = CGPoint(x: m.position.x - o.screen.frame.minX, y: m.position.y - o.screen.frame.minY)
            o.layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        }
        CATransaction.commit()
    }
}
