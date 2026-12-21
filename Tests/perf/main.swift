import AppKit
import SwiftUI
func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func measure(_ n: String, _ s: Double = 2, _ body: () -> Void = {}) { let c = cpu(), t = CACurrentMediaTime(); while CACurrentMediaTime() - t < s { body(); spin(0.008) }; print(n, "\(Int((cpu() - c) / (CACurrentMediaTime() - t) * 100))%") }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.regular); NSApp.finishLaunching(); UserDefaults.standard.setVolatileDomain(["AppleLanguages": ["nl"]], forName: UserDefaults.argumentDomain); Language.isEnglish = false
    let store = Store(); store.apply(store.themes[2])
    measure("leeg")
    let engine = EffectEngine(); engine.start(store.effects); spin(0.1)
    let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height
    if let e = NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { NSApp.sendEvent(e); NSApp.postEvent(e, atStart: true); if let x = NSApp.nextEvent(matching: .any, until: Date() + 0.2, inMode: .default, dequeue: true) { NSApp.sendEvent(x) } }
    let t0 = CACurrentMediaTime()
    measure("effecten, muis beweegt") { let a = (CACurrentMediaTime() - t0) * 5; CGWarpMouseCursorPosition(CGPoint(x: 700 + 300 * cos(a), y: 450 + 200 * sin(a))) }
    CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1)
    spin(1); measure("effecten, muis stil")
    var off = store.effects; off.enabled = false; engine.apply(off)
    let w = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 800, height: 640), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
    store.importFiles([URL(fileURLWithPath: CommandLine.arguments[1])], for: .arrow); store.assign(store.state.designs[0].id, to: .arrow); measure("GIF-cursor actief")
    for (p, q) in [(Page.themes, Part.cursor), (.customize, .cursor), (.customize, .trail), (.customize, .click)] {
        w.contentView = NSHostingView(rootView: ContentView(store: store, page: p, part: q)); w.makeKeyAndOrderFront(nil); spin(0.8)
        measure("venster \(p) \(q) open"); w.orderOut(nil); spin(0.3); measure("venster \(p) \(q) dicht")
    }
    SystemCursor.shared.restoreAll(); w.close()
    exit(0) // kort
}
MainActor.assumeIsolated { run() }
