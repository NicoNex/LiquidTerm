import AppKit
import QuartzCore
import SwiftTerm

/// One tab: a native window whose background is Liquid Glass, with a Metal-rendered terminal on top.
final class TerminalWindowController: NSWindowController, NSWindowDelegate, LocalProcessTerminalViewDelegate {
    static var all: [TerminalWindowController] = []

    let terminal = ThemedTerminalView(frame: .zero)
    private let glass = NSGlassEffectView()
    private var lastOrigin = NSPoint.zero
    private var lastMoveTime = CACurrentMediaTime()
    private var cwd: String?
    private var applied: Settings?

    static func open(in parent: NSWindow? = nil, cwd: String? = nil) {
        let controller = TerminalWindowController(cwd: cwd)
        all.append(controller)
        guard let window = controller.window else { return }
        if let parent {
            parent.addTabbedWindow(window, ordered: .above)
        } else if let last = NSApp.keyWindow, last.windowController is TerminalWindowController {
            window.setFrame(last.frame.offsetBy(dx: 22, dy: -22), display: false)  // cascade
        } else {
            window.center()
        }
        controller.showWindow(nil)
        controller.window?.makeFirstResponder(controller.terminal)
    }

    init(cwd: String?) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false  // the controller owns it
        // .automatic: Cmd-N makes a window, Cmd-T a tab (newWindowForTab), as in Terminal.app.
        window.tabbingMode = .automatic
        window.tabbingIdentifier = "LiquidTerm"
        window.title = "Terminal"
        window.minSize = NSSize(width: 320, height: 180)
        super.init(window: window)
        window.delegate = self

        // Native Liquid Glass fills the window: it refracts and lenses whatever is behind the
        // window at its rounded edges, while the tint keeps the text area calm and readable.
        glass.cornerRadius = 16
        window.contentView = glass

        let content = NSView()
        glass.contentView = content
        terminal.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(terminal)
        let top = (window.contentLayoutGuide as? NSLayoutGuide)?.topAnchor ?? content.topAnchor
        NSLayoutConstraint.activate([
            terminal.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            terminal.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            terminal.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),
            terminal.topAnchor.constraint(equalTo: top, constant: 4),
        ])

        terminal.processDelegate = self
        terminal.onThemeApplied = { [weak self] in self?.applyGlass() }
        applySettings()
        try? terminal.setUseMetal(true)  // falls back to CoreGraphics if Metal is unavailable

        // The account's login shell, as Terminal.app uses; $SHELL is unreliable when launched from Finder.
        let shell = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
        var env = Terminal.getEnvironmentVariables(termName: "xterm-256color", trueColor: true)
        env.append("TERM_PROGRAM=LiquidTerm")
        let dir = cwd ?? FileManager.default.homeDirectoryForCurrentUser.path
        self.cwd = dir
        // A leading "-" in argv[0] makes the shell a login shell, as Terminal.app does.
        terminal.startProcess(executable: shell, environment: env,
                              execName: "-" + (shell as NSString).lastPathComponent, currentDirectory: dir)

        NotificationCenter.default.addObserver(self, selector: #selector(applySettings),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Reapplies only what changed: a font reset clears the selection and recolouring redraws everything.
    @objc private func applySettings() {
        let new = Settings.load()
        guard new != applied else { return }
        let old = applied
        applied = new
        glass.style = new.clearGlass ? .clear : .regular
        terminal.optionAsMetaKey = new.optionAsMeta
        if new.fontFamily != old?.fontFamily || new.fontSize != old?.fontSize { terminal.font = new.font }
        if new.theme != old?.theme { terminal.applyTheme() } else { applyGlass() }
    }

    private func applyGlass() {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let bg = NSColor(hex: Theme.current.palette(for: terminal.effectiveAppearance).bg)
        // The tint is what keeps text readable over any desktop; Reduce Transparency makes it solid.
        glass.tintColor = bg.withAlphaComponent(reduce ? 1 : applied?.glassOpacity ?? 0.5)
    }

    // MARK: Tabs

    override func newWindowForTab(_ sender: Any?) {
        TerminalWindowController.open(in: window, cwd: cwd)
    }

    @objc func selectTabByNumber(_ sender: NSMenuItem) {
        guard let tabs = window?.tabbedWindows ?? window.map({ [$0] }) else { return }
        // Cmd-9 always means the last tab, as in Terminal.app and Safari.
        let index = sender.tag == 9 ? tabs.count - 1 : sender.tag - 1
        if tabs.indices.contains(index) { tabs[index].makeKeyAndOrderFront(nil) }
    }

    func windowWillClose(_ notification: Notification) {
        // Interactive shells ignore SIGTERM; SIGHUP is what Terminal.app sends on close.
        if terminal.process.shellPid > 0 { kill(terminal.process.shellPid, SIGHUP) }
        terminal.terminate()
        NotificationCenter.default.removeObserver(self)
        TerminalWindowController.all.removeAll { $0 === self }
    }

    // MARK: Liquid drag

    /// While the window is dragged, the terminal lags behind and stretches along the motion,
    /// then springs back with a little overshoot, like liquid settling in the glass.
    func windowDidMove(_ notification: Notification) {
        guard let window, let layer = terminal.layer else { return }
        // Only real mouse drags wobble; tiling, tabbing and full screen also move the window.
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

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        window?.title = title.isEmpty ? "Terminal" : title
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        // OSC 7 from ssh names a remote path; keep only folders that exist here.
        guard let directory, let url = URL(string: directory), url.isFileURL,
              FileManager.default.fileExists(atPath: url.path) else { return }
        cwd = url.path
        window?.representedURL = URL(fileURLWithPath: url.path)
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        window?.close()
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

/// The terminal view, recolored from the current theme whenever light/dark mode flips.
final class ThemedTerminalView: LocalProcessTerminalView {
    var onThemeApplied: (() -> Void)?

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTheme()
    }

    func applyTheme() {
        let p = Theme.current.palette(for: effectiveAppearance)
        installColors(p.ansi.map(SwiftTerm.Color.init(hex:)))
        nativeForegroundColor = NSColor(hex: p.fg)
        nativeBackgroundColor = NSColor(hex: p.bg).withAlphaComponent(0)  // the tinted glass is the background
        minimumContrastRatio = 3  // keeps e.g. ANSI white legible on light themes
        caretColor = NSColor(hex: p.cursor)
        selectedTextBackgroundColor = NSColor(hex: p.selection)
        onThemeApplied?()
    }

    // MARK: Terminal.app shortcuts the view doesn't already handle

    @objc func clearScrollback(_ sender: Any?) {
        clearScrollback()
        // Ctrl-L makes the shell redraw at the top; full-screen apps (alternate screen) must not get it.
        if terminalInputStateSnapshot()?.isAlternateBuffer == false { send(txt: "\u{0C}") }
    }

    @objc func biggerFont(_ sender: Any?) { setFontSize(Settings.load().fontSize + 1) }
    @objc func smallerFont(_ sender: Any?) { setFontSize(Settings.load().fontSize - 1) }
    @objc func defaultFontSize(_ sender: Any?) { setFontSize(Settings.defaultFontSize) }

    /// Global like Terminal.app's profile font: every window picks it up from UserDefaults.
    private func setFontSize(_ size: Double) {
        UserDefaults.standard.set(min(max(size, 8), 48), forKey: Settings.Key.fontSize)
    }
}
