import AppKit
import QuartzCore
import SwiftUI

/// A window whose background is Liquid Glass, holding several terminal tabs behind glass pills.
final class TerminalWindowController: NSWindowController, NSWindowDelegate {
    static var all: [TerminalWindowController] = []

    private let glass = NSGlassEffectView()
    private let stack = NSView()  // holds every tab's terminal; only the selected one is visible
    private let strip = TabStrip()
    private var tabs: [TerminalTab] = []
    private var selected: TerminalTab? { tabs.first { $0.id == strip.selected } }
    private var applied: Settings?
    private var lastOrigin = NSPoint.zero
    private var lastMoveTime = CACurrentMediaTime()
    private var closeConfirmed = false
    private var isQuick = false  // the drop-down window of the global hotkey
    private static var quick: TerminalWindowController?

    static func open(cwd: String? = nil) {
        let controller = TerminalWindowController()
        all.append(controller)
        guard let window = controller.window else { return }
        if let last = NSApp.keyWindow, last.windowController is TerminalWindowController {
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
        all.append(controller)
        controller.window?.setFrameTopLeftPoint(topLeft)
        controller.adopt(tab)
        controller.showWindow(nil)
    }

    init() {
        let window = NSWindow(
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
        // An empty unified toolbar makes the titlebar tall enough for the pills, with the
        // traffic lights centred beside them.
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        super.init(window: window)
        window.delegate = self

        // Native Liquid Glass fills the window: it refracts whatever is behind the window at its
        // rounded edges, while the tint keeps the text readable.
        glass.cornerRadius = 16
        window.contentView = glass
        let content = NSView()
        glass.contentView = content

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
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 90),  // after the traffic lights
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            bar.centerYAnchor.constraint(equalTo: glass.topAnchor, constant: 26),  // traffic-light row
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: glass.topAnchor, constant: 48),  // just under the pills (centre 26, height 28)
        ])
        stack.wantsLayer = true

        NotificationCenter.default.addObserver(self, selector: #selector(applySettings),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Settings

    /// Reapplies only what changed: a font reset clears the selection and recolouring redraws everything.
    @objc private func applySettings() {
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
        // The tint is what keeps text readable over any desktop; Reduce Transparency makes it solid.
        glass.tintColor = bg.withAlphaComponent(reduce ? 1 : applied?.glassOpacity ?? 0.5)
    }

    // MARK: Tabs

    private func addTab(cwd: String?) { adopt(TerminalTab(cwd: cwd)) }

    /// Takes in a new tab or one from another window; adding the view moves it out of the old stack.
    private func adopt(_ tab: TerminalTab) {
        tab.terminal.translatesAutoresizingMaskIntoConstraints = false
        stack.addSubview(tab.terminal)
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
            guard $0 !== self, let frame = $0.window?.frame, $0.window?.isVisible == true else { return false }
            return frame.contains(point) && point.y > frame.maxY - 52  // the titlebar band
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
        window?.title = selected?.title ?? "Terminal"  // for the Window menu and Mission Control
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
        NotificationCenter.default.removeObserver(self)
        TerminalWindowController.all.removeAll { $0 === self }
        if isQuick { Self.quick = nil }
    }

    // MARK: Session

    private static let sessionKey = "session"

    /// Windows, their frames and each tab's folder; scrollback is not kept, as in Terminal.app.
    static func saveSession() {
        let windows: [[String: Any]] = all.filter { !$0.isQuick }.compactMap { c in
            guard let frame = c.window?.frame else { return nil }
            return ["frame": NSStringFromRect(frame), "tabs": c.tabs.map(\.cwd),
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
            all.append(controller)
            controller.window?.setFrame(NSRectFromString(w["frame"] as? String ?? ""), display: false)
            if controller.window?.frame.isEmpty != false { controller.window?.center() }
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
            return
        }
        let controller = quick ?? {
            let c = TerminalWindowController()
            c.isQuick = true
            c.window?.level = .floating
            c.window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            c.addTab(cwd: nil)
            all.append(c)
            quick = c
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

    func windowDidResignKey(_ notification: Notification) {
        // Only when another app takes over; Settings and alerts of this app leave it be.
        if isQuick, !NSApp.isActive { window?.orderOut(nil) }
    }

    // MARK: Liquid drag

    /// While the window is dragged, the terminal lags behind and stretches along the motion,
    /// then springs back with a little overshoot, like liquid settling in the glass.
    func windowDidMove(_ notification: Notification) {
        guard let window, let layer = stack.layer else { return }
        // Only real mouse drags wobble; tiling and full screen also move the window.
        guard applied?.liquidDrag == true, NSEvent.pressedMouseButtons & 1 != 0,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            lastOrigin = window.frame.origin
            return
        }
        let now = CACurrentMediaTime()
        let dt = max(now - lastMoveTime, 1.0 / 240)
        let dx = window.frame.origin.x - lastOrigin.x
        let dy = window.frame.origin.y - lastOrigin.y
        lastOrigin = window.frame.origin
        lastMoveTime = now
        guard dt < 0.1 else { return }  // first event of a new drag: no velocity yet

        let target = LiquidDrag.transform(velocity: CGVector(dx: dx / dt, dy: dy / dt), size: layer.bounds.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = target
        CATransaction.commit()

        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = target
        spring.toValue = CATransform3DIdentity
        spring.mass = 1
        spring.stiffness = 170
        spring.damping = 11
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "liquid")
        layer.transform = CATransform3DIdentity
    }
}

enum LiquidDrag {
    /// Maps window velocity (points/s) to an offset against the motion plus a stretch along it,
    /// scaled around the layer's center. Clamped so fast flicks never wreck legibility.
    static func transform(velocity v: CGVector, size: CGSize) -> CATransform3D {
        let speed = hypot(v.dx, v.dy)
        guard speed > 1, size.width > 0, size.height > 0 else { return CATransform3DIdentity }
        let lag = min(speed * 0.006, 14)
        let stretch = min(speed * 0.00002, 0.025)
        let ux = v.dx / speed, uy = v.dy / speed
        var t = CATransform3DMakeTranslation(size.width / 2 - ux * lag, size.height / 2 - uy * lag, 0)
        t = CATransform3DScale(t, 1 + stretch * abs(ux) - stretch * abs(uy) / 2,
                               1 + stretch * abs(uy) - stretch * abs(ux) / 2, 1)
        return CATransform3DTranslate(t, -size.width / 2, -size.height / 2, 0)
    }
}
