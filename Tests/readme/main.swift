import AppKit
import SwiftUI
// The pictures of the README. Run with Curviko quit, or the macOS cursor shows as stripes.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
MainActor.assumeIsolated {
    _ = NSApplication.shared; let store = Store()
    func previews(_ v: NSView) -> [NSView] { (v is PreviewView ? [v] : []) + v.subviews.flatMap(previews) }
    func shot(_ page: Page, _ part: Part, _ n: String) {
        let r = CGRect(x: -5000, y: 0, width: 900, height: 660), w = NSWindow(contentRect: r, styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: ContentView(store: store, page: page, part: part).environment(\.controlActiveState, .key).frame(width: 900, height: 660).background(Color(nsColor: .windowBackgroundColor))); w.contentView = host; host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date() + 0.6)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1800, pixelsHigh: 1320, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; rep.size = r.size; host.cacheDisplay(in: host.bounds, to: rep)
        NSGraphicsContext.saveGraphicsState(); let gc = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = gc
        for v in previews(host) { let r = v.convert(v.bounds, to: host), c = gc.cgContext; c.saveGState(); c.translateBy(x: r.minX, y: host.isFlipped ? host.bounds.height - r.maxY : r.minY); c.clip(to: v.bounds); v.layer!.sublayers!.forEach { l in c.saveGState(); c.translateBy(x: l.frame.minX, y: l.frame.minY); l.render(in: c); c.restoreGState() }; c.restoreGState() }
        NSGraphicsContext.restoreGraphicsState(); try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(n)); w.close() }
    store.apply(store.themes[2]); store.buddy.isOn = true; store.buddy.kind = .starbear; store.buddy.add(.owl); store.buddy.behavior = .explore; store.buddy.add(.fox); store.buddy.behavior = .explore
    for (l, s) in [(Language.english, ""), (.dutch, "-nl")] { store.prefs.language = l; shot(.themes, .cursor, "themes\(s).png"); shot(.customize, .cursor, "cursors\(s).png"); shot(.buddies, .cursor, "buddy\(s).png") }
    SystemCursor.shared.restoreAll(); exit(0)
}
