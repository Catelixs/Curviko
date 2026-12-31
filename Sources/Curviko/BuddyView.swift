import SwiftUI
import UniformTypeIdentifiers

/// The page with the buddies.
struct BuddyView: View {
    @ObservedObject var store: Store
    @ViewState private var importing = false
    @ViewState private var sheet: Sheet?
    @ViewState private var shelf = Shelf.all
    @AppStorage("more-buddy") private var showsMore = false

    private struct Sheet: Identifiable {
        let id = UUID()
        var buddy: OwnBuddy?
        var cut: (SpriteSheet, String, URL)?
    }

    var body: some View {
        VStack(spacing: 16) {
            BuddyStage(store: store)
            if store.buddy.isOn, let blocker = store.buddyBlocker { BlockerRow(blocker: blocker) }
            HStack(alignment: .top, spacing: 20) {
                ScrollView { panel }.frame(width: 252)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        ForEach(Shelf.allCases) { chip($0) }
                        Spacer(minLength: 0)
                    }
                    ScrollView { shelves.padding(.bottom, 20) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 20)
        .dropDestination(for: URL.self) { urls, _ in urls.first.map(open) ?? false }
        .fileImporter(isPresented: $importing, allowedContentTypes: UTType.pictures + [BuddyFile.type]) { result in
            if case .success(let url) = result { open(url) }
        }
        .sheet(item: $sheet) { s in
            BuddyMaker(store: store, buddy: s.buddy, cut: s.cut) { sheet = nil }
        }
    }

    @discardableResult
    private func open(_ url: URL) -> Bool {
        switch store.openBuddy(url) {
        case .done: return true
        case .make(let b): sheet = Sheet(buddy: b); return true
        case .cut(let s, let name, let url): sheet = Sheet(cut: (s, name, url)); return true
        case .failed: return false
        }
    }

    // MARK: Choosing

    private enum Shelf: CaseIterable, Identifiable {
        case all, drawn, animals, bugs, monsters, own
        var id: Self { self }
        var title: String {
            switch self {
            case .all: return L("Alles")
            case .drawn: return L("Getekend")
            case .animals: return L("Dieren")
            case .bugs: return L("Insecten")
            case .monsters: return L("Monstertjes")
            case .own: return L("Van jou")
            }
        }
        var kinds: [BuddyKind] {
            switch self {
            case .drawn: return BuddyKind.drawn
            case .animals: return BuddyKind.animals
            case .bugs: return BuddyKind.bugs
            case .monsters: return BuddyKind.monsters
            case .all, .own: return []
            }
        }
    }

    private static let columns = [GridItem(.adaptive(minimum: 88), spacing: 10)]

    private func chip(_ s: Shelf) -> some View { Chip(title: s.title, on: shelf == s) { shelf = s } }

    @ViewBuilder
    private var shelves: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Shelf.allCases.filter { !$0.kinds.isEmpty && (shelf == .all || shelf == $0) }) { s in
                VStack(alignment: .leading, spacing: 8) {
                    if shelf == .all { title(s.title) }
                    LazyVGrid(columns: Self.columns, spacing: 10) {
                        ForEach(s.kinds) { k in tile(k.title, face(k), of: store.buddy.crew.filter { $0.kind == k }) { call(k) } }
                    }
                }
            }
            if shelf == .all || shelf == .own {
                VStack(alignment: .leading, spacing: 8) {
                    if shelf == .all { title(L("Van jou")) }
                    LazyVGrid(columns: Self.columns, spacing: 10) {
                        ForEach(store.buddy.pals) { p in pal(p) }
                        action(L("Maak zelf"), "plus") { sheet = Sheet(buddy: nil) }
                        action(L("Importeer"), "square.and.arrow.down") { importing = true }
                    }
                    Text(L("Importeer een foto, een GIF, een spritesheet of een buddy van iemand anders. Je kunt het bestand ook hierheen slepen."))
                        .font(.callout).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func title(_ t: String) -> some View { Text(t).familyHeading(15).accessibilityAddTraits(.isHeader) }

    /// Choosing one that is on the screen opens its settings; any other one joins.
    private func call(_ k: BuddyKind, _ pal: UUID? = nil) {
        var b = store.buddy
        if !b.isOn {
            // Turned off: start again with this one, so an old one does not come along unasked.
            if !b.crew.contains(where: { $0.kind == k && $0.pal == pal }) {
                b.chosen = b.crew[0].id
                (b.kind, b.pal, b.main, b.second, b.hue) = (k, pal, nil, nil, 0)
            }
            b.isOn = true
        }
        if let c = b.crew.first(where: { $0.kind == k && (k != .own || $0.pal == pal) }) { b.chosen = c.id } else if b.isFull {
            store.message = String(format: L("Er passen %d buddy's tegelijk op je scherm. Stuur er eerst één naar huis."), BuddySettings.most)
            return
        } else { b.add(k, pal: pal) }
        store.buddy = b
    }

    private func pal(_ p: OwnBuddy) -> some View {
        var s = BuddySettings()
        s.pals = [p]
        (s.kind, s.pal, s.size) = (.own, p.id, 56)
        return tile(p.name, BuddyStudio.face(s), of: store.buddy.crew.filter { $0.kind == .own && $0.pal == p.id }) { call(.own, p.id) }
        .contextMenu { menu(p) }
    }

    @ViewBuilder
    private func menu(_ p: OwnBuddy) -> some View {
        Button(L("Aanpassen…")) { sheet = Sheet(buddy: p) }
        Button(L("Dupliceren")) { store.duplicate(p) }
        Button(L("Bewaar als bestand…")) { store.export(p) }
        Divider()
        Button(L("Verwijderen"), role: .destructive) { store.delete(p) }
    }

    private func face(_ k: BuddyKind) -> CursorFace? {
        var s = BuddySettings()
        if let c = store.buddy.crew.first(where: { $0.kind == k }) { (s.main, s.second, s.hue) = (c.main, c.second, c.hue) }
        s.kind = k
        s.size = 56
        return BuddyStudio.face(s)
    }

    private func tile(_ name: String, _ face: CursorFace?, of members: [Companion], _ choose: @escaping () -> Void) -> some View {
        let here = store.buddy.isOn && !members.isEmpty
        return Button(action: choose) {
            VStack(spacing: 6) {
                FaceView(face: face, side: 56)
                Text(name).font(.callout).fontWeight(here ? .semibold : .regular).foregroundStyle(here ? Color.accent : .primary).lineLimit(1)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(here ? Color.accent.opacity(0.12) : .clear)
            .modifier(Card(selected: here && members.contains { $0.id == store.buddy.one.id }, hovering: false))
        }.explained(L("Zet dit vriendje op je scherm."))
        .buttonStyle(.plain).accessibilityAddTraits(here ? .isSelected : [])
    }

    private func action(_ name: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(Color.accent).frame(width: 56, height: 56)
                Text(name).font(.callout).lineLimit(1)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity).padding(.vertical, 10)
            .modifier(Card(selected: false, hovering: false))
        }
        .buttonStyle(.plain)
    }

    // MARK: The chosen one

    private var panel: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Greyed out without a reason is a riddle: say what turns it on.
            if !store.buddy.isOn { Text(L("Kies een vriendje of zet Toon buddy's aan.")).font(.callout).foregroundStyle(Color.quiet) }
            settings
        }
    }

    private var settings: some View {
        let b = store.buddy
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                FaceView(face: BuddyStudio.face(b.only(b.one)), side: 34)
                Text(b.friend?.name ?? b.kind.title).familyHeading(17).lineLimit(1)
                Spacer(minLength: 0)
                if b.crew.count > 1 {
                    Button(L("Naar huis")) { store.buddy.remove(b.one.id) }.buttonStyle(.link).fixedSize().explained(L("Haalt deze buddy van je scherm."))
                }
            }
            Picker(L("Gedrag"), selection: bind(\.behavior)) { ForEach(Companion.Behavior.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().explained(L("Loopt met je cursor mee, of gaat zelf over je scherm op pad."))
            slider(L("Grootte"), \.size, 28...160).explained(L("Hoe groot je buddy is."))
            moreButton
            if showsMore { more(b) }
            Divider()
            looks
        }
        .padding(16)
        .modifier(Card(selected: false, hovering: false))
        .disabled(!b.isOn || !b.isComplete).opacity(b.isOn ? 1 : 0.5)
        .padding(.bottom, 20)
    }

    /// The finer settings of a buddy, behind "Meer" so the first look stays calm.
    private var moreButton: some View {
        Button { showsMore.toggle() } label: {
            HStack {
                Text(L("Meer")).font(.callout.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right").rotationEffect(.degrees(showsMore ? 90 : 0)).foregroundStyle(Color.quiet)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityValue(showsMore ? L("open") : L("dicht"))
        .explained(L("Snelheid, slapen, springen en meer."))
    }

    @ViewBuilder private func more(_ b: BuddySettings) -> some View {
            slider(L("Snelheid"), \.speed, 0.3...3).explained(L("Hoe snel je buddy beweegt."))
            if b.behavior == .follow { slider(L("Afstand tot je cursor"), \.distance, 0...200).explained(L("Hoe ver je buddy achter je cursor blijft.")) } else {
                toggle(b.kind.flies ? L("Landt op vensters") : L("Loopt op vensters"), \.climbs).explained(L("Je buddy gaat op de rand van vensters zitten."))
                toggle(L("Oppakken met de muis"), \.grabs).explained(L("Pak je buddy op en zet hem ergens anders neer."))
            }
            toggle(L("Springt als je klikt"), \.jumps).explained(L("Je buddy springt op bij elke klik."))
            toggle(L("Valt in slaap"), \.sleeps).explained(L("Je buddy gaat slapen als je de muis even niet beweegt."))
            if b.sleeps, b.behavior == .follow {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Na") + " \(Int(b.sleepAfter)) " + L("seconden")).font(.callout).foregroundStyle(Color.quiet).monospacedDigit()
                    Slider(value: Binding(get: { store.buddy.sleepAfter }, set: { store.buddy.sleepAfter = $0.rounded() }), in: 3...60) { Text(L("Valt in slaap")) }.labelsHidden().explained(L("Na hoeveel seconden stilstand je buddy gaat slapen."))
                }
            }
    }

    /// What can be changed about the look of the chosen buddy.
    @ViewBuilder
    private var looks: some View {
        let b = store.buddy
        if let p = b.friend {
            HStack {
                Button(L("Aanpassen…")) { sheet = Sheet(buddy: p) }.explained(L("Verander de plaatjes van deze buddy."))
                Spacer()
                Menu(L("Meer")) { menu(p) }.fixedSize().explained(L("Dupliceren, bewaren als bestand of verwijderen."))
            }
        } else if b.kind.isSprite {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L("Kleur"))
                    Spacer()
                    if b.hue != 0 { Button(L("Origineel")) { store.buddy.hue = 0 }.buttonStyle(.link).explained(L("Geef je buddy zijn eigen kleur terug.")) }
                }
                Slider(value: bind(\.hue), in: -180...180) { Text(L("Kleur")) }.labelsHidden().explained(L("Schuif om je buddy een andere kleur te geven."))
                Button(L("Zelf hertekenen…")) { if let c = store.ownCopy(of: b.kind) { sheet = Sheet(buddy: c) } }.explained(L("Maak een eigen kopie van deze buddy en teken hem opnieuw."))
            }
        } else if b.kind != .own {
            HStack {
                Text(L("Kleuren"))
                Spacer()
                if b.main != nil || b.second != nil { Button(L("Origineel")) { store.buddy.main = nil; store.buddy.second = nil }.buttonStyle(.link).explained(L("Geef je buddy zijn eigen kleuren terug.")) }
                ColorPicker(L("Kleur 1"), selection: Binding(get: { store.buddy.colors.0.color }, set: { store.buddy.main = RGBA($0) }), supportsOpacity: false).labelsHidden().explained(L("De eerste kleur van je buddy."))
                ColorPicker(L("Kleur 2"), selection: Binding(get: { store.buddy.colors.1.color }, set: { store.buddy.second = RGBA($0) }), supportsOpacity: false).labelsHidden().explained(L("De tweede kleur van je buddy."))
            }
        }
    }

    private func slider(_ title: String, _ key: WritableKeyPath<Companion, Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Slider(value: bind(key), in: range) { Text(title) }.labelsHidden()
        }
    }
    private func toggle(_ title: String, _ key: WritableKeyPath<Companion, Bool>) -> some View {
        SettingRow(title: title) { Toggle(title, isOn: bind(key)).toggleStyle(.switch).controlSize(.small) }
    }
    private func bind<T>(_ key: WritableKeyPath<Companion, T>) -> Binding<T> {
        Binding(get: { store.buddy.one[keyPath: key] }, set: { store.buddy.one[keyPath: key] = $0 })
    }
}

