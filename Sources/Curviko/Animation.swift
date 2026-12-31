import AppKit
import SwiftUI

/// How a picture plays, or which movement a still picture gets.
struct Playback: Codable, Hashable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case loop, once, bounce, reverse
        var id: String { rawValue }
        var title: String {
            switch self {
            case .loop: return L("Steeds opnieuw")
            case .once: return L("Eén keer")
            case .bounce: return L("Heen en terug")
            case .reverse: return L("Achterstevoren")
            }
        }
    }
    enum Motion: String, Codable, CaseIterable, Identifiable {
        case pulse, wiggle, float, spin
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pulse: return L("Pulseren")
            case .wiggle: return L("Wiebelen")
            case .float: return L("Zweven")
            case .spin: return L("Draaien")
            }
        }
    }
    var speed = 1.0
    var mode = Mode.loop
    var motion: Motion?
}

/// The frames in the order they are shown.
struct Timeline: Equatable {
    var order: [Int], frameDuration: Double
    /// The frame that stays when the animation plays once.
    var still = 0
    var count: Int { order.count }

    init(count: Int, frameDuration: Double, play: Playback?, isMotion: Bool = false) {
        let play = play ?? Playback()
        order = Array(0..<count)
        self.frameDuration = frameDuration / min(max(play.speed, 0.1), 10)
        if !isMotion, play.mode == .reverse { order.reverse() }
        if !isMotion, play.mode == .bounce, count > 2 { order += (1..<count - 1).reversed() }
        // macOS takes 24 frames, and more than 60 a second cannot be seen. Files store whole milliseconds, so 16.
        let total = self.frameDuration * Double(order.count), most = min(ImageFiles.maxFrames, max(2, Int((total / 0.016).rounded())))
        if order.count > most {
            order = (0..<most).map { order[Int((Double($0) + 0.5) * Double(order.count) / Double(most))] }
            self.frameDuration = total / Double(most)
        }
        still = play.mode == .once && !isMotion ? order.count - 1 : 0
    }
}

extension CursorRenderer {
    private static let motionFrames = 24, motionLength = 1.2

    /// The frames the picture itself has, without any setting.
    static func ownFrames(_ source: CursorSource) -> (count: Int, frameDuration: Double)? {
        if case .frames(let f) = source { return f.frames.count > 1 ? (f.frames.count, 1 / f.perSecond) : nil }
        if case .shape(let s) = source { return s.pattern.map { (ShapePattern.frames, $0.frameDuration) } }
        guard let file = source.file, let a = ImageFiles.animation(file) else { return nil }
        return (a.frames.count, a.frameDuration)
    }

    /// The frames of an animated design. Nil for a still one.
    static func animation(of design: CursorDesign) -> Timeline? {
        if let own = ownFrames(design.source) { return Timeline(count: own.count, frameDuration: own.frameDuration, play: design.play) }
        guard design.play?.motion != nil else { return nil }
        return Timeline(count: motionFrames, frameDuration: motionLength / Double(motionFrames), play: design.play, isMotion: true)
    }

    /// Moves the drawing for one frame. `pivot` stays in place, and nothing leaves the square.
    static func pose(_ motion: Playback.Motion, frame: Int, pivot: CGPoint, center: CGPoint, isFree: Bool, side: Double, _ ctx: CGContext) {
        let f = Double(frame) / Double(motionFrames) * 2 * .pi, soft = (1 - cos(f)) / 2
        let p = motion == .spin || isFree ? center : pivot
        ctx.translateBy(x: p.x, y: p.y)
        switch motion {
        case .pulse: let k = 1 - 0.18 * soft; ctx.scaleBy(x: k, y: k)
        case .spin: ctx.scaleBy(x: 0.8, y: 0.8); ctx.rotate(by: -f)
        // A pointer hangs from its tip, so it can only swing inward.
        case .wiggle: if isFree { ctx.scaleBy(x: 0.88, y: 0.88); ctx.rotate(by: 0.22 * sin(f)) } else { ctx.rotate(by: 0.24 * soft) }
        case .float: if isFree { ctx.scaleBy(x: 0.9, y: 0.9); ctx.translateBy(x: 0, y: 0.045 * side * sin(f)) } else { ctx.scaleBy(x: 0.94, y: 0.94); ctx.translateBy(x: 0, y: -0.06 * side * soft) }
        }
        ctx.translateBy(x: -p.x, y: -p.y)
    }
}

