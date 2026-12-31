import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable, Identifiable {
    case themes, customize, buddies, tools, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .themes: return L("Thema's")
        case .customize: return L("Aanpassen")
        case .buddies: return L("Buddy's")
        case .tools: return L("Handig")
        case .settings: return L("Instellingen")
        }
    }
    var symbol: String {
        switch self {
        case .themes: return "square.grid.2x2"
        case .customize: return "slider.horizontal.3"
        case .buddies: return "pawprint"
        case .tools: return "magnifyingglass"
        case .settings: return "gearshape"
        }
    }
}

/// The steps of L("Aanpassen"). Size and color are always in view, next to them.
enum Part: Int, CaseIterable, Identifiable {
    case cursor, effect, trail, click
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .cursor: return L("Cursor")
        case .effect: return L("Onscherpte")
        case .trail: return L("Spoor")
        case .click: return L("Klikken")
        }
    }
}

/// Name on the left, pages in the middle, undo on the right. In a narrow window, or with longer Dutch page names,
/// the pages move right instead of sliding over the name.
struct TopBarLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(24, +), height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        let lowest = bounds.minX + sizes[0].width + 12, highest = bounds.maxX - sizes[2].width - 12 - sizes[1].width
        let x = max(lowest, min(bounds.midX - sizes[1].width / 2, highest))
        subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
    }
}

struct ContentView: View {
    @ObservedObject var store: Store
    @ViewState var page = Page.themes
    var part = Part.cursor
    @ObservedObject private var tour = Tour.shared
    @ViewState private var searching = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        VStack(spacing: 0) {
            // Like the other apps of the family: the name on the left, the pages in the middle.
            TopBarLayout {
                HStack(spacing: 7) {
                    Text("Curviko").familyHeading(15)
                    Text("Beta").font(.system(size: 10, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.accent.opacity(0.28)))
                }
                .padding(.leading, 46).allowsHitTesting(false)
                Picker(L("Pagina"), selection: $page) { ForEach(Page.allCases) { Text($0.title).tag($0) } }.explained(L("Wissel tussen de pagina's van Curviko."))
                    .pickerStyle(.segmented).labelsHidden().controlSize(.large).fixedSize().tourSpot(.tabs)
                HStack(spacing: 14) {
                    Button { searching = true } label: { Image(systemName: "magnifyingglass").font(.title3) }
                        .buttonStyle(.borderless).keyboardShortcut("f")
                        .explained(L("Zoeken (⌘F)")).accessibilityLabel(L("Zoeken"))
                    Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward").font(.title3) }
                        .buttonStyle(.borderless).keyboardShortcut("z").disabled(!store.canUndo)
                        .explained(L("Maak ongedaan (⌘Z)")).accessibilityLabel(L("Maak ongedaan"))
                }
            }
            .padding(.horizontal, 20).frame(height: 52)
            Divider()
            Group {
                switch page {
                case .themes: ThemesView(store: store) { page = .customize }
                case .customize: CustomizeView(store: store, part: part)
                case .buddies: BuddyView(store: store)
                case .tools: ToolsView(store: store)
                case .settings: SettingsView(store: store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).tourSpot(.page)
        }
        .accessibilityHidden(tour.step != nil)
        .overlayPreferenceValue(TourSpots.self) { TourView(spots: $0) }
        .background(ThemeBackground(style: UIStyle(store.prefs, dark: scheme == .dark, solid: solid)))
        .onChange(of: tour.page) { _, new in if let new { page = new; tour.page = nil } }
        .onAppear { if let new = tour.page { page = new; tour.page = nil } }
        // A new language reaches every text this way.
        .id(store.prefs.language)
        .tint(Color.accent)
        .familyLook(.curviko(Color.accent, dark: scheme == .dark))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .alert("Curviko", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button(L("Oké")) {}
        } message: { Text(store.message ?? "") }
        .sheet(isPresented: $searching) { SearchSheet(store: store) { go($0) } }
    }

    /// Opens the place of a search result.
    private func go(_ jump: SearchJump) {
        let jumper = SearchJumper.shared
        switch jump {
        case .page(let p, let section): page = p; jumper.section = section
        case .part(let p): page = .customize; jumper.part = p
        case .trail(let t): store.effects.trail = t; page = .customize; jumper.part = .trail
        case .click(let c): store.effects.click = c; page = .customize; jumper.part = .click
        case .theme(let id): if let t = store.themes.first(where: { $0.id == id }) { store.apply(t) }; page = .themes
        }
    }
}

/// The colored part at the top of a page.
struct StageColors: View {
    let effects: EffectSettings
    var body: some View {
        LinearGradient(colors: [effects.trailStart.color.opacity(0.14), effects.trailEnd.color.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// A round button that chooses what a list shows.
struct Chip: View {
    let title: String
    var symbol: String?
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).foregroundStyle(.yellow).imageScale(.small) }
                Text(title).lineLimit(1).fixedSize()
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(on ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.primary))
            .padding(.horizontal, 11).padding(.vertical, 5)
            .background(Capsule().fill(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary.opacity(0.6))))
            .contentShape(Capsule())
        }.explained(L("Kies welke thema's je hieronder ziet."))
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Card: ViewModifier {
    var selected: Bool
    var hovering: Bool
    func body(content: Content) -> some View {
        content
            .background(selected ? AnyShapeStyle(Color.accent.opacity(0.12)) : AnyShapeStyle(Color.box(hovering: hovering)))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Color.accent : .clear, lineWidth: 2))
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
            Label(blocker.text, systemImage: "info.circle").foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !blocker.button.isEmpty { Button(blocker.button, action: blocker.solve).explained(L("Zet aan wat hiervoor nodig is.")) }
        }
        if isCard { row.padding(14).modifier(Card(selected: false, hovering: false)) } else { row }
    }
}

/// One line under a setting that does nothing now.
private struct Reason: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }
}

// MARK: Themes

struct ThemesView: View {
    @ObservedObject var store: Store
    let customize: () -> Void
    @ViewState private var naming = false
    @ViewState private var renaming: Theme?
    @ViewState private var newName = ""
    @ViewState private var shelf = Shelf.all
    @ViewState private var opening = false

    private enum Shelf: Hashable { case all, starred, own, group(Int) }

    private var shown: [Theme] {
        switch shelf {
        // The colorful ones first; a page full of grey says little.
        case .all: return store.state.themes + Catalog.colourfulFirst
        case .starred: return store.themes.filter { store.automation.favorites.contains($0.id) }
        case .own: return store.state.themes
        case .group(let i): return Catalog.groups[i].themes
        }
    }

