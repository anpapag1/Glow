// The timer: one at a time, a line that gets shorter and an effect at the end. It runs to a moment and doesn't count,
// so sleep and a closed Glow make no difference to it.
import AppKit

extension P {
    static var timerLine: Bool { bool("timerLine", true) }
    /// The timer as it was saved, for when Glow opens again and for the tools an AI uses.
    static var timer: Countdown? {
        get { defaults.string(forKey: "timer").flatMap { try? JSONDecoder().decode(Countdown.self, from: Data($0.utf8)) }.flatMap { Countdown.lengths.contains($0.length) ? $0 : nil } }
        set {
            if let newValue, let d = try? JSONEncoder().encode(newValue) { defaults.set(String(decoding: d, as: UTF8.self), forKey: "timer") } else { defaults.removeObject(forKey: "timer") }
        }
    }
}

@MainActor final class Timekeeper {
    static let shared = Timekeeper()
    private var now: Countdown?, endsAt = 0.0           // by a clock that goes on in sleep and that nobody can set
    private var timer: Timer?, observers: [(NotificationCenter, NSObjectProtocol)] = []
    let line = TimerLine()

    private static func clock() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e9 }
    private var rest: Double? { now.map { _ in endsAt - Self.clock() } }

    /// Seconds left, while it runs, and when it ends.
    var left: Double? { rest.flatMap { $0 > 0 ? $0 : nil } }
    var end: Date? { left.map { Date().addingTimeInterval($0) } }

    /// Goes on with what was running when Glow was closed.
    func resume() {
        guard let c = P.timer else { return }
        keep(c.left(at: Date()), c.length)
    }

    func obey(_ o: Countdown.Order) {
        let was = now
        let new = Countdown.obey(o, left: rest, length: now?.length ?? 0)
        if let new { keep(new.left, new.length) } else if was != nil { stop() }
    }

    private func keep(_ left: Double, _ length: Double) {
        endsAt = Self.clock() + left
        now = Countdown(end: Date().addingTimeInterval(left), length: length)
        P.timer = now
        listen()
        look()
    }

    private func stop() {
        now = nil; P.timer = nil
        timer?.invalidate(); timer = nil
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
        line.hide()
    }

    // MARK: looking

    private var sight: Countdown.Sight {
        guard P.livingLight, let c = IslandController.shared, !c.displayAsleep, !LockCards.isLocked, !LockCards.isAway else { return .away }
        // Someone asked for it, so calls and the quiet hours don't hold it back. The line is on the Mac's own screen; the effect at
        // the end plays where the others do.
        if left != nil ? c.hiddenForLight : Screens.hidden { return .fullScreen }
        return LivingLight.shared.isIdle && LivingLight.shared.isReady ? .clear : .busy
    }

    /// Draws what is left, or tells that it is over, and says when to look again.
    private func look() {
        timer?.invalidate(); timer = nil
        guard let now, let rest else { return }
        let sight = sight, screen = IslandController.shared?.lightScreen, path = P.timerLine ? screen.map { TimerLine.path(on: $0).travel } : nil
        var next = Countdown.next(left: rest, length: now.length, sight, path: path)
        if rest > 0, let screen, path != nil, sight == .clear || (sight == .busy && line.isShown) {
            line.show(on: screen, part: rest / now.length, tone: Self.tone(rest, now.length), gain: P.intensity * Looks.shared[Effect.timer.id].strength)
        } else {
            line.hide()
            if rest > 0, sight == .busy, path != nil { next = .wait(min(1, rest)) }         // it comes when the other effect has gone
        }
        switch next {
        case .wait(let s): if let s { plan(s, tolerance: s < rest ? s * 0.3 : 0.3) }
        case .drop: stop()
        case .tell: tell()
        }
    }

    private func plan(_ s: Double, tolerance: Double) {
        if let timer, timer.fireDate.timeIntervalSinceNow <= s { return }
        timer?.invalidate()
        let t = Timer(timeInterval: s, repeats: false) { _ in MainActor.assumeIsolated { Timekeeper.shared.look() } }
        t.tolerance = tolerance
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tell() {
        guard P.bool(Effect.timer.id, true) else { stop(); return }
        Plugins.shared.whenRead {                       // it may be set to play one of them
            guard self.now != nil, self.left == nil else { return }
            if LivingLight.shared.show(Effect.timer.id, Effect.timer.into) { self.stop() } else { self.plan(0.5, tolerance: 0.2) }
        }
    }

    /// The card's colour, warmer towards the end.
    static func tone(_ left: Double, _ length: Double) -> Tone {
        let look = Shown.of(Effect.timer.id, Effect.timer.into).look      // in the palette too
        let own = look.colours.first ?? look.effect.flatMap { pick in Plugins.shared.plugin(pick)?.manifest.tone ?? Effect.card(pick).map { Tone($0.tint) } } ?? Tone(Effect.timer.tint)
        let k = 0.65 * Countdown.warmth(left: left, length: length)
        return Tone(own.r + (1 - own.r) * k, own.g + (0.58 - own.g) * k, own.b + (0.26 - own.b) * k)
    }

    // MARK: news from macOS, only while there is a timer

    private func listen() {
        guard observers.isEmpty else { return }
        let ws = NSWorkspace.shared.notificationCenter, dnc = DistributedNotificationCenter.default()
        func add(_ c: NotificationCenter, _ names: [Notification.Name], _ f: @escaping @MainActor () -> Void) {
            for n in names { observers.append((c, c.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { f() } })) }
        }
        // Several of these come together, and the rest of Glow hears them too.
        let soon: @MainActor () -> Void = { Timekeeper.shared.plan(0.1, tolerance: 0.05) }
        add(.default, [UserDefaults.didChangeNotification, NSApplication.didChangeScreenParametersNotification], soon)
        add(dnc, [MCP.changed, Notification.Name("com.apple.screenIsLocked")], soon)
        add(ws, [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification], soon)
        // Coming back, macOS says so a little before it is so.
        let back: @MainActor () -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { Timekeeper.shared.look() } } }
        add(ws, [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification], back)
        add(dnc, [Notification.Name("com.apple.screenIsUnlocked")], back)
        // Someone set the clock: the time left is the same, and the moment it ends has another name.
        add(.default, [.NSSystemClockDidChange]) { let k = Timekeeper.shared; if let rest = k.rest { k.now?.end = Date().addingTimeInterval(rest); P.timer = k.now } }
    }
}
