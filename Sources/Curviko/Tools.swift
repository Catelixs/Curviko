import AppKit
import IOKit.ps
import SwiftUI

/// The handy functions. Spotlight and the modes are not saved, so the app never starts with a dark screen.
struct ToolSettings: Codable, Equatable {
    enum Highlight: String, Codable, CaseIterable, Identifiable {
        case disc, ring, glow
        var id: String { rawValue }
        var title: String { self == .disc ? L("Vlak") : self == .ring ? L("Ring") : L("Gloed") }
    }
    var findColor = RGBA(0x7C5CFF)

    var highlight = false
    var highlightStyle = Highlight.disc
    var highlightColor = RGBA(0xFFD60A)
    var highlightSize = 70.0
    var highlightOpacity = 0.4

    /// Width of the light around the cursor.
    var spotlightSize = 260.0
    var spotlightDarkness = 0.65
    var spotlightSoftness = 0.3

    var hideIdle = false
    var hideAfter = 5.0
}

enum BatteryMode: String, Codable, CaseIterable, Identifiable {
    case same, save, off
    var id: String { rawValue }
    var title: String { self == .same ? L("Niets veranderen") : self == .save ? L("Energie besparen") : L("Effecten uit") }
}

/// The circle that closes in on the cursor, at a moment after the shortcut.
struct FindMoment: Equatable {
    var diameter: Double, dark: Double, ring: Double
    static let length = 1.6
    static let end = 130.0

    static func at(_ t: Double) -> FindMoment? {
        guard t >= 0, t < length else { return nil }
        let f = min(t / 0.5, 1), ease = 1 - pow(1 - f, 3), leave = min(max((t - 1.25) / (length - 1.25), 0), 1)
        let pulse = t > 0.5 ? sin((t - 0.5) * 12) * 8 : 0
        return FindMoment(diameter: 1100 + (end - 1100) * ease + pulse, dark: 0.55 * min(t / 0.15, 1) * (1 - leave), ring: min(t / 0.1, 1) * (1 - leave))
    }
}

/// What the tools show on one screen.
@MainActor
final class ToolLayers {
    let root = CALayer()
    private let dark = CAGradientLayer(), halo = CAGradientLayer(), ring = CALayer()

    struct Look: Equatable {
        var halo = false
        /// Diameter of the light, or nil for no darkness.
        var light: Double?
        var darkness = 0.0, softness = 0.0
        var ring: Double?
        var ringAlpha = 0.0
        var isEmpty: Bool { !halo && light == nil && ring == nil }
    }

    init() {
        for l in [dark, halo, ring] { l.isHidden = true; root.addSublayer(l) }
        for g in [dark, halo] {
            g.type = .radial
            g.startPoint = CGPoint(x: 0.5, y: 0.5)
            g.endPoint = CGPoint(x: 1, y: 1)
        }
        let black = CGColor(gray: 0, alpha: 1), clear = CGColor(gray: 0, alpha: 0)
        dark.colors = [clear, clear, black, black]
    }

    /// `reach` is how far the darkness must go from the cursor to cover every screen.
    func draw(_ look: Look, _ s: ToolSettings, at p: CGPoint, reach: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dark.isHidden = look.light == nil
        if let light = look.light {
            dark.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            dark.position = p
            let r = light / 2 / reach
            dark.locations = [0, r * (1 - look.softness), r, 1].map { NSNumber(value: $0) }
            dark.opacity = Float(look.darkness)
        }
        halo.isHidden = !look.halo
        if look.halo {
            let c = s.highlightColor.color.opacity(1), color = RGBA(c).cg
            halo.bounds = CGRect(x: 0, y: 0, width: s.highlightSize, height: s.highlightSize)
            halo.cornerRadius = s.highlightSize / 2
            halo.position = p
            halo.opacity = Float(s.highlightOpacity)
            halo.backgroundColor = s.highlightStyle == .disc ? color : nil
            halo.borderColor = color
            halo.borderWidth = s.highlightStyle == .ring ? max(3, s.highlightSize * 0.06) : 0
            halo.colors = s.highlightStyle == .glow ? [color, color.copy(alpha: 0.5)!, color.copy(alpha: 0)!] : nil
        }
        ring.isHidden = look.ring == nil
        if let d = look.ring {
            ring.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            ring.cornerRadius = d / 2
            ring.position = p
            ring.borderWidth = 6
            ring.borderColor = s.findColor.cg
            ring.opacity = Float(look.ringAlpha)
        }
        CATransaction.commit()
    }
}

