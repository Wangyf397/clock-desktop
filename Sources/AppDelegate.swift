import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var statusItem: NSStatusItem!
    private var clockWindow: ClockWindow?
    private var clockView: FlipClockView?
    private var idleTimer: Timer?
    private var activityToken: NSObjectProtocol?

    // MARK: - 启动

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildStatusItem()
        startIdleMonitor()
        if Settings.shared.alwaysOn {
            DispatchQueue.main.async { [weak self] in
                self?.showClock()
            }
        }
    }

    /// 已在运行时，双击 App 图标（或点 Dock 图标）会走到这里：重新显示时钟。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSLog("[ClockSaver] reopen (visible windows: %@)", flag ? "yes" : "no")
        showClock()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        guard let window = clockWindow, window.isVisible else { return }
        if let screen = targetScreen() {
            window.setFrame(screen.frame, display: true)
        } else {
            hideClock(userInitiated: false)
        }
    }

    // MARK: - 菜单栏

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: 24)
        if let button = statusItem.button {
            let icon = Self.makeStatusIcon()
            button.image = icon
            button.imagePosition = .imageOnly
            button.toolTip = "副屏时钟"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        guard let menu = statusItem.menu else { return }
        menu.removeAllItems()

        let title = NSMenuItem(title: "副屏时钟", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        let visible = clockWindow?.isVisible == true
        let toggle = NSMenuItem(title: visible ? "隐藏时钟" : "显示时钟",
                                action: #selector(toggleClock),
                                keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let alwaysOn = NSMenuItem(title: "启动时自动显示",
                                  action: #selector(toggleAlwaysOn),
                                  keyEquivalent: "")
        alwaysOn.target = self
        alwaysOn.state = Settings.shared.alwaysOn ? .on : .off
        menu.addItem(alwaysOn)

        let idleItem = NSMenuItem(title: "空闲触发", action: nil, keyEquivalent: "")
        let idleMenu = NSMenu()
        let idleOptions: [(String, Int)] = [
            ("关闭", 0), ("1 分钟", 1), ("3 分钟", 3), ("5 分钟", 5),
            ("10 分钟", 10), ("15 分钟", 15), ("30 分钟", 30)
        ]
        for (title, minutes) in idleOptions {
            let item = NSMenuItem(title: title,
                                  action: #selector(selectIdle(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.tag = minutes
            item.state = Settings.shared.idleMinutes == minutes ? .on : .off
            idleMenu.addItem(item)
        }
        idleItem.submenu = idleMenu
        menu.addItem(idleItem)

        let screenItem = NSMenuItem(title: "显示屏幕", action: nil, keyEquivalent: "")
        let screenMenu = NSMenu()
        let autoItem = NSMenuItem(title: "自动选择副屏",
                                  action: #selector(selectScreen(_:)),
                                  keyEquivalent: "")
        autoItem.target = self
        autoItem.tag = -1
        autoItem.state = Settings.shared.screenID == nil ? .on : .off
        screenMenu.addItem(autoItem)
        screenMenu.addItem(.separator())
        for (index, screen) in NSScreen.screens.enumerated() {
            var name = screen.localizedName
            if index == 0 { name += "（主屏）" }
            let item = NSMenuItem(title: name,
                                  action: #selector(selectScreen(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = Settings.shared.screenID == screenID(screen) ? .on : .off
            screenMenu.addItem(item)
        }
        screenItem.submenu = screenMenu
        menu.addItem(screenItem)

        menu.addItem(.separator())

        let seconds = NSMenuItem(title: "显示秒",
                                 action: #selector(toggleShowSeconds),
                                 keyEquivalent: "")
        seconds.target = self
        seconds.state = Settings.shared.showSeconds ? .on : .off
        menu.addItem(seconds)

        let hour = NSMenuItem(title: "12 小时制",
                              action: #selector(toggleUse24Hour),
                              keyEquivalent: "")
        hour.target = self
        hour.state = Settings.shared.use24Hour ? .off : .on
        menu.addItem(hour)

        let fontItem = NSMenuItem(title: "字体", action: nil, keyEquivalent: "")
        let fontMenu = NSMenu()
        for style in ClockFontStyle.allCases {
            let item = NSMenuItem(title: style.displayName,
                                  action: #selector(selectFontStyle(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = Settings.shared.fontStyle == style.rawValue ? .on : .off
            fontMenu.addItem(item)
        }
        fontItem.submenu = fontMenu
        menu.addItem(fontItem)

        let themeItem = NSMenuItem(title: "主题", action: nil, keyEquivalent: "")
        let themeMenu = NSMenu()
        for theme in ClockTheme.allCases {
            let item = NSMenuItem(title: theme.displayName,
                                  action: #selector(selectTheme(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = theme.rawValue
            item.state = Settings.shared.theme == theme.rawValue ? .on : .off
            themeMenu.addItem(item)
        }
        themeItem.submenu = themeMenu
        menu.addItem(themeItem)

        menu.addItem(.separator())

        let drift = NSMenuItem(title: "防烧屏漂移",
                               action: #selector(toggleDrift),
                               keyEquivalent: "")
        drift.target = self
        drift.state = Settings.shared.drift ? .on : .off
        menu.addItem(drift)

        let sleep = NSMenuItem(title: "显示时防止屏幕休眠",
                               action: #selector(togglePreventSleep),
                               keyEquivalent: "")
        sleep.target = self
        sleep.state = Settings.shared.preventSleep ? .on : .off
        menu.addItem(sleep)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出",
                              action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
    }

    // MARK: - 动作

    @objc private func toggleClock() {
        if clockWindow?.isVisible == true {
            hideClock(userInitiated: true)
        } else {
            showClock()
        }
    }

    @objc private func toggleAlwaysOn() {
        Settings.shared.alwaysOn.toggle()
        if Settings.shared.alwaysOn {
            showClock()
        }
    }

    @objc private func selectIdle(_ sender: NSMenuItem) {
        Settings.shared.idleMinutes = sender.tag
        if sender.tag == 0 {
            if clockWindow?.isVisible == true, Settings.shared.alwaysOn == false {
                hideClock(userInitiated: false)
            }
        } else if clockWindow?.isVisible != true {
            let idle = secondsSinceLastInput()
            if idle >= Double(sender.tag) * 60 { showClock() }
        }
    }

    @objc private func selectScreen(_ sender: NSMenuItem) {
        if sender.tag < 0 {
            Settings.shared.screenID = nil
        } else {
            guard NSScreen.screens.indices.contains(sender.tag) else { return }
            Settings.shared.screenID = screenID(NSScreen.screens[sender.tag])
        }
        if clockWindow?.isVisible == true, let screen = targetScreen() {
            clockWindow?.setFrame(screen.frame, display: true)
        }
    }

    @objc private func toggleShowSeconds() {
        Settings.shared.showSeconds.toggle()
        clockView?.setShowSeconds(Settings.shared.showSeconds)
    }

    @objc private func toggleUse24Hour() {
        Settings.shared.use24Hour.toggle()
        clockView?.setUse24Hour(Settings.shared.use24Hour)
    }

    @objc private func selectFontStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = ClockFontStyle(rawValue: raw) else { return }
        Settings.shared.fontStyle = raw
        let theme = ClockTheme(rawValue: Settings.shared.theme) ?? .classic
        clockView?.applyAppearance(fontStyle: style, theme: theme)
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = ClockTheme(rawValue: raw) else { return }
        Settings.shared.theme = raw
        let style = ClockFontStyle(rawValue: Settings.shared.fontStyle) ?? .system
        clockView?.applyAppearance(fontStyle: style, theme: theme)
    }

    @objc private func toggleDrift() {
        Settings.shared.drift.toggle()
        clockView?.refreshSettings()
    }

    @objc private func togglePreventSleep() {
        Settings.shared.preventSleep.toggle()
        updateActivity()
    }

    // MARK: - 显示 / 隐藏

    private func showClock() {
        guard let screen = targetScreen() else { return }
        NSLog("[ClockSaver] show on %@", screen.localizedName)
        if clockWindow == nil {
            makeClockWindow(on: screen)
        }
        guard let window = clockWindow else { return }
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        updateActivity()
        if Settings.shared.hideCursor {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    private func makeClockWindow(on screen: NSScreen) {
        let window = ClockWindow(contentRect: screen.frame,
                                 styleMask: [.borderless],
                                 backing: .buffered,
                                 defer: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.isMovable = false
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.onDismiss = { [weak self] in
            self?.hideClock(userInitiated: true)
        }

        let view = FlipClockView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.autoresizingMask = [.width, .height]
        view.onDismiss = { [weak self] in
            self?.hideClock(userInitiated: true)
        }
        window.contentView = view
        clockWindow = window
        clockView = view
    }

    private func hideClock(userInitiated: Bool) {
        guard let window = clockWindow, window.isVisible else { return }
        window.orderOut(nil)
        updateActivity()
    }

    // MARK: - 空闲检测

    private func startIdleMonitor() {
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkIdle()
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    private func checkIdle() {
        let visible = clockWindow?.isVisible == true

        if Settings.shared.hideCursor, visible {
            let mouseIdle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved)
            if mouseIdle > 3 {
                NSCursor.setHiddenUntilMouseMoves(true)
            }
        }

        let minutes = Settings.shared.idleMinutes
        guard minutes > 0 else { return }
        let idle = secondsSinceLastInput()
        if idle >= Double(minutes) * 60 {
            if !visible { showClock() }
        } else if visible {
            hideClock(userInitiated: false)
        }
    }

    private func secondsSinceLastInput() -> CFTimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .null)
    }

    private static func makeStatusIcon() -> NSImage {
        if let path = Bundle.main.path(forResource: "AppIcon", ofType: "icns"),
           let icon = NSImage(contentsOfFile: path) {
            icon.size = NSSize(width: 18, height: 18)
            return icon
        }
        let fallback = NSImage(systemSymbolName: "clock", accessibilityDescription: "副屏时钟") ?? NSImage(size: NSSize(width: 18, height: 18))
        fallback.isTemplate = true
        return fallback
    }

    // MARK: - 屏幕

    private func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        if let identifier = Settings.shared.screenID,
           let match = screens.first(where: { screenID($0) == identifier }) {
            return match
        }
        if screens.count > 1 {
            return screens[1]
        }
        return screens.first
    }

    private func screenID(_ screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return number.stringValue
        }
        return "\(screen.localizedName)-\(Int(screen.frame.width))x\(Int(screen.frame.height))"
    }

    // MARK: - 防休眠

    private func updateActivity() {
        let shouldPrevent = clockWindow?.isVisible == true && Settings.shared.preventSleep
        if shouldPrevent {
            if activityToken == nil {
                activityToken = ProcessInfo.processInfo.beginActivity(
                    options: [.idleDisplaySleepDisabled, .userInitiated],
                    reason: "显示副屏时钟"
                )
            }
        } else if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
    }
}
