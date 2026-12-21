import AppKit
// What exploring buddies cost: this process and the window server, in percent of one core.
MainActor.assumeIsolated {
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
    func spin(_ s: Double) { RunLoop.main.run(until: Date() + s) }
    func server() -> Double { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/ps"); p.arguments = ["-axo", "time=,comm="]; let o = Pipe(); p.standardOutput = o; try! p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); let l = String(decoding: d, as: UTF8.self).split(separator: "\n").first { $0.contains("WindowServer") }!; return l.split(separator: " ")[0].split(separator: ":").reduce(0) { $0 * 60 + Double($1)! } }
    func own() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
    func memory() -> Double { var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4); _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }; return Double(i.phys_footprint) / 1e6 }
    func measure(_ n: String, _ s: Double = 12) { let a = own(), b = server(), t = CACurrentMediaTime(); spin(s); let d = CACurrentMediaTime() - t; print(String(format: "%@: app %.2f%%  window server %.1f%%  geheugen %.0f MB", n, (own() - a) / d * 100, (server() - b) / d * 100, memory())) }
    let e = BuddyEngine(); e.start(); measure("geen buddy's")
    var s = BuddySettings(); s.isOn = true; s.kind = .fox; s.behavior = .explore; s.sleeps = false; e.apply(s); spin(2); measure("1 op ontdekking")
    for k in [BuddyKind.owl, .cat, .ghost, .starbear, .dragon] { s.add(k); s.behavior = .explore; s.sleeps = false }; e.apply(s); spin(2); measure("6 op ontdekking")
    e.apply(nil); measure("weer uit"); exit(0)
}
