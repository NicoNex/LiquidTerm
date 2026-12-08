import AppKit
import SwiftTerm

/// One color set as bare "rrggbb" hex: background, foreground, cursor, selection, then the 16 ANSI colors.
struct Palette {
    let bg: String, fg: String, cursor: String, selection: String
    let ansi: [String]
}

struct Theme {
    let name: String
    let light: Palette
    let dark: Palette

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LiquidTerm/Themes", isDirectory: true)

    /// Built-in themes, then every valid theme file in the themes folder (read once at launch):
    /// *.json, *.itermcolors, *.terminal, or Ghostty themes (no extension or *.conf). A file replaces the theme of the same name.
    static let all: [Theme] = custom().reduce(into: builtIn) { all, theme in
        if let i = all.firstIndex(where: { $0.name == theme.name }) { all[i] = theme } else { all.append(theme) }
    }

    private static func custom() -> [Theme] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                                  options: .skipsHiddenFiles)) ?? []
        return files.sorted { $0.path < $1.path }.compactMap { url in
            do { return try load(url) } catch {
                NSLog("LiquidTerm: skipping theme %@: %@", url.lastPathComponent, "\(error)")
                return nil
            }
        }
    }

    /// nil for files that are not themes; throws for theme files that do not parse.
    private static func load(_ url: URL) throws -> Theme? {
        let name = url.deletingPathExtension().lastPathComponent
        let single: Palette
        switch url.pathExtension {
        case "json": return try Theme(json: Data(contentsOf: url))
        case "itermcolors": single = try Palette(itermcolors: Data(contentsOf: url))
        case "terminal": return try Theme(name: name, terminal: Data(contentsOf: url))
        case "", "conf": single = try Palette(ghostty: String(contentsOf: url, encoding: .utf8))
        default: return nil
        }
        return Theme(name: name, single: single)
    }

    func palette(for appearance: NSAppearance) -> Palette {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    }

    private static let builtIn: [Theme] = [
        Theme(
            name: "Classic",
            light: Palette(bg: "ffffff", fg: "1d1d1f", cursor: "1d1d1f", selection: "b4d5fe", ansi: [
                "000000", "c23621", "25bc24", "adad27", "492ee1", "d338d3", "33bbc8", "cbcccd",
                "818383", "fc391f", "31e722", "eaec23", "5833ff", "f935f8", "14f0f0", "e9ebeb"]),
            dark: Palette(bg: "1e1e1e", fg: "e8e8e8", cursor: "e8e8e8", selection: "3a5a8c", ansi: [
                "000000", "e5534b", "57ab5a", "c69026", "539bf5", "b083f0", "39c5cf", "d1d7e0",
                "636e7b", "ff938a", "6bc46d", "daaa3f", "6cb6ff", "dcbdfb", "56d4dd", "f0f6fc"])),
        Theme(
            name: "Catppuccin",
            light: Palette(bg: "eff1f5", fg: "4c4f69", cursor: "dc8a78", selection: "ccd0da", ansi: [
                "5c5f77", "d20f39", "40a02b", "df8e1d", "1e66f5", "ea76cb", "179299", "acb0be",
                "6c6f85", "d20f39", "40a02b", "df8e1d", "1e66f5", "ea76cb", "179299", "bcc0cc"]),
            dark: Palette(bg: "1e1e2e", fg: "cdd6f4", cursor: "f5e0dc", selection: "45475a", ansi: [
                "45475a", "f38ba8", "a6e3a1", "f9e2af", "89b4fa", "f5c2e7", "94e2d5", "bac2de",
                "585b70", "f38ba8", "a6e3a1", "f9e2af", "89b4fa", "f5c2e7", "94e2d5", "a6adc8"])),
        Theme(
            name: "Gruvbox",
            light: Palette(bg: "fbf1c7", fg: "3c3836", cursor: "3c3836", selection: "d5c4a1", ansi: [
                "fbf1c7", "cc241d", "98971a", "d79921", "458588", "b16286", "689d6a", "7c6f64",
                "928374", "9d0006", "79740e", "b57614", "076678", "8f3f71", "427b58", "3c3836"]),
            dark: Palette(bg: "282828", fg: "ebdbb2", cursor: "ebdbb2", selection: "504945", ansi: [
                "282828", "cc241d", "98971a", "d79921", "458588", "b16286", "689d6a", "a89984",
                "928374", "fb4934", "b8bb26", "fabd2f", "83a598", "d3869b", "8ec07c", "ebdbb2"])),
        Theme(
            name: "Tokyo",
            light: Palette(bg: "e1e2e7", fg: "3760bf", cursor: "3760bf", selection: "b6bfe2", ansi: [
                "e9e9ed", "f52a65", "587539", "8c6c3e", "2e7de9", "9854f1", "007197", "6172b0",
                "a1a6c5", "f52a65", "587539", "8c6c3e", "2e7de9", "9854f1", "007197", "3760bf"]),
            dark: Palette(bg: "1a1b26", fg: "c0caf5", cursor: "c0caf5", selection: "33467c", ansi: [
                "15161e", "f7768e", "9ece6a", "e0af68", "7aa2f7", "bb9af7", "7dcfff", "a9b1d6",
                "414868", "f7768e", "9ece6a", "e0af68", "7aa2f7", "bb9af7", "7dcfff", "c0caf5"])),
        Theme(name: "Dracula", single: Palette(bg: "282a36", fg: "f8f8f2", cursor: "f8f8f2", selection: "44475a", ansi: [
                "21222c", "ff5555", "50fa7b", "f1fa8c", "bd93f9", "ff79c6", "8be9fd", "f8f8f2",
                "6272a4", "ff6e6e", "69ff94", "ffffa5", "d6acff", "ff92df", "a4ffff", "ffffff"])),
        Theme(
            name: "Nord",
            light: Palette(bg: "e5e9f0", fg: "414858", cursor: "7bb3c3", selection: "d8dee9", ansi: [
                "3b4252", "bf616a", "96b17f", "c5a565", "81a1c1", "b48ead", "7bb3c3", "a5abb6",
                "4c566a", "bf616a", "96b17f", "c5a565", "81a1c1", "b48ead", "82afae", "eceff4"]),
            dark: Palette(bg: "2e3440", fg: "d8dee9", cursor: "eceff4", selection: "eceff4", ansi: [
                "3b4252", "bf616a", "a3be8c", "ebcb8b", "81a1c1", "b48ead", "88c0d0", "e5e9f0",
                "596377", "bf616a", "a3be8c", "ebcb8b", "81a1c1", "b48ead", "8fbcbb", "eceff4"])),
        Theme(
            name: "One",
            light: Palette(bg: "fafafa", fg: "383a42", cursor: "526fff", selection: "d0dffc", ansi: [
                "000000", "de3e35", "3f953a", "d2b67c", "2f5af3", "950095", "0184bc", "bbbbbb",
                "000000", "de3e35", "3f953a", "d2b67c", "2f5af3", "a00095", "0184bc", "ffffff"]),
            dark: Palette(bg: "21252b", fg: "abb2bf", cursor: "528bff", selection: "323844", ansi: [
                "21252b", "e06c75", "98c379", "e5c07b", "61afef", "c678dd", "56b6c2", "abb2bf",
                "767676", "e06c75", "98c379", "e5c07b", "61afef", "c678dd", "56b6c2", "abb2bf"])),
        Theme(
            name: "Solarized",
            light: Palette(bg: "fdf6e3", fg: "657b83", cursor: "657b83", selection: "eee8d5", ansi: [
                "073642", "dc322f", "859900", "b58900", "268bd2", "d33682", "2aa198", "bbb5a2",
                "002b36", "cb4b16", "586e75", "657b83", "839496", "6c71c4", "93a1a1", "fdf6e3"]),
            dark: Palette(bg: "002b36", fg: "839496", cursor: "839496", selection: "073642", ansi: [
                "073642", "dc322f", "859900", "b58900", "268bd2", "d33682", "2aa198", "eee8d5",
                "335e69", "cb4b16", "586e75", "657b83", "839496", "6c71c4", "93a1a1", "fdf6e3"])),
        Theme(
            name: "Rosé Pine",
            light: Palette(bg: "faf4ed", fg: "575279", cursor: "575279", selection: "dfdad9", ansi: [
                "f2e9e1", "b4637a", "286983", "ea9d34", "56949f", "907aa9", "d7827e", "575279",
                "9893a5", "b4637a", "286983", "ea9d34", "56949f", "907aa9", "d7827e", "575279"]),
            dark: Palette(bg: "191724", fg: "e0def4", cursor: "e0def4", selection: "403d52", ansi: [
                "26233a", "eb6f92", "31748f", "f6c177", "9ccfd8", "c4a7e7", "ebbcba", "e0def4",
                "6e6a86", "eb6f92", "31748f", "f6c177", "9ccfd8", "c4a7e7", "ebbcba", "e0def4"])),
        Theme(
            name: "Kanagawa",
            light: Palette(bg: "f2ecbc", fg: "545464", cursor: "43436c", selection: "545464", ansi: [
                "1f1f28", "c84053", "6f894e", "77713f", "4d699b", "b35b79", "597b75", "545464",
                "8a8980", "d7474b", "6e915f", "836f4a", "6693bf", "624c83", "5e857a", "43436c"]),
            dark: Palette(bg: "1f1f28", fg: "dcd7ba", cursor: "dcd7ba", selection: "dcd7ba", ansi: [
                "090618", "c34043", "76946a", "c0a36e", "7e9cd8", "957fb8", "6a9589", "c8c093",
                "727169", "e82424", "98bb6c", "e6c384", "7fb4ca", "938aa9", "7aa89f", "dcd7ba"])),
        Theme(
            name: "Everforest",
            light: Palette(bg: "efebd4", fg: "5c6a72", cursor: "f57d26", selection: "eaedc8", ansi: [
                "7a8478", "e67e80", "9ab373", "c1a266", "7fbbb3", "d699b6", "83c092", "b2af9f",
                "a6b0a0", "f85552", "8da101", "dfa000", "3a94c5", "df69ba", "35a77c", "fffbef"]),
            dark: Palette(bg: "232a2e", fg: "d3c6aa", cursor: "e69875", selection: "543a48", ansi: [
                "7a8478", "e67e80", "a7c080", "dbbc7f", "7fbbb3", "d699b6", "83c092", "f2efdf",
                "a6b0a0", "f85552", "8da101", "dfa000", "3a94c5", "df69ba", "35a77c", "fffbef"])),
        Theme(
            name: "GitHub",
            light: Palette(bg: "ffffff", fg: "1f2328", cursor: "0969da", selection: "1f2328", ansi: [
                "1f2328", "cf222e", "116329", "4d2d00", "0969da", "8250df", "1b7c83", "59636e",
                "393f46", "a40e26", "1a7f37", "633c01", "218bff", "a475f9", "3192aa", "818b98"]),
            dark: Palette(bg: "0d1117", fg: "f0f6fc", cursor: "2f81f7", selection: "f0f6fc", ansi: [
                "2f3742", "ff7b72", "3fb950", "d29922", "58a6ff", "be8fff", "39c5cf", "f0f6fc",
                "656c76", "ffa198", "56d364", "e3b341", "79c0ff", "d2a8ff", "56d4dd", "ffffff"])),
        Theme(
            name: "Ayu",
            light: Palette(bg: "f8f9fa", fg: "5c6166", cursor: "ffaa33", selection: "035bd6", ansi: [
                "000000", "ea6c6d", "6cbf43", "eca944", "3199e1", "9e75c7", "46ba94", "bababa",
                "686868", "f07171", "86b300", "f2ae49", "399ee6", "a37acc", "4cbf99", "d1d1d1"]),
            dark: Palette(bg: "0b0e14", fg: "bfbdb6", cursor: "e6b450", selection: "409fff", ansi: [
                "11151c", "ea6c73", "7fd962", "f9af4f", "53bdfa", "cda1fa", "90e1c6", "c7c7c7",
                "686868", "f07178", "aad94c", "ffb454", "59c2ff", "d2a6ff", "95e6cb", "ffffff"])),
        Theme(
            name: "Monokai Pro",
            light: Palette(bg: "faf4f2", fg: "29242a", cursor: "706b6e", selection: "bfb9ba", ansi: [
                "faf4f2", "e14775", "269d69", "cc7a0a", "e16032", "7058be", "1c8ca8", "29242a",
                "a59fa0", "e14775", "269d69", "cc7a0a", "e16032", "7058be", "1c8ca8", "29242a"]),
            dark: Palette(bg: "2d2a2e", fg: "fcfcfa", cursor: "c1c0c0", selection: "5b595c", ansi: [
                "2d2a2e", "ff6188", "a9dc76", "ffd866", "fc9867", "ab9df2", "78dce8", "fcfcfa",
                "727072", "ff6188", "a9dc76", "ffd866", "fc9867", "ab9df2", "78dce8", "fcfcfa"])),
        Theme(name: "Sea Shells", single: Palette(bg: "09141b", fg: "deb88d", cursor: "fca02f", selection: "1e4962", ansi: [
                "17384c", "d15123", "027c9b", "fca02f", "1e4950", "68d4f1", "50a3b5", "deb88d",
                "434b53", "d48678", "628d98", "fdd39f", "1bbcdd", "bbe3ee", "87acb4", "fee4ce"])),
    ]

    /// The theme picked in Settings or the View menu, shared by every window.
    static var current: Theme {
        let name = UserDefaults.standard.string(forKey: Settings.Key.theme)
        return all.first { $0.name == name } ?? all[0]
    }

    /// Not all[0]: registering defaults must not load the themes folder that early.
    static let defaultName = "Classic"
}

