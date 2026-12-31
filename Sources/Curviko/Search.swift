import SwiftUI

extension String {
    /// At most `count` letters, and never a letter with thousands of accents on it: Swift counts that as one letter,
    /// but drawing or searching it is slow.
    func limited(_ count: Int) -> String {
        let scalars = unicodeScalars
        let short = scalars.count > count * 8 ? String(String.UnicodeScalarView(scalars.prefix(count * 8))) : self
        return String(short.prefix(count))
    }
}

/// Where a search result takes you.
enum SearchJump: Equatable {
    case page(Page, section: String? = nil)
    case part(Part)
    case theme(UUID)
    case trail(TrailStyle)
    case click(ClickStyle)
}

struct SearchHit: Identifiable, Equatable {
    var id: String
    var title: String
    var place: String
    var symbol: String
    var jump: SearchJump
    /// The "More" part to open first, when the setting found sits behind it (its `more-…` key).
    var opens: String? = nil
}

/// Everything ⌘F can find: settings, themes and effects. The settings are a list by hand, so a new setting needs a line here.
@MainActor
enum SearchIndex {
    /// A setting: its title, extra words it is known by, and where it is.
    private struct Entry { var title: String, words: [String] = [], jump: SearchJump, symbol: String
        /// Words of settings behind "More", and the key of that "More"; a match on them opens it.
        var more: [String] = [], opens: String? = nil }

    private static var entries: [Entry] {
        func page(_ p: Page, _ section: String? = nil) -> SearchJump { .page(p, section: section) }
        return [
            // Customize
            Entry(title: L("Cursor"), words: [L("Mijn cursors"), L("Foto of GIF"), L("Vorm"), L("Emoji"), L("Animatie")], jump: .part(.cursor), symbol: "cursorarrow"),
            Entry(title: L("Bewegingsonscherpte"), words: [L("Onscherpte")], jump: .part(.effect), symbol: "wind"),
            Entry(title: L("Spoor"), words: [L("Regenboog"), L("Eigen spoorkleuren")], jump: .part(.trail), symbol: "scribble", more: [L("Lengte"), L("Dikte")], opens: "more-trail"),
            Entry(title: L("Effect bij het klikken"), words: [L("Klikken"), L("Elke klik een andere kleur"), L("Eigen klikkleur")], jump: .part(.click), symbol: "cursorarrow.click"),
            Entry(title: L("Geluid bij klikken"), words: [L("Geluid"), L("Volume")], jump: .part(.click), symbol: "speaker.wave.2"),
            Entry(title: L("Andere afbeelding als je klikt"), words: [L("Cursorgrootte bij klikken")], jump: .part(.click), symbol: "cursorarrow.rays"),
            // Buddies
            Entry(title: L("Toon buddy's"), words: [L("Buddy's"), L("Cursor Buddy")], jump: page(.buddies), symbol: "pawprint"),
            Entry(title: L("Gedrag"), jump: page(.buddies), symbol: "figure.walk", more: [L("Snelheid"), L("Afstand tot je cursor"), L("Loopt op vensters"), L("Oppakken met de muis"), L("Valt in slaap")], opens: "more-buddy"),
            Entry(title: L("Maak zelf"), words: [L("Jouw buddy"), L("Importeer")], jump: page(.buddies), symbol: "paintbrush"),
            // Handy
            Entry(title: L("Vind mijn cursor"), jump: page(.tools, "now"), symbol: "scope"),
            Entry(title: L("Spotlight"), words: [L("Donkerte"), L("Zachte rand")], jump: page(.tools, "now"), symbol: "flashlight.on.fill"),
            Entry(title: L("Presentatiestand"), jump: page(.tools, "now"), symbol: "person.wave.2"),
            Entry(title: L("Gamestand"), jump: page(.tools, "now"), symbol: "gamecontroller"),
            Entry(title: L("Markering"), words: [L("Een vaste cirkel rond je cursor.")], jump: page(.tools, "always"), symbol: "circle.circle"),
            Entry(title: L("Verberg de cursor bij stilstand"), jump: page(.tools, "always"), symbol: "eye.slash"),
            Entry(title: L("Voorlezen"), jump: page(.tools, "speech"), symbol: "text.bubble"),
            Entry(title: L("Sneltoetsen"), words: [L("Standaard sneltoetsen")], jump: page(.tools, "keys"), symbol: "keyboard"),
            // Automatic
            Entry(title: L("Vanzelf wisselen"), words: [L("Wissel van thema"), L("Seizoenen en feestdagen"), L("Licht en donker"), L("Vaste tijden"), L("Willekeurig")], jump: page(.tools, "switch"), symbol: "clock"),
            Entry(title: L("Thema per app"), jump: page(.tools, "apps"), symbol: "app.badge"),
            Entry(title: L("Pauzeren in apps"), jump: page(.tools, "pause"), symbol: "pause.circle"),
            // Settings
            Entry(title: L("Stijl van de app"), words: [L("Weergave"), L("Accentkleur"), L("Effect")] + UITheme.allCases.map(\.title) + UIEffect.allCases.map(\.title), jump: page(.settings, "style"), symbol: "paintpalette"),
            Entry(title: L("Taal"), words: ["English", "Nederlands"], jump: page(.settings, "general"), symbol: "globe"),
            Entry(title: L("Leid me rond"), words: [L("Hoe werkt Curviko?")], jump: page(.settings, "general"), symbol: "questionmark.circle"),
            Entry(title: L("Openen bij inloggen"), jump: page(.settings, "general"), symbol: "power"),
            Entry(title: L("Pictogram in de menubalk"), jump: page(.settings, "general"), symbol: "menubar.rectangle"),
            Entry(title: L("Gebruik eigen cursors"), words: [L("Overal mijn cursor")], jump: page(.settings, "cursor"), symbol: "cursorarrow"),
            Entry(title: L("Herstel cursor"), jump: page(.settings, "cursor"), symbol: "arrow.counterclockwise"),
            Entry(title: L("Toon effecten"), words: [L("Pauzeer effecten in schermvullende apps"), L("Alleen op het hoofdscherm")], jump: page(.settings, "effects"), symbol: "sparkles"),
            Entry(title: L("Energie besparen"), words: [L("Op de batterij")], jump: page(.settings, "effects"), symbol: "leaf"),
            Entry(title: L("Reservekopie"), words: [L("Exporteer…"), L("Importeer…"), L("Alles terug naar het begin…")], jump: page(.settings, "backup"), symbol: "externaldrive"),
            Entry(title: L("Zoek naar updates"), words: [L("Over Curviko")], jump: page(.settings, "about"), symbol: "arrow.down.circle"),
        ]
    }

