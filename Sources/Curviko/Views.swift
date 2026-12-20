import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable, Identifiable {
    case themes, customize, tools, automatic, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .themes: return L("Thema's")
        case .customize: return L("Aanpassen")
        case .tools: return L("Handig")
        case .automatic: return L("Automatisch")
        case .settings: return L("Instellingen")
        }
    }
}

/// The steps of L("Aanpassen"). Size and color are always in view, next to them.
enum Part: Int, CaseIterable, Identifiable {
    case cursor, effect, trail, click, buddy
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .cursor: return L("Cursor")
        case .effect: return L("Effect")
        case .trail: return L("Trail")
        case .click: return L("Klikken")
        case .buddy: return "Buddy"
        }
    }
    var next: Part? { Part(rawValue: rawValue + 1) }
    var previous: Part? { Part(rawValue: rawValue - 1) }
}

struct ContentView: View {
    @ObservedObject var store: Store
    @ViewState var page = Page.themes
    var part = Part.cursor

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Picker(L("Pagina"), selection: $page) { ForEach(Page.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 560)
                HStack {
                    Spacer()
                    Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward").font(.title3) }
                        .buttonStyle(.borderless).keyboardShortcut("z").disabled(!store.canUndo)
                        .help(L("Maak ongedaan (⌘Z)")).accessibilityLabel(L("Maak ongedaan"))
                }
            }
            .padding(.horizontal, 20).frame(height: 52)
            Divider()
            switch page {
            case .themes: ThemesView(store: store) { page = .customize }
            case .customize: CustomizeView(store: store, part: part)
            case .tools: ToolsView(store: store)
            case .automatic: AutomationView(store: store)
            case .settings: SettingsView(store: store)
            }
        }
        // A new language reaches every text this way.
        .id(store.prefs.language)
        .tint(Color.accent)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .alert("Curviko", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button(L("Oké")) {}
        } message: { Text(store.message ?? "") }
    }
}

struct Card: ViewModifier {
    var selected: Bool
    var hovering: Bool
    func body(content: Content) -> some View {
        content
            .background(.quaternary.opacity(hovering ? 0.7 : 0.45))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Color.accent : .primary.opacity(0.08), lineWidth: selected ? 2.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// Says why something is grey now, with a button that solves it.
struct BlockerRow: View {
    let blocker: Store.Blocker
    /// Forms bring their own box.
    var isCard = true

    var body: some View {
        let row = HStack(spacing: 12) {
            Label(blocker.text, systemImage: "info.circle").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !blocker.button.isEmpty { Button(blocker.button, action: blocker.solve) }
        }
        if isCard { row.padding(14).modifier(Card(selected: false, hovering: false)) } else { row }
    }
}

/// One line under a setting that does nothing now.
private struct Reason: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

// MARK: Themes

struct ThemesView: View {
    @ObservedObject var store: Store
    let customize: () -> Void
    @ViewState private var naming = false
    @ViewState private var renaming: Theme?
    @ViewState private var newName = ""

    var body: some View {
        let isSaved = store.themes.contains { store.isCurrent($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !isSaved || !store.state.themes.isEmpty {
                    group(L("Van jou")) {
                        if !isSaved {
                            ThemeCard(store: store, theme: store.current, selected: store.cursorsEnabled && store.effects.enabled, action: { naming = true }) {
                                Text(L("Bewaar…")).font(.callout).foregroundStyle(Color.accent)
                            }
                            .overlay(alignment: .topLeading) { adjust(L("Jouw mix"), customize) }
                        }
                        ForEach(store.state.themes) { card($0) }
                    }
                }
                ForEach(Catalog.groups, id: \.title) { g in group(L(g.title)) { ForEach(g.themes) { card($0) } } }
            }
            .padding(20)
        }
        .modifier(SaveTheme(store: store, isPresented: $naming))
        .alert(L("Naam veranderen"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L("Naam"), text: $newName)
            Button(L("Bewaar")) { if let renaming { store.rename(renaming, to: newName) } }
            Button(L("Annuleer"), role: .cancel) {}
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ cards: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16, content: cards)
        }
    }

    private func card(_ theme: Theme) -> some View {
        ThemeCard(store: store, theme: theme, selected: store.isCurrent(theme), action: { store.apply(theme) }) {
            HStack(spacing: 4) {
                ForEach([CursorRole.hand, .text]) { role in
                    FaceView(face: store.face(role, Store.tinted(store.design(theme.cursors[role.rawValue]), theme.tint)), side: 20)
                }
            }
        }
        .overlay(alignment: .topLeading) { adjust(store.title(theme)) { change(theme) } }
        .overlay(alignment: .topTrailing) { star(theme) }
        .contextMenu {
            Button(L("Aanpassen…")) { change(theme) }
            Button(store.automation.favorites.contains(theme.id) ? L("Ster weghalen") : L("Ster geven")) { store.toggleFavorite(theme) }
            Button(L("Dupliceren")) { store.duplicate(theme) }
            if store.state.themes.contains(theme) {
                Button(L("Naam veranderen…")) { newName = theme.name; renaming = theme }
                Divider()
                Button(L("Verwijderen"), role: .destructive) { store.delete(theme) }
            }
        }
    }

    /// Use the theme and open it, so every part of it can be changed or taken out.
    private func change(_ theme: Theme) {
        store.apply(theme)
        customize()
    }

    private func adjust(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "slider.horizontal.3").foregroundStyle(.secondary).padding(10).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(L("Aanpassen")).accessibilityLabel(name + ": " + L("Aanpassen"))
    }

