import AppKit

/// Replaces macOS's own cursors through private CoreGraphics calls (there is no public API for this).
///
/// macOS does not put a replaced cursor back by itself, not even when the app quits.
/// So the original is stored on disk before the first replacement.
@MainActor
final class SystemCursor {
    static let shared = SystemCursor()

    private typealias ConnectionFn = @convention(c) () -> Int32
    private typealias CopyFn = @convention(c) (Int32, UnsafePointer<CChar>, UnsafeMutablePointer<CGSize>, UnsafeMutablePointer<CGPoint>,
                                               UnsafeMutablePointer<UInt>, UnsafeMutablePointer<CGFloat>, UnsafeMutablePointer<Unmanaged<CFArray>?>) -> Int32
    private typealias RegisterFn = @convention(c) (Int32, UnsafePointer<CChar>, Bool, Bool, CGSize, CGPoint, UInt, CGFloat, CFArray,
                                                   UnsafeMutablePointer<Int32>) -> Int32
    private typealias RemoveFn = @convention(c) (Int32, UnsafePointer<CChar>, Bool) -> Int32
    private typealias SetFn = @convention(c) (Int32, UnsafePointer<CChar>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias PropertyFn = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias LoadFn = @convention(c) (Int32, Int32) -> Int32
    private typealias SeedFn = @convention(c) () -> Int32

    private let connection: Int32
    private let copyFn: CopyFn?
    private let registerFn: RegisterFn?
    private let removeFn: RemoveFn?
    private let setFn: SetFn?
    private let seedFn: SeedFn?
    private let loadFn: LoadFn?
    private var replaced: Set<CursorRole> = []
    private var applied: [CursorRole: CursorDesign] = [:]
    /// Ready to swap when a mouse button goes down, so a click does not have to draw anything.
    private var looks: [CursorRole: Looks] = [:]
    private var down: CursorRole?
    private var resting: CursorRole?
    private var onceTimers: [CursorRole: Timer] = [:]

    /// One picture, and the frame that stays when it plays only once.
    private struct Film { var moving: Registered, still: Registered? }
    private struct Looks { var normal: Film, pressed: Film?, idle: Film? }

    var isSupported: Bool { copyFn != nil && registerFn != nil && removeFn != nil }

    /// Changes whenever the visible cursor changes.
    var seed: Int32 { seedFn?() ?? 0 }

    private init() {
        let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
        func load<T>(_ name: String, _ type: T.Type) -> T? {
            guard let lib, let p = dlsym(lib, "SLS" + name) ?? dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGS" + name) else { return nil }
            return unsafeBitCast(p, to: type)
        }
        connection = load("MainConnectionID", ConnectionFn.self)?() ?? 0
        copyFn = load("CopyRegisteredCursorImages", CopyFn.self)
        registerFn = load("RegisterCursorWithImages", RegisterFn.self)
        removeFn = load("RemoveRegisteredCursor", RemoveFn.self)
        setFn = load("SetRegisteredCursor", SetFn.self)
        seedFn = load("CurrentCursorSeed", SeedFn.self)
        loadFn = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CoreCursorSet").map { unsafeBitCast($0, to: LoadFn.self) }
        _ = load("SetConnectionProperty", PropertyFn.self)?(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        // Take the hand before we replace it: macOS hands out our own version afterwards.
        if UserDefaults.standard.bool(forKey: "vervangen-" + CursorRole.hand.rawValue) { _ = putBack(names(.hand)[0]) }
        originalHand = Self.systemFace(.pointingHand)
    }

    private var originalHand: CursorFace?
    /// Set when a cursor of ours could not be taken away because the copy of the original is gone. The app says so once.
    var missingOriginal = false

    private static func systemFace(_ c: NSCursor) -> CursorFace? {
        var rect = CGRect(x: 0, y: 0, width: c.image.size.width * 3, height: c.image.size.height * 3)
        guard let image = c.image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        return CursorFace(image: image, size: c.image.size, hotspot: c.hotSpot)
    }

    struct Registered {
        var size: CGSize, hotspot: CGPoint, frames: UInt, duration: CGFloat, images: [CGImage]
    }

    private func names(_ role: CursorRole) -> [String] {
        // Newer macOS versions use the names ending in S; the others are then aliases that ignore changes.
        switch role {
        case .arrow: return ["com.apple.coregraphics.ArrowS", "com.apple.coregraphics.Arrow"]
        case .text: return ["com.apple.coregraphics.IBeamS", "com.apple.coregraphics.IBeam"]
        case .hand: return ["com.apple.cursor.13"]
        }
    }

    func read(_ name: String) -> Registered? {
        var r = Registered(size: .zero, hotspot: .zero, frames: 0, duration: 0, images: [])
        var array: Unmanaged<CFArray>?
        guard let copyFn, copyFn(connection, name, &r.size, &r.hotspot, &r.frames, &r.duration, &array) == 0 else { return nil }
        r.images = (array?.takeRetainedValue() as? [CGImage]) ?? []
        return r.images.isEmpty ? nil : r
    }

    private func write(_ r: Registered, _ name: String, ours: Bool = true) -> Bool {
        var seed: Int32 = 0
        guard let registerFn else { return false }
        // Remembered past a crash, so a cursor of ours is never kept as the one from macOS.
        let key = "geschreven-" + name, mark = ours ? Self.mark(r) : nil
        if UserDefaults.standard.string(forKey: key) != mark { UserDefaults.standard.set(mark, forKey: key) }
        return registerFn(connection, name, true, true, r.size, r.hotspot, r.frames, r.duration, r.images as CFArray, &seed) == 0
    }

    /// macOS gives the numbers back a little rounded, so only whole tenths count.
    private static func mark(_ r: Registered) -> String {
        [r.size.width, r.size.height, r.hotspot.x, r.hotspot.y].map { String(Int(($0 * 10).rounded())) }.joined(separator: ",") + " \(r.frames) \(r.images.count) \(r.images.first?.width ?? 0)"
    }
    /// Whether the cursor on the screen is the last one Curviko put there.
    private func isOurs(_ name: String) -> Bool {
        guard let r = read(name), let mark = UserDefaults.standard.string(forKey: "geschreven-" + name) else { return false }
        return Self.mark(r) == mark
    }

    // MARK: Room around the cursor

    /// The cursor on screen without the empty room around it, so trails and blur keep their real size.
    /// The picture sits in the top left corner, so cutting from the right and the bottom keeps the click point.
    static func withoutRoom(_ face: CursorFace, pads: Bool = padsCanvas) -> CursorFace {
        guard pads, face.size.width >= minimumCanvas, face.size.height >= minimumCanvas else { return face }
        let image = face.image, w = image.width, h = image.height
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = ctx.data else { return face }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        // Memory starts with the top row.
        var right = 0, bottom = 0
        for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 0 { right = max(right, x + 1); bottom = max(bottom, y + 1) } }
        let side = max(right, bottom)
        guard side > 0, side < w || side < h, let cut = image.cropping(to: CGRect(x: 0, y: 0, width: min(side, w), height: min(side, h))) else { return face }
        let scale = face.size.width / CGFloat(w)
        return CursorFace(image: cut, size: CGSize(width: CGFloat(cut.width) * scale, height: CGFloat(cut.height) * scale), hotspot: face.hotspot)
    }

    /// On a MacBook Neo with macOS 26 or newer, a replaced cursor smaller than 96 points turns back into the normal
    /// arrow as soon as another app is in front. Transparent room around the picture keeps it ours. The picture stays
    /// in the top left corner, so the click point does not move. `CURVIKO_PAD` or the setting "ruimte-om-cursor" forces it on or off.
    static let padsCanvas: Bool = {
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["CURVIKO_PAD"] { return forced == "1" }
        #endif
        if UserDefaults.standard.object(forKey: "ruimte-om-cursor") != nil { return UserDefaults.standard.bool(forKey: "ruimte-om-cursor") }
        return ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 && needsRoom(model: hardwareModel)
    }()
    static let minimumCanvas: CGFloat = 96

    static func needsRoom(model: String) -> Bool { ["Mac17,5"].contains(model) }

    static let hardwareModel: String = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }()

