import AppKit

/// The sound of a click: one of macOS's own or a file of the user.
@MainActor
enum ClickSound {
    static let system = ["Tink", "Pop", "Bottle", "Morse", "Ping", "Glass", "Frog", "Purr", "Blow", "Funk", "Hero", "Submarine", "Basso", "Sosumi"]
    private static var loaded: (name: String, sound: NSSound)?

    static func play(_ name: String, volume: Double) {
        guard !name.isEmpty else { loaded = nil; return }
        if loaded?.name != name {
            loaded = (name.contains(".") ? ImageFiles.read(name).flatMap { NSSound(data: $0) } : NSSound(named: name)?.copy() as? NSSound).map { (name, $0) }
        }
        guard let sound = loaded?.sound else { return }
        // Start again at every click, also when the last one still sounds.
        sound.stop()
        sound.volume = Float(volume)
        sound.play()
    }

    /// Copies a sound into the app's folder.
    static func add(_ url: URL) -> String? {
        guard let data = try? Data(contentsOf: url), data.count < 5_000_000, NSSound(data: data) != nil else { return nil }
        let file = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "snd" : url.pathExtension.lowercased())
        return (try? ImageFiles.write(data, file)) == nil ? nil : file
    }
}
