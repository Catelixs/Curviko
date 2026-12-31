import AppKit
import SwiftUI

/// Themes that change by themselves. Only one way of switching is active at a time, so rules cannot contradict each other;
/// a theme for an app comes on top of that, and only while that app is in front.
struct Automation: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case off, appearance, times, shuffle, seasons
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: return L("Uit")
            case .seasons: return L("Seizoenen en feestdagen")
            case .appearance: return L("Licht en donker")
            case .times: return L("Vaste tijden")
            case .shuffle: return L("Willekeurig")
            }
        }
    }
    enum Interval: String, Codable, CaseIterable, Identifiable {
        case launch, quarter, hour, day
        var id: String { rawValue }
        var title: String {
            switch self {
            case .launch: return L("Als Curviko start")
            case .quarter: return L("Elk kwartier")
            case .hour: return L("Elk uur")
            case .day: return L("Elke dag")
            }
        }
    }
    struct AppRule: Codable, Hashable, Identifiable {
        var app: String, theme: UUID?
        var id: String { app }
    }
    /// The theme starts at this minute of the day and stays until the next rule.
    struct TimeRule: Codable, Hashable, Identifiable {
        var id = UUID()
        var minute: Int
        var theme: UUID?
    }
    var apps: [AppRule] = []
    var mode = Mode.off
    var light: UUID?
    var dark: UUID?
    var times: [TimeRule] = []
    var interval = Interval.day
    /// Themes with a star. Shuffling and the shortcut use these; without any they use every theme.
    var favorites: [UUID] = []
    /// The moment that was handled last. A theme picked by hand stays until the next moment.
    var handled = ""

    struct Moment: Equatable {
        enum Choice: Equatable { case theme(UUID), random, none }
        var key: String, choice: Choice
        var next: Date?
    }

    /// Different for every start of the app.
    static let launch = UUID().uuidString

    /// The built-in theme for a day of the year, by its number in the catalog, and the first day of that period.
    /// Holidays win from the season they fall in.
    static func season(month: Int, day: Int) -> (theme: Int, month: Int, day: Int) {
        switch (month, day) {
        case (12, 27...), (1, 1): return (38, 12, 27)  // New Year: fireworks
        case (12, 1...26): return (37, 12, 1)          // Christmas
        case (2, 14): return (13, 2, 14)               // Valentine
        case (10, 24...): return (31, 10, 24)          // Halloween
        // A season that comes back after a holiday starts a new period, so it is chosen again.
        case (2, 15...): return (12, 2, 15)
        case (1, _), (2, _): return (12, 1, 2)         // Winter; December belongs to Christmas
        case (3...5, _): return (14, 3, 1)
        case (6...8, _): return (39, 6, 1)
        case (11, _): return (32, 11, 1)
        default: return (32, 9, 1)                     // Autumn
        }
    }

    func moment(at now: Date, isDark: Bool, calendar: Calendar = .current, launch: String = Self.launch) -> Moment? {
        func choice(_ t: UUID?) -> Moment.Choice { t.map { .theme($0) } ?? .none }
        func name(_ t: UUID?) -> String { t?.uuidString ?? "-" }
        let today = calendar.startOfDay(for: now), tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        switch mode {
        case .off: return nil
        case .seasons:
            let c = calendar.dateComponents([.year, .month, .day], from: now), s = Self.season(month: c.month!, day: c.day!)
            // The year it started, so New Year's Day is still the same period as the evening before.
            let year = c.year! - (s.month > c.month! ? 1 : 0)
            return Moment(key: "season \(s.theme) \(year)-\(s.month)-\(s.day)", choice: Catalog.theme(s.theme).map { .theme($0.id) } ?? .none, next: tomorrow)
        case .appearance:
            let t = isDark ? dark : light
            return Moment(key: (isDark ? "dark " : "light ") + name(t), choice: choice(t))
        case .times:
            let sorted = times.sorted { $0.minute < $1.minute }
            guard let first = sorted.first, let last = sorted.last else { return nil }
            let c = calendar.dateComponents([.hour, .minute], from: now), minute = c.hour! * 60 + c.minute!
            // Before the first time of the day, yesterday's last one is still on.
            let on = sorted.last { $0.minute <= minute } ?? last, after = sorted.first { $0.minute > minute }
            let t = after ?? first
            let next = calendar.date(bySettingHour: t.minute / 60, minute: t.minute % 60, second: 0, of: after == nil ? tomorrow : today)
            return Moment(key: "time \(on.minute) " + name(on.theme), choice: choice(on.theme), next: next)
        case .shuffle:
            switch interval {
            case .launch: return Moment(key: "launch " + launch, choice: .random)
            case .day: return Moment(key: "day \(Int(today.timeIntervalSince1970))", choice: .random, next: tomorrow)
            case .quarter, .hour:
                let length = interval == .hour ? 3600.0 : 900, n = (now.timeIntervalSince1970 / length).rounded(.down)
                return Moment(key: "\(interval.rawValue) \(Int(n))", choice: .random, next: Date(timeIntervalSince1970: (n + 1) * length))
            }
        }
    }
}

