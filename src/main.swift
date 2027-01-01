// Glow: the wake and charger effects from Veylit, and nothing else.
import AppKit
import IOKit.ps
import Metal
import ServiceManagement
import SwiftUI

// MARK: - What LivingLight expects from its host

enum P {
    static let defaults = UserDefaults.standard
    static func bool(_ k: String, _ d: Bool) -> Bool { defaults.object(forKey: k) == nil ? d : defaults.bool(forKey: k) }
}

enum Motion {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

enum LockCards {
    static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
    /// Someone else is using the Mac, and this account waits behind theirs.
    static var isAway: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?[kCGSessionOnConsoleKey] as? Bool == false }
}

@MainActor final class IslandModel {
    static let shared = IslandModel()
    let cornerRadius: CGFloat = 10
}

@MainActor final class SystemModel {
    static let shared = SystemModel()
    var plugged = false
}

/// Stands in for Veylit's island: the light runs into the notch, or the top middle without one.
@MainActor final class IslandController {
    static let shared: IslandController? = IslandController()
    /// The Mac's own screen, or else the one with the menu bar. None while a closed Mac has nothing connected.
    var lightScreen: NSScreen? {
        let all = Screens.connected
        return all.first { $0.safeAreaInsets.top > 0 } ?? all.first { CGDisplayIsBuiltin(Self.displayID($0)) != 0 } ?? all.first
    }
    static func hasNotch(_ screen: NSScreen) -> Bool { screen.safeAreaInsets.top > 0 }
    func pill(on s: NSScreen) -> CGRect {
        Screens.pill(in: s.frame, top: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea?.width, right: s.auxiliaryTopRightArea?.width)
    }
    /// Nobody would see it, or something fills the screen.
    var hiddenForLight: Bool { LockCards.isLocked || LockCards.isAway || displayAsleep || (P.quietFullScreen && fullscreenForLight) }
    /// For whatever plays by itself and means nothing later; see Busy for the rest.
    var quietForLight: Bool { hiddenForLight || Busy.shared.answer(.passing) != .play }
    var fullscreenForLight: Bool { lightScreen.map(FullScreen.isActive) ?? false }
    /// True too when there is no screen at all.
    var displayAsleep: Bool { lightScreen.map { CGDisplayIsAsleep(Self.displayID($0)) != 0 } ?? true }
    static func displayID(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

// MARK: - App

func onACPower() -> Bool? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return nil }
    return (type as String) == kIOPSACPowerValue
}