extension Theme {
    init(name: String, single: Palette) { self.init(name: name, light: single, dark: single) }

    /// {"name", "light", "dark"}, each palette {"bg", "fg", "cursor", "selection", "ansi": [16]};
    /// one of light or dark may be missing, the other then serves both modes.
    init(json: Data) throws {
        struct Raw: Decodable { let bg, fg: String; let cursor, selection: String?; let ansi: [String] }
        struct File: Decodable { let name: String; let light, dark: Raw? }
        let file = try JSONDecoder().decode(File.self, from: json)
        func palette(_ r: Raw?) throws -> Palette? {
            try r.map { try Palette(checking: $0.bg, $0.fg, $0.cursor, $0.selection, $0.ansi) }
        }
        let light = try palette(file.light), dark = try palette(file.dark)
        guard let any = light ?? dark else { throw CocoaError(.fileReadCorruptFile) }
        self.init(name: file.name, light: light ?? any, dark: dark ?? any)
    }

    /// Terminal.app profile: a plist of archived NSColors. Classic fills in the colors it omits: both variants
    /// if it sets neither background nor text (like Basic), otherwise the one that suits the color it sets.
    init(name: String, terminal data: Data) throws {
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
        guard plist["type"] as? String == "Window Settings" else { throw CocoaError(.fileReadCorruptFile) }
        /// A translucent color is blended over `under`, if given.
        func color(_ key: String, over under: String? = nil) throws -> String? {
            guard let value = plist[key] else { return nil }
            guard let archive = value as? Data,
                  let c = try NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: archive)?.usingColorSpace(.sRGB)
            else { throw CocoaError(.fileReadCorruptFile) }
            let u = under.map(NSColor.init(hex:)) ?? c, a = c.alphaComponent
            let mixed = [(c.redComponent, u.redComponent), (c.greenComponent, u.greenComponent), (c.blueComponent, u.blueComponent)]
                .map { Double($0 * a + $1 * (1 - a)) }
            guard let blended = hex(mixed) else { throw CocoaError(.fileReadCorruptFile) }
            return blended
        }
        let bg = try color("BackgroundColor"), fg = try color("TextColor")
        let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
        let keys = names.map { "ANSI\($0)Color" } + names.map { "ANSIBright\($0)Color" }
        func palette(_ base: Palette) throws -> Palette {
            let bg = bg ?? base.bg
            return try Palette(checking: bg, fg ?? base.fg, color("CursorColor", over: bg),
                               color("SelectionColor", over: bg) ?? base.selection,
                               zip(keys, base.ansi).map { try color($0) ?? $1 })
        }
        let classic = Theme.builtIn[0]
        if let isDark = bg.map(Theme.isDark) ?? fg.map({ !Theme.isDark($0) }) {
            self.init(name: name, single: try palette(isDark ? classic.dark : classic.light))
        } else {
            self.init(name: name, light: try palette(classic.light), dark: try palette(classic.dark))
        }
    }

    private static func isDark(_ hex: String) -> Bool {
        let c = rgb(hex)
        return 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b) < 128
    }
}