/// Windows cursors with animation: a RIFF file with a small icon file for every frame.
enum AniFile {
    struct Content { var icons: [Data], order: [Int], delays: [Double] }

    static func read(_ data: Data) -> Content? {
        let d = [UInt8](data)
        func word(_ i: Int) -> Int { i + 4 <= d.count ? Int(d[i]) | Int(d[i + 1]) << 8 | Int(d[i + 2]) << 16 | Int(d[i + 3]) << 24 : 0 }
        func name(_ i: Int) -> String { i + 4 <= d.count ? String(decoding: d[i..<i + 4], as: UTF8.self) : "" }
        guard d.count > 12, name(0) == "RIFF", name(8) == "ACON" else { return nil }
        var icons: [Data] = [], order: [Int] = [], rates: [Int] = [], steps = 0, rate = 6
        func walk(_ from: Int, _ to: Int) {
            var i = from
            while i + 8 <= to {
                let size = word(i + 4), start = i + 8
                guard size >= 0, size <= to - start else { return }
                switch name(i) {
                case "anih" where size >= 36: steps = word(start + 8); rate = word(start + 28)
                case "rate": rates = (0..<min(size / 4, 2000)).map { word(start + $0 * 4) }
                case "seq ": order = (0..<min(size / 4, 2000)).map { word(start + $0 * 4) }
                case "LIST" where size >= 4 && name(start) == "fram": walk(start + 4, start + size)
                case "icon" where icons.count < 2000: icons.append(Data(d[start..<start + size]))
                default: break
                }
                i = start + size + size % 2
            }
        }
        walk(12, d.count)
        if order.isEmpty { order = Array(0..<min(steps > 0 ? steps : icons.count, icons.count)) }
        order = order.filter(icons.indices.contains)
        guard !order.isEmpty else { return nil }
        // Times are in sixtieths of a second.
        let delays = order.indices.map { Double(min(max(rates.indices.contains($0) ? rates[$0] : rate, 1), 600)) / 60 }
        return Content(icons: icons, order: order, delays: delays)
    }
}

/// Speed, repeating and movement of one picture.
struct PlayControls: View {
    let source: CursorSource
    /// Where the user clicks matters for the normal picture, so a pointer does not spin there.
    var canSpin = true
    @Binding var play: Playback

    var body: some View {
        let moves = CursorRenderer.ownFrames(source) != nil
        VStack(alignment: .leading, spacing: 10) {
            if !moves {
                HStack {
                    Text(L("Beweging"))
                    Spacer()
                    Picker(L("Beweging"), selection: $play.motion) {
                        Text(L("Geen")).tag(Playback.Motion?.none)
                        ForEach(Playback.Motion.allCases.filter { canSpin || $0 != .spin || play.motion == .spin }) { Text($0.title).tag(Playback.Motion?.some($0)) }
                    }.explained(L("Hoe je cursor beweegt."))
                    .labelsHidden().fixedSize()
                }
            }
            if moves || play.motion != nil {
                HStack {
                    Text(L("Afspelen"))
                    Spacer()
                    Picker(L("Afspelen"), selection: $play.mode) {
                        ForEach(moves ? Playback.Mode.allCases : [.loop, .once]) { Text($0.title).tag($0) }
                    }.explained(L("Wanneer de beweging speelt."))
                    .labelsHidden().fixedSize()
                }
                // Pixel art has its own speed.
                if !isPixelFilm {
                    HStack {
                        Text(L("Snelheid"))
                        Spacer(minLength: 12)
                        Text(play.speed.formatted(.number.precision(.fractionLength(0...2))) + "×").foregroundStyle(Color.quiet).monospacedDigit()
                        // Equal steps for slower and faster.
                        Slider(value: Binding(get: { log2(play.speed) }, set: { play.speed = (pow(2, $0) * 20).rounded() / 20 }), in: -2...2) { Text(L("Snelheid")) }.labelsHidden().frame(width: 120).explained(L("Hoe snel de beweging speelt."))
                    }
                }
            }
        }
    }

    private var isPixelFilm: Bool { if case .frames = source { return true } else { return false } }
}
