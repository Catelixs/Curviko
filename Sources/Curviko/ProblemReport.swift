import AppKit

/// A new GitHub issue with the facts that help to find a bug. Nothing about the person: no name, no files, no apps.
enum ProblemReport {
    static func facts(kind: String) -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var chip = "Intel"
        #if arch(arm64)
        chip = "Apple silicon"
        #endif
        return """
        - Curviko: \(Updater.version)
        - macOS: \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)
        - Mac: \(SystemCursor.hardwareModel) (\(chip))
        - Cursor: \(kind)
        - Room around the cursor: \(SystemCursor.padsCanvas ? "on" : "off")
        """
    }

    static func url(kind: String) -> URL {
        let body = """
        **What happened?**


        **What did you expect?**


        **Does it happen in every app, or only in some?**


        ---
        \(facts(kind: kind))

        Want to help more? Settings → Log file → Show in Finder, and drag Curviko.log here. Look at it first: it only says what went wrong.
        """
        var c = URLComponents(string: "https://github.com/\(Updater.repository)/issues/new")!
        c.queryItems = [URLQueryItem(name: "body", value: body)]
        return c.url ?? URL(string: "https://github.com/\(Updater.repository)/issues")!
    }
}

extension Store {
    /// What kind of arrow is in use, in plain words for a bug report.
    var cursorKind: String {
        guard cursorsEnabled, let d = design(for: .arrow) else { return "macOS" }
        let built = Catalog.designs.contains { $0.id == d.id }
        switch d.source {
        case .shape: return built ? "theme" : "own shape"
        case .sticker(let s): if case .emoji = s.picture { return "emoji" } else { return "photo or GIF" }
        case .pixels, .frames: return built ? "theme (pixel art)" : "pixel art"
        case .image: return "picture file"
        }
    }
}