    var body: some View {
        let isSaved = store.themes.contains { store.isCurrent($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Hero(store: store, isSaved: isSaved, customize: customize) { naming = true }
                HStack(spacing: 6) {
                    Chip(title: L("Alles"), on: shelf == .all) { shelf = .all }
                    Chip(title: L("Met ster"), symbol: "star.fill", on: shelf == .starred) { shelf = .starred }
                    Chip(title: L("Van jou"), on: shelf == .own) { shelf = .own }
                    ForEach(Array(Catalog.groups.enumerated()), id: \.offset) { i, g in Chip(title: L(g.title), on: shelf == .group(i)) { shelf = .group(i) } }
                    Spacer(minLength: 0)
                    // With words when there is room: only an icon was easy to miss.
                    ViewThatFits {
                        Button { opening = true } label: { Label(L("Thema openen…"), systemImage: "square.and.arrow.down").fixedSize() }
                        Button { opening = true } label: { Label(L("Thema openen…"), systemImage: "square.and.arrow.down").labelStyle(.iconOnly) }
                    }
                    .buttonStyle(.borderless).explained(L("Een thema openen dat iemand je stuurde")).accessibilityLabel(L("Thema openen…"))
                }
                let list = shown
                if list.isEmpty {
                    Text(shelf == .starred ? L("Nog geen thema's met een ster. Zet je muis op een thema en klik op de ster.") : L("Nog geen eigen thema's. Pas er een aan en bewaar het."))
                        .foregroundStyle(Color.quiet).frame(maxWidth: .infinity).padding(.vertical, 48)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 16)], spacing: 16) { ForEach(list) { card($0) } }
                // Quietly at the very end, under all themes.
                CoffeeNote(dutch: !Language.isEnglish).font(.callout).frame(maxWidth: .infinity).padding(.top, 6)
            }
            .padding(20)
        }
        .modifier(SaveTheme(store: store, isPresented: $naming))
        // Drop a theme to open it, or a picture to make a cursor of it, right from the first page.
        .dropDestination(for: URL.self) { urls, _ in
            let themes = urls.filter { $0.pathExtension.lowercased() == ThemeFile.ending }, pictures = urls.filter { !themes.contains($0) }
            if themes.reduce(false, { store.importTheme($1) || $0 }) { shelf = .own }
            if !pictures.isEmpty {
                SearchJumper.shared.part = .cursor
                SearchJumper.shared.drop = pictures
                customize()
            }
            return true
        }
        .fileImporter(isPresented: $opening, allowedContentTypes: [ThemeFile.type], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            if urls.reduce(false, { store.importTheme($1) || $0 }) { shelf = .own }
        }
        .alert(L("Naam veranderen"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L("Naam"), text: $newName)
            Button(L("Bewaar")) { if let renaming { store.rename(renaming, to: newName) } }
            Button(L("Annuleer"), role: .cancel) {}
        }
    }

    private func card(_ theme: Theme) -> some View {
        ThemeCard(store: store, theme: theme, selected: store.isCurrent(theme), change: { change(theme) }) { store.apply(theme) }
            .contextMenu {
                Button(L("Aanpassen…")) { change(theme) }
                Button(store.automation.favorites.contains(theme.id) ? L("Ster weghalen") : L("Ster geven")) { store.toggleFavorite(theme) }
                Button(L("Dupliceren")) { store.duplicate(theme) }
                if store.state.themes.contains(theme) {
                    Button(L("Naam veranderen…")) { newName = theme.name; renaming = theme }
                    Button(L("Delen als bestand…")) { store.export(theme) }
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

}

/// What is in use now, large.
private struct Hero: View {
    @ObservedObject var store: Store
    let isSaved: Bool
    let customize: () -> Void
    let save: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        let e = store.shownEffects
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Nu in gebruik")).font(.callout).foregroundStyle(Color.quiet)
                Text((store.state.themes.first { store.isCurrent($0) } ?? store.themes.first { store.isCurrent($0) }).map(store.title) ?? L("Jouw mix")).familyHeading(25).lineLimit(1)
                Text(store.summary).foregroundStyle(Color.quiet).lineLimit(1)
                HStack(spacing: 10) {
                    Button(action: customize) { Label(L("Aanpassen"), systemImage: "slider.horizontal.3") }.buttonStyle(.familyMain).explained(L("Verander de cursor, onscherpte, het spoor en de klik van dit thema."))
                    if !isSaved { Button(L("Bewaar als thema"), action: save).explained(L("Bewaar wat je nu ziet als eigen thema.")) }
                    // Your own theme can go to a friend straight from here; before, only a right click could.
                    if let own = store.state.themes.first(where: { store.isCurrent($0) }) {
                        Button { store.export(own) } label: { Label(L("Deel…"), systemImage: "square.and.arrow.up") }
                            .explained(L("Delen als bestand…"))
                    }
                    Button { store.surprise() } label: { Label(L("Verras me"), systemImage: "dice") }.explained(L("Kiest een willekeurige mix. Met ⌘Z ga je terug."))
                    // A safe way out while trying things: the plain macOS cursor, and ⌘Z brings the theme back.
                    if let plain = Catalog.theme(1), !store.isCurrent(plain) {
                        Button(L("Gewone cursor")) { store.apply(plain) }.buttonStyle(.link)
                            .explained(L("Terug naar de gewone macOS-cursor, zonder effecten. Met ⌘Z krijg je je thema terug."))
                    }
                }
                .controlSize(.large).fixedSize().padding(.top, 10)
            }
            .layoutPriority(1)
            EffectPreview(effects: e, face: store.previewFace, animates: hovering).frame(maxWidth: 340).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.leading, 22).frame(height: 156)
        .background(StageColors(effects: store.effects))
        .clipShape(RoundedRectangle(cornerRadius: 16)).contentShape(RoundedRectangle(cornerRadius: 16))
        .onHover { hovering = $0 }
    }
}

@MainActor extension Store {
    /// The effects as they show now: none at all while they are turned off.
    var shownEffects: EffectSettings {
        var e = effects
        if !e.enabled { e.blur = .off; e.trail = .none; e.click = .none }
        return e
    }
    /// The present look in a few words.
    var summary: String {
        let e = shownEffects
        let parts = [e.blur == .off ? nil : L("Bewegingsonscherpte"), e.trail == .none ? nil : L("Spoor") + ": " + e.trail.title, e.click == .none ? nil : L("Klik") + ": " + e.click.title].compactMap { $0 }
        return parts.isEmpty ? L("Zonder effecten") : parts.joined(separator: " · ")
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

private struct ThemeCard: View {
    let store: Store
    let theme: Theme
    let selected: Bool
    let change: () -> Void
    let action: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        let e = theme.effects, plain = theme.cursors.isEmpty && e.trail == .none, name = store.title(theme), starred = store.automation.favorites.contains(theme.id)
        let shape = RoundedRectangle(cornerRadius: 14)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                EffectPreview(effects: e, face: store.face(.arrow, Store.tinted(store.design(theme.cursors[CursorRole.arrow.rawValue]), theme.tint)), animates: hovering)
                    .frame(height: 124)
                    .background(LinearGradient(colors: plain ? [.primary.opacity(0.04), .primary.opacity(0.11)]
                                                   : [e.trailStart.color.opacity(0.12), e.trailEnd.color.opacity(0.28)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(selected ? Color.accent : .primary.opacity(hovering ? 0.2 : 0), lineWidth: selected ? 3 : 1))
                HStack(spacing: 6) {
                    Text(name).fontWeight(.semibold).lineLimit(1)
                    if selected { Image(systemName: "checkmark").font(.caption.bold()) }
                }
                .foregroundStyle(selected ? Color.accent : .primary)
                .padding(.leading, 4).padding(.trailing, 28).frame(height: 32)
            }
            .contentShape(Rectangle())
        }.explained(L("Zet dit thema aan. Met ⌘Z ga je terug."))
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .bottomTrailing) {
            Button { store.toggleFavorite(theme) } label: {
                Image(systemName: starred ? "star.fill" : "star").foregroundStyle(starred ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary)).frame(width: 28, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain).opacity(starred || hovering ? 1 : 0)
            .explained(L("Thema's met een ster gebruik je bij willekeurig wisselen en met de sneltoets voor het volgende thema."))
            .accessibilityLabel(name + ": " + (starred ? L("Ster weghalen") : L("Ster geven")))
        }
        .overlay(alignment: .topLeading) {
            Button(action: change) {
                Image(systemName: "slider.horizontal.3").frame(width: 28, height: 28).background(.regularMaterial, in: Circle()).padding(8).contentShape(Rectangle())
            }
            .buttonStyle(.plain).opacity(hovering ? 1 : 0).explained(L("Aanpassen")).accessibilityLabel(name + ": " + L("Aanpassen"))
        }
        .overlay(alignment: .topTrailing) {
            if store.state.themes.contains(theme) {
                Button { store.export(theme) } label: {
                    Image(systemName: "square.and.arrow.up").frame(width: 28, height: 28).background(.regularMaterial, in: Circle()).padding(8).contentShape(Rectangle())
                }
                .buttonStyle(.plain).opacity(hovering ? 1 : 0).explained(L("Delen als bestand…")).accessibilityLabel(name + ": " + L("Deel…"))
            }
        }
        .onHover { hovering = $0 }
    }
}

// MARK: Customize

