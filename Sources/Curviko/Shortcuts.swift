import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Everything that can have a shortcut that works in every app.
enum ShortcutAction: String, CaseIterable, Identifiable {
    case find, spotlight, highlight, presentation, game, buddy, speak, theme, pause
    var id: String { rawValue }
    var title: String {
        switch self {
        case .find: return L("Vind mijn cursor")
        case .spotlight: return L("Spotlight")
        case .highlight: return L("Markering")
        case .presentation: return L("Presentatiestand")
        case .game: return L("Gamestand")
        case .buddy: return L("Cursor Buddy")
        case .speak: return L("Voorlezen")
        case .theme: return L("Volgende thema")
        case .pause: return L("Curviko pauzeren")
        }
    }
    var symbol: String {
        switch self {
        case .find: return "scope"
        case .spotlight: return "flashlight.on.fill"
        case .highlight: return "circle.circle"
        case .presentation: return "person.wave.2"
        case .game: return "gamecontroller"
        case .buddy: return "pawprint"
        case .speak: return "speaker.wave.2"
        case .theme: return "paintpalette"
        case .pause: return "pause.circle"
        }
    }
    fileprivate var standardKey: Int {
        switch self {
        case .find: return kVK_ANSI_F
        case .spotlight: return kVK_ANSI_S
        case .highlight: return kVK_ANSI_H
        case .presentation: return kVK_ANSI_P
        case .game: return kVK_ANSI_G
        case .buddy: return kVK_ANSI_B
        case .speak: return kVK_ANSI_V
        case .theme: return kVK_ANSI_T
        case .pause: return kVK_ANSI_C
        }
    }
    var standard: KeyCombo { KeyCombo(code: standardKey, modifiers: controlKey | optionKey | cmdKey) }
}

struct KeyCombo: Codable, Hashable {
    var code: Int
    /// Carbon modifiers.
    var modifiers: Int

    /// Saved when the user wants no shortcut, because a missing one means the standard shortcut.
    static let off = KeyCombo(code: -1, modifiers: 0)

    init(code: Int, modifiers: Int) { self.code = code; self.modifiers = modifiers }

    /// Nil when this would take an ordinary key, such as ⌘C or ⌥E, away from other apps.
    init?(code: Int, flags: NSEvent.ModifierFlags) {
        let all: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        let used = all.filter { flags.contains($0.0) }.map(\.1)
        guard used.count > 1 || Self.functionKeys[code] != nil else { return nil }
        self.init(code: code, modifiers: used.reduce(0, |))
    }

    var flags: NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if modifiers & controlKey != 0 { f.insert(.control) }
        if modifiers & optionKey != 0 { f.insert(.option) }
        if modifiers & shiftKey != 0 { f.insert(.shift) }
        if modifiers & cmdKey != 0 { f.insert(.command) }
        return f
    }

    var title: String {
        (modifiers & controlKey != 0 ? "⌃" : "") + (modifiers & optionKey != 0 ? "⌥" : "") + (modifiers & shiftKey != 0 ? "⇧" : "") + (modifiers & cmdKey != 0 ? "⌘" : "") + key
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19",
    ]
    private static let named: [Int: String] = [
        kVK_Space: "␣", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    /// What is printed on the key, in the user's own keyboard layout.
    var key: String {
        if let name = Self.functionKeys[code] ?? Self.named[code] { return name }
        guard code >= 0, let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
        }
        return status == noErr && length > 0 ? String(utf16CodeUnits: chars, count: length).uppercased() : "?"
    }
}

extension Preferences {
    func key(_ action: ShortcutAction) -> KeyCombo? {
        let k = keys[action.rawValue] ?? action.standard
        return k == .off ? nil : k
    }

    /// A shortcut does one thing: giving it to another action takes it away from the first.
    mutating func set(_ combo: KeyCombo?, for action: ShortcutAction) {
        if let combo { for a in ShortcutAction.allCases where a != action && key(a) == combo { keys[a.rawValue] = .off } }
        keys[action.rawValue] = combo == action.standard ? nil : combo ?? .off
    }
}

