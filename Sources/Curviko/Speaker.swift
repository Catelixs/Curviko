import AVFoundation
import NaturalLanguage
import SwiftUI

struct SpeechSettings: Codable, Equatable {
    /// Identifier of a macOS voice. Empty follows the language of the text.
    var voice = ""
    /// 1 is the normal speed of macOS.
    var speed = 1.0
    var volume = 1.0
}

/// Reads text aloud with the voices of macOS. Nothing leaves the Mac, and nothing stays in memory when it is silent.
@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    @Published private(set) var isSpeaking = false
    private var synthesizer: AVSpeechSynthesizer?

    /// False when there is nothing to read.
    @discardableResult
    func speak(_ text: String, _ settings: SpeechSettings) -> Bool {
        stop()
        guard let u = Self.utterance(text, settings) else { return false }
        let s = AVSpeechSynthesizer()
        s.delegate = self
        synthesizer = s
        isSpeaking = true
        s.speak(u)
        return true
    }

    func stop() {
        synthesizer?.delegate = nil
        synthesizer?.stopSpeaking(at: .immediate)
        synthesizer = nil
        if isSpeaking { isSpeaking = false }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { if self?.synthesizer === s { self?.stop() } } }
    }

    static func utterance(_ text: String, _ settings: SpeechSettings) -> AVSpeechUtterance? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        let u = AVSpeechUtterance(string: text)
        u.voice = voice(for: text, settings)
        // Measured: on the scale of macOS 0 is about half the normal speed, 0.5 is normal and 0.69 is twice as fast.
        let k = Float(min(max(settings.speed, 0.5), 2)), normal = AVSpeechUtteranceDefaultSpeechRate
        u.rate = k < 1 ? normal * (2 * k - 1) : normal + (k - 1) * 0.19
        u.volume = Float(settings.volume)
        return u
    }

    /// Short words are a guess, so only the languages the user is likely to read count.
    static func language(of text: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(String(text.prefix(1000)))
        let mine = Set((Locale.preferredLanguages + ["nl", "en"]).map { String($0.prefix(2)) })
        let guesses = r.languageHypotheses(withMaximum: 5)
        guard let best = guesses.max(by: { $0.value < $1.value }) else { return nil }
        if best.value > 0.8 || mine.contains(best.key.rawValue) { return best.key.rawValue }
        return guesses.filter { mine.contains($0.key.rawValue) }.max { $0.value < $1.value }?.key.rawValue ?? best.key.rawValue
    }

    static func voice(for text: String, _ settings: SpeechSettings) -> AVSpeechSynthesisVoice? {
        let chosen = settings.voice.isEmpty ? nil : AVSpeechSynthesisVoice(identifier: settings.voice)
        guard let language = language(of: text) else { return chosen }
        // A Dutch voice reading English is hard to follow, so then another voice takes over.
        if let chosen, chosen.language.hasPrefix(language) { return chosen }
        return best(for: language) ?? chosen
    }

    private static func best(for language: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) && !$0.voiceTraits.contains(.isNoveltyVoice) }
        // The language of the user's own region first, such as nl-NL before nl-BE.
        let region = Locale.preferredLanguages.first { $0.hasPrefix(language) }, usual = AVSpeechSynthesisVoice(language: region ?? language)
        guard let top = all.map(\.quality.rawValue).max() else { return usual }
        if let usual, usual.quality.rawValue == top { return usual }
        return all.first { $0.quality.rawValue == top && $0.language == region } ?? all.first { $0.quality.rawValue == top }
    }

    struct Choice: Identifiable, Hashable { var id: String, title: String }

    /// Voices in the languages of the user, best first. Asking macOS takes a moment, so do this off the main thread.
    nonisolated static func choices() -> [Choice] {
        let mine = Set((Locale.preferredLanguages + ["nl", "en"]).map { String($0.prefix(2)) })
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { mine.contains(String($0.language.prefix(2))) && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.identifier.contains(".eloquence.") }
            .sorted { ($0.language.prefix(2), -$0.quality.rawValue, $0.name) < ($1.language.prefix(2), -$1.quality.rawValue, $1.name) }
            .map { v in Choice(id: v.identifier, title: v.name + " (" + (Locale(identifier: Language.isEnglish ? "en" : "nl").localizedString(forIdentifier: v.language) ?? v.language) + ")") }
    }
}

/// The settings for reading aloud, on the page with handy functions.
struct SpeechSection: View {
    @ObservedObject var store: Store
    @ObservedObject private var speaker = Speaker.shared
    @ViewState private var voices: [Speaker.Choice] = []

    init(store: Store) { self.store = store }

    var body: some View {
        let s = store.prefs.speech
        Section {
            HStack(spacing: 10) {
                Image(systemName: ShortcutAction.speak.symbol).font(.title3).foregroundStyle(Color.accent).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Voorlezen"))
                    Text(L("Kopieer tekst (⌘C) en druk op de sneltoets") + (store.prefs.key(.speak).map { " (" + $0.title + ")" } ?? "") + ". " + L("Nog een keer is stoppen."))
                        .font(.caption).foregroundStyle(Color.quiet)
                }
                Spacer()
                Button(speaker.isSpeaking ? L("Stop") : L("Probeer")) {
                    store.onSpeak(L("Hoi! Ik ben Curviko. Zo klink ik als ik iets voorlees."))
                }.explained(L("Leest een stukje voor met deze stem."))
            }
            Picker(L("Stem"), selection: Binding(get: { s.voice }, set: { store.prefs.speech.voice = $0 })) {
                Text(L("Automatisch")).tag("")
                ForEach(voices) { Text($0.title).tag($0.id) }
                if !s.voice.isEmpty, !voices.contains(where: { $0.id == s.voice }) { Text("…").tag(s.voice) }
            }.explained(L("De stem die voorleest."))
            LabeledContent(L("Snelheid")) {
                Text(s.speed.formatted(.number.precision(.fractionLength(0...2))) + "×").foregroundStyle(Color.quiet).monospacedDigit()
                Slider(value: Binding(get: { s.speed }, set: { store.prefs.speech.speed = ($0 * 10).rounded() / 10 }), in: 0.5...2) { Text(L("Snelheid")) }.labelsHidden().frame(width: 200).explained(L("Hoe snel er wordt voorgelezen."))
            }
            LabeledContent(L("Volume")) {
                Slider(value: Binding(get: { s.volume }, set: { store.prefs.speech.volume = $0 }), in: 0.1...1) { Text(L("Volume")) }.labelsHidden().frame(width: 200).explained(L("Hoe hard er wordt voorgelezen."))
            }
        } footer: {
            Text(L("Tekst geselecteerd? Klik er met rechts op en kies Voorzieningen > Curviko: lees voor. Mooiere stemmen download je in Systeeminstellingen > Toegankelijkheid > Gesproken materiaal."))
        }
        .task { voices = await Task.detached { Speaker.choices() }.value }
    }
}