struct CustomizeView: View {
    @ObservedObject var store: Store
    @ViewState var part = Part.cursor
    @ViewState private var naming = false
    @ObservedObject private var jumper = SearchJumper.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 16) {
                TryStage(store: store, isLow: g.size.height < 560) { naming = true }
                HStack(alignment: .top, spacing: 24) {
                    side.frame(width: 224)
                    VStack(spacing: 14) {
                        steps
                        Group {
                            switch part {
                            case .cursor: CursorsView(store: store)
                            case .effect: EffectsPart(store: store) { BlurView(store: store) }
                            case .trail: EffectsPart(store: store) { TrailView(store: store) }
                            case .click: ClickView(store: store)
                            }
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 16)
        }
        .modifier(SaveTheme(store: store, isPresented: $naming))
        .onAppear { take() }
        .onChange(of: jumper.part) { take() }
    }

    private func take() {
        guard let p = jumper.part else { return }
        part = p
        jumper.part = nil
    }

    /// The steps, each with what is chosen there now.
    private var steps: some View {
        HStack(spacing: 0) { ForEach(Part.allCases) { step($0) } }
            .padding(4).background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }

    private func step(_ p: Part) -> some View {
        let on = part == p, choice = choice(p)
        return Button { part = p } label: {
            VStack(spacing: 1) {
                Text("\(p.rawValue + 1)  " + p.title).fontWeight(.semibold).foregroundStyle(on ? Color.accent : .primary)
                Text(choice).font(.caption).foregroundStyle(Color.quiet)
            }
            .lineLimit(1).padding(.horizontal, 6)
            .frame(maxWidth: .infinity).frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 9).fill(on ? AnyShapeStyle(scheme == .dark ? Color(white: 0.24) : .white) : AnyShapeStyle(.clear)).shadow(color: .black.opacity(on ? 0.14 : 0), radius: 2, y: 1))
            .contentShape(Rectangle())
        }.explained(L("Open deze stap. Met rechts klikken maak je hem leeg."))
        .buttonStyle(.plain)
        .contextMenu { ForEach(pieces(p).filter(store.isUsed)) { q in Button(q == .sound ? L("Geluid weghalen") : L("Weghalen")) { store.remove(q) } } }
        .accessibilityLabel(L("Stap") + " \(p.rawValue + 1): " + p.title + ", " + choice).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pieces(_ p: Part) -> [Store.Piece] {
        switch p {
        case .cursor: return [.cursor]
        case .effect: return [.blur]
        case .trail: return [.trail]
        case .click: return [.click, .sound]
        }
    }

    private func choice(_ p: Part) -> String {
        let e = store.shownEffects
        switch p {
        case .cursor: return store.cursorsEnabled ? CursorRole.allCases.compactMap { store.design(for: $0) }.first.map(store.title) ?? "macOS" : "macOS"
        case .effect: return e.blur.title
        case .trail: return (e.trail == .emoji ? e.trailEmoji + " " : "") + e.trail.title
        case .click:
            let sound = e.clickSound.isEmpty || !e.enabled ? nil : L("Geluid")
            let effect = e.click == .none && sound != nil ? nil : (e.click == .emoji ? e.clickEmoji + " " : "") + e.click.title
            return [effect, sound].compactMap { $0 }.joined(separator: " + ")
        }
    }

    /// What everybody wants to change first.
    private var side: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let sizeReason = store.sizeReason, colorReason = store.colorReason
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("Grootte")).familyHeading(15)
                        Spacer()
                        Text("\(Int((store.scale * 100).rounded()))%").foregroundStyle(Color.quiet).monospacedDigit()
                    }
                    Slider(value: Binding(get: { store.scale }, set: { store.scale = ($0 * 20).rounded() / 20 }), in: 0.5...2.5) { Text(L("Grootte")) }.explained(L("Maakt je cursor groter of kleiner."))
                        .labelsHidden().disabled(sizeReason != nil)
                    if let sizeReason { Reason(sizeReason) }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(L("Kleur")).familyHeading(15)
                        Spacer()
                        if store.state.tint != nil { Button(L("Origineel")) { store.clearTint() }.buttonStyle(.link).explained(L("Geef de cursor zijn eigen kleuren terug.")) }
                    }
                    Group {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 10) {
                            ForEach(Array(Tint.choices.enumerated()), id: \.offset) { i, t in swatch(t, i) }
                        }
                        HStack {
                            Text(L("Eigen kleuren")).font(.callout).foregroundStyle(Color.quiet)
                            Spacer()
                            ColorPicker(L("Kleur 1"), selection: own(\.first), supportsOpacity: false).explained(L("Kies zelf de eerste kleur van je cursor."))
                            ColorPicker(L("Kleur 2"), selection: own(\.second), supportsOpacity: false).explained(L("Kies zelf de tweede kleur van je cursor."))
                        }
                        .labelsHidden()
                    }
                    .disabled(colorReason != nil).opacity(colorReason == nil ? 1 : 0.4)
                    if let colorReason { Reason(colorReason) }
                }
            }
            .padding(.vertical, 6).padding(.bottom, 14).padding(.horizontal, 2)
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
        }.explained(L("Geef je cursor deze kleuren. Met Origineel gaan ze terug."))
        .buttonStyle(.plain).accessibilityLabel(L("Kleur") + " \(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A place to try the cursor. It moves by itself until the mouse comes in; then the real one takes over.
struct TryStage: View {
    @ObservedObject var store: Store
    let isLow: Bool
    let save: () -> Void
    @Environment(\.colorScheme) private var scheme
    @ViewState var ground: Ground?
    @ViewState private var hovering = false
    @ViewState private var dot: CGPoint?
    @ViewState private var wallpaper: CGImage?
    @ViewState private var isMissing = false

    enum Ground: CaseIterable, Identifiable {
        case light, dark, busy
        var id: Self { self }
        var title: String { self == .light ? L("Lichte achtergrond") : self == .dark ? L("Donkere achtergrond") : L("Je eigen bureaublad") }
    }

    var body: some View {
        let ground = ground ?? (scheme == .dark ? .dark : .light), isSaved = store.themes.contains { store.isCurrent($0) }
        // Without effects of its own the real mouse shows less than the example, so the example stays.
        let live = hovering && store.effectsBlocker == nil && store.cursorBlocker == nil
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                if !isLow { Text(store.themes.first { store.isCurrent($0) }.map { L("Thema") + ": " + store.title($0) } ?? L("Jouw mix, nog niet bewaard")).font(.callout).foregroundStyle(Color.quiet).lineLimit(1) }
                Text(L("Probeer het hier")).familyHeading(isLow ? 19 : 25)
                if !isLow { Text(L("Beweeg, klik en sleep. De stip laat zien waar je klikt.")).foregroundStyle(Color.quiet).lineLimit(1) }
                HStack(spacing: 10) {
                    Button(L("Bewaar als thema"), action: save).buttonStyle(.familyMain).disabled(isSaved).explained(isSaved ? L("Dit thema is al bewaard.") : L("Bewaar wat je nu ziet als eigen thema."))
                    Button { store.surprise() } label: { Label(L("Verras me"), systemImage: "dice") }.explained(L("Kiest een willekeurige mix. Met ⌘Z ga je terug."))
                }
                .controlSize(isLow ? .regular : .large).fixedSize().padding(.top, isLow ? 4 : 10)
            }
            .layoutPriority(1)
            EffectPreview(effects: store.shownEffects, face: store.previewFace, animates: !live, pressed: store.pressedFace)
                .frame(maxWidth: 320).frame(maxWidth: .infinity, alignment: .trailing).opacity(live ? 0 : 1)
            VStack(spacing: 4) { ForEach(Ground.allCases) { choice($0, ground == $0) } }
                .padding(4).background(.regularMaterial, in: Capsule()).padding(.horizontal, 14)
        }
        .padding(.leading, 22).frame(height: isLow ? 104 : 150)
        .background(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                backdrop(ground)
                if let dot { Circle().fill(.red).overlay(Circle().strokeBorder(.white, lineWidth: 1)).frame(width: 7, height: 7).position(dot).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { dot = $0.location })
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .environment(\.colorScheme, ground == .dark ? .dark : ground == .light ? .light : scheme)
        .task(id: ground) { if ground == .busy { wallpaper = await Wallpaper.load(); isMissing = wallpaper == nil } }
        .onHover { hovering = $0; if !$0 { dot = nil } }
    }

    @ViewBuilder private func backdrop(_ g: Ground) -> some View {
        switch g {
        case .light: ZStack { Color.white; StageColors(effects: store.effects) }
        case .dark: ZStack { Color(white: 0.1); StageColors(effects: store.effects) }
        case .busy:
            if let wallpaper {
                let haze = scheme == .dark ? Color.black : .white
                Image(decorative: wallpaper, scale: 1).resizable().aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    .overlay(LinearGradient(colors: [haze.opacity(0.8), haze.opacity(0.6), haze.opacity(0)], startPoint: .leading, endPoint: UnitPoint(x: 0.6, y: 0.5)))
            } else if isMissing { pattern } else { Color(nsColor: .windowBackgroundColor); StageColors(effects: store.effects) }
        }
    }

    /// For when the wallpaper cannot be read.
    private var pattern: some View {
            // Stripes and spots in many tones, like a photo or a full page. Calm under the text.
            Canvas { c, size in
                c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [Color(red: 0.62, green: 0.78, blue: 0.95), Color(red: 0.98, green: 0.8, blue: 0.62)]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                var random = SeededRandom()
                for i in 0..<46 {
                    let d = Double.random(in: 14...70, using: &random), x = Double.random(in: 0...1, using: &random) * size.width, y = Double.random(in: 0...1, using: &random) * size.height
                    c.fill(i % 3 == 0 ? Path(CGRect(x: x, y: y, width: d * 1.6, height: d * 0.3)) : Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                           with: .color(Color(hue: Double.random(in: 0...1, using: &random), saturation: 0.6, brightness: i % 4 == 0 ? 0.25 : 0.95).opacity(0.6)))
                }
                c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [.white.opacity(0.9), .white.opacity(0.85), .white.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: size.width * 0.72, y: 0)))
            }
    }

    private func choice(_ g: Ground, _ on: Bool) -> some View {
        Button { ground = g } label: {
            Circle().fill(g == .light ? AnyShapeStyle(.white) : g == .dark ? AnyShapeStyle(Color(white: 0.12)) : AnyShapeStyle(AngularGradient(colors: [.orange, .pink, .blue, .green, .orange], center: .center)))
                .overlay(Circle().strokeBorder(.gray.opacity(0.4), lineWidth: 0.5))
                .frame(width: 18, height: 18).padding(3).overlay(Circle().strokeBorder(on ? Color.accent : .clear, lineWidth: 2)).contentShape(Circle())
        }
        .buttonStyle(.plain).explained(L("Probeer je cursor op deze achtergrond.")).accessibilityLabel(g.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Cursors

struct CursorsView: View {
    @ObservedObject var store: Store
    @ObservedObject private var jumper = SearchJumper.shared
    @ViewState private var role = CursorRole.arrow
    @ViewState private var making: Making?
    @ViewState private var importing = false
    @ViewState private var showsAnimation = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Picker(L("Cursor voor"), selection: $role) { ForEach(CursorRole.allCases) { Text($0.title).tag($0) } }.explained(L("Kies voor welke cursor je hieronder iets kiest: pijl, hand of tekst."))
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Toggle(L("Overal mijn cursor"), isOn: Binding(get: { store.everywhere }, set: { store.everywhere = $0 }))
                            .toggleStyle(.switch).controlSize(.small)
                            .disabled(store.cursorBlocker != nil || store.design(for: .arrow) == nil)
                            .explained(store.design(for: .arrow) == nil ? L("Kies eerst een eigen pijl.") : L("Gebruik je pijl ook waar macOS een andere cursor zou tonen, zoals bij links, tekst en vensterranden."))
                        Text(store.design(for: .arrow) == nil ? L("Kies eerst een eigen pijl.") : L("Je pijl ook bij links, tekst en vensterranden."))
                            .font(.caption).foregroundStyle(Color.quiet)
                    }
                }
                if let b = store.cursorBlocker { BlockerRow(blocker: b) }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L("Maak je eigen cursor")).familyHeading(15).accessibilityAddTraits(.isHeader)
                        Text(L("of sleep een foto of Windows-cursor hierheen")).font(.callout).foregroundStyle(Color.quiet).lineLimit(1)
                    }
                    .explained(L("Elke maat foto of GIF werkt: Curviko maakt hem passend. Het mooist is vierkant, vanaf 256 × 256 pixels. Je kunt bestanden, ook Windows-cursors (.cur en .ani), hierheen slepen."))
                    HStack(spacing: 10) {
                        MakeButton(title: "Emoji", symbol: "face.smiling") { making = Making() }.explained(L("Maak een cursor van een emoji."))
                        MakeButton(title: L("Foto of GIF"), symbol: "photo") { importing = true }.explained(L("Maak een cursor van een foto of GIF van je Mac."))
                        MakeButton(title: L("Vorm"), symbol: "square.on.circle") {
                            making = Making(design: .shape(L("Mijn vorm"), role == .hand ? .hand : role == .text ? .beam : .arrow, 0x7C5CFF, 0x21D4FD, role: role))
                        }.explained(L("Maak een cursor van een vorm in je eigen kleuren."))
                        MakeButton(title: "Pixel art", symbol: "squareshape.split.3x3") {
                            making = Making(design: CursorDesign(name: L("Mijn cursor"), source: .pixels(PixelArt()), hotspot: .zero, role: role))
                        }.explained(L("Teken je eigen cursor, pixel voor pixel."))
                    }
                }
                if store.state.cursorsEnabled, let d = store.design(for: role) { animation(d) }
                let all = store.designs(for: role), own = all.filter(store.isOwn), ready = all.filter { !store.isOwn($0) }
                list(L("Klaar om te gebruiken")) {
                    CursorCard(title: store.standIn(for: role) == nil ? "macOS" : L("Zelfde als pijl"), face: store.face(role, Store.tinted(store.standIn(for: role), store.state.tint)), selected: store.design(for: role) == nil, edit: nil) { store.assign(nil, to: role) }
                    ForEach(own) { card($0) }
                    ForEach(ready.filter { Catalog.isLoose($0) && !$0.isPixels }) { card($0) }
                }
                if role == .arrow { list("Pixel art") { ForEach(ready.filter { Catalog.isLoose($0) && $0.isPixels }) { card($0) } } }
                list(L("Uit thema's")) { ForEach(ready.filter { !Catalog.isLoose($0) }) { card($0) } }
            }
            .padding(.bottom, 20)
        }
        .dropDestination(for: URL.self) { urls, _ in add(urls) }
        // Pictures dropped on the page Themes arrive here.
        .onAppear { takeDrop() }
        .onChange(of: jumper.drop) { takeDrop() }
        .fileImporter(isPresented: $importing, allowedContentTypes: UTType.pictures,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls) }
        }
        .sheet(item: $making) { m in MakerView(store: store, role: role, design: m.design, part: m.part) { making = nil } }
    }

    private func list<C: View>(_ title: String, @ViewBuilder _ cards: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).familyHeading(15).accessibilityAddTraits(.isHeader)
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
        return Panel(title: L("Animatie"), isOpen: $showsAnimation) {
            PlayControls(source: d.source, canSpin: isSticker || isCentered, play: Binding(get: { d.play ?? Playback() }, set: { new in store.adjust(d, for: role) { $0.play = new == Playback() ? nil : new } }))
            Divider()
            HStack(spacing: 12) {
                if let f = tinted.whenIdle.flatMap({ CursorFace($0) }) { FaceView(face: f, side: 36) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Als je stilstaat"))
                    Text(d.idle == nil ? L("Laat iets anders zien als je de muis even niet beweegt.") : L("Na") + " \(Int(d.idleAfter ?? CursorDesign.idleDelay)) " + L("seconden"))
                        .font(.caption).foregroundStyle(Color.quiet)
                }
                Spacer()
                Button(d.idle == nil ? L("Kies…") : L("Aanpassen…")) { making = Making(design: store.editable(tinted), part: .idle) }.explained(L("Kies een beeld voor als je de muis even stilhoudt."))
                if d.idle != nil { Button(L("Verwijderen")) { store.removeIdle(d) }.explained(L("Haal het stilstandbeeld weg.")) }
            }
            if d.idle != nil, store.hiddenBeforeRest != nil {
                HStack {
                    Reason(L("Dit zie je nu niet: de cursor verbergt zich al na") + " \(Int(store.prefs.tools.hideAfter)) " + L("seconden") + ".")
                    Spacer()
                    Button(L("Verberg later")) { store.hideAfterRest() }.controlSize(.small).explained(L("Verbergt de cursor pas na je stilstandbeeld."))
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
    private func takeDrop() {
        guard let urls = jumper.drop else { return }
        jumper.drop = nil
        role = .arrow
        _ = add(urls)
    }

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
                Image(systemName: symbol)
                Text(title).fontWeight(.medium).lineLimit(1).fixedSize()
            }
            .foregroundStyle(Color.accent)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(Color.accent.opacity(hovering ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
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
                Text(title).font(.callout.weight(selected ? .semibold : .regular)).foregroundStyle(selected ? Color.accent : .primary).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 8)
            .modifier(Card(selected: selected, hovering: hovering))
        }.explained(L("Gebruik deze cursor. Met ⌘Z ga je terug."))
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if let edit {
                Button(action: edit) { Image(systemName: "pencil").padding(8).contentShape(Rectangle()) }
                    .buttonStyle(.borderless).opacity(hovering ? 1 : 0).explained(L("Aanpassen")).accessibilityLabel(title + ": " + L("Aanpassen"))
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
            .padding(.bottom, 20)
        }
    }
}

