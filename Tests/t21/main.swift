import AppKit
import SwiftUI
// The calm family style: readable on every theme, Automatisch inside Handig, and a hint on every control.
var failures = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name); if !ok { failures += 1 } }

func srgb(_ c: NSColor, dark: Bool) -> NSColor { FamilyColour.fixed(c, dark: dark).usingColorSpace(.sRGB)! }
func over(_ top: NSColor, _ below: NSColor) -> NSColor {
    let t = top.usingColorSpace(.sRGB)!, b = below.usingColorSpace(.sRGB)!, a = t.alphaComponent
    return NSColor(srgbRed: t.redComponent * a + b.redComponent * (1 - a), green: t.greenComponent * a + b.greenComponent * (1 - a), blue: t.blueComponent * a + b.blueComponent * (1 - a), alpha: 1)
}
func luminance(_ c: NSColor) -> Double {
    let s = c.usingColorSpace(.sRGB)!
    func lin(_ v: CGFloat) -> Double { let v = Double(v); return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(s.redComponent) + 0.7152 * lin(s.greenComponent) + 0.0722 * lin(s.blueComponent)
}
func contrast(_ a: NSColor, _ b: NSColor) -> Double { let l = [luminance(a), luminance(b)].sorted(); return (l[1] + 0.05) / (l[0] + 0.05) }

/// Where a statement that starts at `i` ends: a new line outside brackets, or a bracket that closes what was open before.
func end(of s: [Character], from i: Int) -> Int {
    var depth = 0, inString = false, j = i
    while j < s.count {
        let c = s[j]
        if inString { if c == "\\" { j += 2; continue }; if c == "\"" { inString = false } }
        else if c == "\"" { inString = true }
        else if "([{".contains(c) { depth += 1 }
        else if ")]}".contains(c) { if depth == 0 { return j }; depth -= 1 }
        else if c == "\n" && depth == 0 {
            // Modifiers on the next lines still belong to it.
            var k = j + 1; while k < s.count, s[k] == " " { k += 1 }
            if k < s.count, s[k] == "." { j = k; continue }
            return j
        }
        j += 1
    }
    return s.count
}

@MainActor func run() {
    _ = NSApplication.shared
    for theme in UITheme.allCases {
        for dark in [false, true] {
            let style = UIStyle(theme, dark: dark)
            let box = srgb(NSColor(Color.box()), dark: dark)
            for back in style.colours {
                let card = over(box, srgb(back, dark: dark))
                for (name, colour) in [("quiet", FamilyColour.quiet), ("notice", FamilyColour.notice)] {
                    let c = contrast(srgb(colour, dark: dark), card)
                    check("\(name) op een kaart, \(theme.rawValue) \(dark ? "donker" : "licht"): \(String(format: "%.1f", c))", c >= 4.5)
                }
            }
            var prefs = Preferences(); prefs.uiTheme = theme
            let look = FamilyLook.curviko(UIStyle.accent(prefs), dark: dark)
            let c = contrast(srgb(NSColor(look.onAccent), dark: dark), srgb(NSColor(look.accent), dark: dark))
            check("hoofdknop leesbaar, \(theme.rawValue) \(dark ? "donker" : "licht"): \(String(format: "%.1f", c))", c >= 4.5)
        }
    }
    let blue = srgb(NSColor(UIStyle.accent(Preferences(theme: .standard))), dark: false), family = srgb(FamilyColour.blue, dark: false)
    check("Standaard gebruikt het blauw van de familie", abs(blue.redComponent - family.redComponent) < 0.01 && abs(blue.blueComponent - family.blueComponent) < 0.01)

    check("vijf pagina's: Automatisch zit in Handig", Page.allCases == [.themes, .customize, .buddies, .tools, .settings])
    let store = Store()
    for english in [false, true] {
        Language.isEnglish = english
        let jumps = SearchIndex.hits(english ? "pause in apps" : "pauzeren in apps", store: store).map(\.jump)
        check("\(english ? "en" : "nl"): zoeken brengt je naar Pauzeren in apps op Handig", jumps.contains(.page(.tools, section: "pause")))
        let theme = SearchIndex.hits(english ? "theme per app" : "thema per app", store: store).map(\.jump)
        check("\(english ? "en" : "nl"): zoeken brengt je naar Thema per app op Handig", theme.contains(.page(.tools, section: "apps")))
    }
    Language.isEnglish = false

    // Every slider, switch, list and colour well says what it does when the mouse rests on it.
    // The helpers below pass a hint along at the place where they are used.
    let helpers = ["Slider(value: bind(key), in: range) { Text(title) }", "Toggle(title, isOn: bind(key))", "Toggle(isOn: isOn) { label(",
                   "Slider(value: $value, in: range) { Text(title) }"]
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Sources/Curviko")
    var missing: [String] = []
    for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasSuffix(".swift") && !file.hasPrefix("Nuviko") {
        let text = (try? String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)) ?? ""
        let chars = Array(text)
        var line = 1
        var i = 0
        while i < chars.count {
            if chars[i] == "\n" { line += 1 }
            for token in ["Slider(", "Toggle(", "Picker(", "ColorPicker(", "Stepper(", "DatePicker("] where chars[i] == token.first! {
                guard i + token.count <= chars.count, String(chars[i..<i + token.count]) == token else { continue }
                // Only real uses: not part of a longer name like `AppStylePicker(` or `ShapePicker(`.
                if i > 0, chars[i - 1].isLetter { continue }
                let statement = String(chars[i..<end(of: chars, from: i)])
                if statement.contains("explained(") || helpers.contains(where: { statement.hasPrefix($0) }) { continue }
                // Inside a row helper that is explained where it is used.
                let before = String(chars[max(0, i - 400)..<i])
                if let r = before.range(of: "row(L(", options: .backwards), !before[r.upperBound...].contains("\n            ") , text.contains("explained") {
                    let rowEnd = end(of: chars, from: i - before.distance(from: r.lowerBound, to: before.endIndex))
                    if String(chars[(i - before.distance(from: r.lowerBound, to: before.endIndex))..<rowEnd]).contains("explained(") { continue }
                }
                let lineBefore = before.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
                if lineBefore.contains("SettingRow(") || lineBefore.contains("row(") || lineBefore.contains("LabeledContent(") {
                    // Explained on the row around it.
                    var k = i - lineBefore.count
                    while k < chars.count, chars[k] == " " { k += 1 }
                    if String(chars[k..<end(of: chars, from: k)]).contains("explained(") { continue }
                }
                missing.append("\(file):\(line)")
            }
            i += 1
        }
    }
    check("elke schuif, schakelaar en keuzelijst heeft uitleg bij de muis" + (missing.isEmpty ? "" : ": " + missing.joined(separator: ", ")), missing.isEmpty)
    print(failures == 0 ? "ALLES GOED" : "\(failures) MISLUKT")
    exit(failures == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