/// Shows who is on the screen now and what they do. A click opens the settings of that one.
private struct BuddyStage: View {
    @ObservedObject var store: Store

    var body: some View {
        let b = store.buddy, n = b.crew.count
        ZStack(alignment: .topLeading) {
            StageColors(effects: store.effects)
            Rectangle().fill(.background.opacity(0.45)).frame(height: 34).frame(maxHeight: .infinity, alignment: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(b.isOn ? L("Nu op je scherm") : L("Buddy's staan uit")).font(.callout.weight(.medium)).foregroundStyle(Color.quiet)
                Text(!b.isOn ? L("Kies een vriendje") : n == 1 ? L("1 buddy") : "\(n) " + L("buddy's")).familyHeading(25)
            }
            .padding(.horizontal, 20).padding(.top, 16)
            Toggle(L("Toon buddy's"), isOn: Binding(get: { store.buddy.isOn }, set: { store.buddy.isOn = $0 })).toggleStyle(.switch).explained(L("Zet je buddy's op je scherm of haal ze weg."))
                .padding(.horizontal, 20).padding(.top, 16).frame(maxWidth: .infinity, alignment: .trailing)
            HStack(alignment: .bottom, spacing: 0) { ForEach(b.crew) { member($0) } }
                .padding(.horizontal, 20).padding(.bottom, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .opacity(b.isOn ? 1 : 0.35).disabled(!b.isOn)
        }
        .frame(height: 188).clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    private func member(_ c: Companion) -> some View {
        let on = store.buddy.one.id == c.id, name = store.buddy.only(c).friend?.name ?? c.kind.title
        var s = store.buddy.only(c)
        s.size = 72
        return Button { store.buddy.chosen = c.id } label: {
            VStack(spacing: 4) {
                FaceView(face: BuddyStudio.face(s), side: 72)
                Text(name + " · " + (c.behavior == .follow ? L("volgt") : L("op pad"))).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
                    .foregroundStyle(on ? Color.white : .primary).padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(on ? AnyShapeStyle(Color.accent) : AnyShapeStyle(.background.opacity(0.8))))
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }.explained(L("Kies deze buddy om hem hieronder aan te passen."))
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension BuddyMood {
    var title: String { self == .walk ? L("Lopen") : self == .sit ? L("Zitten") : L("Slapen") }
}

/// Makes or changes a buddy: a picture for sitting, walking and sleeping. Everything happens in this one sheet.
struct BuddyMaker: View {
    let store: Store
    @ViewState var buddy: OwnBuddy?
    @ViewState var cut: (SpriteSheet, String, URL)?
    let close: () -> Void

    private enum Step: Equatable { case overview, emoji(BuddyMood), draw(BuddyMood) }
    @ViewState private var step = Step.overview
    @ViewState private var importing: BuddyMood?
    @ViewState private var film = PixelFrames([PixelArt()])
    @ViewState private var pen = PixelPen()

    var body: some View {
        Group {
            if let c = cut {
                SheetCutter(sheet: c.0, name: c.1) { new in
                    buddy = new
                    cut = nil
                } whole: {
                    if let d = store.buddyPicture(c.2) { buddy = OwnBuddy(name: c.1, sit: d); cut = nil }
                } cancel: { cancel() }
            } else {
                switch step {
                case .overview: overview
                case .emoji(let mood): emoji(mood)
                case .draw(let mood): draw(mood)
                }
            }
        }
        .fileImporter(isPresented: Binding(get: { importing != nil }, set: { if !$0 { importing = nil } }), allowedContentTypes: UTType.pictures) { [mood = importing] result in
            if let mood, case .success(let url) = result, let d = store.buddyPicture(url) { set(d, mood) }
        }
    }

    private func cancel() { store.sweep(); close() }

    private func set(_ d: CursorDesign, _ mood: BuddyMood) {
        if buddy != nil { buddy![mood] = d } else {
            buddy = OwnBuddy(name: "", sit: d)
            // Emoji of animals look to the left.
            if case .sticker(let s) = d.source, case .emoji = s.picture { buddy!.facing = .left }
        }
    }

    private var overview: some View {
        VStack(spacing: 18) {
            Text(L("Jouw buddy")).familyHeading(15)
            HStack(spacing: 14) { ForEach([BuddyMood.sit, .walk, .sleep], id: \.self, content: slot) }
            if let b = buddy {
                HStack {
                    Text(L("Naam"))
                    TextField(L("Mijn buddy"), text: Binding(get: { b.name }, set: { buddy?.name = $0 })).frame(width: 170)
                    Spacer()
                    Text(L("Plaatje kijkt naar"))
                    Picker(L("Plaatje kijkt naar"), selection: Binding(get: { b.facing }, set: { buddy?.facing = $0 })) { ForEach(OwnBuddy.Facing.allCases) { Text($0.title).tag($0) } }.explained(L("Welke kant je plaatje op kijkt, zodat hij goed omdraait."))
                        .labelsHidden().fixedSize()
                }
                Text(L("Zo weet Curviko wanneer je buddy zich moet omdraaien.")).font(.callout).foregroundStyle(Color.quiet)
            } else {
                Text(L("Begin met een plaatje voor zitten. Lopen en slapen mag je overslaan: Curviko laat je buddy dan zelf bewegen.")).foregroundStyle(Color.quiet).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L("Annuleer"), role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button(L("Bewaar")) { if let buddy { store.keep(buddy) }; close() }.keyboardShortcut(.defaultAction).disabled(buddy == nil)
            }
        }
        .padding(20).frame(width: 600)
    }

    private func slot(_ mood: BuddyMood) -> some View {
        VStack(spacing: 10) {
            Text(mood.title).font(.callout.weight(.medium))
            Group {
                if let b = buddy, let f = BuddyStudio.film(b, mood, left: b.facing == .left, pixels: 192) {
                    FaceView(face: BuddyStudio.face(f, 96), side: 96)
                } else {
                    Image(systemName: mood == .sit ? "photo.badge.plus" : "minus").font(.system(size: 26)).foregroundStyle(Color.quiet).frame(width: 96, height: 96)
                }
            }
            if mood != .sit, let b = buddy { Text(b[mood] == nil ? L("Gaat vanzelf") : L("Eigen plaatje")).font(.caption).foregroundStyle(Color.quiet) } else { Text(" ").font(.caption) }
            Menu(L("Kies…")) {
                Button(L("Emoji…")) { step = .emoji(mood) }
                Button(L("Foto of GIF…")) { importing = mood }
                Button(buddy.flatMap { PixelFrames(($0[mood] ?? $0.sit).source) } == nil ? L("Zelf tekenen") : L("Tekening aanpassen…")) { start(mood) }
                if !store.state.designs.isEmpty {
                    Menu(L("Mijn cursors")) { ForEach(store.state.designs) { d in Button(store.title(d)) { set(OwnBuddy.picture(d), mood) } } }
                }
                if mood != .sit, buddy?[mood] != nil { Divider(); Button(L("Gaat vanzelf")) { buddy?[mood] = nil } }
            }.explained(L("Kies een plaatje voor dit moment."))
            .fixedSize().disabled(mood != .sit && buddy == nil)
            .accessibilityLabel(mood.title + ": " + L("Kies…"))
        }
        .padding(.vertical, 14).frame(maxWidth: .infinity)
        .modifier(Card(selected: false, hovering: false))
    }

    private func emoji(_ mood: BuddyMood) -> some View {
        VStack(spacing: 12) {
            Text(L("Kies een emoji")).familyHeading(15)
            EmojiPicker { set(OwnBuddy.picture(.sticker("", .emoji($0))), mood); step = .overview }
            HStack { Spacer(); Button(L("Terug")) { step = .overview }.keyboardShortcut(.cancelAction) }
        }
        .padding(20).frame(width: 600, height: 520)
    }

    /// Starts with what is there, so walking can be made by changing the picture for sitting a little.
    private func start(_ mood: BuddyMood) {
        film = buddy.flatMap { PixelFrames(($0[mood] ?? $0.sit).source) }?.editable ?? PixelFrames([PixelArt()])
        pen = PixelPen()
        step = .draw(mood)
    }

    private func draw(_ mood: BuddyMood) -> some View {
        VStack(spacing: 14) {
            Text(L("Tekenen") + ": " + mood.title).familyHeading(15)
            HStack(alignment: .top, spacing: 20) {
                PixelBoard(pen: $pen, film: $film, hotspot: .constant(.zero), changed: {}, hasHotspot: false)
                VStack(alignment: .leading, spacing: 14) {
                    PixelControls(pen: $pen, film: $film) {}
                    HStack {
                        Spacer()
                        Button(L("Terug")) { step = .overview }.keyboardShortcut(.cancelAction)
                        Button(L("Klaar")) { set(OwnBuddy.picture(film), mood); step = .overview }.keyboardShortcut(.defaultAction).disabled(film.frames.allSatisfy(\.isEmpty))
                    }
                }
                .frame(width: 250)
            }
        }
        .padding(20)
    }
}

/// Shows where a sheet with sprites is cut, and which row is for what.
struct SheetCutter: View {
    @ViewState var sheet: SpriteSheet
    let name: String
    let done: (OwnBuddy) -> Void
    let whole: () -> Void
    let cancel: () -> Void
    @ViewState private var sit = 0
    @ViewState private var walk = -1
    @ViewState private var sleep = -1
    @ViewState private var facing = OwnBuddy.Facing.right

    private var result: OwnBuddy? { sheet.buddy(name, sit: min(sit, sheet.rows - 1), walk: row(walk), sleep: row(sleep), facing: facing) }
    private func row(_ r: Int) -> Int? { r >= 0 && r < sheet.rows ? r : nil }

    var body: some View {
        let b = result, w = Double(sheet.image.width), h = Double(sheet.image.height), k = min(520 / w, 260 / h)
        VStack(spacing: 14) {
            Text(L("Meer beeldjes in één plaatje")).familyHeading(15)
            Text(L("Klopt het raster? Kies dan welke rij voor wat is.")).foregroundStyle(Color.quiet)
            Image(decorative: sheet.image, scale: 1).resizable().interpolation(.none).frame(width: w * k, height: h * k)
                .overlay {
                    Path { p in
                        for i in 0...sheet.columns { let x = Double(i * sheet.cell.width) * k; p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h * k)) }
                        for i in 0...sheet.rows { let y = Double(i * sheet.cell.height) * k; p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w * k, y: y)) }
                    }
                    .stroke(Color.accent.opacity(0.8), lineWidth: 1)
                }
                .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(.gray.opacity(0.18)))
            HStack(spacing: 24) {
                Stepper(L("Kolommen") + ": \(sheet.columns)", value: $sheet.columns, in: 1...min(64, sheet.image.width / 4)).explained(L("Hoeveel plaatjes er naast elkaar in je bestand staan."))
                Stepper(L("Rijen") + ": \(sheet.rows)", value: $sheet.rows, in: 1...min(64, sheet.image.height / 4)).explained(L("Hoeveel rijen plaatjes je bestand heeft."))
                Picker(L("Plaatje kijkt naar"), selection: $facing) { ForEach(OwnBuddy.Facing.allCases) { Text($0.title).tag($0) } }.fixedSize().explained(L("Welke kant je plaatje op kijkt, zodat hij goed omdraait."))
            }
            HStack(spacing: 14) {
                mood(.sit, b, $sit)
                mood(.walk, b, $walk)
                mood(.sleep, b, $sleep)
            }
            HStack {
                Button(L("Het is één plaatje"), action: whole).explained(L("Gebruik het hele bestand als één plaatje."))
                Spacer()
                Button(L("Annuleer"), role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button(L("Volgende")) { if let b { done(b) } }.keyboardShortcut(.defaultAction).disabled(b == nil)
            }
        }
        .padding(20).frame(width: 600)
        .onAppear { if sheet.rows > 1 { walk = 1 } }
    }

    private func mood(_ m: BuddyMood, _ b: OwnBuddy?, _ choice: Binding<Int>) -> some View {
        VStack(spacing: 8) {
            if let b, let f = BuddyStudio.film(b, m, left: b.facing == .left, pixels: 128) { FaceView(face: BuddyStudio.face(f, 64), side: 64) } else { Color.clear.frame(width: 64, height: 64) }
            Text(m.title).font(.callout.weight(.medium))
            Picker(m.title, selection: choice) {
                if m != .sit { Text(L("Gaat vanzelf")).tag(-1) }
                ForEach(0..<sheet.rows, id: \.self) { Text(L("Rij") + " \($0 + 1)").tag($0) }
            }.explained(L("Welke rij plaatjes hierbij hoort."))
            .labelsHidden().fixedSize()
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .modifier(Card(selected: false, hovering: false))
    }
}
