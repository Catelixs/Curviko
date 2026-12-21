import AppKit
MainActor.assumeIsolated {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.regular); NSApp.finishLaunching()
    var fails = 0, state = ""
    func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
    func until(_ limit: Double, _ c: () -> Bool) -> Bool { let t = Date(); while !c() { if Date().timeIntervalSince(t) > limit { return false }; spin(0.02) }; return true }
    func check(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", n, "|", state, "actief:", NSApp.isActive); if !ok { fails += 1 } }
    func covered() -> Bool { !FullScreen.frames(coveredBy: getpid()).isEmpty }
    let w = NSWindow(contentRect: NSScreen.main!.visibleFrame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false; w.collectionBehavior = .fullScreenPrimary
    for n in [NSWindow.willEnterFullScreenNotification, NSWindow.didEnterFullScreenNotification, NSWindow.willExitFullScreenNotification, NSWindow.didExitFullScreenNotification] {
        NotificationCenter.default.addObserver(forName: n, object: w, queue: .main) { state = $0.name.rawValue } }
    NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); w.setFrame(NSScreen.main!.visibleFrame, display: true)
    _ = until(3) { w.isVisible && w.isKeyWindow }
    for round in 1...3 {
        check("\(round) gemaximaliseerd niet schermvullend", !covered())
        w.toggleFullScreen(nil); check("\(round) overgang klaar", until(10) { state.contains("DidEnter") }); check("\(round) schermvullend herkend", until(2, covered))
        w.toggleFullScreen(nil); check("\(round) terug klaar", until(10) { state.contains("DidExit") }); check("\(round) weer normaal", until(2) { !covered() })
    }
    w.close(); print(fails == 0 ? "ALLES GOED" : "\(fails) MISLUKT"); exit(fails == 0 ? 0 : 1)
}