/// Registers the shortcuts with macOS. This needs no permission, because only these keys are passed on.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    var onPress: (ShortcutAction) -> Void = { _ in }
    private var active: [ShortcutAction: KeyCombo] = [:]
    private var refs: [EventHotKeyRef] = []
    private var isListening = false

    /// Returns the actions whose shortcut macOS refused.
    @discardableResult
    func register(_ keys: [ShortcutAction: KeyCombo]) -> Set<ShortcutAction> {
        guard keys != active else { return refused }
        active = keys
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        refused = []
        listen()
        for (i, action) in ShortcutAction.allCases.enumerated() {
            guard let k = keys[action] else { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(k.code), UInt32(k.modifiers), EventHotKeyID(signature: 0x43525643, id: UInt32(i)), GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { refused.insert(action) }
        }
        return refused
    }
    private var refused: Set<ShortcutAction> = []

    private func listen() {
        guard !isListening else { return }
        isListening = true
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let i = Int(id.id)
            guard ShortcutAction.allCases.indices.contains(i) else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { HotKeys.shared.onPress(ShortcutAction.allCases[i]) }
            return noErr
        }, 1, &type, nil, nil)
    }
}

/// Waits for the keys of a new shortcut. Our own shortcuts are off in the meantime, so they can be typed as well.
@MainActor
final class KeyRecorder: ObservableObject {
    static let shared = KeyRecorder()
    @Published private(set) var action: ShortcutAction? { didSet { onChange() } }
    @Published private(set) var isWrong = false
    var onChange: () -> Void = {}
    private var monitor: Any?
    private var observer: Any?

    func start(_ a: ShortcutAction, _ done: @escaping (KeyCombo?) -> Void) {
        stop()
        action = a
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated { self?.take(Int(e.keyCode), e.modifierFlags, done) }
            return nil
        }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func take(_ code: Int, _ flags: NSEvent.ModifierFlags, _ done: (KeyCombo?) -> Void) {
        let plain = flags.intersection([.command, .option, .control, .shift]).isEmpty
        if plain, code == kVK_Escape { return stop() }
        if plain, code == kVK_Delete { stop(); return done(nil) }
        guard let combo = KeyCombo(code: code, flags: flags) else { isWrong = true; return }
        stop()
        done(combo)
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let observer { NotificationCenter.default.removeObserver(observer) }
        monitor = nil
        observer = nil
        isWrong = false
        if action != nil { action = nil }
    }
}

/// A button that shows the shortcut and records a new one.
struct ShortcutField: View {
    @ObservedObject var store: Store
    @ObservedObject private var recorder = KeyRecorder.shared
    let action: ShortcutAction

    init(store: Store, action: ShortcutAction) { self.store = store; self.action = action }

    var body: some View {
        let isRecording = recorder.action == action, key = store.prefs.key(action)
        HStack(spacing: 6) {
            if isRecording, recorder.isWrong {
                Text(L("Gebruik twee van ⌃ ⌥ ⇧ ⌘, of een F-toets.")).font(.caption).foregroundStyle(Color.quiet)
            } else if !isRecording, key != nil, store.refusedKeys.contains(action) {
                Text(L("Al in gebruik")).font(.caption).foregroundStyle(.red)
            }
            Button {
                if isRecording { recorder.stop() } else { recorder.start(action) { store.prefs.set($0, for: action) } }
            } label: {
                Text(isRecording ? L("Druk op toetsen…") : key?.title ?? L("Geen")).frame(minWidth: 108)
                    .foregroundStyle(isRecording ? Color.accent : key == nil ? .secondary : .primary)
            }.explained(L("Klik en druk je nieuwe sneltoets in."))
            .accessibilityLabel(L("Sneltoets") + " " + action.title)
            Button { recorder.stop(); store.prefs.set(nil, for: action) } label: { Image(systemName: "xmark.circle.fill") }.explained(L("Haal deze sneltoets weg."))
                .buttonStyle(.borderless).foregroundStyle(Color.quiet).explained(L("Geen sneltoets")).accessibilityLabel(L("Geen sneltoets"))
                .opacity(key == nil ? 0 : 1).disabled(key == nil)
        }
    }
}
