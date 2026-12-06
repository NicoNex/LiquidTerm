import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var settingsWindow: NSWindow?
    private let hotKey = GlobalHotKey { TerminalWindowController.toggleQuickTerminal() }

    // Defaults must exist before application(_:open:), which comes before didFinishLaunching
    // when LiquidTerm is launched by opening a folder.
    func applicationWillFinishLaunching(_ notification: Notification) {
        Settings.registerDefaults()
        Notifier.start()
        NSApp.servicesProvider = ServiceProvider()  // before launch ends, so a service launch finds it
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let sync = { [weak self] in
            Settings.applyAppearance()
            self?.hotKey.isEnabled = UserDefaults.standard.bool(forKey: Settings.Key.quickTerminal)
        }
        sync()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { _ in sync() }
        NSApp.mainMenu = buildMenu()
        SecureKeyboardEntry.start()
        // Deferred so folders opened at launch (Dock drop, `open -a`) replace the default window.
        DispatchQueue.main.async {
            if TerminalWindowController.all.isEmpty, !TerminalWindowController.restoreSession() {
                TerminalWindowController.open()
            }
        }
        NSApp.activate()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(TerminalWindowController.open(url:))
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        var reply = NSApplication.TerminateReply.terminateCancel
        TerminalWindowController.confirmClose(TerminalWindowController.allTabs, in: nil) { reply = .terminateNow }
        return reply
    }

    func applicationWillTerminate(_ notification: Notification) { TerminalWindowController.saveSession() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // Minimized windows: let AppKit bring one back instead of opening another.
        if TerminalWindowController.all.isEmpty { TerminalWindowController.open() }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "New Window", action: #selector(newWindow(_:)), keyEquivalent: "").target = self
        return menu
    }

    @objc func newWindow(_ sender: Any?) {
        TerminalWindowController.open()
        NSApp.activate()  // the Dock menu does not bring the app forward
    }
    /// Reached only when no terminal window is key (otherwise the window controller handles it).
    @objc func newTab(_ sender: Any?) { newWindow(sender) }

    @objc func selectTheme(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.title, forKey: Settings.Key.theme)
    }

    @objc func openThemesFolder(_ sender: Any?) {
        try? FileManager.default.createDirectory(at: Theme.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Theme.folder)
    }

    @objc func toggleClearGlass(_ sender: Any?) {
        UserDefaults.standard.set(!Settings.load().clearGlass, forKey: Settings.Key.clearGlass)
    }

    @objc func toggleSecureKeyboardEntry(_ sender: Any?) { SecureKeyboardEntry.isOn.toggle() }

    @objc func showSettings(_ sender: Any?) {
        if settingsWindow == nil {
            // A panel that takes key focus only for text input: the terminal window stays key, so
            // its glass keeps the active look and opacity changes show exactly as they will look.
            let window = NSPanel(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "Settings"
            window.styleMask = [.titled, .closable]
            window.becomesKeyOnlyIfNeeded = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settingsWindow?.orderFront(nil)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(selectTheme(_:)) {
            item.state = item.title == Theme.current.name ? .on : .off
        } else if item.action == #selector(toggleClearGlass(_:)) {
            item.state = Settings.load().clearGlass ? .on : .off
        } else if item.action == #selector(toggleSecureKeyboardEntry(_:)) {
            item.state = SecureKeyboardEntry.isOn ? .on : .off
        }
        return true
    }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        func holder(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            holder.submenu = menu
            return holder
        }
        func submenu(_ title: String, _ items: [NSMenuItem]) { main.addItem(holder(title, items)) }
        func item(_ title: String, _ action: Selector?, _ key: String = "",
                  _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            i.tag = tag
            return i
        }
        let find = Int(NSFindPanelAction.showFindPanel.rawValue)
        let next = Int(NSFindPanelAction.next.rawValue)
        let prev = Int(NSFindPanelAction.previous.rawValue)

        submenu("LiquidTerm", [
            item("About LiquidTerm", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Settings…", #selector(showSettings(_:)), ","),
            .separator(),
            item("Secure Keyboard Entry", #selector(toggleSecureKeyboardEntry(_:))),
            .separator(),
            item("Hide LiquidTerm", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit LiquidTerm", #selector(NSApplication.terminate(_:)), "q"),
        ])
        submenu("Shell", [
            item("New Window", #selector(newWindow(_:)), "n"),
            item("New Tab", #selector(TerminalWindowController.newTab(_:)), "t"),
            .separator(),
            item("Close Tab", #selector(TerminalWindowController.closeTab(_:)), "w"),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w", [.command, .shift]),
        ])
        submenu("Edit", [
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSResponder.selectAll(_:)), "a"),
            .separator(),
            item("Find…", #selector(NSTextView.performFindPanelAction(_:)), "f", tag: find),
            item("Find Next", #selector(NSTextView.performFindPanelAction(_:)), "g", tag: next),
            item("Find Previous", #selector(NSTextView.performFindPanelAction(_:)), "g", [.command, .shift], tag: prev),
            .separator(),
            item("Clear Scrollback", #selector(ThemedTerminalView.clearScrollback(_:)), "k"),
        ])
        // Hidden twin so Cmd-= works too (US layouts need Shift for "+").
        let biggerAlias = item("Bigger", #selector(ThemedTerminalView.biggerFont(_:)), "=")
        biggerAlias.isHidden = true
        biggerAlias.allowsKeyEquivalentWhenHidden = true
        submenu("View", [
            item("Bigger", #selector(ThemedTerminalView.biggerFont(_:)), "+"),
            biggerAlias,
            item("Smaller", #selector(ThemedTerminalView.smallerFont(_:)), "-"),
            item("Default Font Size", #selector(ThemedTerminalView.defaultFontSize(_:)), "0"),
            .separator(),
            holder("Theme", Theme.all.map { item($0.name, #selector(selectTheme(_:))) }
                + [.separator(), item("Open Themes Folder", #selector(openThemesFolder(_:)))]),
            item("Clear Glass", #selector(toggleClearGlass(_:))),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        let window = holder("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Show Previous Tab", #selector(TerminalWindowController.showPreviousTab(_:)), "[", [.command, .shift]),
            item("Show Next Tab", #selector(TerminalWindowController.showNextTab(_:)), "]", [.command, .shift]),
            item("Move Tab to New Window", #selector(TerminalWindowController.detachTab(_:))),
            item("Merge All Windows", #selector(TerminalWindowController.mergeWindows(_:))),
            .separator(),
        ] + (1...9).map {
            item($0 == 9 ? "Select Last Tab" : "Select Tab \($0)",
                 #selector(TerminalWindowController.selectTabByNumber(_:)), "\($0)", tag: $0)
        })
        main.addItem(window)
        NSApp.windowsMenu = window.submenu
        return main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