/// A titled box with settings.
struct Panel<Content: View>: View {
    let title: String
    /// With this, the box opens and closes with a click on its title.
    var isOpen: Binding<Bool>?
    /// With this, a button tells what a picture for this effect needs.
    var info: EffectArt.Place?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let isOpen {
                Button { isOpen.wrappedValue.toggle() } label: {
                    HStack {
                        Text(title).familyHeading(15)
                        Spacer()
                        Image(systemName: "chevron.right").rotationEffect(.degrees(isOpen.wrappedValue ? 90 : 0)).foregroundStyle(Color.quiet)
                    }
                    .contentShape(Rectangle())
                }.explained(L("Klap dit open of dicht."))
                .buttonStyle(.plain).accessibilityValue(isOpen.wrappedValue ? L("open") : L("dicht"))
            } else {
                HStack {
                    Text(title).familyHeading(15)
                    Spacer()
                    if let info { ArtInfoButton(place: info) }
                }
            }
            if isOpen?.wrappedValue ?? true { content }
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
    func slider(_ title: String, _ key: WritableKeyPath<EffectSettings, Double>, _ range: ClosedRange<Double>, _ unit: DetailUnit, help: String) -> some View {
        DetailSlider(title: title, value: bind(key), range: range, unit: unit, help: help)
    }
}

