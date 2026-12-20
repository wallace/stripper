import AppKit
import ServiceManagement
import SwiftUI
import StripperCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum Keys {
        static let enabled = "enabled"
        static let notifications = "notificationsEnabled"
        static let welcomeShown = "welcomeShown"
    }

    private let defaults = UserDefaults.standard
    private let monitor = ClipboardMonitor()
    private let notifier = Notifier()
    private var statusItem: NSStatusItem!
    private var cleanedCount = 0
    private var lastResult: CleanResult?
    private var icon: NSImage?
    private var flashIcon: NSImage?
    private var flashEnd: DispatchWorkItem?
    private let welcomeModel = WelcomeModel()
    private var welcomeWindow: NSWindow?

    private static let privacyURL = URL(string: "https://silkyapps.com/link-stripper/privacy/")!
    private static let supportURL = URL(string: "https://silkyapps.com/link-stripper/support/")!
    #if DIRECT_DISTRIBUTION
    // Direct (Homebrew) builds only: App Store builds must take tips through
    // In-App Purchase (App Review Guideline 3.1.1), so they never show this link.
    private static let tipURL = URL(string: "https://ko-fi.com/silkyapps")!
    #endif

    private let enabledItem = NSMenuItem(title: "Clean Copied Links", action: #selector(toggleEnabled), keyEquivalent: "")
    private let notifyItem = NSMenuItem(title: "Show Notifications", action: #selector(toggleNotifications), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let statsItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let lastItem = NSMenuItem(title: "", action: #selector(copyOriginal), keyEquivalent: "")
    private let accessItem = NSMenuItem(title: "", action: #selector(explainClipboardAccess), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [Keys.enabled: true, Keys.notifications: false])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Banana glyph from the app bundle; falls back to an SF Symbol under `swift run`.
        icon = NSImage(named: "MenuBarIcon")
            ?? NSImage(systemSymbolName: "link.badge.plus", accessibilityDescription: nil)
        icon?.isTemplate = true
        icon?.accessibilityDescription = "Link Stripper"
        flashIcon = NSImage(named: "MenuBarIconColor")
        flashIcon?.accessibilityDescription = "Link Stripper: link cleaned"
        statusItem.button?.image = icon
        buildMenu()

        monitor.isEnabled = defaults.bool(forKey: Keys.enabled)
        monitor.onClean = { [weak self] result in self?.handle(result) }
        monitor.start()
        refreshMenu()

        if !defaults.bool(forKey: Keys.welcomeShown) {
            showWelcome()
        }
    }

    private func buildMenu() {
        let menu = NSMenu()
        statsItem.isEnabled = false
        lastItem.isHidden = true
        accessItem.isHidden = true
        for item in [enabledItem, notifyItem, loginItem, lastItem, accessItem] { item.target = self }
        menu.addItem(statsItem)
        menu.addItem(lastItem)
        menu.addItem(accessItem)
        menu.addItem(.separator())
        menu.addItem(enabledItem)
        menu.addItem(notifyItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        var items: [(String, Selector)] = [
            ("About Link Stripper", #selector(showAbout)),
            ("Privacy Policy", #selector(openPrivacyPolicy)),
            ("Get Support…", #selector(openSupport)),
            ("Report a Missed Tracker…", #selector(reportMissedTracker)),
        ]
        #if DIRECT_DISTRIBUTION
        items.append(("Leave a Tip…", #selector(openTipPage)))
        #endif
        for (title, action) in items {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Link Stripper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.delegate = self
        statusItem.menu = menu
    }

    private func refreshMenu() {
        enabledItem.state = monitor.isEnabled ? .on : .off
        notifyItem.state = defaults.bool(forKey: Keys.notifications) ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        statsItem.title = "Links cleaned this session: \(cleanedCount)"
        statusItem.button?.appearsDisabled = !monitor.isEnabled
        if #available(macOS 15.4, *) {
            // macOS asks before apps read what other apps copied. Surface it when
            // we're not on "Allow", since cleaning depends on it.
            switch NSPasteboard.general.accessBehavior {
            case .alwaysDeny:
                accessItem.title = "⚠︎ Clipboard Access Blocked…"
                accessItem.isHidden = false
            case .ask:
                accessItem.title = "Stop Clipboard Prompts…"
                accessItem.isHidden = false
            default:
                accessItem.isHidden = true
            }
        }
        welcomeModel.launchAtLogin = loginItem.state == .on
        welcomeModel.notifications = notifyItem.state == .on
        welcomeModel.clipboardNeedsAttention = clipboardNeedsAttention
        if let lastResult {
            lastItem.isHidden = false
            lastItem.title = "Copy Last Original Link"
            lastItem.toolTip = lastResult.original
        }
    }

    private func handle(_ result: CleanResult) {
        cleanedCount += 1
        lastResult = result
        refreshMenu()
        flashMenuBarIcon()
        if defaults.bool(forKey: Keys.notifications) {
            notifier.notify(result)
        }
    }

    /// Shows the full-colour banana for a moment as feedback that a link was cleaned.
    private func flashMenuBarIcon() {
        guard let flashIcon, let button = statusItem.button else { return }
        flashEnd?.cancel()
        button.image = flashIcon
        let end = DispatchWorkItem { [weak self] in self?.statusItem.button?.image = self?.icon }
        flashEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: end)
    }

    @objc private func toggleEnabled() {
        monitor.isEnabled.toggle()
        defaults.set(monitor.isEnabled, forKey: Keys.enabled)
        refreshMenu()
    }

    @objc private func toggleNotifications() {
        setNotifications(!defaults.bool(forKey: Keys.notifications))
    }

    private func setNotifications(_ on: Bool) {
        guard on else {
            defaults.set(false, forKey: Keys.notifications)
            refreshMenu()
            return
        }
        notifier.requestAuthorization { [weak self] granted in
            guard let self else { return }
            self.defaults.set(granted, forKey: Keys.notifications)
            if !granted { self.showNotificationsDeniedAlert() }
            self.refreshMenu()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        setLaunchAtLogin(SMAppService.mainApp.status != .enabled)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        refreshMenu()
    }

    /// Escape hatch for when the tracking-free link doesn't work: put the
    /// original back without it being cleaned again.
    @objc private func copyOriginal() {
        guard let lastResult else { return }
        let wasEnabled = monitor.isEnabled
        monitor.isEnabled = false
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lastResult.original, forType: .string)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.monitor.isEnabled = wasEnabled
        }
    }

    @objc private func explainClipboardAccess() {
        let alert = NSAlert()
        alert.messageText = "Let Link Stripper read copied links"
        alert.informativeText = """
            macOS asks before an app reads what you copy in other apps. To clean links \
            without being asked each time, set Link Stripper to Allow in System Settings › \
            Privacy & Security › Paste from Other Apps.

            Link Stripper only reads the clipboard when it holds a web link, and nothing \
            ever leaves your Mac.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            openClipboardSettings()
        }
    }

    private func openClipboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard") {
            NSWorkspace.shared.open(url)
        }
    }

    /// On macOS 15.4 and later, true unless the user has set Link Stripper to
    /// always allow reading copied content from other apps.
    private var clipboardNeedsAttention: Bool {
        if #available(macOS 15.4, *) {
            return NSPasteboard.general.accessBehavior != .alwaysAllow
        }
        return false
    }

    private func showWelcome() {
        if welcomeWindow == nil {
            let view = WelcomeView(
                model: welcomeModel,
                menuBarIcon: icon,
                setLaunchAtLogin: { [weak self] in self?.setLaunchAtLogin($0) },
                setNotifications: { [weak self] in self?.setNotifications($0) },
                openClipboardSettings: { [weak self] in self?.openClipboardSettings() },
                done: { [weak self] in self?.welcomeWindow?.close() }
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Welcome to Link Stripper"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            welcomeWindow = window
        }
        defaults.set(true, forKey: Keys.welcomeShown)
        refreshMenu()
        NSApp.activate()
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showAbout() {
        let credits = NSMutableAttributedString(
            string: "Removes tracking parameters from links you copy.\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)])
        var links = [("Privacy Policy", Self.privacyURL), ("Support", Self.supportURL)]
        #if DIRECT_DISTRIBUTION
        links.append(("Leave a Tip", Self.tipURL))
        #endif
        for (index, (title, url)) in links.enumerated() {
            if index > 0 {
                credits.append(NSAttributedString(string: "  ·  "))
            }
            credits.append(NSAttributedString(string: title, attributes: [
                .link: url, .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            ]))
        }
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        credits.addAttribute(.paragraphStyle, value: centered, range: NSRange(location: 0, length: credits.length))
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    @objc private func openPrivacyPolicy() { NSWorkspace.shared.open(Self.privacyURL) }

    @objc private func openSupport() { NSWorkspace.shared.open(Self.supportURL) }

    /// Offers a pre-filled GitHub issue or email for a link that still has tracking
    /// in it. Uses the link on the clipboard, if there is one. Nothing is sent from
    /// here: the browser or mail app opens and the user decides whether to send.
    @objc private func reportMissedTracker() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let report = MissedTrackerReport(
            clipboardText: NSPasteboard.general.string(forType: .string), appVersion: version)

        let alert = NSAlert()
        alert.messageText = "Report a missed tracker"
        if let link = report.link {
            alert.informativeText = """
                This opens a report with the link on your clipboard:

                \(link)

                Remove anything personal from it, such as names, email addresses or \
                account numbers, before you send it. GitHub reports are public.
                """
        } else {
            alert.informativeText = """
                Copy the link that still has tracking in it, then choose this again to \
                fill it in automatically. Or open a report now and paste the link yourself.

                Remove anything personal from the link before you send it. GitHub reports \
                are public.
                """
        }
        alert.addButton(withTitle: "Report on GitHub")
        alert.addButton(withTitle: "Email Silky Apps")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn: NSWorkspace.shared.open(report.githubURL)
        case .alertSecondButtonReturn: NSWorkspace.shared.open(report.emailURL)
        default: break
        }
    }

    #if DIRECT_DISTRIBUTION
    @objc private func openTipPage() { NSWorkspace.shared.open(Self.tipURL) }
    #endif

    private func showNotificationsDeniedAlert() {
        let alert = NSAlert()
        alert.messageText = "Notifications are turned off for Link Stripper"
        alert.informativeText = "Turn them on in System Settings › Notifications › Link Stripper."
        alert.runModal()
    }
}

extension AppDelegate: NSMenuDelegate {
    // Clipboard access can change in System Settings while we run.
    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
