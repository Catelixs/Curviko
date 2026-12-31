import AppKit
import SwiftUI

/// The first time: a short walk past the pages, that can be skipped at any moment.
/// At the end someone chooses where to begin. Later it is in Settings.
@MainActor final class Tour: ObservableObject {
    static let shared = Tour()

    /// A place in the window the tour points at.
    enum Spot: Hashable { case tabs, page }

    enum Step: CaseIterable {
        case welcome, themes, customize, buddies, tools, style, close, begin

        var page: Page? {
            switch self {
            case .themes: return .themes
            case .customize: return .customize
            case .buddies: return .buddies
            case .tools: return .tools
            case .style: return .settings
            case .welcome, .close, .begin: return nil
            }
        }
        var spot: Spot? {
            switch self {
            case .welcome, .close, .begin: return nil
            case .themes, .customize, .buddies, .style: return .page
            case .tools: return .tabs
            }
        }
        var icon: String {
            switch self {
            case .welcome: return "cursorarrow.rays"
            case .themes: return "square.grid.2x2.fill"
            case .customize: return "slider.horizontal.3"
            case .buddies: return "pawprint.fill"
            case .tools: return "magnifyingglass"
            case .style: return "paintpalette.fill"
            case .close: return "menubar.arrow.up.rectangle"
            case .begin: return "sparkles"
            }
        }
        var title: String {
            switch self {
            case .welcome: return L("Welkom bij Curviko")
            case .themes: return L("Kies een thema")
            case .customize: return L("Maak het helemaal van jou")
            case .buddies: return L("Een maatje op je scherm")
            case .tools: return L("Handige extra's")
            case .style: return L("Jouw stijl voor dit venster")
            case .close: return L("Sluit het venster, je cursor blijft")
            case .begin: return L("Klaar! Hoe wil je beginnen?")
            }
        }
        var text: String {
            switch self {
            case .welcome: return L("Je eigen cursor, sporen, klikeffecten en een buddy op je scherm. Zal ik je even rondleiden? Het duurt nog geen minuut.")
            case .themes: return L("Eén klik verandert je cursor en de effecten tegelijk. Ga met de muis op een thema staan om het te zien bewegen.")
            case .customize: return L("Kies stap voor stap: cursor, onscherpte, spoor en klik. Probeer alles eerst uit in het vak. Met Emoji, Foto of GIF, Vorm en Pixel art maak je je eigen cursor.")
            case .buddies: return L("Een klein vriendje dat over je scherm loopt of op ontdekking gaat. Pak het op en zet het ergens anders neer.")
            case .tools: return L("Bij Handig vind je je cursor snel terug, en wisselt Curviko vanzelf van thema, bijvoorbeeld 's avonds. Ook met een sneltoets.")
            case .style: return L("Hier kies je hoe Curviko zelf eruitziet: kleuren, en sneeuw of sterren op de achtergrond. Je cursors veranderen niet mee.")
            case .close: return L("Open Curviko weer met de cursor rechtsboven in de menubalk, of door Curviko nog eens te starten. Alles wordt vanzelf bewaard.")
            case .begin: return L("Je kunt alles later nog veranderen. Zoek je iets? Druk op ⌘F.")
            }
        }
    }

    @Published private(set) var step: Step?
    /// Where the window should go; the window follows it.
    @Published var page: Page?
    private var keys: Any?

    func start() {
        go(to: .welcome)
        guard keys == nil else { return }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.handle(event) else { return event }
            return nil
        }
    }

    func next() { move(1) }
    func back() { move(-1) }

    private func move(_ by: Int) {
        guard let step, let now = Step.allCases.firstIndex(of: step) else { return }
        let new = now + by
        if Step.allCases.indices.contains(new) { go(to: Step.allCases[new]) } else if by > 0 { finish() }
    }

    private func go(to new: Step) {
        if let p = new.page { page = p }
        step = new
    }

    /// Also for Skip. `page`: where to go on.
    func finish(_ page: Page = .themes) {
        step = nil
        self.page = page
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
    }

    /// Keys in the window, while the tour is open. True when it did something with it.
    private func handle(_ event: NSEvent) -> Bool {
        guard let step, event.window?.isKeyWindow == true, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 53: finish()
        case 124: if step != .begin { next() }
        case 123: back()
        case 36, 76: if step == .begin { finish() } else { next() }
        default: break
        }
        // Nothing below the tour may react.
        return true
    }
}