private let tileColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

struct BlurView: View {
    @ObservedObject var store: Store
    @ViewState private var importing = false

    var body: some View {
        let e = store.effects, face = store.tileFace
        Panel(title: L("Bewegingsonscherpte"), info: .blur) {
            Text(L("Vervaagt je cursor bij snelle bewegingen, zoals in een film.")).foregroundStyle(Color.quiet)
            LazyVGrid(columns: tileColumns, spacing: 10) {
                ForEach(BlurLevel.allCases) { level in
                    let look = changed(e.only(.blur)) { if level == .custom { $0.tuneBlur(); $0.blurImage = "" } else { $0.blur = level } }
                    EffectTile(title: level.title, effects: look, face: face, selected: e.blur == level && e.art(.blur) == nil) {
                        store.effects = changed(e) { if level == .custom { $0.tuneBlur(); $0.blurImage = "" } else { $0.blur = level } }
                    }
                }
                ArtTiles(store: store, place: .blur, face: face) { importing = true }
            }
            ArtReport(store: store, place: .blur)
        }
        .modifier(TakesArt(store: store, place: .blur, isChoosing: $importing))
        if e.blur != .off {
            Details(store: store, place: .blur) {
                if e.blur != .custom { Text(L("Verschuif iets, dan maak je er je eigen versie van.")).font(.callout).foregroundStyle(Color.quiet) }
                slider(L("Lengte"), \.blurTime, 0.01...0.3, .milliseconds, preset: e.blur.shutter, help: L("Hoeveel van de beweging je terugziet."))
                slider(L("Sterkte"), \.blurStrength, 0.05...1, .words(L("zwak"), L("sterk")), preset: e.blur.opacity, help: L("Hoe duidelijk de waas is."))
                slider(L("Ruimte ertussen"), \.blurGap, 1...40, .points, preset: 2.5, help: L("Klein is een zachte waas, groot zijn losse plaatjes."))
                slider(L("Grootte aan het eind"), \.blurTail, 0...2, .words(L("smal"), L("breed")), preset: 1, help: L("Laat de waas smaller of juist breder worden."))
                slider(L("Begint bij snelheid"), \.blurFrom, 0...2000, .speed, preset: 250, help: L("Hoger: alleen bij snelle bewegingen."))
                if e.art(.blur) != nil { store.slider(L("Grootte van het plaatje"), \.blurImageSize, 0.3...4, .words(L("klein"), L("groot")), help: L("Hoe groot je eigen plaatje in de waas is.")) }
                SettingRow(title: L("Eén kleur")) {
                    if e.blur == .custom, e.blurTinted { ColorPicker(L("Kleur"), selection: store.color(\.blurColor), supportsOpacity: false).explained(L("De kleur van de waas.")) }
                    Toggle(L("Eén kleur"), isOn: Binding(get: { e.blur == .custom && e.blurTinted }, set: { on in store.effects = changed(e) { $0.tuneBlur(); $0.blurTinted = on } })).toggleStyle(.switch).controlSize(.small).explained(L("Geeft de waas één kleur in plaats van de kleuren van je cursor."))
                }
            }
        }
    }

    /// Shows the value of a ready-made blur too. Moving it makes the blur your own.
    private func slider(_ title: String, _ key: WritableKeyPath<EffectSettings, Double>, _ range: ClosedRange<Double>, _ unit: DetailUnit, preset: Double, help: String) -> some View {
        DetailSlider(title: title, value: Binding(get: { store.effects.blur == .custom ? store.effects[keyPath: key] : preset }, set: { new in store.effects = changed(store.effects) { $0.tuneBlur(); $0[keyPath: key] = new } }), range: range, unit: unit, help: help)
    }
}

struct TrailView: View {
    @ObservedObject var store: Store
    @ViewState private var importing = false

