import SwiftUI

struct EmojiItem: Identifiable, Hashable {
    let string: String
    let name: String
    /// Names in Dutch and English, folded for searching.
    let search: String
    /// Empty, or the default followed by the five skin tones.
    let tones: [String]
    var id: String { string }

    func toned(_ tone: Int) -> String { tones.indices.contains(tone) ? tones[tone] : string }
}

struct EmojiGroup: Identifiable {
    let id: String, title: String, symbol: String
    let items: [EmojiItem]
}

/// Every emoji this version of macOS has. The list and names come from the private framework behind the
/// emoji keyboard, so new emoji appear by themselves after a macOS update.
enum EmojiCatalog {
    private static var loaded: (english: Bool, groups: [EmojiGroup])?
    static var groups: [EmojiGroup] {
        if let loaded, loaded.english == Language.isEnglish { return loaded.groups }
        let new = system() ?? fallback()
        loaded = (Language.isEnglish, new)
        return new
    }
    static func purge() { loaded = nil }

    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased() }

    static func find(_ text: String) -> [EmojiItem] {
        let words = fold(text).split(separator: " ")
        var seen = Set<String>()
        return groups.flatMap(\.items).filter { item in
            (item.string == text || words.allSatisfy { item.search.contains($0) }) && seen.insert(item.string).inserted
        }
    }

    private typealias NameFn = @convention(c) (NSObject, Selector, Int) -> Unmanaged<NSString>?

    private static func system() -> [EmojiGroup]? {
        for f in ["CoreEmoji", "EmojiFoundation"] { dlopen("/System/Library/PrivateFrameworks/\(f).framework/\(f)", RTLD_NOW) }
        func call(_ target: NSObject, _ name: String, _ argument: Any) -> AnyObject? {
            let selector = Selector((name))
            return target.responds(to: selector) ? target.perform(selector, with: argument)?.takeUnretainedValue() : nil
        }
        guard let category = NSClassFromString("EMFEmojiCategory") as? NSObject.Type, let locale = NSClassFromString("EMFEmojiLocaleData") as? NSObject.Type,
              let data = (locale as AnyObject).perform(Selector(("emojiLocaleDataWithLocaleIdentifier:")), with: Language.isEnglish ? "en_US" : "nl_NL")?.takeUnretainedValue() else { return nil }
        let factory = Selector(("categoryWithIdentifier:")), list = Selector(("categoryIdentifierList"))
        // The framework only fills a category made with its own identifier objects, not with equal text.
        guard (category as AnyObject).responds(to: factory), (category as AnyObject).responds(to: list),
              let identifiers = (category as AnyObject).perform(list)?.takeUnretainedValue() as? [NSString] else { return nil }
        let wanted = [("People", "Smileys en mensen", "face.smiling"), ("Nature", "Dieren en natuur", "pawprint"), ("FoodAndDrink", "Eten en drinken", "fork.knife"),
                      ("Activity", "Activiteiten", "soccerball"), ("TravelAndPlaces", "Reizen en plaatsen", "car"), ("Objects", "Objecten", "lightbulb"),
                      ("Symbols", "Symbolen", "heart"), ("Flags", "Vlaggen", "flag")]
        let groups = wanted.compactMap { id, title, symbol -> EmojiGroup? in
            guard let identifier = identifiers.first(where: { $0.hasSuffix("Category" + id) }),
                  let group = (category as AnyObject).perform(factory, with: identifier)?.takeUnretainedValue() as? NSObject,
                  let tokens = call(group, "emojiTokensForLocaleData:", data) as? [NSObject] else { return nil }
            let items = tokens.compactMap(item)
            return items.isEmpty ? nil : EmojiGroup(id: id, title: L(title), symbol: symbol, items: items)
        }
        return groups.count == wanted.count ? groups : nil
    }

    private static func item(_ token: NSObject) -> EmojiItem? {
        guard token.responds(to: Selector(("string"))), let string = token.value(forKey: "string") as? String else { return nil }
        var names: [String] = []
        let nameSelector = Selector(("nameForType:"))
        if token.responds(to: nameSelector) {
            let name = unsafeBitCast(token.method(for: nameSelector), to: NameFn.self)
            names = [1, 3, 0].compactMap { name(token, nameSelector, $0)?.takeUnretainedValue() as String? }.filter { !$0.isEmpty }
        }
        var tones: [String] = []
        let toneSelector = Selector(("_skinToneVariantStrings"))
        if token.responds(to: toneSelector), let all = token.perform(toneSelector)?.takeUnretainedValue() as? [String] {
            switch all.count {
            case 6: tones = all
            // Two people: keep the pairs with the same tone.
            case 25: tones = [string] + stride(from: 0, to: 25, by: 6).map { all[$0] }
            case 26: tones = [string] + stride(from: 1, to: 26, by: 6).map { all[$0] }
            default: break
            }
        }
        return EmojiItem(string: string, name: names.first ?? string, search: fold(names.joined(separator: " ")), tones: tones)
    }

    /// Without the framework: the single-character emoji and the flags that Swift itself knows.
    private static func fallback() -> [EmojiGroup] {
        let singles = (0x203C...0x1FAFF).compactMap(Unicode.Scalar.init).filter { $0.properties.isEmojiPresentation && !(0x1F1E6...0x1F1FF).contains($0.value) && !$0.properties.isEmojiModifier }
            .map { s in EmojiItem(string: String(s), name: (s.properties.name ?? "").lowercased(), search: fold(s.properties.name ?? ""), tones: []) }
        let flags = Locale.Region.isoRegions.map(\.identifier).filter { $0.count == 2 && $0.allSatisfy(\.isLetter) }.map { code in
            let name = Locale(identifier: "nl_NL").localizedString(forRegionCode: code) ?? code
            return EmojiItem(string: String(String.UnicodeScalarView(code.unicodeScalars.compactMap { Unicode.Scalar(0x1F1A5 + $0.value) })), name: name, search: fold(name), tones: [])
        }
        return [EmojiGroup(id: "All", title: "Emoji's", symbol: "face.smiling", items: singles), EmojiGroup(id: "Flags", title: "Vlaggen", symbol: "flag", items: flags)]
    }
}