@MainActor
private final class ToolOverlay: Overlay {
    let layers = ToolLayers()
    init(screen: NSScreen, onTick: @escaping () -> Void) {
        super.init(screen: screen, level: -2, onTick: onTick)
        host.addSublayer(layers.root)
        layers.root.frame = host.bounds
    }
}

/// Draws the highlight, the spotlight and "find my cursor". Without any of these there are no windows and no mouse monitors.
@MainActor
final class ToolEngine {
    struct State: Equatable {
        var highlight = false, spotlight = false
        var settings = ToolSettings()
        var isOn: Bool { highlight || spotlight }
    }
    private(set) var state = State()
    private var overlays: [ToolOverlay] = []
    private var monitors: [Any] = []
    private var observers: [Any] = []
    private var findStart: Double?
    private var last = CGPoint.zero, lastMove = 0.0
    /// The spotlight fades in.
    private var lightStart = 0.0
    /// True while the highlight has to wait, for example in a full-screen app.
    var isQuiet: () -> Bool = { false }
    var isCursorHidden = false { didSet { if isCursorHidden != oldValue { refresh() } } }
    var windowCount: Int { overlays.count }
    var isRunning: Bool { overlays.contains(where: \.isRunning) }
    private(set) var look = ToolLayers.Look()

    func start() {
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close(); self?.update() }
        })
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // After the effects have noticed the new space.
                DispatchQueue.main.async { self?.refresh() }
            })
        }
    }

    func apply(_ new: State) {
        guard new != state else { return }
        if new.spotlight, !state.spotlight { lightStart = CACurrentMediaTime() }
        state = new
        update()
    }

    func find() {
        findStart = CACurrentMediaTime()
        update()
    }

    func refresh() { if !overlays.isEmpty { run() } }

    private func close() {
        overlays.forEach { $0.close() }
        overlays = []
    }

    private func update() {
        if state.isOn, monitors.isEmpty {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in MainActor.assumeIsolated { self?.moved() } }) { monitors.append(m) }
            if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.moved() }; return e }) { monitors.append(m) }
        } else if !state.isOn {
            monitors.forEach { NSEvent.removeMonitor($0) }
            monitors = []
        }
        if state.isOn || findStart != nil {
            if overlays.isEmpty { overlays = NSScreen.screens.map { ToolOverlay(screen: $0) { [weak self] in self?.tick() } } }
            run()
        } else { close() }
    }

    private func moved() { if !isRunning { run() } }

    private func run() {
        lastMove = CACurrentMediaTime()
        tick()
    }

    private func tick() {
        let p = NSEvent.mouseLocation, now = CACurrentMediaTime()
        if p != last { last = p; lastMove = now }
        var l = ToolLayers.Look()
        let s = state.settings, intro = min((now - lightStart) / 0.25, 1)
        l.halo = state.highlight && !isCursorHidden && !isQuiet()
        if state.spotlight {
            l.light = s.spotlightSize * (1 + 0.6 * pow(1 - intro, 3))
            l.darkness = s.spotlightDarkness * intro
            l.softness = s.spotlightSoftness
        }
        if let start = findStart {
            if let m = FindMoment.at(now - start) {
                l.light = min(l.light ?? .infinity, m.diameter)
                l.darkness = max(l.darkness, m.dark)
                l.softness = max(l.softness, 0.1)
                l.ring = m.diameter
                l.ringAlpha = m.ring
            } else { findStart = nil }
        }
        look = l
        let all = overlays.reduce(CGRect.null) { $0.union($1.screen.frame) }, reach = hypot(all.width, all.height) + 100
        for o in overlays { o.layers.draw(l, s, at: CGPoint(x: p.x - o.screen.frame.minX, y: p.y - o.screen.frame.minY), reach: reach) }
        if findStart == nil, !state.isOn { return close() }
        let busy = findStart != nil || (state.spotlight && intro < 1) || now - lastMove < 0.15
        let active = overlays.first { NSMouseInRect(p, $0.screen.frame, false) } ?? overlays.first
        for o in overlays { let on = busy && o === active; if o.isRunning != on { o.isRunning = on } }
    }
}

