import AppKit
import SwiftTerm
import Synchronization

/// One tab: a shell running in a Metal-rendered terminal view.
final class TerminalTab: NSObject, LocalProcessTerminalViewDelegate {
    let id = UUID()
    let terminal: ThemedTerminalView
    private(set) var cwd: String
    private var oscTitle = ""
    private let checkPending = Atomic<Bool>(false)  // set on the output thread, so heavy output queues one check
    private var job: (pid: pid_t, name: String, start: Date)?  // the foreground command, if not the shell
    var onChange: (() -> Void)?
    var onExit: (() -> Void)?

    /// The shell's title (OSC 0/2) if it set one, otherwise the folder name, as Terminal.app shows.
    var title: String {
        oscTitle.isEmpty ? (cwd == NSHomeDirectory() ? "~" : (cwd as NSString).lastPathComponent) : oscTitle
    }

    init(cwd: String?) {
        self.cwd = cwd ?? NSHomeDirectory()
        terminal = ThemedTerminalView(frame: .zero, options: Settings.load().terminalOptions)
        super.init()
        terminal.processDelegate = self
        // The account's login shell, as Terminal.app uses; $SHELL is unreliable when launched from Finder.
        let shell = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
        // The app's own environment, as Terminal.app passes it: SSH_AUTH_SOCK (the Keychain ssh-agent),
        // TMPDIR and the locale must reach the shell.
        var vars = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("XPC_") && $0.key != "__CFBundleIdentifier" }
        vars["TERM"] = "xterm-256color"
        vars["COLORTERM"] = "truecolor"
        vars["TERM_PROGRAM"] = "LiquidTerm"
        vars["SHELL"] = shell
        if vars["LANG"] == nil, let lang = Locale.current.language.languageCode?.identifier,
           let region = Locale.current.region?.identifier {
            vars["LANG"] = "\(lang)_\(region).UTF-8"
        }
        let env = vars.map { "\($0.key)=\($0.value)" }
        // A leading "-" in argv[0] makes the shell a login shell, as Terminal.app does.
        terminal.startProcess(executable: shell, environment: env,
                              execName: "-" + (shell as NSString).lastPathComponent, currentDirectory: self.cwd)
        // Most shells never send OSC 7, so after output settles read the folder from the process itself.
        terminal.setProcessOutputHandler { [weak self] in
            guard let self, !checkPending.exchange(true, ordering: .acquiringAndReleasing) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.checkForeground() }
        }
    }

    private func checkForeground() {
        checkPending.store(false, ordering: .releasing)
        let pid = foregroundPid  // the foreground job (e.g. a nested shell or vim), else the login shell
        if let path = Self.workingDirectory(of: pid), path != cwd {
            cwd = path
            onChange?()
        }
        trackJob(pid)
    }

    private var foregroundPid: pid_t {
        let pgid = tcgetpgrp(terminal.process.childfd)
        return pgid > 0 ? pgid : terminal.process.shellPid
    }

    /// The command running in the foreground (not the shell itself), for close confirmations.
    var runningCommand: String? {
        let pid = foregroundPid
        return pid == terminal.process.shellPid ? nil : Self.processName(pid)
    }

    /// Notices when a command started and when the shell got the terminal back, so a long
    /// command that finishes while nobody is looking can say so.
    private func trackJob(_ pid: pid_t) {
        if pid != terminal.process.shellPid {
            if job?.pid != pid { job = (pid, Self.processName(pid) ?? "Command", Date()) }
            return
        }
        guard let finished = job else { return }
        job = nil
        let seen = NSApp.isActive && terminal.window?.isKeyWindow == true && !terminal.isHidden
        if !seen, Date().timeIntervalSince(finished.start) > 10,
           UserDefaults.standard.bool(forKey: Settings.Key.notifyLongCommands) {
            Notifier.post(title: "\(finished.name) finished", body: "in \(title)")
        }
    }

    private static func processName(_ pid: pid_t) -> String? {
        var name = [CChar](repeating: 0, count: 256)
        return proc_name(pid, &name, UInt32(name.count)) > 0 ? String(cString: name) : nil
    }

    private static func workingDirectory(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.isEmpty ? nil : path
    }

    func close() {
        // Interactive shells ignore SIGTERM; SIGHUP is what Terminal.app sends on close.
        if terminal.process.shellPid > 0 { kill(terminal.process.shellPid, SIGHUP) }
        terminal.terminate()
        terminal.removeFromSuperview()
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        oscTitle = title
        onChange?()
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        // OSC 7 from ssh names a remote path; keep only folders that exist here.
        guard let directory, let url = URL(string: directory), url.isFileURL,
              FileManager.default.fileExists(atPath: url.path) else { return }
        cwd = url.path
        onChange?()
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) { onExit?() }

    func bellRang(source: LocalProcessTerminalView, style: BellStyle) {
        if style.playsSound { source.playDefaultBell() }
        if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }  // one Dock bounce
    }

    /// OSC 9 / OSC 777 from programs (e.g. build tools); the text is untrusted, so it is only displayed.
    func notificationPosted(source: LocalProcessTerminalView, title: String, body: String) {
        Notifier.post(title: title.isEmpty ? self.title : title, body: body)
    }
}

