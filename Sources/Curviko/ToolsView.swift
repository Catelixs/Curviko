import SwiftUI

/// The page with the handy functions. Options only show up for what is turned on.
struct ToolsView: View {
    @ObservedObject var store: Store

    var body: some View {
        let t = store.prefs.tools
        Form {
            Section(L("Nu gebruiken")) {
                row(.find, L("Een cirkel sluit zich om je cursor, zodat je hem meteen ziet.")) {
                    ColorPicker(L("Kleur"), selection: color(\.findColor), supportsOpacity: false).labelsHidden().fixedSize()
                    Button(L("Probeer")) { store.onFind() }
                }
                toggle(.spotlight, L("Maakt het scherm donker, behalve rond je cursor."), isOn: Binding(get: { store.spotlight }, set: { store.spotlight = $0 }))
                if store.spotlight {
                    slider(L("Grootte"), \.spotlightSize, 120...700)
                    slider(L("Donkerte"), \.spotlightDarkness, 0.2...0.95)
                    slider(L("Zachte rand"), \.spotlightSoftness, 0...0.9)
                }
                toggle(.presentation, L("Markering en duidelijke klikken, ook in schermvullende apps."), isOn: mode(.presentation))
                toggle(.game, L("Alle effecten, markering en geluiden uit. Je eigen cursor blijft."), isOn: mode(.game))
            }
            .id("now")
            Section(L("Altijd")) {
                if let reason = waiting { BlockerRow(blocker: reason, isCard: false) }
                toggle(.highlight, store.mode == .presentation ? L("De presentatiestand zet dit al aan.") : L("Een vaste cirkel rond je cursor."),
                       isOn: store.mode == .presentation ? .constant(true) : bind(\.highlight)).disabled(waiting != nil || store.mode == .presentation)
                if t.highlight || store.mode == .presentation {
                    Picker(L("Vorm"), selection: bind(\.highlightStyle)) { ForEach(ToolSettings.Highlight.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                    ColorPicker(L("Kleur"), selection: color(\.highlightColor), supportsOpacity: false)
                    slider(L("Grootte"), \.highlightSize, 40...200)
                    slider(L("Zichtbaarheid"), \.highlightOpacity, 0.1...1)
                }
                Toggle(isOn: bind(\.hideIdle)) { label(L("Verberg de cursor bij stilstand"), L("Hij komt terug zodra je de muis beweegt."), "eye.slash") }.disabled(waiting != nil)
                if t.hideIdle {
                    LabeledContent(L("Na")) {
                        Slider(value: Binding(get: { t.hideAfter }, set: { store.prefs.tools.hideAfter = $0.rounded() }), in: 2...30) { Text(L("Na")) }.labelsHidden().frame(width: 200)
                        Text("\(Int(t.hideAfter)) " + L("seconden")).monospacedDigit().frame(width: 90, alignment: .trailing)
                    }
                    if let rest = store.hiddenBeforeRest {
                        HStack {
                            Text(L("Je cursor heeft een beeld voor als je stilstaat, na") + " \(Int(rest)) " + L("seconden") + ". " + L("Dat zie je zo niet.")).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button(L("Verberg later")) { store.hideAfterRest() }.controlSize(.small)
                        }
                    }
                }
            }
            .id("always")
            SpeechSection(store: store).id("speech")
            Section {
                ForEach(ShortcutAction.allCases) { a in
                    LabeledContent { ShortcutField(store: store, action: a) } label: { HStack(spacing: 8) { Image(systemName: a.symbol).frame(width: 22); Text(a.title) } }
                }
                if !store.prefs.keys.isEmpty { Button(L("Standaard sneltoetsen")) { store.prefs.keys = [:] } }
            } header: { Text(L("Sneltoetsen")) } footer: { Text(L("Ze werken in elke app. Klik op een sneltoets om hem te veranderen.")) }
            .id("keys")
        }
        .formStyle(.grouped)
        .modifier(SectionJumps())
        .frame(maxWidth: 640)
        .onDisappear { KeyRecorder.shared.stop() }
    }

    /// Why the things under "always" rest now.
    private var waiting: Store.Blocker? { store.mode == .game || store.isPaused ? store.effectsBlocker : nil }

    private func label(_ title: String, _ text: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row<C: View>(_ a: ShortcutAction, _ text: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack { label(a.title, text, a.symbol); Spacer(); content() }
    }

    private func toggle(_ a: ShortcutAction, _ text: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { label(a.title, text, a.symbol) }
    }

    private func slider(_ title: String, _ key: WritableKeyPath<ToolSettings, Double>, _ range: ClosedRange<Double>) -> some View {
        LabeledContent(title) { Slider(value: bind(key), in: range) { Text(title) }.labelsHidden().frame(width: 240) }
    }

    private func bind<T>(_ key: WritableKeyPath<ToolSettings, T>) -> Binding<T> {
        Binding(get: { store.prefs.tools[keyPath: key] }, set: { store.prefs.tools[keyPath: key] = $0 })
    }

    private func color(_ key: WritableKeyPath<ToolSettings, RGBA>) -> Binding<Color> {
        Binding(get: { store.prefs.tools[keyPath: key].color }, set: { store.prefs.tools[keyPath: key] = RGBA($0) })
    }

    private func mode(_ m: Store.Mode) -> Binding<Bool> {
        Binding(get: { store.mode == m }, set: { store.mode = $0 ? m : .normal })
    }
}
