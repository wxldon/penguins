import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let overlay = OverlayController()
    private let idle = IdleMonitor()
    private var statusItem: NSStatusItem!

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        setUpStatusItem()
        observeSystemEvents()

        idle.onIdle = { [weak self] in self?.releasePenguins() }
        idle.onActivity = { [weak self] in self?.recallPenguins() }
        idle.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlay.hide()
        idle.stop()
    }

    // MARK: - Showing and hiding

    private func releasePenguins() {
        guard Prefs.enabled else { return }
        overlay.show()
        idle.setOverlayActive(true)
    }

    private func recallPenguins() {
        overlay.hide()
        idle.setOverlayActive(false)
    }

    // MARK: - Status item

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let tux = SpriteFactory.render(.walker, direction: 1, frame: 0)
        statusItem.button?.image = NSImage(cgImage: tux, size: NSSize(width: 18, height: 18))
        statusItem.button?.toolTip = "Penguins"

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggle = item(Prefs.enabled ? "Penguins are on" : "Penguins are off",
                          #selector(toggleEnabled))
        toggle.state = Prefs.enabled ? .on : .off
        menu.addItem(toggle)

        menu.addItem(.separator())
        menu.addItem(item("Release the penguins now", #selector(releaseNow)))
        menu.addItem(.separator())

        menu.addItem(submenu("Appear after", items: [
            ("1 minute", 60.0), ("2 minutes", 120.0), ("5 minutes", 300.0),
            ("10 minutes", 600.0), ("15 minutes", 900.0), ("30 minutes", 1800.0),
        ], current: Prefs.idleSeconds, action: #selector(setIdleSeconds(_:))))

        menu.addItem(submenu("Colony size", items: [
            ("4 (MobaXterm)", 4), ("8 (XPenguins classic)", 8),
            ("12", 12), ("20", 20), ("40", 40), ("100", 100),
        ], current: Prefs.colonySize, action: #selector(setColonySize(_:))))

        menu.addItem(submenu("Penguin size", items: [
            ("Small", 1.1), ("Medium", 1.6), ("Large", 2.2), ("Huge", 3.0),
        ], current: Prefs.penguinScale, action: #selector(setPenguinScale(_:))))

        // Warn when macOS's own screen saver or display sleep will blank over the penguins.
        if let conflict = screenSaverConflict() {
            menu.addItem(.separator())
            let warning = NSMenuItem(title: conflict, action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)
            menu.addItem(item("Open Screen Saver settings…", #selector(openScreenSaverSettings)))
        }

        menu.addItem(.separator())
        let login = item("Launch at login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(item("Quit Penguins", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    private func submenu<T: Equatable>(_ title: String,
                                       items: [(String, T)],
                                       current: T,
                                       action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (label, value) in items {
            let i = NSMenuItem(title: label, action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = value
            i.state = value == current ? .on : .off
            sub.addItem(i)
        }
        parent.submenu = sub
        return parent
    }

    // MARK: - Menu actions

    @objc private func toggleEnabled() {
        Prefs.enabled.toggle()
        if !Prefs.enabled { recallPenguins() }
    }

    @objc private func releaseNow() {
        overlay.show()
        idle.setOverlayActive(true)
    }

    @objc private func setIdleSeconds(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Double else { return }
        Prefs.idleSeconds = v
    }

    @objc private func setColonySize(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Int else { return }
        Prefs.colonySize = v
        overlay.settingsChanged()
    }

    @objc private func setPenguinScale(_ sender: NSMenuItem) {
        guard let v = sender.representedObject as? Double else { return }
        Prefs.penguinScale = v
        overlay.settingsChanged()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change the login item"
            alert.informativeText = """
                \(error.localizedDescription)

                This usually means Penguins.app isn't in a stable location. \
                Move it to /Applications and try again.
                """
            alert.runModal()
        }
    }

    @objc private func openScreenSaverSettings() {
        // Tahoe folded the screen saver pane into Wallpaper settings.
        let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!
        NSWorkspace.shared.open(url)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Conflicts with the system screen saver

    /// macOS blanking the display would cover the penguins entirely, so surface it.
    private func screenSaverConflict() -> String? {
        let value = CFPreferencesCopyValue("idleTime" as CFString,
                                           "com.apple.screensaver" as CFString,
                                           kCFPreferencesCurrentUser,
                                           kCFPreferencesCurrentHost) as? Int
        guard let seconds = value, seconds > 0 else { return nil }
        guard Double(seconds) < Prefs.idleSeconds + 300 else { return nil }
        let minutes = max(1, seconds / 60)
        return "⚠︎ macOS screen saver starts after \(minutes) min and will cover them"
    }

    // MARK: - Sleep and lock

    private func observeSystemEvents() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,
                     NSWorkspace.screensDidSleepNotification] {
            ws.addObserver(self, selector: #selector(suspend), name: name, object: nil)
        }
        for name in [NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification] {
            ws.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(suspend),
                        name: .init("com.apple.screenIsLocked"), object: nil)
        dnc.addObserver(self, selector: #selector(resume),
                        name: .init("com.apple.screenIsUnlocked"), object: nil)

        // Scriptable triggers, handy for testing and for wiring up a hotkey later:
        //   /usr/bin/osascript -e 'do shell script "..."' or any tool that can post
        //   a distributed notification named below.
        dnc.addObserver(self, selector: #selector(releaseNow),
                        name: .init("com.weldonyang.Penguins.release"), object: nil)
        dnc.addObserver(self, selector: #selector(recallNow),
                        name: .init("com.weldonyang.Penguins.recall"), object: nil)
    }

    @objc private func recallNow() {
        recallPenguins()
    }

    /// Nothing to animate into a dark or locked screen; stop burning cycles.
    @objc private func suspend() {
        overlay.hide()
        idle.setOverlayActive(false)
        idle.setPaused(true)
    }

    @objc private func resume() {
        idle.setPaused(false)
    }
}
