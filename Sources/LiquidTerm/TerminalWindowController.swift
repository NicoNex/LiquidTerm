import AppKit
import SwiftUI

/// A window whose background is Liquid Glass, holding several terminal tabs behind glass pills.
final class TerminalWindowController: NSWindowController, NSWindowDelegate {
    static var all: [TerminalWindowController] = []

    private let glass = NSGlassEffectView()
    private let content = NSView()  // over the glass; its theme-coloured fill is the opacity setting
    private let stack = NSView()  // holds every tab's terminal; only the selected one is visible
    private let strip = TabStrip()
    private var barLeading, barCenter, stackTop: NSLayoutConstraint!  // layoutBar sets their constants
    private var tabs: [TerminalTab] = []
    private var selected: TerminalTab? { tabs.first { $0.id == strip.selected } }
    private var applied: Settings?
    private var observers: [NSObjectProtocol] = []
    private var closeConfirmed = false
    private var isQuick = false  // the drop-down window of the global hotkey
    private static var quick: TerminalWindowController?

    static func open(cwd: String? = nil) {
        let controller = TerminalWindowController()
        guard let window = controller.window else { return }
        // The frontmost terminal, not the key window: there is none while another app is active (Dock menu).
        if let last = NSApp.orderedWindows.first(where: {
            $0.isVisible && ($0.windowController as? TerminalWindowController)?.isQuick == false
        }) {
            window.setFrame(last.frame.offsetBy(dx: 22, dy: -22), display: false)  // cascade
        } else {
            window.center()
        }
        controller.addTab(cwd: cwd)
        controller.showWindow(nil)
    }

    /// Opens a window around a tab torn off another one; its shell keeps running.
    static func open(adopting tab: TerminalTab, at topLeft: NSPoint) {
        let controller = TerminalWindowController()
        controller.window?.setFrameTopLeftPoint(topLeft)
        controller.adopt(tab)
        controller.showWindow(nil)
    }

