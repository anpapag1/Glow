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
        keep(c.left(at: Date()), c.length, c.rounds)
    }

    var rounds: Rounds? { now?.rounds }
    /// A break of the rounds begins within a minute, or as soon as it can be seen.
    var breakIsNear: Bool { rounds?.part == .work && (rest ?? 0) < 60 }

    func obey(_ o: Countdown.Order) {
        if o == .rounds { begin(Rounds()); return }
        if o == .skip {
            guard let r = rounds else { return }
            if let next = r.next(P.rounds) { begin(next) } else { stop() }
            return
        }
        let was = now
        let new = Countdown.obey(o, left: rest, length: now?.length ?? 0)
        if let new { var r = rounds; if case .start = o { r = nil }; keep(new.left, new.length, r) } else if was != nil { stop() }
    }

    private func keep(_ left: Double, _ length: Double, _ rounds: Rounds?) {
        endsAt = Self.clock() + left
        now = Countdown(end: Date().addingTimeInterval(left), length: length, rounds: rounds)
        P.timer = now
        Breaks.shared.resting = rounds.map { $0.part != .work } ?? false
        listen()
        look()
    }

    private func stop() {
        now = nil; P.timer = nil; Breaks.shared.resting = false
        timer?.invalidate(); timer = nil
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
        line.hide()
    }

    // MARK: looking

    #if TOOLS
    /// A made-up Mac for the tests: what can be seen, how long ago it was touched, and what would have played.
    var pretend: (sight: Countdown.Sight, idle: Double, played: [String])?
    #endif

    private var sight: Countdown.Sight {
        #if TOOLS
        if let pretend { return pretend.sight }
        #endif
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
        if now.rounds != nil {
            if rest <= 0 { line.hide(); turn(by: -rest); return }
            tellPart(left: rest)
        }
        let sight = sight, card = now.card, screen = IslandController.shared?.lightScreen, path = P.timerLine ? screen.map { TimerLine.path(on: $0).travel } : nil
        var next = Countdown.next(left: rest, length: now.length, sight, path: path)
        if rest > 0, let screen, path != nil, sight == .clear || (sight == .busy && line.isShown) {
            line.show(on: screen, part: rest / now.length, tone: Self.tone(rest, now.length, card), gain: P.intensity * Looks.shared[card.id].strength)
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
            if self.show(.timer) { self.stop() } else { self.plan(0.5, tolerance: 0.2) }
        }
    }

    private func show(_ card: Effect) -> Bool {
        #if TOOLS
        if pretend != nil { pretend?.played.append(card.id); return true }
        #endif
        return LivingLight.shared.show(card.id, card.into)
    }

    // MARK: focus rounds

    private var idle: Double {
        #if TOOLS
        if let pretend { return pretend.idle }
        #endif
        return Breaks.idle
    }
    private var isCovered: Bool {
        #if TOOLS
        if pretend != nil { return false }
        #endif
        return Screens.hidden
    }

    private func begin(_ r: Rounds, late: Double = 0) {
        let n = P.rounds.length(r.part)
        keep(n - late, n, r)
    }

    /// A part is over: the next one, or nobody is there for it yet.
    private func turn(by over: Double) {
        guard var r = rounds else { return }
        let act = r.over(by: over, at: Self.clock(), sight, idle: idle, P.rounds)
        now?.rounds = r
        switch act {
        case .wait(let s): if let s { plan(s, tolerance: s * 0.3) }
        case .call:
            plan(Rounds.glance, tolerance: 1)
            play(.work, if: { self.rounds?.called != nil }) { if !$0 { self.now?.rounds?.called = nil } }
        case .begin(let late): begin(r, late: late)
        case .finish(let loudly): if loudly { tell() } else { stop() }
        }
    }

    /// Plays the light of the part that runs, as soon as it can be seen.
    private func tellPart(left: Double) {
        guard let r = rounds, r.tells(left: left) else { return }
        switch sight {
        case .away: return
        case .fullScreen: plan(Rounds.glance, tolerance: 1)
        case .busy: plan(0.5, tolerance: 0.2)
        case .clear:
            if isCovered { plan(Rounds.glance, tolerance: 1); return }        // the effect may play on another screen than the line's
            play(r.card, if: { self.rounds.map { $0.part == r.part && $0.round == r.round && !$0.told } ?? false }) { played in
                if played { self.now?.rounds?.told = true; P.timer = self.now } else { self.plan(0.5, tolerance: 0.2) }
            }
        }
    }

    /// The effects that were added may still be being read; `holds` says whether it is wanted by then.
    private func play(_ card: Effect, if holds: @escaping @MainActor () -> Bool, _ then: @escaping @MainActor (Bool) -> Void) {
        guard P.bool(card.id, true) else { then(true); return }
        Plugins.shared.whenRead { if holds() { then(self.show(card)) } }
    }

    /// The card's colour, warmer towards the end.
    static func tone(_ left: Double, _ length: Double, _ card: Effect = .timer) -> Tone {
        let look = Shown.of(card.id, card.into).look      // in the palette too
        let own = look.colours.first ?? look.effect.flatMap { pick in Plugins.shared.plugin(pick)?.manifest.tone ?? Effect.card(pick).map { Tone($0.tint) } } ?? Tone(card.tint)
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
