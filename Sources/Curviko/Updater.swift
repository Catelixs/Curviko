import AppKit
import CryptoKit

/// Looks on GitHub for a newer version, at most once a day, and installs it
/// when you ask for it. Only the question "what is the newest version?" goes out:
/// nothing about you, your cursors or your Mac is sent.
enum Updater {
    static let repository = "Catelixs/Curviko"
    static let bundleID = "io.github.catelixs.curviko"
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases/latest")! }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    struct Release: Equatable {
        let version: String
        let download: URL
        /// SHA-256 of the disk image, as GitHub calculated it.
        let digest: String
    }
    enum Result { case newer(Release), upToDate, failed }
    private struct Problem: Error { let text: String }
    private static let lastCheckKey = "lastUpdateCheck"

    private static var latest: URL {
        #if DEBUG
        // Only in a debug build: a release never takes its updates from anywhere else.
        if let test = ProcessInfo.processInfo.environment["CURVIKO_UPDATE_TEST"].flatMap(URL.init) { return test }
        #endif
        return URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    /// True when the app runs straight from the disk image or from the hidden
    /// place macOS uses for downloads that were not moved yet.
    static var isRunningFromDownload: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    // MARK: - Checking

    @MainActor static func checkDaily(enabled: Bool, _ completion: @escaping (Release) -> Void) {
        let last = UserDefaults.standard.object(forKey: lastCheckKey) as? Date ?? .distantPast
        guard enabled, Bundle.main.bundleIdentifier == bundleID,
              Date().timeIntervalSince(last) > 86_400 || Date() < last else { return }
        check { if case let .newer(release) = $0 { completion(release) } }
    }

    /// Everyone who asked while the question was on its way gets the same answer.
    @MainActor private static var waiting: [@MainActor (Result) -> Void] = []
    /// An answer stays good for a minute, so pressing "Check" again and again asks GitHub once
    /// (GitHub allows 60 questions an hour).
    @MainActor private static var recent: (time: Double, result: Result)?

    @MainActor static func check(_ completion: @escaping @MainActor (Result) -> Void) {
        if let recent, ProcessInfo.processInfo.systemUptime - recent.time < 60 { return completion(recent.result) }
        waiting.append(completion)
        guard waiting.count == 1 else { return }
        var request = URLRequest(url: latest, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Curviko", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        URLSession.shared.dataTask(with: request) { data, response, problem in
            let status = (response as? HTTPURLResponse)?.statusCode
            let release = status == 200 ? data.flatMap(release) : nil
            if release == nil { Log.warning("Update check failed: " + (problem.map { $0.localizedDescription } ?? "answer \(status.map(String.init) ?? "none")")) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let result: Result
                    if let release {
                        UserDefaults.standard.set(Date(), forKey: lastCheckKey)
                        result = isNewer(release.version, than: version) ? .newer(release) : .upToDate
                        recent = (ProcessInfo.processInfo.systemUptime, result)
                    } else { result = .failed }
                    let all = waiting
                    waiting = []
                    all.forEach { $0(result) }
                }
            }
        }.resume()
    }

    static func release(from answer: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: answer) as? [String: Any], let tag = json["tag_name"] as? String,
              let file = (json["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == "Curviko.dmg" }),
              let url = (file["browser_download_url"] as? String).flatMap(URL.init), (url.scheme == "https" && url.host == "github.com") || latest.scheme == "http",
              let digest = file["digest"] as? String, digest.hasPrefix("sha256:") else { return nil }
        return Release(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")), download: url, digest: String(digest.dropFirst(7)))
    }

    static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    // MARK: - Installing

    /// False when the app cannot replace itself: it runs from the disk image, or
    /// is in a folder that belongs to someone else.
    static var canInstall: Bool {
        !isRunningFromDownload && Bundle.main.bundlePath.hasSuffix(".app")
            && FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    /// Puts the new version in place of this one. The current app stays as it is
    /// until the new one has been checked completely.
    static func install(_ release: Release) async throws {
        let files = FileManager.default, app = Bundle.main.bundleURL
        let work = files.temporaryDirectory.appendingPathComponent("Curviko-Update-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }

        let image = work.appendingPathComponent("Curviko.dmg")
        let (download, response) = try await URLSession.shared.download(from: release.download)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem(text: "download") }
        try files.moveItem(at: download, to: image)
        let hash = SHA256.hash(data: try Data(contentsOf: image, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard hash == release.digest.lowercased() else { throw Problem(text: "digest") }

        let disk = work.appendingPathComponent("disk", isDirectory: true)
        try run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", disk.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }
        // On the same disk as the app, so putting it in place is one step.
        let near = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: near) }
        let new = near.appendingPathComponent("Curviko.app")
        try run("/usr/bin/ditto", [disk.appendingPathComponent("Curviko.app").path, new.path])
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", new.path])
        let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == bundleID,
              info?["CFBundleShortVersionString"] as? String == release.version else { throw Problem(text: "contents") }
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    /// Opens the new version as soon as this one has stopped.
    static func reopenAfterQuit() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; open \"$1\"",
                             "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath]
        try? process.run()
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Problem(text: tool) }
    }
}

// MARK: - In the app

extension Store {
    /// The daily check: quiet, without pop-ups.
    func checkDaily() {
        guard NuvikoOnline.shared.isOnline else { return }
        Updater.checkDaily(enabled: prefs.checkForUpdates) { [weak self] in self?.newVersion = $0 }
    }

    /// "Check now" in Settings and the menu.
    func checkNow() {
        guard !isUpdating else { return }
        // Offline the notice in Settings says so; asking would only end in an error.
        guard NuvikoOnline.shared.isOnline else { updateNote = nil; return }
        updateNote = L("Zoeken…")
        Updater.check { [weak self] result in
            guard let self else { return }
            switch result {
            case let .newer(release):
                self.newVersion = release
                self.updateNote = nil
            case .upToDate:
                self.newVersion = nil
                self.updateNote = L("Je hebt de nieuwste versie.")
            case .failed:
                self.updateNote = L("Zoeken lukte niet. Heb je internet?")
            }
        }
    }

    /// Downloads, checks and installs the new version, then restarts. Your cursors and settings stay.
    func installUpdate() {
        guard let release = newVersion, !isUpdating, NuvikoOnline.shared.isOnline else { return }
        // Restarting closes the editor, and what you were making would be lost.
        if NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
            message = L("Sluit eerst de editor, dan kan Curviko bijwerken.")
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard Updater.canInstall else {
            NSWorkspace.shared.open(Updater.releasesPage)
            return
        }
        isUpdating = true
        updateNote = L("Nieuwe versie downloaden…")
        Task.detached(priority: .userInitiated) { [weak self] in
            var worked = true
            do { try await Updater.install(release) } catch {
                Log.error("Update to \(release.version) failed: \(error)")
                worked = false
            }
            await self?.installed(worked)
        }
    }

    private func installed(_ worked: Bool) {
        isUpdating = false
        guard worked else {
            updateNote = L("Bijwerken lukte niet; download hem zelf.")
            NSWorkspace.shared.open(Updater.releasesPage)
            return
        }
        Updater.reopenAfterQuit()
        NSApp.terminate(nil)
    }
}