    init() {
        let window = TerminalWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden  // the pills carry the titles
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false  // the controller owns it
        window.tabbingMode = .disallowed  // our own glass tabs replace the system tab bar
        window.minSize = NSSize(width: 360, height: 200)
        // An empty unified toolbar makes the titlebar tall enough for a lone +, with the
        // traffic lights centred beside it.
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        super.init(window: window)
        window.delegate = self
        Self.all.append(self)  // windowWillClose takes it out

        // Native Liquid Glass fills the window: it refracts whatever is behind the window at its
        // rounded edges, while a theme-coloured fill over it keeps the text readable.
        glass.cornerRadius = 16
        window.contentView = glass
        glass.contentView = content
        content.wantsLayer = true
        content.layer?.cornerRadius = 16
        content.layer?.cornerCurve = .continuous

        let bar = TabBarHost(rootView: TabBar(
            strip: strip,
            select: { [weak self] in self?.select($0) },
            close: { [weak self] id in self?.tabs.first { $0.id == id }.map { self?.requestClose($0) } },
            add: { [weak self] in self?.newTab(nil) },
            move: { [weak self] in self?.move($0, to: $1) },
            tearOff: { [weak self] in self?.tearOff($0) }))
        bar.safeAreaRegions = []  // it sits inside the titlebar on purpose

        for view in [stack, bar] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        barLeading = bar.leadingAnchor.constraint(equalTo: content.leadingAnchor)
        barCenter = bar.centerYAnchor.constraint(equalTo: glass.topAnchor)
        stackTop = stack.topAnchor.constraint(equalTo: glass.topAnchor)
        layoutBar()
        NSLayoutConstraint.activate([
            barLeading, barCenter, stackTop,
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
        ])

        // On the main queue: defaults may change on any thread, and this touches views.
        observers = [
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                                   queue: .main) { [weak self] _ in self?.applySettings() },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil,
                queue: .main) { [weak self] _ in self?.applyGlass() },
        ]
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// A lone + sits in the traffic-light row; pills get a row below it, which leaves the titlebar
    /// free to drag and double-click.
    private func layoutBar() {
        let hasPills = strip.items.count > 1
        barLeading.constant = hasPills ? 12 : 90  // after the traffic lights
        barCenter.constant = hasPills ? 52 : 26  // the traffic lights' centre
        stackTop.constant = barCenter.constant + 22  // just under the pills, 28 high
    }

    // MARK: Settings

    /// Reapplies only what changed: a font reset clears the selection and recolouring redraws everything.
    private func applySettings() {
        let new = Settings.load()
        guard new != applied else { return }
        let old = applied
        applied = new
        glass.style = new.clearGlass ? .clear : .regular
        tabs.forEach { apply(new, to: $0, old: old) }
        applyGlass()
    }

    private func apply(_ settings: Settings, to tab: TerminalTab, old: Settings?) {
        tab.terminal.optionAsMetaKey = settings.optionAsMeta
        if settings.fontFamily != old?.fontFamily || settings.fontSize != old?.fontSize {
            tab.terminal.font = settings.font
        }
        if settings.theme != old?.theme { tab.terminal.applyTheme() }
        tab.terminal.bellStyle = settings.bellStyle
        if settings.cursorStyle != old?.cursorStyle { tab.terminal.setCursorStyle(settings.cursorStyle) }
        if settings.scrollback != old?.scrollback, old != nil { tab.terminal.changeScrollback(settings.scrollback) }
    }

    private func applyGlass() {
        guard let terminal = selected?.terminal ?? tabs.first?.terminal else { return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let bg = NSColor(hex: Theme.current.palette(for: terminal.effectiveAppearance).bg)
        // The glass's tint only colours it and barely changes how much shows through, so a fill
        // over the glass sets the opacity. Reduce Transparency makes it solid.
        glass.tintColor = bg.withAlphaComponent(0.3)
        content.layer?.backgroundColor = bg.withAlphaComponent(reduce ? 1 : applied?.glassOpacity ?? 0.5).cgColor
    }

    // MARK: Tabs

    private func addTab(cwd: String?) { adopt(TerminalTab(cwd: cwd)) }

    /// Takes in a new tab or one from another window; adding the view moves it out of the old stack.
    private func adopt(_ tab: TerminalTab) {
        tab.terminal.translatesAutoresizingMaskIntoConstraints = false
        stack.addSubview(tab.terminal)
        // In a window, so the renderer is built once (before, it is rebuilt on moving in); falls back
        // to CoreGraphics without Metal. Idempotent for tabs moved from another window.
        try? tab.terminal.setUseMetal(true)
        NSLayoutConstraint.activate([
            tab.terminal.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            tab.terminal.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            tab.terminal.topAnchor.constraint(equalTo: stack.topAnchor),
            tab.terminal.bottomAnchor.constraint(equalTo: stack.bottomAnchor),
        ])
        tab.terminal.onThemeApplied = { [weak self] in self?.applyGlass() }
        tab.onChange = { [weak self] in self?.refreshStrip() }
        tab.onExit = { [weak self, weak tab] in tab.map { self?.close($0) } }
        // Insert after the current tab, as Terminal.app and Safari do.
        let index = selected.flatMap { s in tabs.firstIndex { $0 === s } }.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: index)
        if let applied { apply(applied, to: tab, old: nil) } else { applySettings() }
        select(tab.id)
    }

    private func select(_ id: UUID) {
        strip.selected = id
        for tab in tabs { tab.terminal.isHidden = tab.id != id }
        refreshStrip()
        // Async: a click on a pill would otherwise leave the focus in the tab bar.
        DispatchQueue.main.async { [weak self] in
            if let terminal = self?.selected?.terminal { self?.window?.makeFirstResponder(terminal) }
        }
    }

    private func close(_ tab: TerminalTab) {
        guard let index = tabs.firstIndex(where: { $0 === tab }) else { return }
        tab.close()
        detach(at: index)
    }

    /// Drops a tab without ending its shell; an emptied window closes with nothing left to kill.
    private func detach(at index: Int) {
        let tab = tabs.remove(at: index)
        if tabs.isEmpty { window?.close(); return }
        if strip.selected == tab.id { select(tabs[min(index, tabs.count - 1)].id) } else { refreshStrip() }
    }

    private func move(_ id: UUID, to index: Int) {
        guard let from = tabs.firstIndex(where: { $0.id == id }), tabs.indices.contains(index) else { return }
        tabs.insert(tabs.remove(at: from), at: index)
        refreshStrip()
    }

    /// Dropped on another window's tab bar, the tab joins that window; elsewhere it gets its own.
    private func tearOff(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let point = NSEvent.mouseLocation
        let target = Self.all.first {
            guard $0 !== self, !$0.isQuick, let frame = $0.window?.frame, $0.window?.isVisible == true else { return false }
            return frame.contains(point) && point.y > frame.maxY - $0.stackTop.constant  // the titlebar and tab bar
        }
        if let target { target.adopt(tabs[index]) } else { Self.open(adopting: tabs[index], at: point) }
        detach(at: index)
    }

    @objc func detachTab(_ sender: Any?) {
        guard tabs.count > 1, let tab = selected, let frame = window?.frame else { return }
        Self.open(adopting: tab, at: NSPoint(x: frame.minX + 22, y: frame.maxY - 22))
        detach(at: tabs.firstIndex { $0 === tab }!)
    }

    /// Pulls every tab of the other windows into this one, as Safari and Terminal.app do.
    /// (Not named mergeAllWindows: NSWindow answers that one itself for native tabs.)
    @objc func mergeWindows(_ sender: Any?) {
        for other in Self.all where other !== self && !other.isQuick {
            while let tab = other.tabs.first {
                adopt(tab)
                other.detach(at: 0)
            }
        }
    }

    // MARK: Closing

    /// Asks first when a program other than the shell is running, as Terminal.app does.
    static func confirmClose(_ tabs: [TerminalTab], in window: NSWindow?, then close: @escaping () -> Void) {
        let commands = tabs.compactMap(\.runningCommand)
        guard !commands.isEmpty else { return close() }
        let alert = NSAlert()
        alert.messageText = "Do you want to terminate running processes?"
        alert.informativeText = "Closing will terminate: " + commands.joined(separator: ", ") + "."
        alert.addButton(withTitle: "Terminate")
        alert.addButton(withTitle: "Cancel")
        if let window {
            alert.beginSheetModal(for: window) { if $0 == .alertFirstButtonReturn { close() } }
        } else if alert.runModal() == .alertFirstButtonReturn {
            close()
        }
    }

    static var allTabs: [TerminalTab] { all.flatMap(\.tabs) }

    private func requestClose(_ tab: TerminalTab) {
        Self.confirmClose([tab], in: window) { [weak self] in self?.close(tab) }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if closeConfirmed || tabs.allSatisfy({ $0.runningCommand == nil }) { return true }
        Self.confirmClose(tabs, in: sender) { [weak self] in
            self?.closeConfirmed = true
            sender.close()
        }
        return false
    }

    private func refreshStrip() {
        strip.items = tabs.map { TabStrip.Item(id: $0.id, title: $0.title) }
        layoutBar()
        let title = selected?.title ?? "Terminal"  // for the Window menu and Mission Control
        if window?.title != title { window?.title = title }
    }

    @objc func newTab(_ sender: Any?) { addTab(cwd: selected?.cwd) }

    @objc func closeTab(_ sender: Any?) { selected.map(requestClose) }

    @objc func showNextTab(_ sender: Any?) { step(1) }
    @objc func showPreviousTab(_ sender: Any?) { step(-1) }

    private func step(_ delta: Int) {
        guard let current = selected, let index = tabs.firstIndex(where: { $0 === current }) else { return }
        select(tabs[(index + delta + tabs.count) % tabs.count].id)
    }

    @objc func selectTabByNumber(_ sender: NSMenuItem) {
        // Cmd-9 always means the last tab, as in Terminal.app and Safari.
        let index = sender.tag == 9 ? tabs.count - 1 : sender.tag - 1
        if tabs.indices.contains(index) { select(tabs[index].id) }
    }

    func windowWillClose(_ notification: Notification) {
        tabs.forEach { $0.close() }
        tabs.removeAll()
        for o in observers {  // each lives in one of these two centres; removing from the other is a no-op
            NotificationCenter.default.removeObserver(o)
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
        TerminalWindowController.all.removeAll { $0 === self }
        if isQuick { Self.quick = nil }
    }

    // MARK: Session

    private static let sessionKey = "session"

    /// Windows, their frames and each tab's folder; scrollback is not kept, as in Terminal.app.
    static func saveSession() {
        let windows: [[String: Any]] = all.filter { !$0.isQuick }.compactMap { c in
            return ["frame": c.window?.frameDescriptor ?? "", "tabs": c.tabs.map(\.cwd),
                    "selected": c.tabs.firstIndex { $0 === c.selected } ?? 0]
        }
        UserDefaults.standard.set(windows, forKey: sessionKey)
    }

    /// Reopens the last session; false when there was none.
    static func restoreSession() -> Bool {
        let windows = UserDefaults.standard.array(forKey: sessionKey) as? [[String: Any]] ?? []
        for w in windows {
            guard let folders = w["tabs"] as? [String], !folders.isEmpty else { continue }
            let controller = TerminalWindowController()
            guard let window = controller.window else { continue }
            window.setFrame(from: w["frame"] as? String ?? "")
            // A window saved on a display that is gone comes back centred on this one.
            if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) { window.center() }
            let fm = FileManager.default
            folders.forEach { controller.addTab(cwd: fm.fileExists(atPath: $0) ? $0 : nil) }
            let index = w["selected"] as? Int ?? 0
            if controller.tabs.indices.contains(index) { controller.select(controller.tabs[index].id) }
            controller.showWindow(nil)
        }
        return !all.isEmpty
    }

    // MARK: Quick terminal

    /// The global hotkey's window: drops from the top of the screen under the pointer, floats over
    /// every Space and full-screen app, and hides again on the hotkey or when it loses focus.
    static func toggleQuickTerminal() {
        if let quick, let window = quick.window, window.isKeyWindow {
            window.orderOut(nil)
            // Give the keyboard back to the app the user came from, unless other windows remain.
            if !all.contains(where: { $0.window?.isVisible == true }) { NSApp.hide(nil) }
            return
        }
        let controller = quick ?? {
            let c = TerminalWindowController()
            c.isQuick = true
            c.window?.level = .floating
            c.window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            c.addTab(cwd: nil)
            quick = c
            // Hides when another app takes over; Settings and alerts of this app leave it be.
            c.observers.append(NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak c] _ in
                c?.window?.orderOut(nil)
            })
            return c
        }()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let window = controller.window, let area = screen?.visibleFrame else { return }
        let height = (area.height * 0.45).rounded()
        window.setFrame(NSRect(x: area.minX + 8, y: area.maxY - height, width: area.width - 16, height: height),
                        display: false)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

/// Does what a double click on a titlebar does, as chosen in System Settings > Desktop & Dock: AppKit
/// skips it here, and takes titlebar clicks for moving the window before any view sees them.
private final class TerminalWindow: NSWindow {
    private var pressedTitlebar = false  // by the last mouse down

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .leftMouseDown else { return super.sendEvent(event) }
        let onTitlebar = isTitlebar(event.locationInWindow)
        // Both clicks must land there: the first may press + or close a tab, which moves the bar from under the pointer.
        let isDoubleClick = event.clickCount == 2 && onTitlebar && pressedTitlebar
        pressedTitlebar = onTitlebar
        guard isDoubleClick else { return super.sendEvent(event) }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "None": break
        case "Minimize": performMiniaturize(nil)
        default: performZoom(nil)
        }
    }

    private func isTitlebar(_ point: NSPoint) -> Bool {
        guard point.y > contentLayoutRect.maxY,
              let content = (contentView as? NSGlassEffectView)?.contentView else { return false }
        return contentView?.superview?.hitTest(point) === content  // not a pill or a button
    }
}