/// Tells when the mouse has not been used for a while, and when it is used again.
/// Only listens to the mouse while it lies still, so moving costs nothing.
@MainActor
class IdleWatch {
    private(set) var isIdle = false
    var onChange: (Bool) -> Void = { _ in }
    private(set) var delay: Double?
    private var timer: Timer?
    private var monitors: [Any] = []
    /// Seconds since the mouse was used. Replaceable for tests.
    var idle: () -> Double = {
        [CGEventType.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseUp, .scrollWheel]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }

    /// What a subclass does at that moment; false to try again later.
    func begin() -> Bool { true }
    func end() {}

    func update(after seconds: Double?) {
        guard seconds != delay else { return }
        delay = seconds
        wake()
    }

    /// Acts as if the mouse was used just now.
    func wake() {
        timer?.invalidate()
        timer = nil
        if isIdle {
            isIdle = false
            monitors.forEach { NSEvent.removeMonitor($0) }
            monitors = []
            end()
            onChange(false)
        }
        if let delay { wait(delay) }
    }

    private func wait(_ s: Double) {
        timer?.invalidate()
        let t = Timer(timeInterval: max(s, 0.2), repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        t.tolerance = min(s * 0.1, 0.5)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func check() {
        guard let delay else { return }
        let since = idle()
        if isIdle { return since < 1.1 ? wake() : wait(1) }
        guard since >= delay - 0.05, NSEvent.pressedMouseButtons == 0 else { return wait(delay - since) }
        guard begin() else { return wait(delay) }
        isIdle = true
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .rightMouseDragged, .scrollWheel]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in MainActor.assumeIsolated { self?.wake() } }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.wake() }; return e }) { monitors.append(m) }
        onChange(true)
        // A menu or a drag can keep the event to itself, so look once a second as well.
        wait(1)
    }
}

/// Hides the cursor when the mouse is not used. macOS shows it again by itself if Curviko would stop.
@MainActor
final class IdleHider: IdleWatch {
    var isHidden: Bool { isIdle }
    func show() { wake() }
    override func begin() -> Bool { CGDisplayHideCursor(CGMainDisplayID()) == .success }
    override func end() { CGDisplayShowCursor(CGMainDisplayID()) }
}

/// Tells when the Mac switches between battery and power adapter.
@MainActor
enum PowerSource {
    static var isBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return type as String == kIOPMBatteryPowerKey
    }
    private static var change: () -> Void = {}

    static func watch(_ body: @escaping () -> Void) {
        change = body
        guard let source = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { PowerSource.change() } }, nil)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
}

/// A short message in the middle of the screen, so a shortcut always gives an answer.
@MainActor
enum Notice {
    private static var window: NSWindow?
    private static var timer: Timer?

    static func show(_ text: String, _ symbol: String) {
        timer?.invalidate()
        let view = NSHostingView(rootView: Label(text, systemImage: symbol).font(.title3.weight(.medium)).padding(.horizontal, 20).padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule()).fixedSize())
        let size = view.fittingSize, p = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        let frame = CGRect(x: area.midX - size.width / 2, y: area.minY + 90, width: size.width, height: size.height)
        // One window, used again while it is showing: pressing a shortcut many times made a new window every time.
        let w = window ?? {
            let w = PassWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.disableCursorRects()
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.level = .statusBar
            w.animationBehavior = .none
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            return w
        }()
        w.contentView = view
        w.setFrame(frame, display: false)
        w.orderFrontRegardless()
        window = w
        let t = Timer(timeInterval: 1.3, repeats: false) { _ in
            MainActor.assumeIsolated {
                window?.orderOut(nil)
                window?.close()
                window = nil
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