/// Waits for the next moment. Between two moments this does nothing at all.
@MainActor
final class Automator {
    private let store: Store
    private var timer: Timer?
    private var observers: [(NotificationCenter, Any)] = []

    init(_ store: Store) {
        self.store = store
        func watch(_ center: NotificationCenter, _ name: Notification.Name, delay: Double = 0) {
            observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self?.run() }
            }))
        }
        // macOS writes the setting just after it tells about the change.
        watch(DistributedNotificationCenter.default(), Notification.Name("AppleInterfaceThemeChangedNotification"), delay: 0.2)
        watch(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        watch(.default, .NSSystemClockDidChange)
        watch(.default, .NSSystemTimeZoneDidChange)
    }

    /// The setting of macOS itself, because Curviko can have its own light or dark window.
    static var isDark: Bool {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        return CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String == "Dark"
    }

    func run() {
        timer?.invalidate()
        timer = nil
        let now = Date()
        guard let moment = store.automation.moment(at: now, isDark: Self.isDark) else { return }
        store.handle(moment)
        guard let next = moment.next else { return }
        let t = Timer(fire: next.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.run() } }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// The page with the rules.
/// Switching themes by itself, a theme per app and pausing in apps. A part of the page Handig, inside its form.
struct AutomationSections: View {
    @ObservedObject var store: Store

