import AppKit
import SwiftUI

/// AppKit refuses to quit while a sheet is open. Then the cursor would stay changed, also at logout.
final class CurvikoApplication: NSApplication {
    override func terminate(_ sender: Any?) {
        for w in windows { if let sheet = w.attachedSheet { w.endSheet(sheet) } }
        super.terminate(sender)
    }
}

@main
enum Main {
    @MainActor static let delegate = AppDelegate()
    @MainActor static func main() {
        let app = CurvikoApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

/// Swaps the cursor while a mouse button is down. Only listens when a cursor has a click picture.
@MainActor
final class ClickWatcher {
    private var monitors: [Any] = []
    private var timer: Timer?

    func update(active: Bool) {
        guard active == monitors.isEmpty else { return }
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        guard active else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in MainActor.assumeIsolated { self?.down() } }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in MainActor.assumeIsolated { self?.down() }; return e }) { monitors.append(m) }
    }

    var sound: () -> Void = {}

    private func down() {
        sound()
        guard let hold = SystemCursor.shared.press() else { return }
        let earliest = CACurrentMediaTime() + hold
        timer?.invalidate()
        // Look at the button itself: a control that tracks the mouse keeps the mouse-up event to itself.
        let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard NSEvent.pressedMouseButtons == 0, CACurrentMediaTime() >= earliest else { return }
                SystemCursor.shared.release()
                self?.timer?.invalidate()
                self?.timer = nil
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let store = Store()
    private let engine = EffectEngine()
    private var status: NSStatusItem?
    private var window: NSWindow?
    private var signals: [DispatchSourceSignal] = []
    private let clicks = ClickWatcher()
    private let tools = ToolEngine()
    private let hider = IdleHider()
    private let rester = IdleWatch()
    private let buddy = BuddyEngine()
    private lazy var automator = Automator(store)
    private var frontTimer: Timer?
    private var checkTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            other.activate()
            exit(0)
        }
        // Safe start: when the last two starts ended in a crash, begin with everything off.
        let defaults = UserDefaults.standard
        let failed = defaults.bool(forKey: "start-bezig") ? defaults.integer(forKey: "mislukte-starts") + 1 : 0
        defaults.set(failed, forKey: "mislukte-starts")
        defaults.set(true, forKey: "start-bezig")
        let safeStart = failed >= 2
        let os = ProcessInfo.processInfo.operatingSystemVersion
        Log.info("Curviko \(Updater.version) started on macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(SystemCursor.hardwareModel)")
        if failed > 0 { Log.warning("The last start did not finish (\(failed)×)" + (safeStart ? "; safe start: cursors, effects and buddies off" : "")) }
        if store.restoredFromBackup { Log.error("Settings could not be read; the backup copy was used (kept: instellingen-onleesbaar.json)") }
        if safeStart {
            store.cursorsEnabled = false
            store.effects.enabled = false
            store.buddy.isOn = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { Self.startWorked() }
        store.onEffects = { [weak self] in
            self?.engine.apply($0)
            self?.watchClicks()
        }
        clicks.sound = { [weak self] in
            guard let self, !self.engine.isQuiet else { return }
            let e = self.store.activeEffects
            if e.enabled { ClickSound.play(e.clickSound, volume: e.clickVolume) }
        }
        store.onCursors = { [weak self] in
            self?.watchClicks()
            // A new cursor starts with its normal picture.
            self?.rester.update(after: nil)
            self?.rester.update(after: SystemCursor.shared.restDelay)
        }
        rester.onChange = { SystemCursor.shared.rest($0) }
        store.onTools = { [weak self] in self?.updateTools() }
        store.onPause = { [weak self] in self?.updatePause() }
        store.onSpeak = { [weak self] in self?.speak($0) }
        store.onFind = { [weak self] in self?.find() }
        buddy.isQuiet = { [weak self] in self?.engine.isQuiet ?? false }
        tools.isQuiet = { [weak self] in self?.engine.isQuiet ?? false }
        hider.onChange = { [weak self] in self?.tools.isCursorHidden = $0 }
        HotKeys.shared.onPress = { [weak self] in self?.perform($0) }
        KeyRecorder.shared.onChange = { [weak self] in self?.updateKeys() }
        store.onBattery = PowerSource.isBattery
        PowerSource.watch { [weak self] in self?.store.onBattery = PowerSource.isBattery }
        store.onPreferences = { [weak self] in self?.applyPreferences() }
        store.onAutomation = { [weak self] in self?.automator.run() }
        automator.run()
        engine.start(store.activeEffects)
        tools.start()
        buddy.start()
        store.sweep()
        store.applyCursors()

        // Put the original cursor back on `kill` and logout too.
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: s, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.cleanUp() }
                exit(0)
            }
            source.resume()
            signals.append(source)
        }
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(self, selector: #selector(reapply), name: name, object: nil)
        }

        ws.addObserver(self, selector: #selector(updatePause), name: NSWorkspace.didActivateApplicationNotification, object: nil)

        NSApp.servicesProvider = self
        applyPreferences()
        store.checkDaily()
        // Nuviko can see Curviko and give it the same style as the other apps.
        NuvikoLink.start(isOn: !CommandLine.arguments.contains("--self-test"), theme: { [weak self] in self?.store.prefs.uiTheme.rawValue ?? "" }) { [weak self] name in
            guard let self, let theme = UITheme(rawValue: name) else { return false }
            var prefs = self.store.prefs
            prefs.uiTheme = theme
            // Another theme shows its own colours, as when it is chosen in Curviko.
            (prefs.accent, prefs.uiEffect) = (nil, .theme)
            self.store.prefs = prefs
            return true
        }
        // Once, at the third start: the other apps of the family, and Nuviko that installs them.
        NuvikoFamily.start(isOn: !CommandLine.arguments.contains("--self-test"), dutch: { [weak self] in let language = self?.store.prefs.language ?? .system; return language == .dutch || (language == .system && NuvikoFamily.isDutchMac) })
        // Curviko often stays open for weeks.
        let updates = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.checkDaily() }
        }
        updates.tolerance = 600
        // Self-repair once a minute, in case macOS dropped our cursors.
        let repair = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in MainActor.assumeIsolated { SystemCursor.shared.reassert() } }
        repair.tolerance = 10
        // Test hook: only works together with a test address for the updater.
        #if DEBUG
        if ProcessInfo.processInfo.environment["CURVIKO_UPDATE_TEST"] != nil, CommandLine.arguments.contains("--update-now") {
            Updater.check { [weak self] in
                guard case let .newer(release) = $0 else { return }
                self?.store.newVersion = release
                self?.store.installUpdate()
            }
        }
        #endif
        let seen = UserDefaults.standard.string(forKey: "versie")
        if let seen, Updater.isNewer(Updater.version, than: seen) {
            Notice.show(String(format: L("Curviko is bijgewerkt naar %@"), Updater.version), "checkmark.circle")
        }
        UserDefaults.standard.set(Updater.version, forKey: "versie")
        var mustShow = false
        if safeStart {
            store.message = L("Curviko stopte een paar keer onverwacht bij het starten. Daarom staan je eigen cursors, effecten en buddy nu uit. Zet ze één voor één weer aan om te zien wat het probleem gaf.")
            mustShow = true
        } else if store.restoredFromBackup {
            store.message = L("Je instellingen waren beschadigd en zijn teruggezet van een reservekopie.")
            mustShow = true
        } else if Updater.isRunningFromDownload {
            store.message = L("Sleep Curviko eerst naar de map Apps (Applications) en open hem daar. Anders werken bijwerken en openen bij inloggen niet.")
            mustShow = true
        }
        // Somebody who used Curviko before the tour existed has seen the pages already.
        if defaults.object(forKey: "rondleiding") == nil { defaults.set(defaults.bool(forKey: "gestart"), forKey: "rondleiding") }
        let wantsTour = !defaults.bool(forKey: "rondleiding")
        // The very first start shows what Curviko is for: a colourful cursor with a trail, not a nearly plain arrow.
        if store.isNew, !safeStart, !defaults.bool(forKey: "gestart"), let first = Catalog.theme(3) { store.apply(first) }
        if mustShow || store.prefs.windowAtLaunch || !defaults.bool(forKey: "gestart") || wantsTour {
            defaults.set(true, forKey: "gestart")
            showWindow()
            // A short walk past the pages, once. Not on top of a message such as "move me to Applications": then next time.
            if wantsTour && !mustShow {
                Tour.shared.start()
                defaults.set(true, forKey: "rondleiding")
            }
        } else {
            Store.purge()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        cleanUp()
    }

    nonisolated private static func startWorked() {
        UserDefaults.standard.set(false, forKey: "start-bezig")
        UserDefaults.standard.set(0, forKey: "mislukte-starts")
    }

    private func cleanUp() {
        // Quitting on purpose is not a failed start.
        Self.startWorked()
        store.saveNow()
        hider.update(after: nil)
        rester.update(after: nil)
        SystemCursor.shared.restoreAll()
        Log.info("Quit; the normal cursor is back")
        Log.flush()
    }

    /// Most of the memory belongs to the window, so it only exists while it is open.
    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        window = nil
        // Closing during the tour also ends it, and its keys.
        if Tour.shared.step != nil { Tour.shared.finish() }
        DispatchQueue.main.async {
            closing.contentView = nil
            DispatchQueue.main.async { Store.purge() }
        }
    }

    /// A theme or buddy file opened in Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        var any = false
        for url in urls {
            switch url.pathExtension.lowercased() {
            case ThemeFile.ending: any = store.importTheme(url) || any
            case BuddyFile.ending: if case .done = store.openBuddy(url) { any = true }
            default: break
            }
        }
        if any || store.message != nil { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return true }

    @objc private func reapply() {
        SystemCursor.shared.forget()
        store.applyCursors()
    }

    private func watchClicks() {
        let e = store.activeEffects
        clicks.update(active: SystemCursor.shared.reactsToClicks || (e.enabled && !e.clickSound.isEmpty))
    }

    private func applyPreferences() {
        let p = store.prefs
        NSApp.appearance = p.mode.appearance
        EffectEngine.saveEnergy = store.savesEnergy
        EffectEngine.mainScreenOnly = p.mainScreenOnly
        updateKeys()
        buildMenus()
        updatePause()
        updateTools()
    }

    private func updateTools() {
        tools.apply(store.tools)
        buddy.apply(store.activeBuddy)
        hider.update(after: store.hideAfter)
    }

    private func updateKeys() {
        let keys = KeyRecorder.shared.action == nil ? Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.compactMap { a in store.prefs.key(a).map { (a, $0) } }) : [:]
        let refused = HotKeys.shared.register(keys)
        if refused != store.refusedKeys { store.refusedKeys = refused }
        // Without a shortcut and without a menu there would be no way to continue.
        if store.prefs.key(.pause) == nil, !store.prefs.menuIcon { store.pausedByKey = false }
    }

    private func find() {
        hider.show()
        tools.find()
    }

    /// Reads a text aloud; without one the text that was copied last. Doing it again stops.
    private func speak(_ text: String?) {
        if Speaker.shared.isSpeaking { return Speaker.shared.stop() }
        guard let text = text ?? NSPasteboard.general.string(forType: .string), Speaker.shared.speak(text, store.prefs.speech) else {
            return Notice.show(L("Kopieer eerst een stuk tekst (⌘C)."), ShortcutAction.speak.symbol)
        }
        buddy.jump()
    }

    /// "Read aloud" in the Services menu: macOS hands over the selected text, so this needs no permission.
    @objc func readAloud(_ board: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        Speaker.shared.stop()
        speak(board.string(forType: .string) ?? "")
    }

    /// A shortcut. The message tells what happened, because most of these change nothing you can see at once.
    private func perform(_ action: ShortcutAction) {
        toggle(action)
        switch action {
        case .find, .speak: break
        case .theme: if let t = store.themes.first(where: store.isCurrent) { Notice.show(store.title(t), action.symbol) }
        default: Notice.show(action.title + ": " + (isOn(action) ? L("aan") : L("uit")), action.symbol)
        }
    }

    private func toggle(_ action: ShortcutAction) {
        switch action {
        case .find: find()
        case .speak: speak(nil)
        case .spotlight: store.spotlight.toggle()
        case .highlight: store.prefs.tools.highlight.toggle()
        case .presentation: store.mode = store.mode == .presentation ? .normal : .presentation
        case .game: store.mode = store.mode == .game ? .normal : .game
        case .buddy: store.buddy.isOn.toggle()
        case .theme: store.nextTheme()
        case .pause: togglePause()
        }
    }

    private func isOn(_ action: ShortcutAction) -> Bool {
        switch action {
        case .find, .theme: return false
        case .speak: return Speaker.shared.isSpeaking
        case .spotlight: return store.spotlight
        case .highlight: return store.prefs.tools.highlight
        case .presentation: return store.mode == .presentation
        case .game: return store.mode == .game
        case .buddy: return store.buddy.isOn
        case .pause: return store.pausedByKey
        }
    }

    private func togglePause() { store.pausedByKey.toggle() }

    @objc private func updatePause() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        store.isPaused = store.pausedByKey || store.prefs.pausedApps.contains(front)
        // Another app in front: make sure it shows our cursor and not macOS's own.
        // One check after the last switch, also when someone flips through apps quickly.
        checkTimer?.invalidate()
        let check = Timer(timeInterval: 0.3, repeats: false) { _ in MainActor.assumeIsolated { SystemCursor.shared.reassert() } }
        RunLoop.main.add(check, forMode: .common)
        checkTimer = check
        // A theme means drawing new cursors, so not for apps you only pass by.
        frontTimer?.invalidate()
        let t = Timer(timeInterval: 0.15, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.setFront(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "") }
        }
        RunLoop.main.add(t, forMode: .common)
        frontTimer = t
    }

    private func buildMenus() {
        if !store.prefs.menuIcon {
            if let status { NSStatusBar.system.removeStatusItem(status) }
            status = nil
        } else if status == nil {
            addStatusItem()
        }
        buildMainMenu()
    }

    private func addStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "cursorarrow.motionlines", accessibilityDescription: "Curviko")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item
    }

    private func buildMainMenu() {
        // Needed for copy, paste and Command-Q while the window is open.
        let main = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(), m = NSMenu(title: title)
            m.items = items
            holder.submenu = m
            main.addItem(holder)
        }
        let hideOthers = NSMenuItem(title: L("Verberg andere"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        sub("Curviko", [
            NSMenuItem(title: L("Over Curviko"), action: #selector(showAbout), keyEquivalent: ""),
            .separator(),
            NSMenuItem(title: L("Instellingen…"), action: #selector(showSettings), keyEquivalent: ","),
            .separator(),
            NSMenuItem(title: L("Verberg Curviko"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
            hideOthers,
            .separator(),
            NSMenuItem(title: L("Stop Curviko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ])
        sub(L("Wijzig"), [
            NSMenuItem(title: L("Knip"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: L("Kopieer"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: L("Plak"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: L("Selecteer alles"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ])
        sub(L("Venster"), [NSMenuItem(title: L("Sluit"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")])
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, on: Bool? = nil, key: String = "") {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            if let on { i.state = on ? .on : .off }
            menu.addItem(i)
        }
        add(L("Curviko openen…"), #selector(showWindow))
        if let new = store.newVersion {
            add(String(format: L("Bijwerken naar %@"), new.version), #selector(installUpdate))
            menu.items.last?.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)
        }
        menu.addItem(.separator())
        let themes = NSMenuItem(title: L("Thema"), action: nil, keyEquivalent: ""), list = NSMenu()
        for t in store.themes {
            let i = NSMenuItem(title: store.title(t), action: #selector(pickTheme(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = t.id
            i.state = store.isCurrent(t) ? .on : .off
            list.addItem(i)
        }
        themes.submenu = list
        menu.addItem(themes)
        menu.addItem(.separator())
        add(L("Verras me"), #selector(surprise))
        add(L("Eigen cursors"), #selector(toggleCursors), on: store.cursorsEnabled)
        add(L("Effecten"), #selector(toggleEffects), on: store.effects.enabled)
        menu.addItem(.separator())
        for a in ShortcutAction.allCases where a != .theme {
            if a == .pause { menu.addItem(.separator()) }
            add(a.title, #selector(pickAction(_:)), on: a == .find || a == .speak ? nil : isOn(a))
            if a == .speak, Speaker.shared.isSpeaking { menu.items.last?.title = L("Stop met voorlezen") }
            menu.items.last?.representedObject = a.rawValue
            if let k = store.prefs.key(a), k.key.count == 1 {
                menu.items.last?.keyEquivalent = k.key.lowercased()
                menu.items.last?.keyEquivalentModifierMask = k.flags
            }
        }
        add(L("Stop Curviko"), #selector(quit), key: "q")
    }

    @objc private func pickTheme(_ item: NSMenuItem) {
        if let t = store.themes.first(where: { $0.id == item.representedObject as? UUID }) { store.apply(t) }
    }
    @objc private func pickAction(_ item: NSMenuItem) {
        if let a = (item.representedObject as? String).flatMap(ShortcutAction.init) { toggle(a) }
    }
    @objc private func surprise() { store.surprise() }
    @objc private func toggleCursors() { store.cursorsEnabled.toggle() }
    @objc private func toggleEffects() { store.effects.enabled.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func installUpdate() { store.installUpdate() }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: L("Gratis en open source. Onderdeel van de Catelixs-familie."))])
    }
    @objc func showSettings() {
        showWindow()
        Tour.shared.page = .settings
    }

    @objc func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 960, height: 660),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Curviko"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: ContentView(store: store))
            w.contentMinSize = CGSize(width: 920, height: 480)
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