    /// Case, accents and the order of the words do not matter. Every word typed is the start of a word in the texts,
    /// so "kl" finds "klikken" but not "spoorkleuren".
    static func matches(_ query: String, _ texts: [String]) -> Bool {
        let typed = fold(query).split(whereSeparator: { $0 == " " })
        guard !typed.isEmpty else { return false }
        let words = texts.flatMap { fold($0).split(whereSeparator: { !$0.isLetter && !$0.isNumber }) }
        return typed.allSatisfy { t in words.contains { $0.hasPrefix(t) } }
    }

    private static func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    static func hits(_ query: String, store: Store) -> [SearchHit] {
        // Nobody types more; pasting a whole text should not make every key slow.
        let query = query.limited(100)
        var out: [SearchHit] = []
        // A setting whose own name matches comes before one that only matches by its extra words.
        let found = entries.enumerated().filter { matches(query, [$0.element.title] + $0.element.words + $0.element.more) }
        for (i, e) in found.filter({ matches(query, [$0.element.title]) }) + found.filter({ !matches(query, [$0.element.title]) }) {
            out.append(SearchHit(id: "s\(i)", title: e.title, place: place(e.jump), symbol: e.symbol, jump: e.jump,
                                 opens: matches(query, [e.title] + e.words) ? nil : e.opens))
        }
        for t in TrailStyle.drawn where t != .none && matches(query, [t.title, L("Spoor")]) {
            out.append(SearchHit(id: "t-" + t.rawValue, title: t.title, place: place(.part(.trail)), symbol: "scribble", jump: .trail(t)))
        }
        for c in ClickStyle.drawn where c != .none && matches(query, [c.title, L("Klikken")]) {
            out.append(SearchHit(id: "c-" + c.rawValue, title: c.title, place: place(.part(.click)), symbol: "cursorarrow.click", jump: .click(c)))
        }
        for k in BuddyKind.allCases where k != .own && matches(query, [k.title]) {
            out.append(SearchHit(id: "b-" + k.rawValue, title: k.title, place: Page.buddies.title, symbol: "pawprint", jump: .page(.buddies)))
        }
        // Themes last: there are many, and a setting is what people look for most.
        for t in store.themes where matches(query, [store.title(t)]) {
            out.append(SearchHit(id: "th-" + t.id.uuidString, title: store.title(t), place: Page.themes.title, symbol: "square.grid.2x2", jump: .theme(t.id)))
        }
        return out
    }

