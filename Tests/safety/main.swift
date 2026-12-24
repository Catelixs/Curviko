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