/// The terminal view, recolored from the current theme whenever light/dark mode flips.
final class ThemedTerminalView: LocalProcessTerminalView {
    var onThemeApplied: (() -> Void)?

    /// SwiftTerm's Metal view, rebuilt on every window change. While the window resizes, its last
    /// frame must stay put at its size until the next one is drawn, not stretch to fill the view.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview.layer is CAMetalLayer { subview.layerContentsPlacement = .topLeft }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTheme()
    }

    func applyTheme() {
        let p = Theme.current.palette(for: effectiveAppearance)
        installColors(p.ansi.map(SwiftTerm.Color.init(hex:)))
        nativeForegroundColor = NSColor(hex: p.fg)
        nativeBackgroundColor = NSColor(hex: p.bg).withAlphaComponent(0)  // the glass and its fill are the background
        minimumContrastRatio = 3  // keeps e.g. ANSI white legible on light themes
        caretColor = NSColor(hex: p.cursor)
        selectedTextBackgroundColor = NSColor(hex: p.selection)
        onThemeApplied?()
    }

    // MARK: Dropped files, typed as shell-escaped paths like Terminal.app

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        registerForDraggedTypes([.fileURL])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                               options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return false }
        pasteText(urls.map { Self.shellEscaped($0.path) + " " }.joined())
        return true
    }

    /// Backslash before every character the shell could read as syntax (spaces, quotes, $, ...).
    static func shellEscaped(_ path: String) -> String {
        // A backslash can't carry a newline or other control character; $'...' (zsh, bash) can, as \xNN.
        if path.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            return "$'" + path.unicodeScalars.map { c in
                c.value < 0x20 || c.value == 0x7F ? String(format: "\\x%02x", c.value)
                    : c == "'" || c == "\\" ? "\\\(c)" : String(c)
            }.joined() + "'"
        }
        return String(path.flatMap { $0.isLetter || $0.isNumber || "/._-+,:@%".contains($0) ? [$0] : ["\\", $0] })
    }

    // MARK: Terminal.app shortcuts the view doesn't already handle

    @objc func clearScrollback(_ sender: Any?) {
        clearScrollback()
        // Ctrl-L makes the shell redraw at the top; only the shell itself may get it, never a program's stdin.
        if tcgetpgrp(process.childfd) == process.shellPid { send(txt: "\u{0C}") }
    }

    @objc func biggerFont(_ sender: Any?) { setFontSize(Settings.load().fontSize + 1) }
    @objc func smallerFont(_ sender: Any?) { setFontSize(Settings.load().fontSize - 1) }
    @objc func defaultFontSize(_ sender: Any?) { setFontSize(Settings.defaultFontSize) }

    /// Global like Terminal.app's profile font: every window picks it up from UserDefaults.
    private func setFontSize(_ size: Double) {
        UserDefaults.standard.set(min(max(size, 8), 48), forKey: Settings.Key.fontSize)
    }
}