    var body: some View {
        let e = store.effects, face = store.tileFace, loose = [.comet, .sparkles, .stars, .bubbles, .emoji, .image].contains(e.trail)
        Panel(title: L("Spoor"), info: .trail) {
            LazyVGrid(columns: tileColumns, spacing: 10) {
                ForEach(TrailStyle.drawn) { style in
                    EffectTile(title: style.title, effects: changed(e) { $0.trail = style; $0.blur = .off; $0.click = .none }, face: face,
                               selected: e.trail == style) { store.effects.trail = style }
                }
                ArtTiles(store: store, place: .trail, face: face) { importing = true }
            }
            if e.trail == .emoji { EmojiRow(choices: Store.trailEmoji, selection: store.bind(\.trailEmoji)) }
            ArtReport(store: store, place: .trail)
        }
        .modifier(TakesArt(store: store, place: .trail, isChoosing: $importing))
        if e.trail != .none {
            Details(store: store, place: .trail) {
                store.slider(L("Lengte"), \.trailLife, 0.1...2, .milliseconds, help: L("Hoe lang het spoor achter je cursor blijft."))
                if e.trail != .ghosts { store.slider(e.trail == .emoji || e.trail == .image ? L("Grootte") : L("Dikte"), \.trailWidth, 2...48, .points, help: L("Hoe breed het spoor is.")) }
                store.slider(L("Zichtbaarheid"), \.trailOpacity, 0.1...1, .words(L("doorzichtig"), L("vol")), help: L("Hoe goed je het spoor ziet."))
                if ![.ghosts, .bubbles].contains(e.trail) { store.slider(L("Wordt kleiner"), \.trailTaper, 0...1.4, .words(L("gelijk"), L("spits")), help: L("Laat het spoor naar het eind dunner worden.")) }
                if e.trail != .line { store.slider(L("Ruimte ertussen"), \.trailGap, 0.3...5, .words(L("klein"), L("groot")), help: L("Hoeveel ruimte er tussen de stukjes van het spoor zit.")) }
                if loose { store.slider(L("Zwalkt opzij"), \.trailSpread, 0...4, .words(L("recht"), L("wild")), help: L("Hoe ver de stukjes opzij dwarrelen.")) }
                if loose { store.slider(L("Valt of stijgt"), \.trailFall, -400...400, .signed, help: L("Links stijgen de stukjes op, rechts vallen ze naar beneden.")) }
                if e.trail == .image {
                    SettingRow(title: L("Wijst met de muis mee")) { Toggle(L("Wijst met de muis mee"), isOn: store.bind(\.trailAims)).toggleStyle(.switch).controlSize(.small) }.explained(L("Draait de plaatjes in het spoor mee met de richting waarin je beweegt."))
                }
                if e.trail == .emoji || (e.trail == .image && !e.trailAims) { store.slider(L("Scheef gezet"), \.trailTurn, 0...4, .words(L("recht"), L("scheef")), help: L("Hoe scheef elk plaatje in het spoor staat.")) }
                if ![.ghosts, .emoji, .image].contains(e.trail) {
                    SettingRow(title: L("Regenboog")) { Toggle(L("Regenboog"), isOn: store.bind(\.rainbow)).toggleStyle(.switch).controlSize(.small) }.explained(L("Laat het spoor door alle kleuren lopen."))
                    if !e.rainbow {
                        SettingRow(title: L("Eigen spoorkleuren")) {
                            ColorPicker(L("Beginkleur"), selection: store.color(\.trailStart), supportsOpacity: false).explained(L("De kleur vlak achter je cursor."))
                            ColorPicker(L("Eindkleur"), selection: store.color(\.trailEnd), supportsOpacity: false).explained(L("De kleur aan het eind van het spoor."))
                        }
                    }
                }
            }
        }
    }
}

/// All sliders of one effect, with a way back. Closed at first, so the step stays calm; it remembers what you chose.
private struct Details<Content: View>: View {
    @ObservedObject var store: Store
    let place: EffectArt.Place
    let content: Content
    @AppStorage private var isOpen: Bool
    init(store: Store, place: EffectArt.Place, @ViewBuilder content: () -> Content) {
        (self.store, self.place, self.content) = (store, place, content())
        _isOpen = AppStorage(wrappedValue: false, "more-\(place.rawValue)")
    }
    var body: some View {
        Panel(title: L("Meer"), isOpen: $isOpen) {
            content
            HStack { Spacer(); Button(L("Standaardwaarden")) { store.resetDetails(place) }.controlSize(.small).disabled(place == .blur && store.effects.blur != .custom).explained(L("Zet de schuifjes hierboven terug zoals ze waren.")) }
        }
    }
}

/// How the value next to a slider is written.
enum DetailUnit {
    case percent, points, milliseconds, speed, count, signed, turns
    /// A percentage with plain words at the two ends (from low to high); the number stays in the tooltip.
    case words(String, String)
    @MainActor func text(_ v: Double) -> String {
        switch self {
        case .percent, .words: return "\(Int((v * 100).rounded()))%"
        case .points: return "\(Int(v.rounded())) pt"
        case .milliseconds: return v < 1 ? "\(Int((v * 1000).rounded())) ms" : String(format: "%.1f s", v)
        case .speed: return "\(Int(v.rounded())) pt/s"
        case .count: return "\(Int(v.rounded()))"
        case .signed: return v.rounded() == 0 ? "0" : String(format: "%+.0f", v)
        case .turns: return String(format: abs(v) < 0.05 ? "0×" : "%+.1f×", v)
        }
    }
    /// Plain words for the two ends, for units a newcomer does not read easily (ms, pt, pt/s). The number stays in the tooltip.
    @MainActor var ends: (low: String, high: String)? {
        switch self {
        case .milliseconds: return (L("kort"), L("lang"))
        case .points: return (L("klein"), L("groot"))
        case .speed: return (L("langzaam"), L("snel"))
        case .words(let low, let high): return (low, high)
        default: return nil
        }
    }
}

