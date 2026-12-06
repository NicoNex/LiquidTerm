import AppKit
import SwiftUI

/// Every preference, stored in UserDefaults. Windows observe UserDefaults and reapply what changed,
/// so the menu items and the Settings window need no other wiring.
struct Settings: Equatable {
    enum Key {
        static let theme = "theme", clearGlass = "clearGlass", glassOpacity = "glassOpacity"
        static let fontFamily = "fontFamily", fontSize = "fontSize"
        static let optionAsMeta = "optionAsMeta", liquidDrag = "liquidDrag"
        static let appearance = "appearance"  // "auto", "light" or "dark"; app-wide, so not in Settings
    }
    static let defaultFontSize = 13.0

    var theme: String, clearGlass: Bool, glassOpacity: Double
    var fontFamily: String, fontSize: Double
    var optionAsMeta: Bool, liquidDrag: Bool

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.theme: Theme.all[0].name, Key.clearGlass: false, Key.glassOpacity: 0.5,
            Key.fontFamily: "", Key.fontSize: defaultFontSize,
            Key.optionAsMeta: true, Key.liquidDrag: true, Key.appearance: "auto",
        ])
    }

    static func load() -> Settings {
        let d = UserDefaults.standard
        return Settings(
            theme: d.string(forKey: Key.theme) ?? "", clearGlass: d.bool(forKey: Key.clearGlass),
            glassOpacity: d.double(forKey: Key.glassOpacity),
            fontFamily: d.string(forKey: Key.fontFamily) ?? "", fontSize: d.double(forKey: Key.fontSize),
            optionAsMeta: d.bool(forKey: Key.optionAsMeta), liquidDrag: d.bool(forKey: Key.liquidDrag))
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

    static let monospacedFamilies: [String] = NSFontManager.shared.availableFontFamilies.filter {
        NSFont(name: $0, size: 12)?.isFixedPitch == true
    }
}

struct SettingsView: View {
    @AppStorage(Settings.Key.appearance) private var appearance = "auto"
    @AppStorage(Settings.Key.theme) private var theme = Theme.all[0].name
    @AppStorage(Settings.Key.clearGlass) private var clearGlass = false
    @AppStorage(Settings.Key.glassOpacity) private var glassOpacity = 0.5
    @AppStorage(Settings.Key.fontFamily) private var fontFamily = ""
    @AppStorage(Settings.Key.fontSize) private var fontSize = Settings.defaultFontSize
    @AppStorage(Settings.Key.optionAsMeta) private var optionAsMeta = true
    @AppStorage(Settings.Key.liquidDrag) private var liquidDrag = true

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
                    Slider(value: $glassOpacity, in: 0.05...1)
                }
                Toggle("Liquid wobble while dragging", isOn: $liquidDrag)
            }
            Section("Text") {
                Picker("Font", selection: $fontFamily) {
                    Text("SF Mono (System)").tag("")
                    Divider()
                    ForEach(Settings.monospacedFamilies, id: \.self) { Text($0).tag($0) }
                }
                Stepper("Size: \(Int(fontSize)) pt", value: $fontSize, in: 8...48)
            }
            Section("Keyboard") {
                Toggle("Use Option as Meta key", isOn: $optionAsMeta)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
    }
}