    private func star(_ theme: Theme) -> some View {
        let on = store.automation.favorites.contains(theme.id)
        return Button { store.toggleFavorite(theme) } label: {
            Image(systemName: on ? "star.fill" : "star").foregroundStyle(on ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary)).padding(10).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L("Thema's met een ster gebruik je bij willekeurig wisselen en met de sneltoets voor het volgende thema."))
        .accessibilityLabel(store.title(theme) + ": " + (on ? L("Ster weghalen") : L("Ster geven")))
    }
}

private struct SaveTheme: ViewModifier {
    let store: Store
    @Binding var isPresented: Bool
    @ViewState private var name = ""
    func body(content: Content) -> some View {
        let own = store.ownBase
        content.alert(L("Thema bewaren"), isPresented: $isPresented) {
            TextField(L("Naam"), text: $name)
            if let own { Button(L("Bewaar in") + " ‘" + own.name + "’") { store.updateTheme(own) } }
            Button(own == nil ? L("Bewaar") : L("Bewaar als nieuw thema")) { store.saveTheme(named: name); name = "" }
            Button(L("Annuleer"), role: .cancel) {}
        } message: { Text(L("Je huidige cursors en effecten worden samen bewaard.")) }
    }
}

private struct ThemeCard<Accessory: View>: View {
    let store: Store
    let theme: Theme
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let accessory: Accessory
    @ViewState private var hovering = false