extension Palette {
    /// Ghostty theme: `palette = N=#rrggbb`, `background = …`, `foreground = …`, `cursor-color = …`,
    /// `selection-background = …` (the `#` is optional).
    init(ghostty text: String) throws {
        var kv: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let p = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count == 2 else { continue }
            guard p[0] == "palette" else { kv[p[0]] = p[1]; continue }
            let q = p[1].split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if q.count == 2 { kv["palette " + q[0]] = q[1] }
        }
        try self.init(checking: kv["background"], kv["foreground"], kv["cursor-color"], kv["selection-background"],
                      (0..<16).map { kv["palette \($0)"] })
    }

    /// iTerm2 .itermcolors plist: "Ansi N Color", "Background Color", … with "Red/Green/Blue Component" in 0–1.
    init(itermcolors data: Data) throws {
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
        // shortcut: ignores "Color Space" and treats components as sRGB; convert if P3 themes look off.
        func color(_ key: String) -> String? {
            guard let c = plist[key] as? [String: Any] else { return nil }
            return hex(["Red", "Green", "Blue"].compactMap { c["\($0) Component"] as? Double })
        }
        try self.init(checking: color("Background Color"), color("Foreground Color"), color("Cursor Color"),
                      color("Selection Color"), (0..<16).map { color("Ansi \($0) Color") })
    }

    /// Validates hex colors; a missing cursor falls back to fg, a missing selection to bright black.
    fileprivate init(checking bg: String?, _ fg: String?, _ cursor: String?, _ selection: String?, _ ansi: [String?]) throws {
        func hex(_ s: String?) -> String? {
            guard let s else { return nil }
            let h = s.hasPrefix("#") ? String(s.dropFirst()) : s
            return h.count == 6 && h.allSatisfy(\.isHexDigit) ? h.lowercased() : nil
        }
        let a = ansi.compactMap(hex)
        guard let bg = hex(bg), let fg = hex(fg), a.count == 16 else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "needs background, foreground and 16 palette colors"])
        }
        self.init(bg: bg, fg: fg, cursor: hex(cursor) ?? fg, selection: hex(selection) ?? a[8], ansi: a)
    }
}

/// Three components in 0–1 to "rrggbb"; nil if any is missing, or not finite (it would trap in Int()).
private func hex(_ v: [Double]) -> String? {
    guard v.count == 3, v.allSatisfy(\.isFinite) else { return nil }
    return v.map { String(format: "%02x", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
}

/// "rrggbb" (every Palette is validated) to 8-bit components.
private func rgb(_ hex: String) -> (r: UInt16, g: UInt16, b: UInt16) {
    let v = UInt32(hex, radix: 16) ?? 0
    return (UInt16(v >> 16 & 0xff), UInt16(v >> 8 & 0xff), UInt16(v & 0xff))
}

extension NSColor {
    convenience init(hex: String) {
        let c = rgb(hex)
        self.init(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
    }
}

extension SwiftTerm.Color {
    convenience init(hex: String) {
        let c = rgb(hex)
        self.init(red8: c.r, green8: c.g, blue8: c.b)
    }
}
