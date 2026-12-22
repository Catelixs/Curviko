import AppKit
import SwiftUI
// What the style of the window costs. Only while the window is in front.
func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
@MainActor func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
@MainActor func measure(_ n: String, _ s: Double = 3) { let c = cpu(), t = CACurrentMediaTime(); spin(s); print(n, String(format: "%.1f%%", (cpu() - c) / (CACurrentMediaTime() - t) * 100)) }
func sh(_ c: String) -> String { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", c]; let o = Pipe(); p.standardOutput = o; try? p.run(); p.waitUntilExit(); return String(data: o.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "" }
/// What the window server spends, which draws the layers.
func server(_ s: Int = 3) -> String { sh("top -l \(s + 1) -s 1 -stats pid,cpu -pid $(pgrep -x WindowServer) | grep -E '^[0-9]+ ' | tail -\(s) | awk '{t+=$2} END {printf \"%.1f%%\", t/NR}'") }
@MainActor func run() {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.regular); NSApp.finishLaunching(); Language.isEnglish = true
    let store = Store()
    let w = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 900, height: 660), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: ContentView(store: store, page: .settings).environment(\.controlActiveState, .key)); NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); spin(1)
    print("window server, nothing:", server())
    for t in [UITheme.standard, .midnight, .frost, .space, .blur] { var p = store.prefs; p.uiTheme = t; store.prefs = p; spin(0.5); measure("theme \(t.rawValue), window in front")
        if t == .frost || t == .space { print("  window server:", server()); for n in 0..<2 { _ = sh("screencapture -x -o -l \(w.windowNumber) \(CommandLine.arguments[1])/screen-\(t.rawValue)-\(n).png"); spin(0.7) } } }
    for e in [UIEffect.rain, .mist] { var p = store.prefs; p.uiEffect = e; store.prefs = p; spin(0.5); measure("effect \(e.rawValue)") }
    w.orderOut(nil); NSApp.hide(nil); spin(0.5); measure("window hidden")
    w.close(); exit(0)
}
MainActor.assumeIsolated { run() }
