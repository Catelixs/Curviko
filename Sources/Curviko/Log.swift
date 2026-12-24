import Foundation

/// What went wrong, so a problem can be found later. A plain text file in `~/Library/Logs/Curviko` (also in the
/// Console app). It stays on this Mac and is never sent. Paths in the home folder are written with "~", so a log you
/// share does not show the name of your account. Old lines move to `Curviko-old.log`, so it never grows large.
enum Log {
    static var folder: URL {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CURVIKO_DATA"] != nil { return AppFolders.root }
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Curviko", isDirectory: true)
    }
    static var file: URL { folder.appendingPathComponent("Curviko.log") }
    static let limit = 256 * 1024

    private static let queue = DispatchQueue(label: "io.github.catelixs.curviko.log")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func info(_ text: String) { write("INFO", text) }
    static func warning(_ text: String) { write("WARNING", text) }
    static func error(_ text: String) { write("ERROR", text) }

    /// Home folder as "~", one line per entry, at most 500 characters.
    static func clean(_ text: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let flat = text.replacingOccurrences(of: home, with: "~").replacingOccurrences(of: "\n", with: " ")
        return flat.count > 500 ? String(flat.prefix(500)) + "…" : flat
    }

    private static func write(_ level: String, _ text: String) {
        let line = "\(stamp.string(from: Date())) [\(level)] \(clean(text))\n"
        queue.async {
            let files = FileManager.default
            try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            if let size = (try? files.attributesOfItem(atPath: file.path))?[.size] as? Int, size > limit {
                let old = folder.appendingPathComponent("Curviko-old.log")
                try? files.removeItem(at: old)
                try? files.moveItem(at: file, to: old)
            }
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: file) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    /// Waits until every line is on disk (for tests and before quitting).
    static func flush() { queue.sync {} }
}
