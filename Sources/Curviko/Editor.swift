import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Pictures and Windows cursors.
    static let pictures: [UTType] = [.image, .svg, .pdf] + ["cur", "ani"].compactMap { UTType(filenameExtension: $0) }
}

private struct DesignImage: View {
    let design: CursorDesign
    var side: Double
    private var sized: CursorDesign {
        var d = design
        d.size = min(side, 192)
        return d
    }
    var body: some View {
        if CursorRenderer.animation(of: design) != nil {
            // Sharp at the size it is shown, within reason: there are up to 24 pictures.
            FaceView(face: CursorFace(sized, keep: false), side: side)
        } else if let image = CursorRenderer.image(for: design, pixels: Int(side * 2)) {
            Image(decorative: image, scale: 2).frame(width: side, height: side)
        }
    }
}

struct EditorView: View {
    @ViewState var design: CursorDesign
    enum Part: CaseIterable { case normal, pressed, idle }
    /// Which picture is being edited.
    @ViewState var part = Part.normal
    let save: (CursorDesign) -> Void
    let cancel: () -> Void

    @ViewState private var choosingEmoji = false
    @ViewState private var choosingShape = false

    @ViewState private var pen = PixelPen()
    private let side = 384.0

    /// A drawing clicks with its outermost point until the user picks another one.
    @ViewState private var ownHotspot = false
    @ViewState private var importing = false

    /// The extra picture on screen: the one for clicking or the one for lying still.
    private var extra: CursorDesign.Pressed? {
        get { part == .pressed ? design.pressed : part == .idle ? design.idle : nil }
        nonmutating set { if part == .pressed { design.pressed = newValue } else if part == .idle { design.idle = newValue } }
    }
    private var source: CursorSource {
        get { extra?.source ?? design.source }
        nonmutating set { if part == .normal { design.source = newValue } else { extra?.source = newValue } }
    }
    private var hotspot: CGPoint {
        get { extra?.hotspot ?? design.hotspot }
        nonmutating set { if part == .normal { design.hotspot = newValue } else { extra?.hotspot = newValue } }
    }
    private var play: Playback {
        get { (part == .normal ? design.play : extra?.play) ?? Playback() }
        nonmutating set { let p = newValue == Playback() ? nil : newValue; if part == .normal { design.play = p } else { extra?.play = p } }
    }
    private var shown: CursorDesign { (part == .pressed ? design.whenPressed : part == .idle ? design.whenIdle : nil) ?? design }
    private var isEmpty: Bool { part != .normal && extra == nil }

