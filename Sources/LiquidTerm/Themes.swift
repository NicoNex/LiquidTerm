import AppKit
import SwiftTerm

/// One color set: background, foreground, cursor, selection, then the 16 ANSI colors.
struct Palette: Decodable {
    let bg: String, fg: String, cursor: String, selection: String
    let ansi: [String]
}

struct Theme: Decodable {
    let name: String
    let light: Palette
    let dark: Palette

    init(name: String, light: Palette, dark: Palette) {
        self.name = name; self.light = light; self.dark = dark
    }

    /// A custom theme may give only "light" or only "dark"; it is then used in both modes.
    init(from decoder: Decoder) throws {
        enum K: CodingKey { case name, light, dark }
        let c = try decoder.container(keyedBy: K.self)
        name = try c.decode(String.self, forKey: .name)
        let light = try c.decodeIfPresent(Palette.self, forKey: .light)
        let dark = try c.decodeIfPresent(Palette.self, forKey: .dark)
        guard let any = light ?? dark, [light, dark].allSatisfy({ $0 == nil || $0!.ansi.count == 16 }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "needs light or dark with 16 ansi colors"))
        }
        self.light = light ?? any
        self.dark = dark ?? any
    }

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LiquidTerm/Themes", isDirectory: true)

    /// Built-in themes, then every valid *.json in the themes folder (read once at launch).
    static let all: [Theme] = builtIn + custom()

    private static func custom() -> [Theme] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.path < $1.path }.compactMap { url in
            do { return try JSONDecoder().decode(Theme.self, from: Data(contentsOf: url)) } catch {
                NSLog("LiquidTerm: skipping theme %@: %@", url.lastPathComponent, "\(error)")
                return nil
            }
        }
    }

    func palette(for appearance: NSAppearance) -> Palette {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    }

    static let builtIn: [Theme] = [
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
    ]

    /// The theme picked in Settings or the View menu, shared by every window.
    static var current: Theme {
        get { all.first { $0.name == UserDefaults.standard.string(forKey: Settings.Key.theme) } ?? all[0] }
        set { UserDefaults.standard.set(newValue.name, forKey: Settings.Key.theme) }
    }
}

/// "rrggbb" to 8-bit components; malformed input yields black.
private func rgb(_ hex: String) -> (r: UInt16, g: UInt16, b: UInt16) {
    let v = UInt32(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0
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
