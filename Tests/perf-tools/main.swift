import AppKit
func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
func server() -> Double { let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", "ps -o time= -p $(pgrep -x WindowServer)"]; p.standardOutput = o; try! p.run(); p.waitUntilExit(); let t = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":").map { Double($0) ?? 0 }; return t.reduce(0) { $0 * 60 + $1 } }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func measure(_ n: String, _ body: () -> Void = {}) { let w = server(), c = cpu(), t = CACurrentMediaTime(); while CACurrentMediaTime() - t < 3 { body(); spin(0.008) }; let d = CACurrentMediaTime() - t, me = (cpu() - c) / d * 100; print(n, "Curviko \(Int(me))%  WindowServer \(Int((server() - w) / d * 100))%") }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
    let home = NSEvent.mouseLocation, H = NSScreen.screens[0].frame.height, t0 = CACurrentMediaTime()
    func circle() { let a = (CACurrentMediaTime() - t0) * 5; CGWarpMouseCursorPosition(CGPoint(x: 700 + 300 * cos(a), y: 450 + 200 * sin(a))) }
    let t = ToolEngine(); t.start(); measure("nothing on, resting"); measure("nothing on, moving", circle)
    var s = ToolEngine.State(); s.highlight = true; t.apply(s); spin(0.5); measure("highlight, resting"); measure("highlight, moving") { circle(); t.refresh() }
    s.spotlight = true; t.apply(s); spin(0.6); measure("spotlight, resting"); measure("spotlight, moving") { circle(); t.refresh() }
    t.apply(.init()); let bud = BuddyEngine(); bud.start(); var bs = BuddySettings(); bs.isOn = true; bs.sleeps = false; bud.apply(bs); spin(3); measure("buddy, resting"); measure("buddy, following") { circle(); bud.refresh() }; bud.apply(nil)
    let h = IdleHider(); h.update(after: 5); t.apply(.init()); measure("hide when resting on")
    h.update(after: nil); CGWarpMouseCursorPosition(CGPoint(x: home.x, y: H - home.y)); CGAssociateMouseAndMouseCursorPosition(1); exit(0)
}
MainActor.assumeIsolated { run() }
