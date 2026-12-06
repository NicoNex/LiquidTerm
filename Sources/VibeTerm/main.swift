import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMenu()
        TerminalWindowController.open()
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { TerminalWindowController.open() }
        return true
    }

    @objc func newWindow(_ sender: Any?) { TerminalWindowController.open() }
    /// Reached only when no terminal window is key (otherwise the window controller handles it).
    @objc func newWindowForTab(_ sender: Any?) { TerminalWindowController.open() }

    @objc func selectTheme(_ sender: NSMenuItem) { Theme.current = Theme.all[sender.tag] }

    @objc func toggleFrostedGlass(_ sender: Any?) {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "frostedGlass"), forKey: "frostedGlass")
        NotificationCenter.default.post(name: .glassStyleChanged, object: nil)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(selectTheme(_:)) {
            item.state = Theme.all[item.tag].name == Theme.current.name ? .on : .off
        } else if item.action == #selector(toggleFrostedGlass(_:)) {
            item.state = UserDefaults.standard.bool(forKey: "frostedGlass") ? .on : .off
        }
        return true
    }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            holder.submenu = menu
            main.addItem(holder)
            return menu
        }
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

        _ = submenu("VibeTerm", [
            item("About VibeTerm", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Hide VibeTerm", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit VibeTerm", #selector(NSApplication.terminate(_:)), "q"),
        ])
        _ = submenu("Shell", [
            item("New Window", #selector(newWindow(_:)), "n"),
            item("New Tab", #selector(NSResponder.newWindowForTab(_:)), "t"),
            .separator(),
            item("Close Tab", #selector(NSWindow.performClose(_:)), "w"),
        ])
        _ = submenu("Edit", [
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
        let themes = Theme.all.enumerated().map { item($0.element.name, #selector(selectTheme(_:)), tag: $0.offset) }
        let view = submenu("View", [
            item("Bigger", #selector(ThemedTerminalView.biggerFont(_:)), "+"),
            item("Smaller", #selector(ThemedTerminalView.smallerFont(_:)), "-"),
            item("Default Font Size", #selector(ThemedTerminalView.defaultFontSize(_:)), "0"),
            .separator(),
            item("Frosted Glass Rim", #selector(toggleFrostedGlass(_:))),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        let themeMenu = NSMenu(title: "Theme")
        themes.forEach(themeMenu.addItem)
        let themeHolder = NSMenuItem(title: "Theme", action: nil, keyEquivalent: "")
        themeHolder.submenu = themeMenu
        view.insertItem(themeHolder, at: 4)

        let window = submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:))),
            .separator(),
            item("Show Previous Tab", #selector(NSWindow.selectPreviousTab(_:)), "[", [.command, .shift]),
            item("Show Next Tab", #selector(NSWindow.selectNextTab(_:)), "]", [.command, .shift]),
            item("Move Tab to New Window", #selector(NSWindow.moveTabToNewWindow(_:))),
            item("Merge All Windows", #selector(NSWindow.mergeAllWindows(_:))),
            .separator(),
        ] + (1...9).map {
            item($0 == 9 ? "Select Last Tab" : "Select Tab \($0)",
                 #selector(TerminalWindowController.selectTabByNumber(_:)), "\($0)", tag: $0)
        })
        NSApp.windowsMenu = window
        return main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
