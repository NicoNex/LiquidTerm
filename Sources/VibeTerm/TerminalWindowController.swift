import AppKit
import QuartzCore
import SwiftTerm

/// One tab: a native window whose background is Liquid Glass, with a Metal-rendered terminal on top.
final class TerminalWindowController: NSWindowController, NSWindowDelegate, LocalProcessTerminalViewDelegate {
    static var all: [TerminalWindowController] = []

    let terminal = ThemedTerminalView(frame: .zero)
    private let glass = NSGlassEffectView()
    /// Blurred, tinted pane under the text, inset so the glass rim keeps its refraction visible.
    private let readingPane = NSVisualEffectView()
    private let readingTint = NSView()
    private var lastOrigin = NSPoint.zero
    private var lastMoveTime = CACurrentMediaTime()
    private var cwd: String?

    static func open(in parent: NSWindow? = nil, cwd: String? = nil) {
        let controller = TerminalWindowController(cwd: cwd)
        all.append(controller)
        if let parent, let window = controller.window {
            parent.addTabbedWindow(window, ordered: .above)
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
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "VibeTerm"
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
        readingPane.blendingMode = .behindWindow
        readingPane.material = .underWindowBackground
        readingPane.state = .active
        readingPane.wantsLayer = true
        readingPane.layer?.cornerRadius = 10
        readingPane.layer?.cornerCurve = .continuous
        readingTint.wantsLayer = true
        readingTint.frame = readingPane.bounds
        readingTint.autoresizingMask = [.width, .height]
        readingPane.addSubview(readingTint)
        for view in [readingPane, terminal] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        let top = (window.contentLayoutGuide as? NSLayoutGuide)?.topAnchor ?? content.topAnchor
        let rim: CGFloat = 8
        NSLayoutConstraint.activate([
            readingPane.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: rim),
            readingPane.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -rim),
            readingPane.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -rim),
            readingPane.topAnchor.constraint(equalTo: top),
            terminal.leadingAnchor.constraint(equalTo: readingPane.leadingAnchor, constant: 8),
            terminal.trailingAnchor.constraint(equalTo: readingPane.trailingAnchor, constant: -4),
            terminal.bottomAnchor.constraint(equalTo: readingPane.bottomAnchor, constant: -6),
            terminal.topAnchor.constraint(equalTo: readingPane.topAnchor, constant: 6),
        ])

        terminal.processDelegate = self
        terminal.onThemeApplied = { [weak self] palette in self?.applyGlass(palette) }
        terminal.applyTheme()
        try? terminal.setUseMetal(true)  // falls back to CoreGraphics if Metal is unavailable

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        var env = Terminal.getEnvironmentVariables(termName: "xterm-256color", trueColor: true)
        env.append("TERM_PROGRAM=VibeTerm")
        let dir = cwd ?? FileManager.default.homeDirectoryForCurrentUser.path
        self.cwd = dir
        // A leading "-" in argv[0] makes the shell a login shell, as Terminal.app does.
        terminal.startProcess(executable: shell, environment: env,
                              execName: "-" + (shell as NSString).lastPathComponent, currentDirectory: dir)

        if let key = NSApp.keyWindow { window.setFrame(key.frame, display: false) } else { window.center() }
        lastOrigin = window.frame.origin
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged),
                                               name: .themeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(glassStyleChanged),
                                               name: .glassStyleChanged, object: nil)
        glassStyleChanged()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func applyGlass(_ palette: Palette) {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let bg = NSColor(hex: palette.bg)
        glass.tintColor = bg.withAlphaComponent(reduce ? 1 : 0.25)
        // Strong enough that text contrast holds over any desktop, light enough to feel the glass.
        readingTint.layer?.backgroundColor = bg.withAlphaComponent(reduce ? 1 : 0.5).cgColor
    }

    @objc private func themeChanged() { terminal.applyTheme() }

    @objc private func glassStyleChanged() {
        glass.style = UserDefaults.standard.bool(forKey: "frostedGlass") ? .regular : .clear
        terminal.applyTheme()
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
        terminal.terminate()
        NotificationCenter.default.removeObserver(self)
        TerminalWindowController.all.removeAll { $0 === self }
    }

    // MARK: Liquid drag

    /// While the window is dragged, the terminal lags behind and stretches along the motion,
    /// then springs back with a little overshoot, like liquid settling in the glass.
    func windowDidMove(_ notification: Notification) {
        guard let window, let layer = terminal.layer,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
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
        guard let directory, let url = URL(string: directory) else { return }
        cwd = url.isFileURL ? url.path : directory
        window?.representedURL = URL(fileURLWithPath: cwd!)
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

extension Notification.Name {
    static let glassStyleChanged = Notification.Name("VibeTermGlassStyleChanged")
}

/// The terminal view, recolored from the current theme whenever light/dark mode flips.
final class ThemedTerminalView: LocalProcessTerminalView {
    var onThemeApplied: ((Palette) -> Void)?
    private var fontSize = UserDefaults.standard.double(forKey: "fontSize").nonZero ?? 13

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTheme()
    }

    func applyTheme() {
        let p = Theme.current.palette(for: effectiveAppearance)
        installColors(p.ansi.map(SwiftTerm.Color.init(hex:)))
        nativeForegroundColor = NSColor(hex: p.fg)
        nativeBackgroundColor = NSColor(hex: p.bg)
        backgroundOpacity = 0  // the tinted glass behind is the background
        minimumContrastRatio = 3  // keeps e.g. ANSI white legible on light themes
        caretColor = NSColor(hex: p.cursor)
        selectedTextBackgroundColor = NSColor(hex: p.selection)
        font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        onThemeApplied?(p)
    }

    // MARK: Terminal.app shortcuts the view doesn't already handle

    @objc func clearScrollback(_ sender: Any?) {
        clearScrollback()
        send(txt: "\u{0C}")  // Ctrl-L: let the shell redraw its prompt at the top
    }

    @objc func biggerFont(_ sender: Any?) { setFontSize(fontSize + 1) }
    @objc func smallerFont(_ sender: Any?) { setFontSize(fontSize - 1) }
    @objc func defaultFontSize(_ sender: Any?) { setFontSize(13) }

    private func setFontSize(_ size: Double) {
        fontSize = min(max(size, 8), 48)
        UserDefaults.standard.set(fontSize, forKey: "fontSize")
        font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }
}

private extension Double {
    var nonZero: Double? { self == 0 ? nil : self }
}