// MARK: - Pointing at places

struct TourSpots: PreferenceKey {
    static let defaultValue: [Tour.Spot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Tour.Spot: Anchor<CGRect>], nextValue: () -> [Tour.Spot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

extension View {
    /// Adds to the places inside it, instead of replacing them.
    func tourSpot(_ spot: Tour.Spot) -> some View { transformAnchorPreference(key: TourSpots.self, value: .bounds) { $0[spot] = $1 } }
}

/// Dims the window, except for the place it is about, with a card next to it.
struct TourView: View {
    let spots: [Tour.Spot: Anchor<CGRect>]
    @ObservedObject private var tour = Tour.shared
    @Environment(\.accessibilityReduceMotion) private var isStill
    private let width = 380.0
    private let corner = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        if let step = tour.step {
            GeometryReader { space in
                let light = step.spot.flatMap { spots[$0] }.map { space[$0] }
                ZStack(alignment: .topLeading) {
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: space.size))
                        if let light { path.addPath(corner.path(in: light.insetBy(dx: -4, dy: -4))) }
                    }
                    .fill(Color.black.opacity(light == nil ? 0.62 : 0.5), style: FillStyle(eoFill: true))
                    if let light { corner.path(in: light.insetBy(dx: -4, dy: -4)).stroke(Color.accent, lineWidth: 2) }
                    // Catches every click, also in the light part.
                    Color.white.opacity(0.001).contentShape(Rectangle()).onTapGesture {}
                    card(step).frame(width: width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place(light, space.size))
                        .padding(36)
                }
            }
            .transition(.opacity)
            .animation(isStill ? nil : .easeInOut(duration: 0.2), value: step)
        }
    }

    /// On the side with the most room; over a whole page it goes to the bottom right corner.
    private func place(_ light: CGRect?, _ space: CGSize) -> Alignment {
        guard let light else { return .center }
        if light.maxY < space.height / 3 { return .center }
        if light.minX > width + 60 { return .leading }
        return space.width - light.maxX > width + 60 ? .trailing : .bottomTrailing
    }

    private func card(_ step: Tour.Step) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Image(systemName: step.icon).font(.system(size: 24, weight: .medium)).foregroundStyle(Color.accent).frame(height: 30)
                Spacer()
                if step != .begin {
                    Button(L("Sla over")) { tour.finish() }.buttonStyle(.plain).foregroundStyle(Color.quiet).explained(L("Stop de rondleiding. Je vindt hem terug in Instellingen."))
                        .padding(.vertical, 6).padding(.leading, 12).contentShape(Rectangle())
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(step.title).font(.system(size: 19, weight: .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(step.text).font(.system(size: 13)).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            }
            if step == .begin { choices } else { buttons(step) }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private func buttons(_ step: Tour.Step) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(Tour.Step.allCases, id: \.self) { Circle().fill($0 == step ? Color.accent : Color.primary.opacity(0.18)).frame(width: 6, height: 6) }
            }
            .accessibilityHidden(true)
            Spacer()
            if step != .welcome { Button(L("Terug")) { tour.back() } }
            Button(step == .welcome ? L("Leid me rond") : L("Volgende")) { tour.next() }.buttonStyle(.familyMain)
        }
        .controlSize(.large)
    }

    @ViewBuilder private var choices: some View {
        choice("square.grid.2x2", L("Kies een kant-en-klaar thema"), L("Met één klik een nieuwe cursor"), isMain: true) { tour.finish(.themes) }
        choice("slider.horizontal.3", L("Maak mijn eigen mix"), L("Cursor, effect, spoor en klik"), isMain: false) { tour.finish(.customize) }
    }

    private func choice(_ icon: String, _ title: String, _ text: String, isMain: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18, weight: .medium)).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(text).font(.system(size: 12)).opacity(0.75)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.6)
            }
            .foregroundStyle(isMain ? Color.white : Color.primary)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isMain ? Color.accent : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