struct EmojiPicker: View {
    let pick: (String) -> Void
    @ViewState private var search = ""
    @ViewState private var group = EmojiCatalog.groups[0].id
    @ViewState private var hovered: EmojiItem?
    @AppStorage("huidtint") private var tone = 0

    var body: some View {
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let items = searching ? EmojiCatalog.find(search) : EmojiCatalog.groups.first { $0.id == group }?.items ?? []
        VStack(spacing: 12) {
            HStack {
                TextField(L("Zoek, bijvoorbeeld ‘hond’ of ‘hart’"), text: $search).textFieldStyle(.roundedBorder)
                Menu(EmojiCatalog.hand(tone)) { ForEach(0..<6) { i in Button(EmojiCatalog.hand(i)) { tone = i } } }.explained(L("Kies een huidskleur voor de emoji."))
                    .fixedSize().explained(L("Huidtint")).accessibilityLabel(L("Huidtint"))
            }
            HStack(spacing: 4) {
                ForEach(EmojiCatalog.groups) { g in
                    Button { group = g.id; search = "" } label: {
                        Image(systemName: g.symbol).frame(maxWidth: .infinity).frame(height: 28)
                            .background(RoundedRectangle(cornerRadius: 7).fill(!searching && group == g.id ? Color.accent.opacity(0.2) : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).explained(g.title).accessibilityLabel(g.title)
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 4)], spacing: 4) {
                    ForEach(items) { item in
                        Button { pick(item.toned(tone)) } label: {
                            Text(item.toned(tone)).font(.system(size: 28)).frame(width: 42, height: 42)
                                .background(RoundedRectangle(cornerRadius: 8).fill(hovered == item ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(item.name)
                        .onHover { inside in if inside { hovered = item } else if hovered == item { hovered = nil } }
                    }
                }
                if items.isEmpty { Text(L("Geen emoji gevonden.")).foregroundStyle(Color.quiet).padding(40) }
            }
            .id(searching ? "zoeken" : group)
            Text(hovered?.name ?? " ").font(.callout).foregroundStyle(Color.quiet).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension EmojiCatalog {
    static func name(of emoji: String) -> String {
        guard let name = groups.lazy.flatMap(\.items).first(where: { $0.string == emoji || $0.tones.contains(emoji) })?.name else { return emoji }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func hand(_ tone: Int) -> String { ["👋", "👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"][min(max(tone, 0), 5)] }
}