    var body: some View {
        let e = theme.effects, plain = theme.cursors.isEmpty && e.trail == .none
        Button(action: action) {
            VStack(spacing: 0) {
                EffectPreview(effects: e, face: store.face(.arrow, Store.tinted(store.design(theme.cursors[CursorRole.arrow.rawValue]), theme.tint)), animates: hovering)
                    .frame(height: 128)
                    .background(LinearGradient(colors: plain ? [.primary.opacity(0.03), .primary.opacity(0.07)]
                                                   : [e.trailStart.color.opacity(0.10), e.trailEnd.color.opacity(0.24)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack {
                    Text(store.title(theme)).font(.headline).lineLimit(1)
                    Spacer()
                    accessory
                }
                .padding(.horizontal, 14).frame(height: 44)
            }
            .modifier(Card(selected: selected, hovering: hovering))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Customize

struct CustomizeView: View {
    @ObservedObject var store: Store
    @ViewState var part = Part.cursor
    @ViewState private var naming = false

    var body: some View {
        HStack(spacing: 0) {
            side.frame(width: 264)
            Divider()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    ForEach(Part.allCases) { p in
                        step(p)
                        if p.next != nil { Rectangle().fill(.quaternary).frame(height: 2).frame(maxWidth: .infinity) }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                Group {
                    switch part {
                    case .cursor: CursorsView(store: store)
                    case .effect: EffectsPart(store: store) { BlurView(store: store) }
                    case .trail: EffectsPart(store: store) { TrailView(store: store) }
                    case .click: ClickView(store: store)
                    case .buddy: BuddyView(store: store)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                Divider()
                HStack {
                    if let p = part.previous { Button(L("Vorige")) { part = p } }
                    Spacer()
                    let isSaved = store.themes.contains { store.isCurrent($0) }
                    if let n = part.next {
                        if !isSaved { Button(L("Bewaar als thema")) { naming = true } }
                        Button { part = n } label: { Text(L("Volgende") + ": " + n.title) }.buttonStyle(.borderedProminent)
                    } else {
                        Button(L("Bewaar als thema")) { naming = true }.buttonStyle(.borderedProminent).disabled(isSaved).help(isSaved ? L("Dit thema is al bewaard.") : "")
                    }
                }
                .controlSize(.large).padding(.horizontal, 20).frame(height: 56)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .modifier(SaveTheme(store: store, isPresented: $naming))
    }

    /// What everybody wants to change first, with the result right above it.
    private var side: some View {
        let e = store.effects, hidden = !e.enabled
        var shown = e
        if hidden { shown.blur = .off; shown.trail = .none; shown.click = .none }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EffectPreview(effects: shown, face: store.previewFace, animates: true, pressed: store.pressedFace)
                    .frame(height: 168)
                    .background(LinearGradient(colors: [e.trailStart.color.opacity(0.10), e.trailEnd.color.opacity(0.24)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                pieces
                let sizeReason = store.sizeReason, colorReason = store.colorReason
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("Grootte")).font(.headline)
                        Spacer()
                        Text("\(Int((store.scale * 100).rounded()))%").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Slider(value: Binding(get: { store.scale }, set: { store.scale = ($0 * 20).rounded() / 20 }), in: 0.5...2.5) { Text(L("Grootte")) }
                        .labelsHidden().disabled(sizeReason != nil)
                    if let sizeReason { Reason(sizeReason) }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L("Kleur")).font(.headline)
                        Spacer()
                        if store.state.tint != nil { Button(L("Origineel")) { store.clearTint() }.buttonStyle(.link).help(L("Geef de cursor zijn eigen kleuren terug.")) }
                    }
                    Group {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 10) {
                            ForEach(Array(Tint.choices.enumerated()), id: \.offset) { i, t in swatch(t, i) }
                        }
                        HStack {
                            Text(L("Eigen kleuren")).font(.callout).foregroundStyle(.secondary)
                            Spacer()
                            ColorPicker(L("Kleur 1"), selection: own(\.first), supportsOpacity: false)
                            ColorPicker(L("Kleur 2"), selection: own(\.second), supportsOpacity: false)
                        }
                        .labelsHidden()
                    }
                    .disabled(colorReason != nil).opacity(colorReason == nil ? 1 : 0.4)
                    if let colorReason { Reason(colorReason) }
                }
                Button { store.surprise() } label: { Label(L("Verras me"), systemImage: "dice").frame(maxWidth: .infinity) }.controlSize(.large)
            }
            .padding(20)
        }
    }

    /// What the present look is made of. Click one to change it, or take it out.
    @ViewBuilder private var pieces: some View {
        let used = Store.Piece.allCases.filter(store.isUsed)
        VStack(alignment: .leading, spacing: 4) {
            Text(L("Wat erin zit")).font(.headline).padding(.bottom, 2)
            if used.isEmpty { Text(L("Nog niets: dit is de gewone macOS-cursor.")).font(.callout).foregroundStyle(.secondary) }
            ForEach(used) { p in
                let (symbol, text, target) = describe(p)
                HStack(spacing: 8) {
                    Button { part = target } label: {
                        HStack(spacing: 8) {
                            Image(systemName: symbol).foregroundStyle(Color.accent).frame(width: 20)
                            Text(text).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(L("Aanpassen"))
                    Button { store.remove(p) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                        .buttonStyle(.plain).help(L("Weghalen")).accessibilityLabel(text + ": " + L("Weghalen"))
                }
                .frame(height: 24)
            }
        }
    }

    private func describe(_ p: Store.Piece) -> (String, String, Part) {
        let e = store.effects
        switch p {
        case .cursor: return ("cursorarrow", L("Cursor") + ": " + (CursorRole.allCases.compactMap { store.design(for: $0) }.first.map(store.title) ?? ""), .cursor)
        case .blur: return ("wind", "Motion blur: " + e.blur.title, .effect)
        case .trail: return ("scribble.variable", L("Trail") + ": " + (e.trail == .emoji ? e.trailEmoji + " " : "") + e.trail.title, .trail)
        case .click: return ("cursorarrow.click", L("Klik") + ": " + (e.click == .emoji ? e.clickEmoji + " " : "") + e.click.title, .click)
        case .sound: return ("speaker.wave.2", L("Geluid") + ": " + (e.clickSound.contains(".") ? L("Eigen geluid") : e.clickSound), .click)
        }
    }

    private var tint: Tint { store.state.tint ?? Tint(first: store.effects.trailStart, second: store.effects.trailEnd) }
    private func own(_ key: WritableKeyPath<Tint, RGBA>) -> Binding<Color> {
        Binding(get: { tint[keyPath: key].color }, set: { var t = tint; t[keyPath: key] = RGBA($0); store.recolor(t) })
    }

    private func swatch(_ t: Tint, _ i: Int) -> some View {
        let on = store.state.tint == t
        return Button { store.recolor(t) } label: {
            Circle().fill(LinearGradient(colors: [t.first.color, t.second.color], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 30, height: 30)
                .padding(3)
                .overlay(Circle().strokeBorder(on ? Color.accent : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(L("Kleur") + " \(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func step(_ p: Part) -> some View {
        let on = part == p
        return Button { part = p } label: {
            HStack(spacing: 8) {
                Text("\(p.rawValue + 1)").font(.callout.bold()).monospacedDigit()
                    .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(on ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.quaternary)))
                Text(p.title).fontWeight(on ? .semibold : .regular).fixedSize()
            }
            .frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(L("Stap") + " \(p.rawValue + 1): " + p.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Cursors

struct CursorsView: View {
    @ObservedObject var store: Store
    @ViewState private var role = CursorRole.arrow
    @ViewState private var making: Making?
    @ViewState private var importing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Picker(L("Cursor voor"), selection: $role) { ForEach(CursorRole.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    Toggle(L("Overal mijn cursor"), isOn: Binding(get: { store.everywhere }, set: { store.everywhere = $0 }))
                        .toggleStyle(.switch).controlSize(.small)
                        .disabled(store.cursorBlocker != nil || store.design(for: .arrow) == nil)
                        .help(store.design(for: .arrow) == nil ? L("Kies eerst een eigen pijl.") : L("Gebruik je pijl ook waar macOS een andere cursor zou tonen, zoals bij links, tekst en vensterranden."))
                }
                if let b = store.cursorBlocker { BlockerRow(blocker: b) }
                HStack(spacing: 10) {
                    MakeButton(title: "Emoji", symbol: "face.smiling") { making = Making() }
                    MakeButton(title: L("Foto of GIF"), symbol: "photo") { importing = true }
                    MakeButton(title: L("Vorm"), symbol: "square.on.circle") {
                        making = Making(design: .shape(L("Mijn vorm"), role == .hand ? .hand : role == .text ? .beam : .arrow, 0x7C5CFF, 0x21D4FD, role: role))
                    }
                    MakeButton(title: "Pixel art", symbol: "squareshape.split.3x3") {
                        making = Making(design: CursorDesign(name: L("Mijn cursor"), source: .pixels(PixelArt()), hotspot: .zero, role: role))
                    }
                }
                Text(L("Elke maat foto of GIF werkt: Curviko maakt hem passend. Het mooist is vierkant, vanaf 256 × 256 pixels. Je kunt bestanden, ook Windows-cursors (.cur en .ani), hierheen slepen."))
                    .multilineTextAlignment(.center)
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                if store.state.cursorsEnabled, let d = store.design(for: role) { animation(d) }
                let all = store.designs(for: role), own = all.filter(store.isOwn), ready = all.filter { !store.isOwn($0) }
                list(nil) {
                    CursorCard(title: store.standIn(for: role) == nil ? "macOS" : L("Zelfde als pijl"), face: store.face(role, Store.tinted(store.standIn(for: role), store.state.tint)), selected: store.design(for: role) == nil, edit: nil) { store.assign(nil, to: role) }
                    ForEach(own) { card($0) }
                }
                list(L("Vormen")) { ForEach(ready.filter { Catalog.isLoose($0) && !$0.isPixels }) { card($0) } }
                if role == .arrow { list("Pixel art") { ForEach(ready.filter { Catalog.isLoose($0) && $0.isPixels }) { card($0) } } }
                list(L("Uit thema's")) { ForEach(ready.filter { !Catalog.isLoose($0) }) { card($0) } }
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls) }
        .fileImporter(isPresented: $importing, allowedContentTypes: UTType.pictures,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
        .sheet(item: $making) { m in MakerView(store: store, role: role, design: m.design, part: m.part) { making = nil } }
    }

    private func list<C: View>(_ title: String?, @ViewBuilder _ cards: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline).accessibilityAddTraits(.isHeader) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12)], spacing: 12, content: cards)
        }
    }

    private func card(_ d: CursorDesign) -> some View {
        CursorCard(title: store.title(d), face: (role == .arrow && store.design(for: role)?.id != d.id ? d : Store.tinted(d, store.state.tint)).flatMap { CursorFace($0) }, selected: store.design(for: role)?.id == d.id, edit: { edit(d) }) { store.choose(d, for: role) }
            .contextMenu {
                Button(L("Aanpassen…")) { edit(d) }
                Menu(L("Gebruik als")) { ForEach(CursorRole.allCases) { r in Button(r.title) { store.assign(d.id, to: r) } } }
                Menu(L("Exporteer")) { ExportItems(design: d) }
                if store.isOwn(d) {
                    Button(L("Dupliceren")) { store.duplicate(d) }
                    Divider()
                    Button(L("Verwijderen"), role: .destructive) { store.delete(d) }
                }
            }
    }

    /// Movement of the chosen cursor, and what it does when the mouse lies still.
    private func animation(_ d: CursorDesign) -> some View {
        let tinted = Store.tinted(d, store.state.tint) ?? d, isCentered = hypot(d.hotspot.x - 0.5, d.hotspot.y - 0.5) < 0.1
        var isSticker: Bool { if case .sticker = d.source { return true } else { return false } }
        return Panel(title: L("Animatie")) {
            PlayControls(source: d.source, canSpin: isSticker || isCentered, play: Binding(get: { d.play ?? Playback() }, set: { new in store.adjust(d, for: role) { $0.play = new == Playback() ? nil : new } }))
            Divider()
            HStack(spacing: 12) {
                if let f = tinted.whenIdle.flatMap({ CursorFace($0) }) { FaceView(face: f, side: 36) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Als je stilstaat"))
                    Text(d.idle == nil ? L("Laat iets anders zien als je de muis even niet beweegt.") : L("Na") + " \(Int(d.idleAfter ?? CursorDesign.idleDelay)) " + L("seconden"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(d.idle == nil ? L("Kies…") : L("Aanpassen…")) { making = Making(design: store.editable(tinted), part: .idle) }
                if d.idle != nil { Button(L("Verwijderen")) { store.removeIdle(d) } }
            }
            if d.idle != nil, store.hiddenBeforeRest != nil {
                HStack {
                    Reason(L("Dit zie je nu niet: de cursor verbergt zich al na") + " \(Int(store.prefs.tools.hideAfter)) " + L("seconden") + ".")
                    Spacer()
                    Button(L("Verberg later")) { store.hideAfterRest() }.controlSize(.small)
                }
            }
        }
    }

    private struct Making: Identifiable {
        let id = UUID()
        var design: CursorDesign?
        var part = EditorView.Part.normal
    }

    /// One picture opens in the editor; several at once, or a ready-made cursor, are added directly.
    @discardableResult
    private func add(_ urls: [URL]) -> Bool {
        let designs = store.readFiles(urls, for: role)
        if designs.count == 1, case .sticker = designs[0].source { making = Making(design: designs[0]) } else { designs.forEach(store.put) }
        return !designs.isEmpty
    }

    /// Built-in cursors stay as they are: changing one makes your own copy.
    private func edit(_ design: CursorDesign) {
        making = Making(design: store.editable(design))
    }
}

private struct MakeButton: View {
    let title: String, symbol: String
    let action: () -> Void
    @ViewState private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.title3).foregroundStyle(Color.accent)
                Text(title).lineLimit(1).fixedSize()
            }
            .frame(maxWidth: .infinity).frame(height: 48)
            .modifier(Card(selected: false, hovering: hovering))
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
    }
}

private struct CursorCard: View {
    let title: String
    let face: CursorFace?
    let selected: Bool
    let edit: (() -> Void)?
    let action: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                FaceView(face: face, side: 48)
                Text(title).font(.callout).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 8)
            .modifier(Card(selected: selected, hovering: hovering))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if let edit {
                Button(action: edit) { Image(systemName: "pencil").padding(8).contentShape(Rectangle()) }
                    .buttonStyle(.borderless).opacity(hovering ? 1 : 0).help(L("Aanpassen")).accessibilityLabel(title + ": " + L("Aanpassen"))
            }
        }
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Effects

/// Settings that only matter while effects are on.
private struct EffectsPart<Above: View, Content: View>: View {
    @ObservedObject var store: Store
    /// Works without effects too.
    @ViewBuilder let top: Above
    @ViewBuilder let content: Content

    init(store: Store, @ViewBuilder above: () -> Above = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.store = store
        top = above()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                top
                if let b = store.effectsBlocker { BlockerRow(blocker: b) }
                VStack(spacing: 16) { content }.disabled(store.effectsBlocker != nil).opacity(store.effectsBlocker == nil ? 1 : 0.5)
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
    }
}

/// A titled box with settings.
struct Panel<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).modifier(Card(selected: false, hovering: false))
    }
}

struct SettingRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View { HStack { Text(title); Spacer(minLength: 16); content.labelsHidden() }.frame(minHeight: 24) }
}

@MainActor private extension Store {
    func bind<T>(_ key: WritableKeyPath<EffectSettings, T>) -> Binding<T> {
        Binding(get: { self.effects[keyPath: key] }, set: { self.effects[keyPath: key] = $0 })
    }
    func color(_ key: WritableKeyPath<EffectSettings, RGBA>) -> Binding<Color> {
        Binding(get: { self.effects[keyPath: key].color }, set: { self.effects[keyPath: key] = RGBA($0) })
    }
    func slider(_ title: String, _ key: WritableKeyPath<EffectSettings, Double>, _ range: ClosedRange<Double>) -> some View {
        SettingRow(title: title) { Slider(value: bind(key), in: range) { Text(title) }.frame(width: 240) }
    }
}

private let tileColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

struct BlurView: View {
    @ObservedObject var store: Store

    var body: some View {
        let e = store.effects, face = store.tileFace
        Panel(title: "Motion blur") {
            Text(L("Vervaagt je cursor bij snelle bewegingen, zoals in een film.")).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(tileColumns.prefix(2)), spacing: 10) {
                ForEach(BlurLevel.allCases) { level in
                    EffectTile(title: level.title, effects: changed(e) { $0.blur = level; $0.trail = .none; $0.click = .none }, face: face,
                               selected: e.blur == level) { store.effects.blur = level }
                }
            }
        }
    }
}

struct TrailView: View {
    @ObservedObject var store: Store

    var body: some View {
        let e = store.effects, face = store.tileFace
        VStack(spacing: 16) {
            Panel(title: "Trail") {
                LazyVGrid(columns: tileColumns, spacing: 10) {
                    ForEach(TrailStyle.allCases) { style in
                        EffectTile(title: style.title, effects: changed(e) { $0.trail = style; $0.blur = .off; $0.click = .none }, face: face,
                                   selected: e.trail == style) { store.effects.trail = style }
                    }
                }
                if e.trail == .emoji { EmojiRow(choices: Store.trailEmoji, selection: store.bind(\.trailEmoji)) }
                if e.trail != .none {
                    store.slider(L("Lengte"), \.trailLife, 0.1...1.2)
                    if e.trail != .ghosts { store.slider(e.trail == .emoji ? L("Grootte") : L("Dikte"), \.trailWidth, 2...36) }
                    store.slider(L("Zichtbaarheid"), \.trailOpacity, 0.1...1)
                    if e.trail != .ghosts && e.trail != .emoji {
                        SettingRow(title: L("Regenboog")) { Toggle(L("Regenboog"), isOn: store.bind(\.rainbow)).toggleStyle(.switch).controlSize(.small) }
                        if !e.rainbow {
                            SettingRow(title: L("Eigen trailkleuren")) {
                                ColorPicker(L("Beginkleur"), selection: store.color(\.trailStart), supportsOpacity: false)
                                ColorPicker(L("Eindkleur"), selection: store.color(\.trailEnd), supportsOpacity: false)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct ClickView: View {
    @ObservedObject var store: Store
    @ViewState private var editing: CursorDesign?

    var body: some View {
        let e = store.effects, face = store.tileFace, arrow = store.design(for: .arrow), blocked = store.cursorBlocker
        EffectsPart(store: store, above: {
            Panel(title: L("Andere afbeelding als je klikt")) {
                if let blocked { BlockerRow(blocker: blocked, isCard: false) } else if let arrow {
                    HStack(spacing: 16) {
                        picture(L("Bewegen"), CursorFace(Store.tinted(arrow, store.state.tint) ?? arrow))
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        picture(L("Klik"), (Store.tinted(arrow, store.state.tint) ?? arrow).whenPressed.flatMap { CursorFace($0) })
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Je cursor wisselt zolang je de muisknop indrukt.")).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button(arrow.pressed == nil ? L("Kies…") : L("Aanpassen…")) { editing = store.editable(Store.tinted(arrow, store.state.tint) ?? arrow) }
                                if arrow.pressed != nil { Button(L("Verwijderen")) { store.removePressed(arrow) } }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    SettingRow(title: L("Cursorgrootte bij klikken")) {
                        Text("\(Int((e.pressScale * 100).rounded()))%").foregroundStyle(.secondary).monospacedDigit()
                        Slider(value: Binding(get: { e.pressScale }, set: { store.effects.pressScale = ($0 * 20).rounded() / 20 }), in: 0.5...1.5) { Text(L("Cursorgrootte bij klikken")) }.frame(width: 190)
                    }
                } else {
                    Text(L("Kies eerst bij stap 1 een eigen cursor.")).foregroundStyle(.secondary)
                }
            }
        }) {
            Panel(title: L("Effect bij het klikken")) {
                LazyVGrid(columns: tileColumns, spacing: 10) {
                    ForEach(ClickStyle.allCases) { style in
                        EffectTile(title: style.title, effects: changed(e) { $0.click = style; $0.blur = .off; $0.trail = .none }, face: face,
                                   selected: e.click == style) { store.effects.click = style }
                    }
                }
                if e.click == .emoji { EmojiRow(choices: Store.clickEmoji, selection: store.bind(\.clickEmoji)) }
                if e.click != .none {
                    store.slider(L("Grootte"), \.clickSize, 0.5...2.5)
                    store.slider(L("Duur"), \.clickLife, 0.5...2.5)
                    store.slider(L("Zichtbaarheid"), \.clickOpacity, 0.1...1)
                    if [.ring, .echo, .square, .rays].contains(e.click) { store.slider(L("Dikte"), \.clickWidth, 1...10) }
                    if [.burst, .rays, .confetti].contains(e.click) { store.slider(L("Aantal"), \.clickCount, 4...24) }
                    if e.click == .emoji { store.slider(L("Aantal"), \.clickEmojiCount, 1...8) }
                    if e.click != .emoji {
                        SettingRow(title: L("Elke klik een andere kleur")) { Toggle(L("Elke klik een andere kleur"), isOn: store.bind(\.clickRainbow)).toggleStyle(.switch).controlSize(.small) }
                        if !e.clickRainbow {
                            SettingRow(title: L("Eigen klikkleur")) { ColorPicker(L("Klikkleur"), selection: store.color(\.clickColor), supportsOpacity: false) }
                            SettingRow(title: L("Andere kleur bij rechts klikken")) {
                                if e.clickRightOwn { ColorPicker(L("Andere kleur bij rechts klikken"), selection: store.color(\.clickRightColor), supportsOpacity: false) }
                                Toggle(L("Andere kleur bij rechts klikken"), isOn: store.bind(\.clickRightOwn)).toggleStyle(.switch).controlSize(.small)
                            }
                        }
                    }
                }
            }
            SoundPanel(store: store)
        }
        .sheet(item: $editing) { d in MakerView(store: store, role: .arrow, design: d, part: .pressed) { editing = nil } }
    }

    private func picture(_ title: String, _ face: CursorFace?) -> some View {
        VStack(spacing: 6) {
            Group { if let face { FaceView(face: face, side: 56) } else { Image(systemName: "plus").font(.title2).foregroundStyle(.secondary).frame(width: 56, height: 56) } }
                .padding(8).background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct SoundPanel: View {
    @ObservedObject var store: Store

    var body: some View {
        let e = store.effects
        Panel(title: L("Geluid bij klikken")) {
            SettingRow(title: L("Geluid")) {
                Picker(L("Geluid"), selection: Binding(get: { e.clickSound }, set: { store.effects.clickSound = $0; play() })) {
                    Text(L("Geen")).tag("")
                    ForEach(ClickSound.system, id: \.self) { Text($0).tag($0) }
                    if e.clickSound.contains(".") { Text(L("Eigen geluid")).tag(e.clickSound) }
                }
                .fixedSize()
                Button(L("Eigen geluid…"), action: choose)
            }
            if !e.clickSound.isEmpty {
                SettingRow(title: L("Volume")) { Slider(value: store.bind(\.clickVolume), in: 0.05...1) { Text(L("Volume")) } onEditingChanged: { if !$0 { play() } }.frame(width: 240) }
            }
        }
    }

    private func play() { ClickSound.play(store.effects.clickSound, volume: store.effects.clickVolume) }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let file = ClickSound.add(url) else { store.message = L("Dit geluid werkt niet. Kies een kort geluid, kleiner dan 5 MB."); return }
        store.effects.clickSound = file
        play()
    }
}

private func changed(_ e: EffectSettings, _ change: (inout EffectSettings) -> Void) -> EffectSettings {
    var e = e
    change(&e)
    return e
}

private struct EmojiRow: View {
    let choices: [String]
    @Binding var selection: String
    @ViewState private var choosing = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(choices.contains(selection) ? choices : [selection] + choices.dropLast(), id: \.self) { e in
                Button { selection = e } label: {
                    Text(e).font(.system(size: 22)).frame(maxWidth: .infinity).frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: 8).fill(selection == e ? AnyShapeStyle(Color.accent.opacity(0.25)) : AnyShapeStyle(.clear)))
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selection == e ? .isSelected : [])
            }
            Button { choosing = true } label: { Image(systemName: "plus.circle").font(.title2).frame(width: 36, height: 36).contentShape(Rectangle()) }
                .help(L("Kies een andere emoji")).accessibilityLabel(L("Kies een andere emoji"))
                .popover(isPresented: $choosing, arrowEdge: .bottom) {
                    EmojiPicker { selection = $0; choosing = false }.padding(14).frame(width: 400, height: 420)
                }
        }
        .buttonStyle(.plain)
    }
}

private struct EffectTile: View {
    let title: String
    let effects: EffectSettings
    let face: CursorFace?
    let selected: Bool
    let action: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                // The big preview already shows the chosen one, so a tile only moves under the mouse.
                EffectPreview(effects: effects, face: face, animates: hovering).frame(height: 72)
                Text(title).font(.callout).lineLimit(1).padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity)
            .modifier(Card(selected: selected, hovering: hovering))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Settings

struct SettingsView: View {
    @ObservedObject var store: Store
    @ViewState private var resetting = false
    @ViewState private var replacing: URL?
    @ViewState private var confirmsImport = false

    var body: some View {
        Form {
            Section(L("Uiterlijk")) {
                Picker(L("Taal"), selection: pref(\.language)) { ForEach(Language.allCases) { Text($0.title).tag($0) } }
                Picker(L("Weergave"), selection: pref(\.mode)) { ForEach(Preferences.Mode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                LabeledContent(L("Accentkleur")) {
                    HStack(spacing: 6) {
                        accent(nil, 0)
                        ForEach(Array(Preferences.accents.enumerated()), id: \.offset) { i, c in accent(c, i + 1) }
                    }
                }
            }
            Section(L("Algemeen")) {
                Toggle(L("Openen bij inloggen"), isOn: Binding(get: { store.launchAtLogin }, set: { store.launchAtLogin = $0 }))
                Toggle(L("Toon dit venster bij het starten"), isOn: pref(\.windowAtLaunch))
                Toggle(isOn: pref(\.menuIcon)) {
                    Text(L("Pictogram in de menubalk"))
                    Text(L("Zonder pictogram open je dit venster door Curviko nog eens te starten."))
                }
            }
            Section(L("Cursor")) {
                Toggle(L("Gebruik eigen cursors"), isOn: Binding(get: { store.cursorsEnabled }, set: { store.cursorsEnabled = $0 }))
                let off = !store.cursorsEnabled || store.design(for: .arrow) == nil
                Toggle(isOn: Binding(get: { store.everywhere }, set: { store.everywhere = $0 })) {
                    Text(L("Overal mijn cursor"))
                    if off { Text(store.cursorsEnabled ? L("Kies eerst een eigen pijl.") : L("Eigen cursors staan uit.")) }
                }
                .disabled(off)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Zie je ergens toch de gewone pijl?"))
                        Text(L("Zet je cursor opnieuw neer. Curviko doet dit ook vanzelf als je van app wisselt.")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L("Herstel cursor")) { store.repairCursors() }
                }
                .disabled(!store.cursorsEnabled)
            }
            Section(L("Effecten")) {
                Toggle(L("Toon effecten"), isOn: Binding(get: { store.effects.enabled }, set: { store.effects.enabled = $0 }))
                Toggle(isOn: Binding(get: { store.effects.pauseInFullScreen }, set: { store.effects.pauseInFullScreen = $0 })) {
                    Text(L("Pauzeer effecten in schermvullende apps"))
                    if store.mode == .presentation { Text(L("De presentatiestand staat aan en werkt daar juist wel.")) }
                }
                .disabled(store.mode == .presentation)
                Toggle(isOn: Binding(get: { store.prefs.saveEnergy }, set: { on in
                    var p = store.prefs
                    p.saveEnergy = on
                    if on, p.battery == .save { p.battery = .same }
                    store.prefs = p
                })) {
                    Text(L("Energie besparen"))
                    Text(L("Tekent effecten met hooguit 60 beelden per seconde."))
                }
                Picker(L("Op de batterij"), selection: pref(\.battery)) {
                    // Saving energy all the time already covers the battery.
                    ForEach(BatteryMode.allCases.filter { $0 != .save || !store.prefs.saveEnergy }) { Text($0.title).tag($0) }
                }
                if NSScreen.screens.count > 1 || store.prefs.mainScreenOnly { Toggle(L("Alleen op het hoofdscherm"), isOn: pref(\.mainScreenOnly)) }
            }
            Section {
                HStack {
                    Button(L("Exporteer…"), action: export)
                    Button(L("Importeer…"), action: chooseImport)
                    Spacer()
                    Button(L("Alles terug naar het begin…"), role: .destructive) { resetting = true }
                }
            } header: { Text(L("Reservekopie")) } footer: { Text(L("Alle eigen cursors, thema's en instellingen in één bestand.")) }
            Section(L("Over Curviko")) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Curviko " + Updater.version)
                            Text(L("Bèta")).font(.caption.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Color.orange.opacity(0.2), in: Capsule()).foregroundStyle(.orange)
                        }
                        if let new = store.newVersion, !store.isUpdating {
                            Text(String(format: L("Versie %@ staat klaar. Je cursors en instellingen blijven bewaard."), new.version))
                                .font(.caption).foregroundStyle(.secondary)
                        } else if let note = store.updateNote {
                            Text(note).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if store.isUpdating {
                        ProgressView().controlSize(.small)
                    } else if let new = store.newVersion {
                        Button(String(format: L("Bijwerken naar %@"), new.version)) { store.installUpdate() }.buttonStyle(.borderedProminent)
                    } else {
                        Button(L("Zoek naar updates")) { store.checkNow() }
                    }
                }
                Toggle(isOn: pref(\.checkForUpdates)) {
                    Text(L("Elke dag naar updates zoeken"))
                    Text(L("Vraagt GitHub alleen wat de nieuwste versie is. Er gaat niets over jou of je Mac mee."))
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Curviko is nog in bèta"))
                        Text(L("We werken hard aan een volledige versie. Zie je iets geks? Laat het ons weten.")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L("Meld een probleem")) { NSWorkspace.shared.open(URL(string: "https://github.com/\(Updater.repository)/issues")!) }
                }
                HStack {
                    Text(L("Na stoppen komt de normale macOS-cursor terug.")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Stop Curviko")) { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 640)
        .alert(L("Alles terug naar het begin?"), isPresented: $resetting) {
            Button(L("Verwijder alles"), role: .destructive) { store.reset() }
            Button(L("Annuleer"), role: .cancel) {}
        } message: { Text(L("Je eigen cursors en thema's worden verwijderd. Dit kan niet ongedaan worden gemaakt.")) }
        .alert(L("Importeren vervangt alles"), isPresented: $confirmsImport) {
            Button(L("Importeer"), role: .destructive) { if let replacing, let data = try? Data(contentsOf: replacing) { store.restore(from: data) } }
            Button(L("Annuleer"), role: .cancel) {}
        } message: { Text(L("Je huidige cursors, thema's en instellingen worden vervangen.")) }
    }

    private func pref<T>(_ key: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { store.prefs[keyPath: key] }, set: { store.prefs[keyPath: key] = $0 })
    }

    private func accent(_ c: RGBA?, _ i: Int) -> some View {
        let on = store.prefs.accent == c
        return Button { store.prefs.accent = c } label: {
            Circle().fill(c.map { AnyShapeStyle($0.color) } ?? AnyShapeStyle(AngularGradient(colors: [.blue, .purple, .red, .orange, .green, .blue], center: .center)))
                .frame(width: 18, height: 18).padding(3)
                .overlay(Circle().strokeBorder(on ? Color.primary : .clear, lineWidth: 2)).contentShape(Circle())
        }
        .buttonStyle(.plain).help(c == nil ? L("Zelfde als macOS") : "")
        .accessibilityLabel(c == nil ? L("Zelfde als macOS") : L("Kleur") + " \(i)").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Curviko.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.export().write(to: url, options: .atomic) } catch { store.message = L("Exporteren mislukt") + ": " + error.localizedDescription }
    }

    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        replacing = url
        confirmsImport = true
    }
}
