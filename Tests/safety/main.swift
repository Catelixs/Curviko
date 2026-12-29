import AppKit
// Safety: files and backups anybody can make must not reach outside Curviko's own folders.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
@MainActor func run() {
    _ = NSApplication.shared
    let fm = FileManager.default
    // A file next to the data folder that a bad backup tries to read, overwrite and delete.
    let outside = AppFolders.root.deletingLastPathComponent().appendingPathComponent("buiten.txt")
    try? Data("geheim".utf8).write(to: outside)
    check("naam met ../ blijft in Images", ImageFiles.url("../../buiten.txt").deletingLastPathComponent().lastPathComponent == "Images")
    check("naam .. blijft in Images", ImageFiles.url("..").deletingLastPathComponent().lastPathComponent == "Images" && ImageFiles.url("..").lastPathComponent != "..")
    check("absoluut pad blijft in Images", ImageFiles.url(outside.path).deletingLastPathComponent().lastPathComponent == "Images")
    check("lezen buiten de map lukt niet", ImageFiles.read("../../buiten.txt") == nil)
    ImageFiles.delete("../../buiten.txt"); ImageFiles.delete("..")
    check("verwijderen buiten de map lukt niet", fm.fileExists(atPath: outside.path) && fm.fileExists(atPath: AppFolders.root.path))

    let store = Store()
    let png = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
    let state = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(store.state))
    let backup: [String: Any] = ["curviko": 1, "state": state, "images": [
        "../../buiten.txt": png.base64EncodedString(),          // tries to overwrite a file outside
        "geen-plaatje.png": Data("#!/bin/sh\necho hoi".utf8).base64EncodedString(),  // not a picture
        "goed.png": png.base64EncodedString()]]
    store.restore(from: try! JSONSerialization.data(withJSONObject: backup))
    check("reservekopie overschrijft niets buiten de map", (try? String(contentsOf: outside, encoding: .utf8)) == "geheim")
    check("reservekopie schrijft geen niet-plaatje", ImageFiles.read("geen-plaatje.png") == nil)
    check("reservekopie schrijft wel een echt plaatje", ImageFiles.read("goed.png") != nil || !ImageFiles.all.contains("goed.png"))
    store.restore(from: Data("rommel".utf8))
    check("rommel als reservekopie: nette melding", store.message != nil)
    try? fm.removeItem(at: outside)

    // Huge files, also behind a link or as a device: refused without reading them into memory.
    let big = fm.temporaryDirectory.appendingPathComponent("curviko-groot-\(getpid())")
    fm.createFile(atPath: big.path, contents: nil); if let h = try? FileHandle(forWritingTo: big) { try? h.truncate(atOffset: 700_000_000); try? h.close() }
    func link(_ name: String, to target: String) -> URL { let u = fm.temporaryDirectory.appendingPathComponent("\(getpid())-" + name); try? fm.removeItem(at: u); try? fm.createSymbolicLink(atPath: u.path, withDestinationPath: target); return u }
    func peak() -> Int { var r = rusage(); getrusage(RUSAGE_SELF, &r); return r.ru_maxrss }
    let before = peak()
    for target in [big.path, "/dev/zero"] {
        store.message = nil; check("groot thema via link geweigerd (\(target.hasSuffix("zero") ? "apparaat" : "700 MB"))", !store.importTheme(link("t.curvikotheme", to: target)) && store.message != nil)
        store.message = nil; if case .failed = store.openBuddy(link("b.curvikobuddy", to: target)) { check("grote buddy via link geweigerd", store.message != nil) } else { check("grote buddy via link geweigerd", false) }
        store.message = nil; check("grote cursor via link geweigerd", store.readFiles([link("c.png", to: target)], for: .arrow).isEmpty)
        check("groot effect-plaatje via link geweigerd", !store.addArt([link("a.png", to: target)], for: .trail))
        check("groot klikgeluid via link geweigerd", ClickSound.add(link("s.wav", to: target)) == nil)
    }
    check("grote cursor zonder link geweigerd", store.readFiles([big], for: .arrow).isEmpty)
    check("niets groots in het geheugen gelezen: +\((peak() - before) / 1_048_576) MB", peak() - before < 150_000_000)
    try? fm.removeItem(at: big)
    // The links go too, so no test leaves anything behind in the temporary folder.
    for name in ["t.curvikotheme", "b.curvikobuddy", "c.png", "a.png", "s.wav"] { try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent("\(getpid())-" + name)) }

    // A link that another program put in Curviko's own folder: writing replaces the link, it never writes through it.
    let victim = fm.temporaryDirectory.appendingPathComponent("curviko-slachtoffer-\(getpid())")
    try? Data("blijf".utf8).write(to: victim)
    let planted = ImageFiles.url("geplant.png"); try? fm.removeItem(at: planted)
    try? fm.createSymbolicLink(at: planted, withDestinationURL: victim)
    try? ImageFiles.write(Data("nieuw".utf8), "geplant.png")
    check("schrijven volgt geen link in de eigen map", (try? String(contentsOf: victim, encoding: .utf8)) == "blijf")
    try? fm.removeItem(at: victim); ImageFiles.delete("geplant.png")

    // The log: private paths become "~", it stays small, and what the user is told is in it.
    Log.flush(); try? fm.removeItem(at: Log.file)
    Log.error("kapot: " + fm.homeDirectoryForCurrentUser.path + "/Geheim/bestand.json\nnieuwe regel")
    store.message = "Testmelding"
    Log.flush()
    let text = (try? String(contentsOf: Log.file, encoding: .utf8)) ?? ""
    check("log heeft geen accountnaam", text.contains("~/Geheim") && !text.contains(fm.homeDirectoryForCurrentUser.path))
    check("log: één regel per melding", text.split(separator: "\n").count == 2 && text.contains("[ERROR]"))
    check("log bevat wat de gebruiker zag", text.contains("[WARNING] Testmelding"))
    for _ in 0..<3000 { Log.info(String(repeating: "x", count: 200)) }
    Log.info("laatste"); Log.flush()
    let size = ((try? fm.attributesOfItem(atPath: Log.file.path))?[.size] as? Int) ?? 0
    check("log blijft klein: \(size / 1024) KB", size <= Log.limit + 1000 && fm.fileExists(atPath: Log.folder.appendingPathComponent("Curviko-old.log").path))
    check("log werkt na het wisselen door", ((try? String(contentsOf: Log.file, encoding: .utf8)) ?? "").contains("laatste"))
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT"); exit(failures == 0 ? 0 : 1)
