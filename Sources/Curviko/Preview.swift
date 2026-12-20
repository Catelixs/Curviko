import SwiftUI

/// Runs the real effect model along a figure eight, so a preview shows exactly what the mouse will do.
private final class PreviewDriver {
    private var model = EffectModel()
    private var last = -1.0
    private(set) var clicked = -1.0
    private static let period = 1.9

    /// Without a trail or blur there is no movement to show, and a click is clearer in one place.
    private var moves = true
    /// An emoji floats up from the click and needs room above the cursor.
    private var isLow = false

    private func point(_ t: Double, _ size: CGSize, _ cursor: CGSize) -> CGPoint {
        if !moves { return CGPoint(x: size.width * 0.5 - cursor.width * 0.2, y: size.height * (isLow ? 0.25 : 0.5) + cursor.height * 0.3) }
        let a = 2 * Double.pi * t / Self.period
        return CGPoint(x: size.width * (0.5 + 0.34 * sin(a)) - cursor.width * 0.25, y: size.height * (0.5 + 0.27 * sin(2 * a)) + cursor.height * 0.3)
    }

    func frame(_ t: Double, size: CGSize, settings: EffectSettings, cursor: CGSize) -> (EffectScene, CGPoint) {
        let moved = settings.trail != .none || settings.blur != .off
        isLow = settings.click == .emoji
        if moved != moves { moves = moved; last = -1 }
        if t < last || t - last > 0.1 || last < 0 {
            model = EffectModel()
            model.needsSpeed = false
            model.shutterScale = 2.5
            model.settings = settings
            for i in 0..<120 {
                // A picture of only a click effect needs a click to show.
                if i == 100, !moves { model.click(at: point(t, size, cursor), time: t - 20.0 / 120) }
                model.move(to: point(t - Double(120 - i) / 120, size, cursor), time: t - Double(120 - i) / 120)
            }
        } else if (t / Self.period * 1.5).rounded(.down) > (last / Self.period * 1.5).rounded(.down) {
            model.click(at: point(t, size, cursor), time: t)
            clicked = t
        }
        last = t
        model.settings = settings
        let p = point(t, size, cursor)
        model.move(to: p, time: t)
        return (model.scene(time: t, cursorSize: max(cursor.width, cursor.height)), p)
    }
}

/// A moving cursor with its effects. Still until `animates`.
///
/// Uses layers, not a SwiftUI `Canvas`: animating that makes SwiftUI update the whole window for every frame.
struct EffectPreview: NSViewRepresentable {
    var effects: EffectSettings
    var face: CursorFace?
    var animates: Bool
    var pressed: CursorFace?

    func makeNSView(context: Context) -> PreviewView { PreviewView() }
    func updateNSView(_ view: PreviewView, context: Context) { view.show(effects, face, pressed: pressed, animates: animates) }
}

final class PreviewView: NSView {
    private let driver = PreviewDriver()
    private let layers = SceneLayers(scale: 2)
    private let cursor = CALayer()
    private var effects = EffectSettings()
    private var face: CursorFace?, pressed: CursorFace?
    private var showsPressed = false
    private var link: CADisplayLink?
    private var wantsRunning = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(layers.root)
        layer?.addSublayer(cursor)
        setAccessibilityHidden(true)
    }
    required init?(coder: NSCoder) { nil }

    // Clicks belong to the card behind the preview.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ effects: EffectSettings, _ face: CursorFace?, pressed: CursorFace? = nil, animates: Bool) {
        self.effects = effects
        self.effects.enabled = true
        self.face = face
        self.pressed = pressed
        showsPressed = false
        if let face { cursor.show(face) }
        wantsRunning = animates && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        setRunning(wantsRunning)
    }

    override func layout() {
        super.layout()
        // Also while running, so there is a picture before the first tick.
        draw(at: link == nil ? Self.stillTime : CACurrentMediaTime())
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // SwiftUI sets the values before the view has a window, so start here too.
        setRunning(wantsRunning && window != nil)
    }

    private static let stillTime = 0.26

    private func setRunning(_ run: Bool) {
        if run, link == nil, window != nil {
            // The system suspends this link while the view is not visible.
            link = displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        } else if !run {
            link?.invalidate()
            link = nil
            draw(at: Self.stillTime)
        }
    }

    @objc private func tick() { draw(at: CACurrentMediaTime()) }

    private func draw(at t: Double) {
        guard let face, bounds.width > 0 else { return }
        let (scene, tip) = driver.frame(t, size: bounds.size, settings: effects, cursor: face.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layers.frame = bounds
        layers.draw(scene, cursor: face, settings: effects, origin: .zero)
        cursor.anchorPoint = CGPoint(x: face.hotspot.x / face.size.width, y: 1 - face.hotspot.y / face.size.height)
        cursor.bounds = CGRect(origin: .zero, size: face.size)
        cursor.position = tip
        if let pressed {
            let now = driver.clicked > 0 && t - driver.clicked < 0.45
            if now != showsPressed { showsPressed = now; cursor.show(now ? pressed : face) }
        }
        CATransaction.commit()
    }
}

extension CALayer {
    /// Shows a face. The window server plays the frames, so this costs the app nothing.
    func show(_ face: CursorFace) {
        contents = face.image
        removeAnimation(forKey: "frames")
        guard face.frames.count > 1, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let a = CAKeyframeAnimation(keyPath: "contents")
        a.values = face.frames
        a.calculationMode = .discrete
        a.duration = face.frameDuration * Double(face.frames.count)
        a.repeatCount = face.playsOnce ? 1 : .infinity
        a.isRemovedOnCompletion = face.playsOnce
        add(a, forKey: "frames")
    }
}

private struct AnimatedFace: NSViewRepresentable {
    let face: CursorFace
    final class LayerView: NSView { override func hitTest(_ point: NSPoint) -> NSView? { nil } }

    func makeNSView(context: Context) -> LayerView {
        let v = LayerView()
        v.wantsLayer = true
        v.layer?.contentsGravity = .resizeAspect
        return v
    }
    func updateNSView(_ v: LayerView, context: Context) { v.layer?.show(face) }
}

struct FaceView: View {
    let face: CursorFace?
    var side: Double
    var body: some View {
        if let face, face.frames.count > 1 {
            AnimatedFace(face: face).frame(width: side, height: side)
        } else if let face {
            Image(decorative: face.image, scale: 1).resizable().interpolation(.high)
                .aspectRatio(face.size.width / max(face.size.height, 1), contentMode: .fit).frame(width: side, height: side)
        } else {
            Image(systemName: "questionmark.square.dashed").frame(width: side, height: side)
        }
    }
}