    private var film: Binding<PixelFrames>? {
        guard let now = PixelFrames(source) else { return nil }
        return Binding(get: { PixelFrames(source) ?? now }, set: { source = $0.source })
    }
    private var isPixels: Bool { film != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(spacing: 12) {
                Picker(L("Klik"), selection: $part) {
                    Text(L("Als je beweegt")).tag(Part.normal)
                    Text(L("Als je klikt")).tag(Part.pressed)
                    Text(L("Als je stilstaat")).tag(Part.idle)
                }.explained(L("Kies welk beeld van je cursor je hier bewerkt."))
                .pickerStyle(.segmented).labelsHidden().frame(width: 384)
                if let film {
                    PixelBoard(pen: $pen, film: film, hotspot: Binding(get: { hotspot }, set: { hotspot = $0; ownHotspot = true }), changed: followTip)
                        .opacity(isEmpty ? 0.35 : 1).disabled(isEmpty)
                } else {
                    canvas.opacity(isEmpty ? 0.35 : 1).allowsHitTesting(!isEmpty)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                TextField(L("Naam"), text: $design.name).textFieldStyle(.roundedBorder)
                if isEmpty {
                    choosePressed
                } else {
                    if let film { PixelControls(pen: $pen, film: film, changed: followTip) }
                    if case .shape(let style) = source { shapeControls(style) }
                    if case .sticker(let sticker) = source { stickerControls(sticker) }
                    if !hasFixedHotspot {
                        row(L("Klikpunt")) {
                            Button(L("Punt")) { ownHotspot = false; followTip() }.explained(L("Je klikt met de punt van je cursor."))
                            Button(L("Midden")) { ownHotspot = true; hotspot = CGPoint(x: 0.5, y: 0.5) }.explained(L("Je klikt met het midden van je cursor."))
                        }
                        .controlSize(.small)
                    }
                    PlayControls(source: source, canSpin: part != .normal || !hasTip, play: Binding(get: { play }, set: { play = $0 }))
                    if part == .idle {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("Na") + " \(Int(design.idleAfter ?? CursorDesign.idleDelay)) " + L("seconden"))
                            Slider(value: Binding(get: { design.idleAfter ?? CursorDesign.idleDelay }, set: { design.idleAfter = $0.rounded() }), in: 1...30) { Text(L("Na")) }.labelsHidden().explained(L("Na hoeveel seconden stilstand dit beeld verschijnt."))
                        }
                    }
                    if part != .normal { Button(part == .idle ? L("Verwijder stilstandbeeld") : L("Verwijder klikbeeld")) { extra = nil }.buttonStyle(.link).explained(L("Haalt dit extra beeld weg.")) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Grootte") + ": \(Int(design.size)) pt")
                    Slider(value: Binding(get: { design.size }, set: { design.size = $0.rounded() }), in: 16...128).explained(L("Hoe groot je cursor is."))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Voorbeeld op ware grootte")).font(.callout).foregroundStyle(Color.quiet)
                    HStack(spacing: 0) {
                        DesignImage(design: shown, side: design.size).frame(width: 125, height: isPixels ? 90 : 128).clipped().background(.white)
                        DesignImage(design: shown, side: design.size).frame(width: 125, height: isPixels ? 90 : 128).clipped().background(Color(white: 0.12))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                }
                if !isEmpty, !isPixels { Text(hint).font(.callout).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 0)
                HStack {
                    Menu(L("Exporteer")) { ExportItems(design: design, part: part == .normal ? nil : shown, frame: pen.index) }.fixedSize().explained(L("Bewaar je cursor als plaatje op je Mac."))
                    Spacer()
                    Button(L("Annuleer"), role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                    Button(L("Bewaar")) {
                        if design.name.trimmingCharacters(in: .whitespaces).isEmpty { design.name = L("Naamloos") }
                        // An empty drawing would make the cursor invisible.
                        if let p = design.pressed, PixelFrames(p.source)?.frames.allSatisfy(\.isEmpty) == true { design.pressed = nil }
                        if let p = design.idle, PixelFrames(p.source)?.frames.allSatisfy(\.isEmpty) == true { design.idle = nil }
                        save(design)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(PixelFrames(design.source)?.frames.allSatisfy(\.isEmpty) == true)
                }
            }
            .frame(width: 250)
        }
        .padding(20)
        .frame(minHeight: isPixels ? 600 : 510)
        .fixedSize()
        .fileImporter(isPresented: $importing, allowedContentTypes: UTType.pictures) { result in
            guard case .success(let url) = result, let new = ImageFiles.importDesign(from: url) else { return }
            // Keep the arrow and crop that are already chosen.
            if case .sticker(var s) = source, case .sticker(let n) = new.source, !isEmpty { s.picture = n.picture; source = .sticker(s) } else { setExtra(new) }
        }
        .onChange(of: part) { pen = PixelPen() }
        .onAppear { ownHotspot = !(isPixels && isBlank) && CursorRenderer.tip(of: design) != design.hotspot }
    }

    private var isBlank: Bool { CursorRenderer.tip(of: shown) == nil }
    private func followTip() { if !ownHotspot, let tip = CursorRenderer.tip(of: shown) { hotspot = tip } }

    private func setExtra(_ new: CursorDesign) {
        var source = new.source, hotspot = new.hotspot
        // The same small arrow in the same place, so the point does not jump when you click.
        if case .sticker(var s) = source {
            if case .sticker(let normal) = design.source { s.hasPointer = normal.hasPointer; s.pointer = normal.pointer; s.crop = normal.crop }
            source = .sticker(s)
            hotspot = s.hotspot
        }
        extra = .init(source: source, hotspot: hotspot)
        ownHotspot = true
    }

    private var choosePressed: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(part == .idle ? L("Nu verandert je cursor niet als de muis stilstaat. Kies wat je dan wilt zien:") : L("Nu verandert je cursor niet als je klikt. Kies wat je dan wilt zien:")).fixedSize(horizontal: false, vertical: true)
            Group {
                Button { choosingEmoji = true } label: { Label(L("Emoji…"), systemImage: "face.smiling").frame(maxWidth: .infinity) }.explained(L("Gebruik een emoji voor dit beeld."))
                    .popover(isPresented: $choosingEmoji, arrowEdge: .trailing) {
                        EmojiPicker { setExtra(.sticker("", .emoji($0))); choosingEmoji = false }.padding(14).frame(width: 400, height: 420)
                    }
                Button { importing = true } label: { Label(L("Foto of GIF…"), systemImage: "photo").frame(maxWidth: .infinity) }.explained(L("Gebruik een foto of GIF van je Mac."))
                Button { setExtra(CursorDesign(name: "", source: .pixels(PixelArt()), hotspot: design.hotspot)) } label: {
                    Label(L("Zelf tekenen"), systemImage: "squareshape.split.3x3").frame(maxWidth: .infinity)
                }.explained(L("Teken dit beeld zelf."))
                Button {
                    // At rest the same picture needs a movement, or nothing would change.
                    let moves = CursorRenderer.ownFrames(design.source) != nil
                    extra = .init(source: design.source, hotspot: design.hotspot, play: part == .idle && !moves ? Playback(motion: .wiggle) : design.play)
                } label: {
                    Label(L("Begin met hetzelfde beeld"), systemImage: "doc.on.doc").frame(maxWidth: .infinity)
                }.explained(L("Gebruik hetzelfde plaatje, met een beweging erbij."))
            }
            .controlSize(.large)
        }
    }

