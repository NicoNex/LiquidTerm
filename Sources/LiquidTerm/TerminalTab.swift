import AppKit
import SwiftTerm

/// One tab: a shell running in a Metal-rendered terminal view.
final class TerminalTab: NSObject, LocalProcessTerminalViewDelegate {
    let id = UUID()
    let terminal = ThemedTerminalView(frame: .zero)
    private(set) var cwd: String
    private var oscTitle = ""
    private var cwdCheckPending = false
    var onChange: (() -> Void)?
    var onExit: (() -> Void)?

    /// The shell's title (OSC 0/2) if it set one, otherwise the folder name, as Terminal.app shows.
    var title: String {
        oscTitle.isEmpty ? (cwd == NSHomeDirectory() ? "~" : (cwd as NSString).lastPathComponent) : oscTitle
    }

    init(cwd: String?) {
        self.cwd = cwd ?? NSHomeDirectory()
        super.init()
        terminal.processDelegate = self
        try? terminal.setUseMetal(true)  // falls back to CoreGraphics if Metal is unavailable
        // The account's login shell, as Terminal.app uses; $SHELL is unreliable when launched from Finder.
        let shell = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"
        var env = Terminal.getEnvironmentVariables(termName: "xterm-256color", trueColor: true)
        env.append("TERM_PROGRAM=LiquidTerm")
        // A leading "-" in argv[0] makes the shell a login shell, as Terminal.app does.
        terminal.startProcess(executable: shell, environment: env,
                              execName: "-" + (shell as NSString).lastPathComponent, currentDirectory: self.cwd)
        // Most shells never send OSC 7, so after output settles read the folder from the process itself.
        terminal.setProcessOutputHandler { [weak self] in
            DispatchQueue.main.async { self?.scheduleCwdCheck() }
        }
    }

    private func scheduleCwdCheck() {
        guard !cwdCheckPending else { return }
        cwdCheckPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            cwdCheckPending = false
            // The foreground job (e.g. a nested shell or vim), else the login shell.
            let pgid = tcgetpgrp(terminal.process.childfd)
            let pid = pgid > 0 ? pgid : terminal.process.shellPid
            if let path = Self.workingDirectory(of: pid), path != cwd {
                cwd = path
                onChange?()
            }
        }
    }

    static func workingDirectory(of pid: pid_t) -> String? {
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