    /// The side in points of what is registered for a design: the design itself, or more with room around it.
    static func canvas(for design: CursorDesign, pads: Bool = padsCanvas) -> CGFloat {
        let side = design.size.rounded()
        return pads ? max(side, minimumCanvas) : side
    }

    /// macOS takes an animation as one tall picture with the first frame on top.
    /// With room around it, every frame sits in the top left corner of a bigger square.
    static func strip(_ design: CursorDesign, pixels: Int, canvas: Int, frames: Int, still: Int) -> CGImage? {
        guard frames > 1 || canvas > pixels else { return CursorRenderer.image(for: design, pixels: pixels, frame: still) }
        guard let ctx = CGContext(data: nil, width: canvas, height: canvas * frames, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        for i in 0..<frames {
            guard let image = CursorRenderer.image(for: design, pixels: pixels, frame: frames > 1 ? i : still) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: (frames - i) * canvas - pixels, width: pixels, height: pixels))
        }
        return ctx.makeImage()
    }

    /// Big versions only where they stay affordable: an animation holds up to 24 pictures per size.
    /// With room around the picture every size costs more, so then one big version less.
    static func scales(_ design: CursorDesign, pads: Bool = padsCanvas) -> [Int] {
        let small = design.size <= 64 && !pads
        if CursorRenderer.animation(of: design) != nil { return small ? [1, 2, 5] : [1, 2] }
        return small ? [1, 2, 5, 10] : [1, 2, 5]
    }

    private func registration(of design: CursorDesign, scales: [Int], animated: Bool) -> Registered? {
        let timeline = CursorRenderer.animation(of: design), animation = animated ? timeline : nil, side = design.size.rounded(), canvas = Self.canvas(for: design)
        let images = scales.compactMap { Self.strip(design, pixels: Int(side) * $0, canvas: Int(canvas) * $0, frames: animation?.count ?? 1, still: timeline?.still ?? 0) }
        guard images.count == scales.count else { return nil }
        return Registered(size: CGSize(width: canvas, height: canvas),
                          hotspot: CGPoint(x: min(design.hotspot.x * side, side - 1), y: min(design.hotspot.y * side, side - 1)),
                          frames: UInt(animation?.count ?? 1), duration: animation?.frameDuration ?? 0, images: images)
    }

    private func film(_ design: CursorDesign, scales: [Int]) -> Film? {
        guard let moving = registration(of: design, scales: scales, animated: true) else { return nil }
        return Film(moving: moving, still: moving.frames > 1 && design.play?.mode == .once ? registration(of: design, scales: scales, animated: false) : nil)
    }

    // MARK: All other cursors

    /// Resizing, dragging, crosshair, zoom and so on. Left alone: the hand (it has its own role), the
    /// screenshot cursors 8 to 10, which must stay precise, and the puff of smoke (25).
    private static let others = (2...43).filter { ![8, 9, 10, 13, 25].contains($0) }.map { "com.apple.cursor.\($0)" }
    private var appliedToOthers: CursorDesign?
    private static let othersKey = "vervangen-overige"

    func applyToOthers(_ design: CursorDesign) {
        guard isSupported, appliedToOthers != design || read(Self.others[0])?.size.width != Self.canvas(for: design) else { return }
        // There are many, so keep the memory small: no 10x version, and large animations stand still here.
        let moves = CursorRenderer.animation(of: design) != nil && design.size <= 64 && design.play?.mode != .once
        guard let new = registration(of: design, scales: moves || Self.padsCanvas ? [1, 2] : [1, 2, 5], animated: moves) else { return }
        let isOurs = appliedToOthers != nil || UserDefaults.standard.bool(forKey: Self.othersKey)
        let names = Self.others.filter { keepOriginal($0, isOurs: isOurs) }
        UserDefaults.standard.set(true, forKey: Self.othersKey)
        for name in names { _ = write(new, name) }
        refresh()
        appliedToOthers = design
    }

    /// Stores macOS's own version of a numbered cursor. What is registered now may have been left by another program
    /// or an earlier run, so let macOS load its own again. That only works once per process.
    private func keepOriginal(_ name: String, isOurs: Bool) -> Bool {
        if hasBackup(name) { return true }
        let present = read(name)
        if present != nil { _ = removeFn?(connection, name, true) }
        if let n = Int32(name.split(separator: ".").last ?? "") { _ = loadFn?(connection, n) }
        if read(name) == nil {
            guard let present, !isOurs else { return false }
            _ = write(present, name, ours: false)
        }
        return backup(name)
    }

    /// Only removing ours is not enough: running apps think the cursor is still there and then show nothing new.
    private func putBack(_ name: String) -> Bool {
        if let original = loadBackup(name) { return write(original, name, ours: false) }
        return removeFn?(connection, name, true) == 0
    }

    func restoreOthers() {
        guard appliedToOthers != nil || UserDefaults.standard.bool(forKey: Self.othersKey) else { return }
        for name in Self.others where hasBackup(name) || read(name) != nil { _ = putBack(name) }
        appliedToOthers = nil
        UserDefaults.standard.removeObject(forKey: Self.othersKey)
        refresh()
    }

    /// After sleep or a user switch macOS may have dropped our cursors, so do not trust what we remember.
    func forget() {
        applied = [:]
        appliedToOthers = nil
    }

    func apply(_ design: CursorDesign, to role: CursorRole) -> Bool {
        guard isSupported else { return false }
        let targets = names(role)
        // Already in place: switching themes should not draw everything again.
        if replaced.contains(role), applied[role] == design, let first = targets.first(where: { read($0) != nil }), read(first)?.size.width == Self.canvas(for: design) { return true }
        // macOS enlarges the cursor when you shake the mouse. The big versions keep it sharp, like Apple's own.
        guard let normal = film(design, scales: Self.scales(design)) else { return false }
        let new = normal.moving
        // Without a safe copy of the original there is no way back, so do not start.
        // A cursor of ours on the screen (left by a crash, with the copy gone) is never kept as the original: then there is no copy until macOS shows its own again.
        if role == .hand { guard keepOriginal(targets[0], isOurs: UserDefaults.standard.bool(forKey: "vervangen-hand")) else { return false } } else { guard targets.allSatisfy({ read($0) == nil || isOurs($0) || backup($0) }) else { return false } }
        let first = targets.first { role == .hand || read($0) != nil }
        guard let first else { return false }
        for name in targets where role == .hand || read(name) != nil { _ = write(new, name) }
        guard read(first)?.size == new.size else { return false }
        if down == role { down = nil }
        if resting == role { resting = nil }
        // A resting cursor is never enlarged by shaking, so it needs no big version.
        looks[role] = Looks(normal: normal, pressed: design.whenPressed.flatMap { film($0, scales: Self.scales($0)) }, idle: design.whenIdle.flatMap { film($0, scales: [1, 2]) })
        endAfterOnce(normal, role)
        replaced.insert(role)
        applied[role] = design
        UserDefaults.standard.set(true, forKey: "vervangen-" + role.rawValue)
        refresh()
        return true
    }

    func restore(_ role: CursorRole) -> Bool {
        // The stored flag also catches a cursor left behind by a crash.
        let key = "vervangen-" + role.rawValue
        guard replaced.contains(role) || UserDefaults.standard.bool(forKey: key) else { return true }
        var ok = true
        if role == .hand {
            ok = putBack(names(role)[0])
        } else {
            for name in names(role) where read(name) != nil {
                guard let original = loadBackup(name) else {
                    // Left by a crash, and the copy is gone: macOS has no way to give its own back until you log in again.
                    // Say so once, instead of failing every time.
                    if isOurs(name) { missingOriginal = true } else { ok = false }
                    continue
                }
                ok = write(original, name, ours: false) && ok
            }
        }
        if ok {
            replaced.remove(role)
            looks[role] = nil
            if down == role { down = nil }
            if resting == role { resting = nil }
            onceTimers[role]?.invalidate()
            onceTimers[role] = nil
            applied[role] = nil
            UserDefaults.standard.removeObject(forKey: key)
        }
        refresh()
        return ok
    }

    /// The untouched macOS cursor, for previews.
    func originalFace(_ role: CursorRole) -> CursorFace? {
        if role != .hand, let name = names(role).first(where: { read($0) != nil }),
           let r = replaced.contains(role) ? loadBackup(name) : read(name), let image = r.images.dropFirst(2).first ?? r.images.last {
            return CursorFace(image: image, size: r.size, hotspot: r.hotspot)
        }
        return role == .hand ? originalHand : Self.systemFace(role == .text ? .iBeam : .arrow)
    }

    // MARK: Clicking and resting

    var reactsToClicks: Bool { looks.values.contains { $0.pressed != nil } }

    /// After how many seconds without movement something should happen. Nil when nothing does.
    var restDelay: Double? {
        looks.compactMap { role, l -> Double? in
            if l.idle != nil { return applied[role]?.idleAfter ?? CursorDesign.idleDelay }
            // An animation that plays once starts again when you pick up the mouse.
            return l.normal.still != nil ? 1 : nil
        }.min()
    }

    /// Which of our cursors is on screen. macOS does not tell, so compare size and click point.
    private func visibleRole() -> CursorRole? {
        guard let shown = NSCursor.currentSystem else { return nil }
        return CursorRole.allCases.first { r in
            guard let c = applied[r], replaced.contains(r) else { return false }
            let side = c.size.rounded()
            return abs(shown.image.size.width - Self.canvas(for: c)) < 0.6 && abs(shown.hotSpot.x - c.hotspot.x * side) < 1.1 && abs(shown.hotSpot.y - c.hotspot.y * side) < 1.1
        }
    }

    /// Shows the click picture when the cursor on screen is one of ours. Returns how long it should stay at least.
    func press() -> Double? {
        let known = down ?? resting
        release()
        guard reactsToClicks, let role = known ?? visibleRole(), let pressed = looks[role]?.pressed else { return nil }
        resting = nil
        play(pressed, role)
        down = role
        // A short click should still be seen, and a short animation should play once.
        let m = pressed.moving
        return m.frames > 1 ? min(Double(m.frames) * m.duration, 1.2) : 0.12
    }

    func release() {
        guard let role = down else { return }
        down = nil
        if let normal = looks[role]?.normal { show(normal.still ?? normal.moving, role) }
    }

    /// The mouse lies still, or moves again.
    func rest(_ isStill: Bool) {
        if isStill {
            guard down == nil, resting == nil, let role = visibleRole(), let l = looks[role], l.idle != nil || l.normal.still != nil else { return }
            resting = role
            if let idle = l.idle { play(idle, role) }
        } else if let role = resting {
            resting = nil
            if down == nil, let normal = looks[role]?.normal { play(normal, role) }
        }
    }

    private func play(_ f: Film, _ role: CursorRole) {
        show(f.moving, role)
        endAfterOnce(f, role)
    }

    /// macOS repeats every animation, so one that plays once is replaced by its last frame.
    private func endAfterOnce(_ f: Film, _ role: CursorRole) {
        onceTimers[role]?.invalidate()
        onceTimers[role] = nil
        guard let still = f.still else { return }
        let t = Timer(timeInterval: Double(f.moving.frames) * f.moving.duration - 0.01, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.onceTimers[role] = nil
                // Making it the current cursor would be wrong while another one is on screen.
                if self.visibleRole() == role { self.show(still, role) } else { self.store(still, role) }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        onceTimers[role] = t
    }

    private func store(_ r: Registered, _ role: CursorRole) {
        for name in names(role) where role == .hand || read(name) != nil { _ = write(r, name) }
    }

    private func show(_ r: Registered, _ role: CursorRole) {
        var seed: Int32 = 0
        for name in names(role) where role == .hand || read(name) != nil {
            _ = write(r, name)
            _ = setFn?(connection, name, &seed)
        }
    }

    /// Self-repair, after another app comes to the front and once a minute: checks that our cursors are still
    /// registered, puts them back when macOS or another program removed them, and announces them again,
    /// so the app in front does not hold on to macOS's own cursor.
    func reassert() {
        guard isSupported else { return }
        var seed: Int32 = 0
        for role in replaced where down != role && resting != role && onceTimers[role] == nil {
            guard let l = looks[role] else { continue }
            let r = l.normal.still ?? l.normal.moving
            let targets = names(role).filter { role == .hand || read($0) != nil }
            if targets.isEmpty { continue }
            if targets.contains(where: { n in read(n).map { $0.size != r.size || $0.frames != r.frames || $0.hotspot != r.hotspot } ?? true }) {
                show(r, role)
            } else {
                for name in targets { _ = setFn?(connection, name, &seed) }
            }
        }
        if let d = appliedToOthers, read(Self.others[0])?.size.width != Self.canvas(for: d) {
            appliedToOthers = nil
            applyToOthers(d)
        }
    }

    func restoreAll() {
        for role in CursorRole.allCases { _ = restore(role) }
        restoreOthers()
    }

    private func refresh() {
        var seed: Int32 = 0
        _ = setFn?(connection, "com.apple.coregraphics.Arrow", &seed)
    }

    // MARK: Backup

    private struct BackupInfo: Codable { var system: String, size: CGSize, hotspot: CGPoint, frames: UInt, duration: Double, count: Int }
    private let system = ProcessInfo.processInfo.operatingSystemVersionString

    private func backupFolder(_ name: String) -> URL { AppFolders.folder("Origineel/" + name) }

    /// Keeps an existing copy from this macOS version: the live cursor may already be ours.
    private func backup(_ name: String) -> Bool {
        if loadBackup(name) != nil { return true }
        guard let r = read(name) else { return false }
        let folder = backupFolder(name)
        do {
            for (i, image) in r.images.enumerated() {
                guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
                try png.write(to: folder.appendingPathComponent("\(i).png"))
            }
            let info = BackupInfo(system: system, size: r.size, hotspot: r.hotspot, frames: r.frames, duration: r.duration, count: r.images.count)
            try JSONEncoder().encode(info).write(to: folder.appendingPathComponent("info.json"), options: .atomic)
            return true
        } catch { return false }
    }

    private func hasBackup(_ name: String) -> Bool {
        guard let data = try? Data(contentsOf: AppFolders.root.appendingPathComponent("Origineel/\(name)/info.json")) else { return false }
        return (try? JSONDecoder().decode(BackupInfo.self, from: data))?.system == system
    }

    private func loadBackup(_ name: String) -> Registered? {
        let folder = backupFolder(name)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("info.json")),
              let info = try? JSONDecoder().decode(BackupInfo.self, from: data), info.system == system else { return nil }
        let images = (0..<info.count).compactMap { i -> CGImage? in
            guard let src = CGImageSourceCreateWithURL(folder.appendingPathComponent("\(i).png") as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(src, 0, nil)
        }
        guard images.count == info.count else { return nil }
        return Registered(size: info.size, hotspot: info.hotspot, frames: info.frames, duration: info.duration, images: images)
    }
}
