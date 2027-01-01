// Jobs on this Mac that say how far they are: a line at the bottom of the screen, and an effect when one ends. They tell Glow
// themselves, with `Glow --progress` or over MCP; Glow never looks for them. While there are none, nothing here runs or listens.
import AppKit

extension P {
    static var progressLine: Bool { bool("progressLine", true) }
}

@MainActor final class Jobkeeper {
    static let shared = Jobkeeper()
    private var jobs = Jobs(), looked = -Double.infinity
    private var timer: Timer?, observers: [(NotificationCenter, NSObjectProtocol)] = []
    private(set) var looks = 0                          // for --jobcost
    let line = ProgressLine()
    var listens: Bool { !observers.isEmpty }

    private static var now: Jobs.Moment { .init(awake: ProcessInfo.processInfo.systemUptime, real: Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9) }

    /// For the menu.
    var listed: [Jobs.Job] { let now = Self.now; jobs.tidy(at: now); return jobs.listed(at: now) }

    /// A script may say something hundreds of times in a second. All of it counts, and the screen follows once a second; an end doesn't
    /// wait that long.
    func heard(_ news: Jobs.News, _ name: String) {
        jobs.heard(news, name, at: Self.now)
        if !listens { if jobs.isEmpty { return }; listen() }
        let ends = [.done, .fail, .stop].contains(news), wait = looked + (ends ? 0.25 : 1) - Self.now.awake
        if wait <= 0 { look() } else { plan(wait, tolerance: 0.05) }
    }

    func hide(_ name: String?) {
        if let name { jobs.hide(name) } else { jobs.all.forEach { jobs.hide($0.name) } }
        look()
    }

    private func stop() {
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
        line.hide()
    }

    // MARK: looking

    /// Shows what there is to show, tells what there is to tell, and says when to look again.
    func look() {
        timer?.invalidate(); timer = nil
        let now = Self.now
        looked = now.awake; looks += 1
        jobs.tidy(at: now)
        guard !jobs.isEmpty else { stop(); return }
        if let well = jobs.news(at: now) { tell(well) }
        show(at: now)
        if let s = jobs.next(at: now) { plan(s, tolerance: s < 5 ? 0.1 : s * 0.05) }
    }

    /// Locked, asleep or paused: macOS, or the settings, say when that is over.
    private var away: Bool { !P.livingLight || LockCards.isLocked || LockCards.isAway || IslandController.shared?.displayAsleep != false }

    private func show(at now: Jobs.Moment) {
        guard P.progressLine, let what = jobs.line(at: now), !away, let c = IslandController.shared, let screen = c.lightScreen else { line.hide(); return }
        // Like the timer's, it is on the Mac's own screen, and calls and the quiet hours leave it alone: it is faint, and still.
        if c.hiddenForLight { line.hide(); plan(5, tolerance: 1.5); return }        // not every film tells macOS when it is over
        guard line.isShown || LivingLight.shared.isIdle else { plan(0.5, tolerance: 0.2); return }       // it comes when the other effect has gone
        line.show(on: screen, what, tone: Self.tone(what), gain: P.intensity * Looks.shared[Effect.progress.id].strength, lift: Self.lift)
        plan(30, tolerance: 10)                         // nor when it begins, and a job may have nothing to say for a while
    }

    /// Out of the way of the timer's line for as long as there is a timer, and not only while that line is seen: it goes away for every
    /// effect, and this one would move down and up again.
    static var lift: Double { P.timerLine && Timekeeper.shared.left != nil ? ProgressLine.lift : 0 }

    /// The effect at the end keeps to what a signal does: after the call, and not in the quiet hours.
    private func tell(_ well: Bool) {
        func over(played: Bool = false) { jobs.tell(at: Self.now, played: played) }
        let may = Busy.shared.answer(.lasting)
        guard P.bool(Effect.progress.id, true), may != .drop else { over(); return }
        guard may == .play, !away else { return }       // the end of either brings us back here
        if Screens.hidden { plan(5, tolerance: 1.5); return }
        guard LivingLight.shared.isReady, LivingLight.shared.isIdle else { plan(0.5, tolerance: 0.2); return }
        let pick = Looks.shared[Effect.progress.id].effect
        if let pick, pick.hasPrefix("plugin:"), Plugins.shared.plugin(pick) == nil, !asked {        // it may not have been read yet
            asked = true
            Plugins.shared.whenRead { Jobkeeper.shared.look() }
            return
        }
        asked = false
        // Whatever has been picked for a good end, a bad one is red.
        let red = Self.red, played = LivingLight.shared.show(Effect.progress.id, .job(done: well), out: !well, tones: well || pick == nil ? nil : [red, red])
        if played { over(played: true); line.hide() } else { plan(0.5, tolerance: 0.2) }
    }
    private var asked = false

    private static let red = Tone(1.0, 0.24, 0.20)
    /// The card's colour, or red.
    static func tone(_ what: Jobs.Line) -> Tone {
        if what == .broken { return red }
        let look = Shown.of(Effect.progress.id, Effect.progress.into).look
        return look.colours.first ?? look.effect.flatMap { pick in Plugins.shared.plugin(pick)?.manifest.tone ?? Effect.card(pick).map { Tone($0.tint) } } ?? Tone(Effect.progress.tint)
    }

    private func plan(_ s: Double, tolerance: Double) {
        if let timer, timer.fireDate.timeIntervalSinceNow <= s { return }
        timer?.invalidate()
        let t = Timer(timeInterval: s, repeats: false) { _ in MainActor.assumeIsolated { Jobkeeper.shared.look() } }
        t.tolerance = tolerance
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: news from macOS, only while there is a job

    private func listen() {
        let ws = NSWorkspace.shared.notificationCenter, dnc = DistributedNotificationCenter.default()
        func add(_ c: NotificationCenter, _ names: [Notification.Name], _ f: @escaping @MainActor () -> Void) {
            for n in names { observers.append((c, c.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { f() } })) }
        }
        // Several of these come together, and the rest of Glow hears them too. The timer's line also comes and goes with a setting.
        let soon: @MainActor () -> Void = { Jobkeeper.shared.plan(0.2, tolerance: 0.05) }
        add(.default, [UserDefaults.didChangeNotification, NSApplication.didChangeScreenParametersNotification], soon)
        add(dnc, [MCP.changed, Notification.Name("com.apple.screenIsLocked")], soon)
        add(ws, [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification], soon)
        // Coming back, macOS says so a little before it is so.
        let back: @MainActor () -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { Jobkeeper.shared.look() } } }
        add(ws, [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification], back)
        add(dnc, [Notification.Name("com.apple.screenIsUnlocked")], back)
    }

    /// A call is over; see Busy.
    func callEnded() { if listens { look() } }
}