    /// A picture with a tip would no longer point at the place where you click when it spins.
    private var hasTip: Bool { !hasFixedHotspot && hypot(hotspot.x - 0.5, hotspot.y - 0.5) > 0.1 }
    private var hasFixedHotspot: Bool { if case .sticker(let s) = source { return s.hasPointer } else { return false } }

    private var hint: String {
        if hasFixedHotspot { return L("Je klikt met de punt van het pijltje (rood kruisje).") }
        return L("Klik in het grote voorbeeld om het klikpunt (rood kruisje) te kiezen.")
    }

    private func row<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        HStack { Text(title); Spacer(); content().labelsHidden() }
    }

    private func stickerControls(_ sticker: Sticker) -> some View {
        func set(_ change: (inout Sticker) -> Void) {
            var s = sticker
            change(&s)
            if s.hasPointer != sticker.hasPointer { hotspot = s.hotspot }
            source = .sticker(s)
        }
        return VStack(alignment: .leading, spacing: 10) {
            if case .emoji(let e) = sticker.picture {
                row(L("Emoji")) {
                    Button(e + "  " + L("Kies andere…")) { choosingEmoji = true }.explained(L("Kies een andere emoji."))
                        .popover(isPresented: $choosingEmoji, arrowEdge: .trailing) {
                            EmojiPicker { new in
                                if design.name == EmojiCatalog.name(of: e) { design.name = EmojiCatalog.name(of: new) }
                                set { $0.picture = .emoji(new) }
                                choosingEmoji = false
                            }
                            .padding(14).frame(width: 400, height: 420)
                        }
                }
            } else {
                Button(L("Andere foto of GIF…")) { importing = true }.explained(L("Kies een andere foto of GIF."))
                Picker(L("Uitsnede"), selection: Binding(get: { sticker.crop }, set: { c in set { $0.crop = c } })) { ForEach(Sticker.Crop.allCases) { Text($0.title).tag($0) } }.explained(L("Hoe je foto in de cursor past."))
                    .pickerStyle(.segmented).labelsHidden()
                if case .file(let file) = sticker.picture {
                    ForEach(ImageFiles.advice(file), id: \.self) { Text($0).font(.callout).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
                }
            }
            row(L("Pijltje")) { Toggle(L("Pijltje"), isOn: Binding(get: { sticker.hasPointer }, set: { on in set { $0.hasPointer = on } })).toggleStyle(.switch).controlSize(.small) }.explained(L("Zet een klein pijltje bij je plaatje, zodat je ziet waar je klikt."))
            if sticker.hasPointer {
                row(L("Kleur en rand")) {
                    ColorPicker(L("Kleur"), selection: Binding(get: { sticker.pointer.fill.color }, set: { c in set { $0.pointer.fill = RGBA(c); $0.pointer.fill2 = RGBA(c) } })).explained(L("De kleur van het pijltje."))
                    ColorPicker(L("Rand"), selection: Binding(get: { sticker.pointer.outline.color }, set: { c in set { $0.pointer.outline = RGBA(c) } })).explained(L("De rand van het pijltje."))
                }
            }
        }
    }

    private var canvas: some View {
        let hot = CGPoint(x: hotspot.x * side, y: hotspot.y * side)
        return ZStack {
            Canvas { ctx, size in
                let n = 32, cell = size.width / Double(n)
                for y in 0..<n {
                    for x in 0..<n where (x + y) % 2 == 0 {
                        ctx.fill(Path(CGRect(x: Double(x) * cell, y: Double(y) * cell, width: cell, height: cell)), with: .color(.gray.opacity(0.18)))
                    }
                }
            }
            DesignImage(design: shown, side: side)
            Path { p in
                p.move(to: CGPoint(x: hot.x - 9, y: hot.y)); p.addLine(to: CGPoint(x: hot.x + 9, y: hot.y))
                p.move(to: CGPoint(x: hot.x, y: hot.y - 9)); p.addLine(to: CGPoint(x: hot.x, y: hot.y + 9))
            }
            .stroke(.red, lineWidth: 2)
        }
        .frame(width: side, height: side)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { touch($0.location) })
        .accessibilityLabel(L("Tekenvlak"))
    }

    private func touch(_ p: CGPoint) {
        guard !hasFixedHotspot else { return }
        ownHotspot = true
        hotspot = CGPoint(x: min(max(p.x / side, 0), 1), y: min(max(p.y / side, 0), 1))
    }

    private func shapeControls(_ style: ShapeStyle) -> some View {
        func set(_ change: (inout ShapeStyle) -> Void) {
            var s = style
            change(&s)
            source = .shape(s)
        }
        func color(_ key: WritableKeyPath<ShapeStyle, RGBA>) -> Binding<Color> {
            Binding(get: { style[keyPath: key].color }, set: { c in set { $0[keyPath: key] = RGBA(c) } })
        }
        return VStack(alignment: .leading, spacing: 10) {
            row(L("Vorm")) {
                Button { choosingShape = true } label: { Text(style.kind.title + "…") }.explained(L("Kies een andere vorm."))
                    .accessibilityLabel(L("Vorm") + ": " + style.kind.title)
                    .popover(isPresented: $choosingShape, arrowEdge: .trailing) {
                        ShapePicker(style: style) { k in
                            set { $0.kind = k }
                            hotspot = k.hotspot
                            ownHotspot = true
                            choosingShape = false
                        }
                    }
            }
            row(L("Patroon")) {
                Picker(L("Patroon"), selection: Binding(get: { style.pattern }, set: { p in set { $0.pattern = p } })) {
                    Text(L("Geen")).tag(ShapePattern?.none)
                    ForEach(ShapePattern.allCases) { Text($0.title).tag(ShapePattern?.some($0)) }
                }.explained(L("Een patroon in je vorm."))
                .fixedSize()
            }
            if style.pattern != .rainbow {
                HStack(spacing: 8) {
                    Text(L("Kleuren"))
                    Spacer()
                    ColorPicker(L("Kleur 1"), selection: color(\.fill)).explained(L("De eerste kleur van je vorm."))
                    ColorPicker(L("Kleur 2"), selection: color(\.fill2)).explained(L("De tweede kleur van je vorm."))
                }
                .labelsHidden()
            }
            HStack {
                Text(L("Rand"))
                Spacer()
                ColorPicker(L("Rand"), selection: color(\.outline)).labelsHidden().explained(L("De kleur van de rand."))
            }
            HStack {
                Text(L("Gloed"))
                Spacer()
                Toggle(L("Gloed"), isOn: Binding(get: { style.glow }, set: { g in set { $0.glow = g } })).toggleStyle(.switch).controlSize(.small).labelsHidden().explained(L("Een zachte gloed rond je vorm."))
            }
        }
    }
}

