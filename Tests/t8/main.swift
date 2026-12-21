import AppKit
import Carbon.HIToolbox
import SwiftUI
let out = URL(fileURLWithPath: CommandLine.arguments[1])
var fails = 0
func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n); if !ok { fails += 1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
let visible = unsafeBitCast(dlsym(dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW), "CGCursorIsVisible") ?? dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGCursorIsVisible"), to: (@convention(c) () -> UInt32).self)
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching(); Language.isEnglish = false
    // Shortcuts
    var p = Preferences(); check("standaard: \(p.key(.find)!.title)", p.key(.pause)!.title == "⌃⌥⌘C" && p.key(.find)!.modifiers == controlKey | optionKey | cmdKey)
    check("⌘C en ⌥E geweigerd", KeyCombo(code: kVK_ANSI_C, flags: .command) == nil && KeyCombo(code: kVK_ANSI_E, flags: .option) == nil && KeyCombo(code: kVK_F6, flags: []) != nil)
    p.set(p.key(.pause), for: .find); check("één toets, één actie", p.key(.pause) == nil && p.key(.find)!.title == "⌃⌥⌘C"); p.set(nil, for: .game); check("geen toets", p.key(.game) == nil)
    let back = try! JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p)); check("toetsen bewaard", back == p)
    func old(_ s: String) -> AppState { try! AppState.decode(Data(s.utf8)) }
    check("oude schakelaar uit blijft uit", old(#"{"prefs":{"hotKey":false}}"#).prefs.key(.pause) == nil && old(#"{"prefs":{"hotKey":true}}"#).prefs.key(.pause) != nil)
    check("oude instellingen krijgen standaard", old(#"{"prefs":{"saveEnergy":true}}"#).prefs.tools == ToolSettings() && old(#"{"prefs":{"saveEnergy":true}}"#).prefs.saveEnergy)
    var hits: [ShortcutAction] = []; HotKeys.shared.onPress = { hits.append($0) }
    let all = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.standard) }); let refused = HotKeys.shared.register(all); check("macOS accepteert alle toetsen \(refused)", refused.isEmpty)
    for i in ShortcutAction.allCases.indices { var ev: EventRef?, id = EventHotKeyID(signature: 0x43525643, id: UInt32(i)); CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &ev); SetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id); SendEventToEventTarget(ev, GetApplicationEventTarget()) }
    check("elke toets de juiste actie", hits == ShortcutAction.allCases); HotKeys.shared.register([:])
    var got: KeyCombo?? = .none; let r = KeyRecorder.shared; r.start(.find) { got = $0 }; r.take(kVK_ANSI_K, .command, { got = $0 }); check("te gewone toets: hint", r.isWrong && r.action == .find); r.take(kVK_ANSI_K, [.command, .shift], { got = $0 }); check("opnemen", got??.title == "⇧⌘K" && r.action == nil); r.start(.find) { _ in }; r.take(kVK_Escape, [], { _ in fails += 1 }); check("escape stopt", r.action == nil)
    // Find
    check("cirkel krimpt en stopt", FindMoment.at(0)!.diameter > 1000 && abs(FindMoment.at(0.5)!.diameter - 130) < 1 && FindMoment.at(1.59)!.dark < 0.02 && FindMoment.at(1.6) == nil)
    // Modes
    let store = Store(); store.effects.enabled = false; store.effects.trail = .line; store.mode = .presentation; var e = store.activeEffects
    check("presentatie: klikken aan, trail uit, ook schermvullend", e.isActive && e.click == .ring && e.trail == .none && !e.pauseInFullScreen && store.tools.highlight && store.effects.trail == .line && !store.effects.enabled)
    store.effects.enabled = true; store.mode = .game; check("gamestand: alles uit", !store.activeEffects.isActive && !store.tools.highlight && store.effects.enabled); store.prefs.tools.highlight = true; check("ook markering", !store.tools.highlight); store.mode = .normal; check("markering terug", store.tools.highlight && store.activeEffects.isActive)
    store.prefs.battery = .off; store.onBattery = true; check("batterij: effecten uit", !store.activeEffects.isActive); store.prefs.battery = .save; check("batterij: besparen", store.savesEnergy && store.activeEffects.isActive); store.onBattery = false; check("stekker erin", !store.savesEnergy)
    store.isPaused = true; check("pauze: geen markering", !store.tools.highlight && store.hideAfter == nil); store.isPaused = false; e = store.effects
    let first = store.themes[0], second = store.themes[1]; store.apply(first); store.nextTheme(); check("volgende thema", store.isCurrent(second)); store.apply(store.themes.last!); store.nextTheme(); check("rond", store.isCurrent(first))
    store.spotlight = true; store.mode = .game; store.reset(); check("herstellen zet alles uit", !store.spotlight && store.mode == .normal)
    print("    batterij nu:", PowerSource.isBattery)
    // Engine
    let t = ToolEngine(); t.start(); check("uit: geen vensters", t.windowCount == 0)
    t.find(); check("zoeken loopt", t.windowCount == NSScreen.screens.count && t.isRunning && t.look.ring != nil); spin(0.8); check("cirkel bij cursor \(Int(t.look.ring ?? 0))", abs((t.look.ring ?? 0) - 130) < 12); spin(1.2); check("daarna alles weg", t.windowCount == 0 && !t.isRunning)
    var st = ToolEngine.State(); st.spotlight = true; t.apply(st); spin(0.8); check("spotlight staat stil zonder tekenen", t.windowCount > 0 && !t.isRunning && t.look.light == st.settings.spotlightSize && abs(t.look.darkness - 0.65) < 0.001)
    st.highlight = true; t.apply(st); check("markering", t.look.halo); t.isCursorHidden = true; check("markering weg als cursor weg is", !t.look.halo); t.isCursorHidden = false; t.isQuiet = { true }; t.refresh(); check("markering wacht in schermvullende app, spotlight niet", !t.look.halo && t.look.light != nil); t.isQuiet = { false }
    t.find(); spin(0.7); check("zoeken met spotlight aan", t.look.ring != nil && t.look.light! <= 140); spin(1.2); check("spotlight terug", t.look.light == 260 && t.windowCount > 0)
    t.apply(.init()); check("uit: alles gesloten", t.windowCount == 0)
    // Hide
    _ = SystemCursor.shared; let h = IdleHider(); var idle = 0.0, states: [Bool] = []; h.idle = { idle }; h.onChange = { states.append($0) }
    check("cursor zichtbaar", visible() == 1); h.update(after: 0.3); spin(0.6); check("blijft bij gebruik", !h.isHidden && visible() == 1); idle = 99; spin(0.6); check("verborgen", h.isHidden && visible() == 0); idle = 0; spin(1.3); check("terug bij beweging", visible() == 1 && states.prefix(2) == [true, false]); idle = 99; spin(0.7); let hid = visible() == 0; h.update(after: nil); let t1 = CACurrentMediaTime(); while visible() == 0, CACurrentMediaTime() - t1 < 0.5 { spin(0.005) }; check("uitzetten toont hem na \(Int((CACurrentMediaTime() - t1) * 1000)) ms", hid && visible() == 1 && !h.isHidden); spin(0.6); check("blijft zichtbaar", visible() == 1)
    check("echte stilstand leesbaar: \(Int(IdleHider().idle())) s", IdleHider().idle() >= 0)
    Notice.show("Gamestand: aan", "gamecontroller"); spin(0.2); let notice = NSApp.windows.first { $0.level == .statusBar && $0.isVisible }; check("melding \(notice?.frame ?? .zero)", notice != nil && notice!.frame.width > 120); spin(1.5); check("melding weg", !NSApp.windows.contains { $0.level == .statusBar && $0.isVisible })
    // Every Dutch text has a translation
    let files = try! FileManager.default.contentsOfDirectory(atPath: "Sources/Curviko").map { try! String(contentsOfFile: "Sources/Curviko/" + $0, encoding: .utf8) }.joined(), rx = try! NSRegularExpression(pattern: #"(?<![A-Za-z])L\("([^"\\]+)"\)"#)
    let used = Set(rx.matches(in: files, range: NSRange(files.startIndex..., in: files)).map { String(files[Range($0.range(at: 1), in: files)!]) }); let missing = used.filter { Language.table[$0] == nil && !["Nederlands", "Emoji", "Trail", "Cursor", "Ring", "…"].contains($0) }; check("alles vertaald \(missing)", missing.isEmpty)
    // Pictures
    func layers(_ look: ToolLayers.Look, _ s: ToolSettings, _ name: String) { let l = ToolLayers(), w = 700, hh = 440; l.root.frame = CGRect(x: 0, y: 0, width: w, height: hh); l.draw(look, s, at: CGPoint(x: 330, y: 220), reach: 1900)
        let c = CGContext(data: nil, width: w, height: hh, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: 1)!; c.setFillColor(CGColor(red: 0.9, green: 0.93, blue: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: hh)); c.setFillColor(CGColor(gray: 0.5, alpha: 1)); for y in stride(from: 10, to: hh, by: 40) { c.fill(CGRect(x: 20, y: y, width: 600, height: 8)) }; l.root.render(in: c); try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name)) }
    var s = ToolSettings(); layers(.init(halo: true, light: 260, darkness: 0.65, softness: 0.3), s, "licht.png"); s.highlightStyle = .glow; layers(.init(halo: true, ring: 130, ringAlpha: 1), s, "gloed.png")
    func shot<V: View>(_ v: V, _ w: Double, _ h: Double, _ n: String, dark: Bool = false) {
        let win = NSWindow(contentRect: CGRect(x: -5000, y: 0, width: w, height: h), styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: v.frame(width: w, height: h).background(Color(nsColor: .windowBackgroundColor))); win.contentView = host; host.layoutSubtreeIfNeeded(); spin(0.3)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!; host.cacheDisplay(in: host.bounds, to: rep)
        func previews(_ v: NSView) -> [NSView] { (v is PreviewView ? [v] : []) + v.subviews.flatMap(previews) }
        NSGraphicsContext.saveGraphicsState(); let gc = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = gc
        for v in previews(host) { let r = v.convert(v.bounds, to: host), c = gc.cgContext; c.saveGState(); c.translateBy(x: r.minX, y: host.isFlipped ? host.bounds.height - r.maxY : r.minY); c.clip(to: v.bounds); v.layer!.sublayers!.forEach { l in c.saveGState(); c.translateBy(x: l.frame.minX, y: l.frame.minY); l.render(in: c); c.restoreGState() }; c.restoreGState() }
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); win.close() }
    store.prefs.tools.highlight = true; store.prefs.tools.hideIdle = true
    shot(ContentView(store: store, page: .tools), 900, 1250, "handig.png"); Language.isEnglish = true; store.spotlight = true; store.prefs.mode = .dark; shot(ContentView(store: store, page: .tools), 780, 660, "tools-en.png", dark: true); shot(ContentView(store: store, page: .settings), 780, 900, "settings.png")
    SystemCursor.shared.restoreAll(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
