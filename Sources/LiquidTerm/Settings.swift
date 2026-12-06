import AppKit
import SwiftTerm
import SwiftUI

/// The per-window preferences, stored in UserDefaults (Key also names the app-wide ones). Windows
/// observe UserDefaults and reapply what changed,
/// so the menu items and the Settings window need no other wiring.
struct Settings: Equatable {
    enum Key {
        static let theme = "theme", clearGlass = "clearGlass"
        static let glassOpacity = "glassOpacity", clearGlassOpacity = "clearGlassOpacity"  // one opacity per style
        static let fontFamily = "fontFamily", fontSize = "fontSize"
        static let optionAsMeta = "optionAsMeta"
        static let appearance = "appearance"  // "auto", "light" or "dark"; app-wide, so not in Settings
        static let cursorShape = "cursorShape", cursorBlink = "cursorBlink", scrollback = "scrollback"
        static let bell = "bell", notifyLongCommands = "notifyLongCommands"
        static let secureKeyboardEntry = "secureKeyboardEntry", quickTerminal = "globalHotKey"
    }
    static let defaultFontSize = 13.0

    var theme: String, clearGlass: Bool
    var glassOpacity: Double  // of the current style
    var fontFamily: String, fontSize: Double
    var optionAsMeta: Bool
    var cursorShape: String, cursorBlink: Bool, scrollback: Int, bell: String

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.theme: Theme.defaultName, Key.clearGlass: false, Key.glassOpacity: 0.5, Key.clearGlassOpacity: 0.6,
            Key.fontFamily: "", Key.fontSize: defaultFontSize,
            Key.optionAsMeta: false, Key.appearance: "auto",
            Key.cursorShape: "Block", Key.cursorBlink: false, Key.scrollback: 10_000,
            Key.bell: BellStyle.sound.tagName, Key.notifyLongCommands: true,
            // Off by default: Control-` is taken system-wide once on (VS Code uses it for its terminal).
            Key.secureKeyboardEntry: false, Key.quickTerminal: false,
        ])
    }

    static func load() -> Settings {
        let d = UserDefaults.standard
        return Settings(
            theme: d.string(forKey: Key.theme) ?? "", clearGlass: d.bool(forKey: Key.clearGlass),
            glassOpacity: d.double(forKey: d.bool(forKey: Key.clearGlass) ? Key.clearGlassOpacity : Key.glassOpacity),
            fontFamily: d.string(forKey: Key.fontFamily) ?? "", fontSize: d.double(forKey: Key.fontSize),
            optionAsMeta: d.bool(forKey: Key.optionAsMeta),
            cursorShape: d.string(forKey: Key.cursorShape) ?? "", cursorBlink: d.bool(forKey: Key.cursorBlink),
            scrollback: d.integer(forKey: Key.scrollback), bell: d.string(forKey: Key.bell) ?? "")
    }

    var cursorStyle: CursorStyle {
        CursorStyle(tagName: (cursorBlink ? "blink" : "steady") + cursorShape) ?? .blinkBlock
    }

    var bellStyle: BellStyle { BellStyle(tagName: bell) ?? .sound }

    /// What a new terminal starts with; apps may still change the cursor, and reset returns to this.
    var terminalOptions: TerminalOptions {
        TerminalOptions(cursorStyle: cursorStyle, scrollback: scrollback)
    }

    /// An empty family means the system monospaced font (SF Mono).
    var font: NSFont {
        if !fontFamily.isEmpty,
           let font = NSFontManager.shared.font(withFamily: fontFamily, traits: [], weight: 5, size: fontSize) {
            return font
        }
        return .monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    /// nil follows the system; terminals recolour through viewDidChangeEffectiveAppearance.
    static func applyAppearance() {
        let name: NSAppearance.Name? = switch UserDefaults.standard.string(forKey: Key.appearance) {
        case "light": .aqua
        case "dark": .darkAqua
        default: nil
        }
        if NSApp.appearance?.name != name { NSApp.appearance = name.flatMap(NSAppearance.init(named:)) }
    }

    /// One Core Text query (~8 ms) instead of opening every installed family (~165 ms).
    static let monospacedFamilies: [String] = {
        let traits = [kCTFontSymbolicTrait: CTFontSymbolicTraits.traitMonoSpace.rawValue]
        let mono = CTFontDescriptorCreateWithAttributes([kCTFontTraitsAttribute: traits] as CFDictionary)
        let found = CTFontCollectionCreateMatchingFontDescriptors(
            CTFontCollectionCreateWithFontDescriptors([mono] as CFArray, nil)) as? [CTFontDescriptor] ?? []
        return Set(found.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }).sorted()
    }()
}

