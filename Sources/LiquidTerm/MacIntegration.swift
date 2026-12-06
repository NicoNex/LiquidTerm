import AppKit
import Carbon.HIToolbox
import UserNotifications

/// UserDefaults keys for the macOS integration (to move into Settings.Key).
enum IntegrationKey {
    static let secureKeyboardEntry = "secureKeyboardEntry", globalHotKey = "globalHotKey"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [secureKeyboardEntry: false, globalHotKey: true])
    }
}

// MARK: Open folders

extension TerminalWindowController {
    /// A folder opens as is; a file opens in the folder that holds it.
    static func open(url: URL) {
        var isDir: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        open(cwd: isDir.boolValue ? url.path : url.deletingLastPathComponent().path)
    }
}

/// Finder › Services › New LiquidTerm Window Here (NSServices in Info.plist, NSMessage openFolder).
final class ServiceProvider: NSObject {
    @objc func openFolder(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = pboard.readObjects(forClasses: [NSURL.self],
                                      options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { error.pointee = "No folder to open."; return }
        NSApp.activate()
        urls.forEach(TerminalWindowController.open(url:))
    }
}

// MARK: Secure Keyboard Entry

/// Like Terminal.app: blocks other processes from reading keystrokes, only while we are frontmost.
/// The Carbon calls are reference counted, so `enabled` keeps them balanced.
enum SecureKeyboardEntry {
    private static var enabled = false

    static var isOn: Bool {
        get { UserDefaults.standard.bool(forKey: IntegrationKey.secureKeyboardEntry) }
        set { UserDefaults.standard.set(newValue, forKey: IntegrationKey.secureKeyboardEntry); update(active: NSApp.isActive) }
    }

    static func start() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in update(active: true) }
        nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in update(active: false) }
        nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in update(active: false) }
        update(active: NSApp.isActive)
    }

    private static func update(active: Bool) {
        let want = active && isOn
        guard want != enabled else { return }
        enabled = want
        _ = want ? EnableSecureEventInput() : DisableSecureEventInput()
    }
}

// MARK: Global hotkey

/// A system-wide hotkey through Carbon (still the only public API that needs no Accessibility permission).
final class GlobalHotKey {
    private static var nextID: UInt32 = 1
    private let id: UInt32, keyCode: Int, modifiers: Int, action: () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(keyCode: Int = kVK_ANSI_Grave, modifiers: Int = controlKey, action: @escaping () -> Void) {
        (id, self.keyCode, self.modifiers, self.action) = (Self.nextID, keyCode, modifiers, action)
        Self.nextID += 1
    }

    deinit { isEnabled = false }

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? register() : unregister()
        }
    }

    private func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            let me = Unmanaged<GlobalHotKey>.fromOpaque(data!).takeUnretainedValue()
            guard pressed.id == me.id else { return OSStatus(eventNotHandledErr) }  // another instance's key
            me.action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: OSType(0x4C54524D), id: id),  // 'LTRM'
                            GetApplicationEventTarget(), 0, &hotKey)
    }

    private func unregister() {
        hotKey.map { _ = UnregisterEventHotKey($0) }
        handler.map { _ = RemoveEventHandler($0) }
        (hotKey, handler) = (nil, nil)
    }
}

// MARK: Notifications

/// Posts a user notification. Authorization is asked on first use (the system prompts only once).
enum Notifier {
    private static let delegate = Delegate()

    static func post(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.delegate = delegate
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private final class Delegate: NSObject, UNUserNotificationCenterDelegate {
        // Show banners even while LiquidTerm is frontmost (the default hides them).
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                    withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
            done([.banner, .list, .sound])
        }

        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                    withCompletionHandler done: @escaping () -> Void) {
            DispatchQueue.main.async { NSApp.activate() }
            done()
        }
    }
}

// MARK: Quick terminal

extension TerminalWindowController {
    // TEMP: replaced by the quick terminal
    static func toggleQuickTerminal() {
        if NSApp.isActive { NSApp.hide(nil); return }
        NSApp.unhide(nil)
        NSApp.activate()
        if let window = all.last?.window { window.makeKeyAndOrderFront(nil) } else { open() }
    }
}