@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var item: NSStatusItem!
    var observers: [NSObjectProtocol] = []
    var alert: NSObjectProtocol?
    private var told = false
    private var ready = false, waiting: [URL] = [], asked = Date.distantPast

    func applicationDidFinishLaunching(_ note: Notification) {
        // Without this macOS naps an idle menu bar app, and it hears about a cable late.
        alert = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for devices")
        SystemModel.shared.plugged = onACPower() ?? false
        if SystemModel.shared.plugged { LivingLight.noteChargerSide() }        // once it is out, the port can't be asked
        LivingLight.shared.prepare()
        Plugins.shared.load()
        Headphones.shared.watch({ LivingLight.shared.connected() }, named: { Rules.shared.happened(.device, "bt:" + $0, ends: $1) }, jack: { LivingLight.shared.cable(.audio, out: $0, side: USB.jackSide) })
        USB.shared.watch { kind, out, side, model in
            // A rule for this very device goes before what every device gets.
            if !Rules.shared.happened(.device, model, ends: out, side: side) { LivingLight.shared.cable(kind, out: out, side: side) }
        }
        Senses.shared.listen()
        Timekeeper.shared.resume()
        LivingLight.shared.cableSide = USB.networkSide()       // a cable may already be in at launch
        Displays.shared.watch()
        Battery.shared.changed { _ in false }                  // notes where the battery stands
        Gadgets.shared.check()
        Wired.shared.watch { if !Rules.shared.deviceJustPlayed { LivingLight.shared.cable(.network, out: $0) } }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = menuBarIcon()
        item.button?.appearsDisabled = !P.livingLight
        observers.append(NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                Pause.shared.check(); Answers.shared.check(); Gadgets.shared.check(); self.item.button?.appearsDisabled = !P.livingLight
                if Senses.shared.forCalls != P.quietCalls { Senses.shared.listen() }
                if Breaks.shared.isStale { Breaks.shared.listen() }
            }
        })
        Pause.shared.check()
        NSApp.mainMenu = keys()
        let menu = NSMenu(); menu.delegate = self; item.menu = menu

        let ws = NSWorkspace.shared.notificationCenter, dnc = DistributedNotificationCenter.default()
        func add(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor () -> Void) {
            observers.append(c.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { f() } })
        }
        add(ws, NSWorkspace.screensDidSleepNotification) { LivingLight.shared.cover() }
        add(ws, NSWorkspace.screensDidWakeNotification) {
            LivingLight.lock.screenLit()
            if !LockCards.isLocked { LivingLight.shared.uncover() }
            LivingLight.shared.watchCover()
        }
        // Should macOS skip a notification, one of these still gets the cover off.
        for n in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] { add(ws, n) { LivingLight.shared.watchCover() } }
        add(dnc, Notification.Name("com.apple.screenIsLocked")) { Answers.shared.stop(); LivingLight.shared.cover(); LivingLight.shared.watchCover() }
        add(dnc, Notification.Name("com.apple.screenIsUnlocked")) {
            LivingLight.lock.finish()
            // A watch or a finger can unlock it before the screen is lit; then waking lifts the cover.
            if IslandController.shared?.displayAsleep == false { LivingLight.shared.uncover() }
        }
        add(ws, NSWorkspace.didWakeNotification) { Pause.shared.check(); Senses.shared.woke(); Gadgets.shared.soon() }
        add(dnc, Notification.Name("com.apple.screenIsUnlocked")) { Senses.shared.woke() }
        for n in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] { add(.default, n) { Pause.shared.check(); Senses.shared.clockChanged() } }
        observers.append(dnc.addObserver(forName: MCP.signal, object: nil, queue: .main) { n in
            let name = n.object as? String ?? "", hue = Project.received(n.userInfo)
            MainActor.assumeIsolated { _ = Answers.shared.heard(name, hue: hue) }
        })
        observers.append(dnc.addObserver(forName: MCP.clear, object: nil, queue: .main) { n in
            let name = n.object as? String ?? "", hue = Project.received(n.userInfo)
            MainActor.assumeIsolated { Answers.shared.clear(name, hue: hue) }
        })
        observers.append(dnc.addObserver(forName: MCP.timer, object: nil, queue: .main) { n in
            let order = try? Countdown.Order(n.object as? String ?? "")
            MainActor.assumeIsolated { order.map(Timekeeper.shared.obey) }
        })
        observers.append(dnc.addObserver(forName: MCP.progress, object: nil, queue: .main) { n in
            let job = Jobs.received(n.object, n.userInfo)
            MainActor.assumeIsolated { if let job { Jobkeeper.shared.heard(job.news, job.name) } }
        })
        // An AI changed something, or was asked to show it.
        // Any program can say so as often as it likes, so several in a row count as one.
        add(dnc, MCP.changed) {
            guard !self.told else { return }
            self.told = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                MainActor.assumeIsolated {
                    self.told = false
                    Looks.shared.reload(); Rules.shared.reload(); Answers.shared.check(); Senses.shared.listen(); Plugins.shared.load(); Pause.shared.check(); Gadgets.shared.check(); self.item.button?.appearsDisabled = !P.livingLight
                }
            }
        }
        observers.append(dnc.addObserver(forName: MCP.play, object: nil, queue: .main) { n in
            let id = n.object as? String ?? ""
            MainActor.assumeIsolated {
                // Any program can send this, so it keeps to the same limits as everything else, and to one in three seconds.
                guard LivingLight.shared.isIdle, abs(self.asked.timeIntervalSinceNow) > 3 else { return }
                self.asked = Date()
                Plugins.shared.whenRead { if let e = Effect.any(id), LivingLight.shared.hears(.passing, own: e.onOwnScreen) { e.play() } }
            }
        })
        add(.default, NSApplication.didChangeScreenParametersNotification) {
            for light in [LivingLight.shared, .lock, .far] + LivingLight.beside { light.screensChanged() }
        }

        let source = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated {
                if let now = onACPower(), now != SystemModel.shared.plugged {
                    SystemModel.shared.plugged = now
                    LivingLight.shared.powerChanged(plugged: now) {}
                }
                Battery.shared.changed(LivingLight.shared.battery)
            }
        }, nil).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        // There is no Dock icon, so the first time show where everything is.
        // If an action in Shortcuts started Glow, or a file that someone opened is already showing, that waits for the next time.
        if !P.bool("welcomed", false) { Actions.unlessCalled { if SettingsWindow.shared.window != nil { return }; P.defaults.set(true, forKey: "welcomed"); SettingsWindow.shared.show(welcome: true) } }
        ready = true; Actions.launched = true
        if !waiting.isEmpty { let all = waiting; waiting = []; DispatchQueue.main.async { Importer.shared.open(all) } }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        @discardableResult func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            return i
        }
        if let last = LivingLight.last, let e = Effect.any(last.id) {
            let what = LivingLight.about ?? e.title
            add(t("Τελευταίο: \(what), \(clock(last.at))", "Last: \(what), \(clock(last.at))"), #selector(customizeLast)).toolTip = t("Προσαρμογή", "Customise")
            menu.addItem(.separator())
        }
        if Answers.shared.waiting { add(t("Σταμάτα τις υπενθυμίσεις", "Stop reminding me"), #selector(answered)) }
        if let r = Breaks.shared.offer { add(t("\(r.effect.title): ξανά σε 5 λεπτά", "\(r.effect.title): remind me again in 5 minutes"), #selector(remindLater)) }
        progressMenu(in: menu)
        timerMenu(in: menu)
        add(t("Ρυθμίσεις…", "Settings…"), #selector(settings), ",")
        if P.livingLight {
            if let why = Busy.shared.reason { menu.addItem(withTitle: why, action: nil, keyEquivalent: "").isEnabled = false }
            let waits = NSMenu()
            for (title, tag) in [(t("Για 1 ώρα", "For 1 hour"), 1), (t("Μέχρι το πρωί", "Until morning"), 2), (t("Μέχρι να τα ανάψω", "Until I turn them on"), 0)] {
                let i = waits.addItem(withTitle: title, action: #selector(pause), keyEquivalent: "")
                i.target = self; i.tag = tag
            }
            menu.addItem(withTitle: t("Παύση εφέ", "Pause effects"), action: nil, keyEquivalent: "").submenu = waits
        } else {
            menu.addItem(withTitle: Pause.until.map { t("Παύση μέχρι \(clock($0))", "Paused until \(clock($0))") } ?? t("Σε παύση", "Paused"), action: nil, keyEquivalent: "").isEnabled = false
            add(t("Συνέχεια", "Resume"), #selector(resume))
        }
        menu.addItem(.separator())
        add(t("Έξοδος", "Quit"), #selector(quit), "q")
    }

    /// Opening Glow again while it runs brings up its settings.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { settings(); return false }

    /// Effects opened from the Finder.
    func application(_ app: NSApplication, open urls: [URL]) {
        guard ready else { waiting += urls; return }     // they come before the rest has been set up
        Importer.shared.open(urls)
    }

    @objc func settings() { SettingsWindow.shared.show() }
    @objc func customizeLast() { if let id = LivingLight.last?.id { SettingsWindow.shared.show(card: id) } }
    @objc func pause(_ i: NSMenuItem) { Pause.shared.start(until: i.tag == 1 ? Date().addingTimeInterval(3600) : i.tag == 2 ? Pause.morning(after: Date()) : nil) }
    @objc func remindLater() { Breaks.shared.later() }
    @objc func resume() { Pause.shared.end() }
    @objc func answered() { Answers.shared.stop() }

    /// Never seen, because Glow has no menu bar of its own, but without it ⌘V, ⌘C and ⌘W do nothing in the settings.
    private func keys() -> NSMenu {
        let bar = NSMenu()
        func menu(_ title: String, _ items: [(String, Selector, String)]) {
            let m = NSMenu(title: title)
            for (name, action, key) in items { m.addItem(withTitle: name, action: action, keyEquivalent: key) }
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = m
        }
        menu("Glow", [(t("Κλείσιμο", "Close"), #selector(NSWindow.performClose(_:)), "w"), (t("Ελαχιστοποίηση", "Minimise"), #selector(NSWindow.performMiniaturize(_:)), "m"), (t("Έξοδος", "Quit"), #selector(NSApplication.terminate(_:)), "q")])
        menu(t("Επεξεργασία", "Edit"), [(t("Αναίρεση", "Undo"), Selector(("undo:")), "z"), (t("Επανάληψη", "Redo"), Selector(("redo:")), "Z"), (t("Αποκοπή", "Cut"), #selector(NSText.cut(_:)), "x"),
                                       (t("Αντιγραφή", "Copy"), #selector(NSText.copy(_:)), "c"), (t("Επικόλληση", "Paste"), #selector(NSText.paste(_:)), "v"), (t("Επιλογή όλων", "Select All"), #selector(NSText.selectAll(_:)), "a")])
        return bar
    }
    @objc func quit() { NSApp.terminate(nil) }
}

// Started by an AI's app rather than by the person: talk, and never show anything.
if CommandLine.arguments.contains("--mcp") { MainActor.assumeIsolated { MCP.serve() } }
if CommandLine.arguments.contains("--signal") || CommandLine.arguments.contains("--clear") { MainActor.assumeIsolated { MCP.send(CommandLine.arguments) } }
if let i = CommandLine.arguments.firstIndex(of: "--timer") { MainActor.assumeIsolated { MCP.time(CommandLine.arguments.dropFirst(i + 1).first ?? "") } }
if CommandLine.arguments.contains("--progress") { MainActor.assumeIsolated { MCP.report(CommandLine.arguments) } }
if let i = CommandLine.arguments.firstIndex(of: "--tool") { MainActor.assumeIsolated { MCP.once(CommandLine.arguments.dropFirst(i + 1).first ?? "") } }

#if TOOLS
MainActor.assumeIsolated { Tools.run(CommandLine.arguments) }
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