struct SettingsView: View {
    @AppStorage(Settings.Key.appearance) private var appearance = "auto"
    @AppStorage(Settings.Key.theme) private var theme = Theme.defaultName
    @AppStorage(Settings.Key.clearGlass) private var clearGlass = false
    @AppStorage(Settings.Key.glassOpacity) private var frostedOpacity = 0.5
    @AppStorage(Settings.Key.clearGlassOpacity) private var clearOpacity = 0.6
    @AppStorage(Settings.Key.fontFamily) private var fontFamily = ""
    @AppStorage(Settings.Key.fontSize) private var fontSize = Settings.defaultFontSize
    @AppStorage(Settings.Key.optionAsMeta) private var optionAsMeta = false
    @AppStorage(Settings.Key.cursorShape) private var cursorShape = "Block"
    @AppStorage(Settings.Key.cursorBlink) private var cursorBlink = false
    @AppStorage(Settings.Key.scrollback) private var scrollback = 10_000
    @AppStorage(Settings.Key.bell) private var bell = BellStyle.sound.tagName
    @AppStorage(Settings.Key.notifyLongCommands) private var notifyLongCommands = true
    @AppStorage(Settings.Key.quickTerminal) private var quickTerminal = false

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Mode", selection: $appearance) {
                    Text("Auto").tag("auto")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
                Picker("Theme", selection: $theme) {
                    ForEach(Theme.all, id: \.name) { Text($0.name).tag($0.name) }
                }
                Picker("Glass", selection: $clearGlass) {
                    Text("Frosted").tag(false)
                    Text("Clear").tag(true)
                }
                .pickerStyle(.segmented)
                LabeledContent("Opacity") {
                    Slider(value: clearGlass ? $clearOpacity : $frostedOpacity, in: 0.05...1)
                }
            }
            Section("Text") {
                Picker("Font", selection: $fontFamily) {
                    Text("SF Mono (System)").tag("")
                    Divider()
                    ForEach(Settings.monospacedFamilies, id: \.self) { Text($0).tag($0) }
                }
                Stepper("Size: \(Int(fontSize)) pt", value: $fontSize, in: 8...48)
                Picker("Cursor", selection: $cursorShape) {
                    ForEach(["Block", "Bar", "Underline"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Blinking cursor", isOn: $cursorBlink)
            }
            Section("Terminal") {
                Picker("Scrollback", selection: $scrollback) {
                    ForEach([1_000, 10_000, 100_000], id: \.self) { Text("\($0.formatted()) lines").tag($0) }
                }
                Picker("Bell", selection: $bell) {
                    Text("Off").tag(BellStyle.none.tagName)
                    Text("Sound").tag(BellStyle.sound.tagName)
                    Text("Flash").tag(BellStyle.visual.tagName)
                    Text("Sound + Flash").tag(BellStyle.soundAndVisual.tagName)
                }
                Toggle("Notify when a long command finishes in the background", isOn: $notifyLongCommands)
                Toggle("Quick terminal on Control-` (drops down from the top)", isOn: $quickTerminal)
            }
            Section("Keyboard") {
                // Off by default, as in Terminal.app: many layouts (Italian, German...) type @ # [ ] with Option.
                Toggle("Use Option as Meta key", isOn: $optionAsMeta)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
    }
}