struct DetailSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: DetailUnit
    /// What changes when you move it, shown when the mouse rests on it.
    let help: String
    var body: some View {
        SettingRow(title: title) {
            if let ends = unit.ends {
                Text(ends.low).font(.caption).foregroundStyle(Color.quiet).frame(width: 52, alignment: .trailing)
                Slider(value: $value, in: range) { Text(title) }.frame(width: 200).explained(help + " (" + unit.text(value) + ")").accessibilityValue(unit.text(value))
                Text(ends.high).font(.caption).foregroundStyle(Color.quiet).frame(width: 66, alignment: .leading)
            } else {
                Slider(value: $value, in: range) { Text(title) }.frame(width: 200).explained(help)
                Text(unit.text(value)).font(.callout).foregroundStyle(Color.quiet).monospacedDigit().frame(width: 66, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct ClickView: View {
    @ObservedObject var store: Store
    @ViewState private var editing: CursorDesign?
    @ViewState private var importing = false

    var body: some View {
        let e = store.effects, face = store.tileFace, arrow = store.design(for: .arrow), blocked = store.cursorBlocker
        EffectsPart(store: store, above: {
            Panel(title: L("Andere afbeelding als je klikt")) {
                if let blocked { BlockerRow(blocker: blocked, isCard: false) } else if let arrow {
                    HStack(spacing: 16) {
                        picture(L("Bewegen"), CursorFace(Store.tinted(arrow, store.state.tint) ?? arrow))
                        Image(systemName: "arrow.right").foregroundStyle(Color.quiet)
                        picture(L("Klik"), (Store.tinted(arrow, store.state.tint) ?? arrow).whenPressed.flatMap { CursorFace($0) })
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Je cursor wisselt zolang je de muisknop indrukt.")).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Button(arrow.pressed == nil ? L("Kies…") : L("Aanpassen…")) { editing = store.editable(Store.tinted(arrow, store.state.tint) ?? arrow) }.explained(L("Kies een beeld dat je ziet zolang je de muisknop indrukt."))
                                if arrow.pressed != nil { Button(L("Verwijderen")) { store.removePressed(arrow) }.explained(L("Haal het klikbeeld weg.")) }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    SettingRow(title: L("Cursorgrootte bij klikken")) {
                        Text("\(Int((e.pressScale * 100).rounded()))%").foregroundStyle(Color.quiet).monospacedDigit()
                        Slider(value: Binding(get: { e.pressScale }, set: { store.effects.pressScale = ($0 * 20).rounded() / 20 }), in: 0.5...1.5) { Text(L("Cursorgrootte bij klikken")) }.frame(width: 190).explained(L("Maakt je cursor kleiner of groter zolang je klikt."))
                    }
                } else {
                    Text(L("Kies eerst bij stap 1 een eigen cursor.")).foregroundStyle(Color.quiet)
                }
            }
        }) {
            Panel(title: L("Effect bij het klikken"), info: .click) {
                LazyVGrid(columns: tileColumns, spacing: 10) {
                    ForEach(ClickStyle.drawn) { style in
                        EffectTile(title: style.title, effects: changed(e) { $0.click = style; $0.blur = .off; $0.trail = .none }, face: face,
                                   selected: e.click == style) { store.effects.click = style }
                    }
                    ArtTiles(store: store, place: .click, face: face) { importing = true }
                }
                if e.click == .emoji { EmojiRow(choices: Store.clickEmoji, selection: store.bind(\.clickEmoji)) }
                ArtReport(store: store, place: .click)
            }
            .modifier(TakesArt(store: store, place: .click, isChoosing: $importing))
            if e.click != .none {
                let isPicture = e.click == .emoji || e.click == .image, flies = [.burst, .rays, .confetti, .emoji].contains(e.click) || (e.click == .image && e.clickEmojiCount >= 1.5)
                Details(store: store, place: .click) {
                    store.slider(L("Grootte"), \.clickSize, 0.3...4, .words(L("klein"), L("groot")), help: L("Hoe groot het effect bij een klik is."))
                    store.slider(L("Duur"), \.clickLife, 0.3...4, .words(L("kort"), L("lang")), help: L("Hoe lang het effect na een klik te zien is."))
                    store.slider(L("Zichtbaarheid"), \.clickOpacity, 0.1...1, .words(L("doorzichtig"), L("vol")), help: L("Hoe goed je het klikeffect ziet."))
                    if [.ring, .echo, .square, .rays].contains(e.click) { store.slider(L("Dikte"), \.clickWidth, 1...14, .points, help: L("Hoe dik de lijnen van het klikeffect zijn.")) }
                    if [.burst, .rays, .confetti].contains(e.click) { store.slider(L("Aantal"), \.clickCount, 3...30, .count, help: L("Hoeveel stukjes er bij een klik wegvliegen.")) }
                    if isPicture { store.slider(L("Aantal"), \.clickEmojiCount, 1...10, .count, help: L("Hoeveel plaatjes er bij een klik verschijnen.")) }
                    if flies { store.slider(L("Vliegt hoe ver"), \.clickSpread, 0...3, .words(L("dichtbij"), L("ver")), help: L("Hoe ver de stukjes van je klik wegvliegen.")) }
                    if isPicture || flies { store.slider(L("Valt of stijgt"), \.clickFall, -300...300, .signed, help: L("Links stijgen de stukjes op, rechts vallen ze naar beneden.")) }
                    if isPicture || e.click == .burst || e.click == .rays { store.slider(L("Draait rond"), \.clickSpin, -2...2, .turns, help: L("Laat het effect linksom of rechtsom draaien.")) }
                    if !isPicture {
                        SettingRow(title: L("Elke klik een andere kleur")) { Toggle(L("Elke klik een andere kleur"), isOn: store.bind(\.clickRainbow)).toggleStyle(.switch).controlSize(.small) }.explained(L("Geeft elke klik een nieuwe kleur."))
                        if !e.clickRainbow {
                            SettingRow(title: L("Eigen klikkleur")) { ColorPicker(L("Klikkleur"), selection: store.color(\.clickColor), supportsOpacity: false) }.explained(L("De kleur van het klikeffect."))
                            SettingRow(title: L("Andere kleur bij rechts klikken")) {
                                if e.clickRightOwn { ColorPicker(L("Andere kleur bij rechts klikken"), selection: store.color(\.clickRightColor), supportsOpacity: false).explained(L("De kleur bij een klik met rechts.")) }
                                Toggle(L("Andere kleur bij rechts klikken"), isOn: store.bind(\.clickRightOwn)).toggleStyle(.switch).controlSize(.small).explained(L("Geeft een klik met rechts een eigen kleur."))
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
            Group { if let face { FaceView(face: face, side: 56) } else { Image(systemName: "plus").font(.title2).foregroundStyle(Color.quiet).frame(width: 56, height: 56) } }
                .padding(8).background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.caption).foregroundStyle(Color.quiet)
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
                }.explained(L("Het geluid bij elke klik. Je hoort het meteen."))
                .fixedSize()
                Button(L("Eigen geluid…"), action: choose).explained(L("Kies een geluid van je Mac."))
            }
            if !e.clickSound.isEmpty {
                SettingRow(title: L("Volume")) { Slider(value: store.bind(\.clickVolume), in: 0.05...1) { Text(L("Volume")) } onEditingChanged: { if !$0 { play() } }.frame(width: 240) }.explained(L("Hoe hard het klikgeluid is."))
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
                }.explained(L("Gebruik deze emoji."))
                .accessibilityAddTraits(selection == e ? .isSelected : [])
            }
            Button { choosing = true } label: { Image(systemName: "plus.circle").font(.title2).frame(width: 36, height: 36).contentShape(Rectangle()) }
                .explained(L("Kies een andere emoji")).accessibilityLabel(L("Kies een andere emoji"))
                .popover(isPresented: $choosing, arrowEdge: .bottom) {
                    EmojiPicker { selection = $0; choosing = false }.padding(14).frame(width: 400, height: 420)
                }
        }
        .buttonStyle(.plain)
    }
}

struct EffectTile: View {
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
                Text(title).font(.callout.weight(selected ? .semibold : .regular)).foregroundStyle(selected ? Color.accent : .primary).lineLimit(1).padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity)
            .modifier(Card(selected: selected, hovering: hovering))
        }.explained(L("Kies dit effect. Je ziet het meteen bovenaan."))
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
            Section {
                AppStylePicker(store: store).explained(L("De kleuren van dit venster. Je cursors veranderen niet."))
                Picker(L("Weergave"), selection: pref(\.mode)) { ForEach(Preferences.Mode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented).explained(L("Licht, donker of zoals macOS."))
                LabeledContent(L("Accentkleur")) {
                    HStack(spacing: 6) {
                        accent(nil, 0)
                        ForEach(Array(Preferences.accents.enumerated()), id: \.offset) { i, c in accent(c, i + 1) }
                    }
                }
                Picker(L("Effect"), selection: pref(\.uiEffect)) { ForEach(UIEffect.allCases) { Text($0.title).tag($0) } }.explained(L("Iets dat achter dit venster beweegt, zoals sneeuw."))
            } header: { Text(L("Stijl van de app")) } footer: { Text(L("Alleen dit venster verandert, je cursors en effecten niet.")) }
            .id("style")
            Section(L("Algemeen")) {
                Picker(L("Taal"), selection: pref(\.language)) { ForEach(Language.allCases) { Text($0.title).tag($0) } }.explained(L("De taal van Curviko."))
                LabeledContent(L("Hoe werkt Curviko?")) { Button(L("Leid me rond")) { Tour.shared.start() }.explained(L("Een korte rondleiding langs de pagina's.")) }
                Toggle(L("Openen bij inloggen"), isOn: Binding(get: { store.launchAtLogin }, set: { store.launchAtLogin = $0 })).explained(L("Start Curviko vanzelf als je Mac opstart."))
                Toggle(L("Toon dit venster bij het starten"), isOn: pref(\.windowAtLaunch)).explained(L("Opent dit venster als Curviko start. Uit: Curviko start stil."))
                Toggle(isOn: pref(\.menuIcon)) {
                    Text(L("Pictogram in de menubalk"))
                    Text(L("Zonder pictogram open je dit venster door Curviko nog eens te starten."))
                }.explained(L("Toont Curviko in de menubalk bovenin je scherm."))
            }
            .id("general")
            Section(L("Cursor")) {
                Toggle(L("Gebruik eigen cursors"), isOn: Binding(get: { store.cursorsEnabled }, set: { store.cursorsEnabled = $0 })).explained(L("Uit: je ziet weer de gewone macOS-cursor. Effecten blijven."))
                let off = !store.cursorsEnabled || store.design(for: .arrow) == nil
                Toggle(isOn: Binding(get: { store.everywhere }, set: { store.everywhere = $0 })) {
                    Text(L("Overal mijn cursor"))
                    Text(off ? (store.cursorsEnabled ? L("Kies eerst een eigen pijl.") : L("Eigen cursors staan uit.")) : L("Je pijl ook bij links, tekst en vensterranden."))
                }.explained(L("Gebruikt je pijl ook bij links, tekst en vensterranden."))
                .disabled(off)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Zie je ergens toch de gewone pijl?"))
                        Text(L("Zet je cursor opnieuw neer. Curviko doet dit ook vanzelf als je van app wisselt.")).font(.caption).foregroundStyle(Color.quiet)
                    }
                    Spacer()
                    Button(L("Herstel cursor")) { store.repairCursors() }.explained(L("Zet je eigen cursor opnieuw neer."))
                }
                .disabled(!store.cursorsEnabled)
            }
            .id("cursor")
            Section(L("Effecten")) {
                Toggle(L("Toon effecten"), isOn: Binding(get: { store.effects.enabled }, set: { store.effects.enabled = $0 })).explained(L("Uit: geen onscherpte, spoor of klikeffect. Je cursor blijft."))
                Toggle(isOn: Binding(get: { store.effects.pauseInFullScreen }, set: { store.effects.pauseInFullScreen = $0 })) {
                    Text(L("Pauzeer effecten in schermvullende apps"))
                    if store.mode == .presentation { Text(L("De presentatiestand staat aan en werkt daar juist wel.")) }
                }.explained(L("Geen effecten in games en video's die het hele scherm vullen."))
                .disabled(store.mode == .presentation)
                Toggle(isOn: Binding(get: { store.prefs.saveEnergy }, set: { on in
                    var p = store.prefs
                    p.saveEnergy = on
                    if on, p.battery == .save { p.battery = .same }
                    store.prefs = p
                })) {
                    Text(L("Energie besparen"))
                    Text(L("Tekent effecten met hooguit 60 beelden per seconde."))
                }.explained(L("Gebruikt minder stroom; effecten bewegen iets minder soepel."))
                Picker(L("Op de batterij"), selection: pref(\.battery)) {
                    // Saving energy all the time already covers the battery.
                    ForEach(BatteryMode.allCases.filter { $0 != .save || !store.prefs.saveEnergy }) { Text($0.title).tag($0) }
                }.explained(L("Wat Curviko doet als je Mac niet aan de lader zit."))
                if NSScreen.screens.count > 1 || store.prefs.mainScreenOnly { Toggle(L("Alleen op het hoofdscherm"), isOn: pref(\.mainScreenOnly)).explained(L("Effecten alleen op je hoofdscherm, niet op andere schermen.")) }
            }
            .id("effects")
            Section {
                HStack {
                    Button(L("Exporteer…"), action: export).explained(L("Bewaar al je cursors, thema's en instellingen in één bestand."))
                    Button(L("Importeer…"), action: chooseImport).explained(L("Haal alles terug uit een reservekopie. Curviko vraagt het eerst."))
                    Spacer()
                    Button(L("Alles terug naar het begin…"), role: .destructive) { resetting = true }.explained(L("Wist je eigen cursors en thema's. Curviko vraagt het eerst."))
                }
            } header: { Text(L("Reservekopie")) } footer: { Text(L("Alle eigen cursors, thema's en instellingen in één bestand.")) }
            .id("backup")
            Section(L("Over Curviko")) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Curviko " + Updater.version)
                            Text(L("Bèta")).font(.caption.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Color.notice.opacity(0.14), in: Capsule()).foregroundStyle(Color.notice)
                        }
                        if let new = store.newVersion, !store.isUpdating {
                            Text(String(format: L("Versie %@ staat klaar. Je cursors en instellingen blijven bewaard."), new.version))
                                .font(.caption).foregroundStyle(Color.quiet)
                        } else if let note = store.updateNote {
                            Text(note).font(.caption).foregroundStyle(Color.quiet)
                        }
                    }
                    Spacer()
                    if store.isUpdating {
                        ProgressView().controlSize(.small)
                    } else if let new = store.newVersion {
                        Button(String(format: L("Bijwerken naar %@"), new.version)) { store.installUpdate() }.buttonStyle(.familyMain).explained(L("Haalt de nieuwe versie en start Curviko opnieuw. Je instellingen blijven."))
                    } else {
                        Button(L("Zoek naar updates")) { store.checkNow() }.disabled(store.updateNote == L("Zoeken…")).explained(L("Kijkt nu of er een nieuwe versie is."))
                    }
                }
                OfflineNotice(.updates, dutch: !Language.isEnglish)
                Toggle(isOn: pref(\.checkForUpdates)) {
                    Text(L("Elke dag naar updates zoeken"))
                    Text(L("Vraagt GitHub alleen wat de nieuwste versie is. Er gaat niets over jou of je Mac mee."))
                }.explained(L("Kijkt één keer per dag of er een nieuwe versie is."))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Curviko is nog in bèta"))
                        Text(L("We werken hard aan een volledige versie. Zie je iets geks? Laat het ons weten.")).font(.caption).foregroundStyle(Color.quiet)
                    }
                    Spacer()
                    Button(L("Meld een probleem")) { NSWorkspace.shared.open(ProblemReport.url(kind: store.cursorKind)) }
                        .explained(L("Opent GitHub met je macOS-versie en Mac-model al ingevuld. Verder gaat er niets mee."))
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Logbestand"))
                        Text(L("Wat er misging, zodat een probleem te vinden is. Het blijft op je Mac.")).font(.caption).foregroundStyle(Color.quiet)
                    }
                    Spacer()
                    Button(L("Toon in Finder")) {
                        Log.info("Log opened from Settings")
                        Log.flush()
                        NSWorkspace.shared.activateFileViewerSelecting([Log.file])
                    }.explained(L("Opent de map met het logbestand."))
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Steun Curviko"))
                        Text(L("Alles blijft gratis. Een koffie helpt ons verder te bouwen.")).font(.caption).foregroundStyle(Color.quiet)
                    }
                    Spacer()
                    CoffeeButton(dutch: !Language.isEnglish)
                }
                HStack {
                    Text(L("Na stoppen komt de normale macOS-cursor terug.")).font(.caption).foregroundStyle(Color.quiet)
                    Spacer()
                    Button(L("Stop Curviko")) { NSApp.terminate(nil) }.explained(L("Sluit Curviko af. De gewone macOS-cursor komt terug."))
                }
            }
            .id("about")
        }
        .formStyle(.grouped)
        .modifier(SectionJumps())
        // The theme of the window shows around the groups.
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 640)
        .alert(L("Alles terug naar het begin?"), isPresented: $resetting) {
            Button(L("Verwijder alles"), role: .destructive) { store.reset() }
            Button(L("Annuleer"), role: .cancel) {}
        } message: { Text(L("Je eigen cursors en thema's worden verwijderd. Dit kan niet ongedaan worden gemaakt.")) }
        .alert(L("Importeren vervangt alles"), isPresented: $confirmsImport) {
            Button(L("Importeer"), role: .destructive) { if let replacing {
                    // A huge file would only fill the memory; a real backup is far smaller.
                    if let data = SafeRead.data(replacing, max: 500_000_000 - 1) { store.restore(from: data) } else { store.message = L("Dit bestand is geen reservekopie van Curviko.") }
                } }
            Button(L("Annuleer"), role: .cancel) {}
        } message: { Text(L("Je huidige cursors, thema's en instellingen worden vervangen.")) }
    }

    private func pref<T>(_ key: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { store.prefs[keyPath: key] }, set: { store.prefs[keyPath: key] = $0 })
    }

    private func accent(_ c: RGBA?, _ i: Int) -> some View {
        let on = store.prefs.accent == c
        let auto = L("Kleur van het thema")
        return Button { store.prefs.accent = c } label: {
            Circle().fill(c.map { AnyShapeStyle($0.color) } ?? AnyShapeStyle(UIStyle.accent(Preferences(theme: store.prefs.uiTheme))))
                .frame(width: 18, height: 18).padding(3)
                .overlay(Circle().strokeBorder(on ? Color.primary : .clear, lineWidth: 2)).contentShape(Circle())
        }
        .buttonStyle(.plain).explained(c == nil ? auto : L("Geef knoppen en keuzes in dit venster deze kleur."))
        .accessibilityLabel(c == nil ? auto : L("Kleur") + " \(i)").accessibilityAddTraits(on ? .isSelected : [])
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