/// Makes or changes a cursor. Without a design it starts with choosing an emoji.
struct MakerView: View {
    let store: Store
    let role: CursorRole
    @ViewState var design: CursorDesign?
    var part = EditorView.Part.normal
    let close: () -> Void

    var body: some View {
        if let design {
            EditorView(design: design, part: part) { new in
                store.finish(new, as: role)
                close()
            } cancel: {
                store.sweep()
                close()
            }
        } else {
            VStack(spacing: 12) {
                Text(L("Kies een emoji")).familyHeading(15)
                EmojiPicker { e in
                    var d = CursorDesign.sticker(EmojiCatalog.name(of: e), .emoji(e))
                    d.role = role
                    design = d
                }
                HStack { Spacer(); Button(L("Annuleer"), role: .cancel, action: close).keyboardShortcut(.cancelAction) }
            }
            .padding(20).frame(width: 560, height: 520)
        }
    }
}

/// All shapes at once, in the colors that are chosen now.
private struct ShapePicker: View {
    let style: ShapeStyle
    let choose: (ShapeKind) -> Void

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(52), spacing: 6), count: 6), spacing: 6) {
                ForEach(ShapeKind.allCases) { kind in
                    Button { choose(kind) } label: {
                        picture(kind).frame(width: 52, height: 52)
                            .background(RoundedRectangle(cornerRadius: 8).fill(kind == style.kind ? AnyShapeStyle(Color.accent.opacity(0.25)) : AnyShapeStyle(.clear)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).explained(kind.title).accessibilityLabel(kind.title).accessibilityAddTraits(kind == style.kind ? .isSelected : [])
                }
            }
            .padding(14)
        }
        .frame(width: 376, height: 380)
    }

    private func picture(_ kind: ShapeKind) -> some View {
        var s = style
        s.kind = kind
        s.pattern = nil
        return DesignImage(design: CursorDesign(name: "", source: .shape(s), hotspot: .zero), side: 38)
    }
}