    var body: some View {
        let a = store.automation
        Group {
            Section {
                Picker(selection: bind(\.mode)) { ForEach(Automation.Mode.allCases) { Text($0.title).tag($0) } } label: { Text(L("Wissel van thema")) }.explained(L("Kies wanneer Curviko vanzelf van thema wisselt, of zet het uit."))
                switch a.mode {
                case .off: EmptyView()
                case .appearance:
                    theme(bind(\.light)) { Label(L("Als macOS licht is"), systemImage: "sun.max") }
                    theme(bind(\.dark)) { Label(L("Als macOS donker is"), systemImage: "moon") }
                case .times:
                    ForEach(a.times.sorted { $0.minute < $1.minute }) { r in
                        HStack {
                            DatePicker(L("Vanaf"), selection: time(r), displayedComponents: .hourAndMinute).fixedSize().explained(L("Vanaf deze tijd geldt het thema hiernaast."))
                            if a.times.contains(where: { $0.id != r.id && $0.minute == r.minute }) { Text(L("Deze tijd staat er twee keer in.")).font(.caption).foregroundStyle(.red) }
                            Spacer()
                            theme(Binding(get: { r.theme }, set: { t in change(r) { $0.theme = t } })) { EmptyView() }.labelsHidden().fixedSize()
                            remove { store.automation.times.removeAll { $0.id == r.id } }
                        }
                    }
                    Button(L("Tijd toevoegen")) { addTime() }.explained(L("Voeg een tijd toe met een eigen thema."))
                case .seasons:
                    let now = Calendar.current.dateComponents([.month, .day], from: Date())
                    if let t = Catalog.theme(Automation.season(month: now.month!, day: now.day!).theme) {
                        LabeledContent(L("Nu"), value: store.title(t))
                    }
                    Text(L("Lente, zomer, herfst en winter, met Valentijn, Halloween, Kerst en Oud en Nieuw ertussen. Elke nieuwe periode kiest Curviko het thema dat erbij hoort."))
                        .font(.callout).foregroundStyle(Color.quiet)
                case .shuffle:
                    Picker(L("Wanneer"), selection: bind(\.interval)) { ForEach(Automation.Interval.allCases) { Text($0.title).tag($0) } }.explained(L("Hoe vaak Curviko een ander thema kiest."))
                    Text(store.hasFavorites ? L("Kiest uit je thema's met een ster.") : L("Kiest uit alle thema's. Geef minstens twee thema's een ster op de pagina Thema's om alleen daaruit te kiezen."))
                        .font(.callout).foregroundStyle(Color.quiet)
                }
            } header: { Text(L("Vanzelf wisselen")) } footer: {
                if a.mode != .off { Text(L("Kies je zelf een ander thema, dan blijft dat tot de volgende wissel. Een mix die je niet had bewaard, komt als ‘Jouw mix’ bij je thema's.")) }
                else { Text(L("Laat Curviko zelf van thema wisselen: mee met licht en donker, op vaste tijden, met de seizoenen of als verrassing.")) }
            }
            .id("switch")
            Section {
                ForEach(a.apps) { r in
                    let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: r.app), isPaused = store.prefs.pausedApps.contains(r.app)
                    HStack {
                        if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(url?.deletingPathExtension().lastPathComponent ?? r.app)
                            if isPaused { Text(L("Werkt niet: Curviko is in deze app gepauzeerd.")).font(.caption).foregroundStyle(Color.quiet) }
                        }
                        if isPaused { Button(L("Niet meer pauzeren")) { store.prefs.pausedApps.removeAll { $0 == r.app } }.buttonStyle(.link).font(.caption).explained(L("Curviko werkt weer in deze app.")) }
                        Spacer()
                        theme(Binding(get: { r.theme }, set: { t in if let i = store.automation.apps.firstIndex(where: { $0.app == r.app }) { store.automation.apps[i].theme = t } })) { EmptyView() }
                            .labelsHidden().fixedSize().disabled(isPaused)
                        remove { store.automation.apps.removeAll { $0.app == r.app } }
                    }
                }
                Button(L("App toevoegen…"), action: addApp).explained(L("Kies een app die een eigen thema krijgt."))
            } header: { Text(L("Thema per app")) } footer: { Text(L("Dit thema zie je alleen zolang de app vooraan staat. Daarna komt je gewone thema terug.")) }
            .id("apps")
            Section {
                ForEach(store.prefs.pausedApps, id: \.self) { id in
                    let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                    HStack {
                        if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22) }
                        Text(url?.deletingPathExtension().lastPathComponent ?? id)
                        Spacer()
                        Button { store.prefs.pausedApps.removeAll { $0 == id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless).explained(L("Verwijderen")).accessibilityLabel(L("Verwijderen"))
                    }
                }
                Button(L("App toevoegen…"), action: addPausedApp).explained(L("Kies een app waarin Curviko pauzeert."))
            } header: { Text(L("Pauzeren in apps")) } footer: { Text(L("In deze apps zie je de gewone macOS-cursor, zonder effecten.")) }
            .id("pause")
            if !store.cursorsEnabled || !store.effects.enabled, a.mode != .off || !a.apps.isEmpty {
                Section {
                    if !store.cursorsEnabled { off(L("Eigen cursors staan uit, dus van een thema zie je alleen de effecten.")) { store.cursorsEnabled = true } }
                    if !store.effects.enabled { off(L("Effecten staan uit, dus van een thema zie je alleen de cursors.")) { store.effects.enabled = true } }
                }
            }
        }
    }

    private func off(_ text: String, _ fix: @escaping () -> Void) -> some View {
        HStack { Label(text, systemImage: "info.circle").foregroundStyle(Color.quiet); Spacer(); Button(L("Zet aan"), action: fix).explained(L("Zet dit weer aan.")) }
    }

    private func remove(_ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "minus.circle") }.buttonStyle(.borderless).explained(L("Verwijderen")).accessibilityLabel(L("Verwijderen"))
    }

    private func theme<V: View>(_ selection: Binding<UUID?>, @ViewBuilder _ label: () -> V) -> some View {
        Picker(selection: selection) {
            Text(L("Niets veranderen")).tag(UUID?.none)
            ForEach(store.themes) { Text(store.title($0)).tag(UUID?.some($0.id)) }
        } label: { label() }.explained(L("Kies het thema dat hierbij hoort."))
    }

    private func bind<T>(_ key: WritableKeyPath<Automation, T>) -> Binding<T> {
        Binding(get: { store.automation[keyPath: key] }, set: { store.automation[keyPath: key] = $0 })
    }

    private func change(_ r: Automation.TimeRule, _ body: (inout Automation.TimeRule) -> Void) {
        guard let i = store.automation.times.firstIndex(where: { $0.id == r.id }) else { return }
        body(&store.automation.times[i])
    }

    private func time(_ r: Automation.TimeRule) -> Binding<Date> {
        let today = Calendar.current.startOfDay(for: Date())
        return Binding(get: { Calendar.current.date(bySettingHour: r.minute / 60, minute: r.minute % 60, second: 0, of: today) ?? today }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            change(r) { $0.minute = (c.hour ?? 0) * 60 + (c.minute ?? 0) }
        })
    }

    private func addTime() {
        let used = Set(store.automation.times.map(\.minute))
        let free = ([8, 18, 22, 12] + Array(0..<24)).map { $0 * 60 }.first { !used.contains($0) } ?? 0
        store.automation.times.append(.init(minute: free))
    }

    private func addPausedApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier }) where !store.prefs.pausedApps.contains(id) { store.prefs.pausedApps.append(id) }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier }) where !store.automation.apps.contains(where: { $0.app == id }) { store.automation.apps.append(.init(app: id, theme: nil)) }
    }
}
