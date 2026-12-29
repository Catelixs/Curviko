import AppKit
// The bugs the owner found on 26 December 2026: every check repeats the attack.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
@MainActor func run() {
    _ = NSApplication.shared
    let store = Store()

    // 1, 2, 8: a backup with extreme numbers and far too many buddies.
    var state = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state)) as! [String: Any]
    var effects = state["effects"] as! [String: Any]
    (effects["clickCount"], effects["trailLife"]) = (1e308, 1e9)
    state["effects"] = effects
    state["scale"] = 1e308
    let huge: [String: Any] = ["id": UUID().uuidString, "kind": "cat", "size": 1e308, "distance": -1e308, "speed": 1e308, "sleepAfter": 0, "hue": 1e300]
    state["buddy"] = ["isOn": true, "crew": (0..<2000).map { _ in var c = huge; c["id"] = UUID().uuidString; return c }]
    store.restore(from: try! JSONSerialization.data(withJSONObject: ["curviko": 1, "state": state, "images": [:]] as [String: Any]))
    let b = store.state.buddy
    check("1: buddy-grootte begrensd (\(b.size))", b.size <= 160 && b.size >= 28 && Int((b.size * store.state.scale).rounded()) > 0)
    check("1: afstand, snelheid, slaap en kleur begrensd", b.distance == 0 && b.speed == 3 && b.sleepAfter == 3 && b.hue == 180)
    check("2: aantal deeltjes per klik begrensd", store.state.effects.clickCount <= 30)
    check("2: levensduur van het spoor begrensd", store.state.effects.trailLife <= 2)
    check("2: grootte van alle cursors begrensd", store.state.scale <= 2.5)
    check("8: hooguit \(BuddySettings.most) buddies (\(b.crew.count))", b.crew.count == BuddySettings.most)

    // The same for the settings file itself, and a 1.2 file with one buddy.
    let old = try! JSONSerialization.data(withJSONObject: ["buddy": ["kind": "dog", "size": 1e308]])
    check("1: oude instellingen begrensd", (try? AppState.decode(old))?.buddy.size == 160)
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT"); exit(failures == 0 ? 0 : 1)