    static func place(_ jump: SearchJump) -> String {
        switch jump {
        case .page(let p, _): return p.title
        case .part(let p): return Page.customize.title + " › " + p.title
        case .trail: return Page.customize.title + " › " + Part.trail.title
        case .click: return Page.customize.title + " › " + Part.click.title
        case .theme: return Page.themes.title
        }
    }
}

/// Tells the pages where a search result wants to go.
@MainActor
final class SearchJumper: ObservableObject {
    static let shared = SearchJumper()
    @Published var part: Part?
    @Published var section: String?
    /// Pictures dropped on the page Themes, for the cursor maker.
    @Published var drop: [URL]?
}

/// The search window of ⌘F: type, then pick with the arrow keys and return, or click.
struct SearchSheet: View {
    @ObservedObject var store: Store
    let go: (SearchJump) -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var query: String
    @ViewState private var chosen = 0
    @FocusState private var focused: Bool

    init(store: Store, query: String = "", go: @escaping (SearchJump) -> Void) {
        self.store = store
        self.go = go
        _query = ViewState(initialValue: query)
    }

    var body: some View {
        let hits = SearchIndex.hits(query, store: store)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.quiet)
                TextField(L("Zoek een instelling, thema of effect"), text: Binding(get: { query }, set: { query = $0.limited(100) }))
                    .textFieldStyle(.plain).font(.title3).focused($focused)
                    .onSubmit { pick(hits) }
                    .onKeyPress(.downArrow) { chosen = min(chosen + 1, max(hits.count - 1, 0)); return .handled }
                    .onKeyPress(.upArrow) { chosen = max(chosen - 1, 0); return .handled }
                    .onChange(of: query) { chosen = 0 }
                Button(L("Klaar")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(L("Bijvoorbeeld: spoor, confetti, sneltoetsen of taal.")).foregroundStyle(Color.quiet).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if hits.isEmpty {
                Text(L("Niets gevonden. Probeer een ander woord.")).foregroundStyle(Color.quiet).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(hits.enumerated()), id: \.element.id) { i, hit in
                                // A real button, so VoiceOver and the keyboard can use it too.
                                Button { chosen = i; pick(hits) } label: { row(hit, on: i == chosen) }.buttonStyle(.plain).id(i)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: chosen) { _, i in reader.scrollTo(i) }
                }
            }
        }
        .frame(width: 460, height: 420)
        .onAppear { focused = true }
    }

    private func row(_ hit: SearchHit, on: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: hit.symbol).frame(width: 22).foregroundStyle(on ? .white : Color.accent)
            Text(hit.title).lineLimit(1)
            Spacer(minLength: 8)
            Text(hit.place).font(.callout).foregroundStyle(on ? .white.opacity(0.85) : .secondary).lineLimit(1)
        }
        .foregroundStyle(on ? .white : .primary)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.accent : .clear))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func pick(_ hits: [SearchHit]) {
        guard hits.indices.contains(chosen) else { return }
        if let key = hits[chosen].opens { UserDefaults.standard.set(true, forKey: key) }
        go(hits[chosen].jump)
        dismiss()
    }
}

/// Scrolls a page to the part a search result points at.
struct SectionJumps: ViewModifier {
    @ObservedObject private var jumper = SearchJumper.shared

    func body(content: Content) -> some View {
        ScrollViewReader { reader in
            content
                .onAppear { go(reader) }
                .onChange(of: jumper.section) { go(reader) }
        }
    }

    private func go(_ reader: ScrollViewProxy) {
        guard let section = jumper.section else { return }
        // After the page is laid out, or there is nothing to scroll to yet.
        DispatchQueue.main.async {
            withAnimation { reader.scrollTo(section, anchor: .top) }
            jumper.section = nil
        }
    }
}
