// "Every 50 minutes", for people: it starts again once you've been away, and can be put off for five minutes.
// macOS has no notification for either leaving or coming back, so while such a rule is on Glow looks at how long ago the last
// key or movement was: once every five minutes while you work, once a minute while you are away or something is being watched,
// and once an interval while the screen is locked or dark.
import AppKit
import IOKit.pwr_mgt

/// When each rule is due. Times are seconds of a clock that only goes forward, so setting the Mac's clock changes nothing here.
struct BreakCount {
    struct Turn: Equatable { let id: String, step: Double, rests: Bool }      // rests: starts again after you've been away
    /// What can be seen of the person: how long since they touched anything, whether an app shows them something, and whether the screen is locked or dark.
    struct Reading { var idle: Double, film = false, shut = false }

    static let away = 300.0, later = 300.0, glance = 60.0

    private var turns: [Turn] = [], from: [String: Double] = [:]
    private var woke: Double, rested: Double             // the last wake or unlock, and the last moment they were known to be away
    private var seen: Double, looked: Double             // the last sign of them, and the last time Glow looked for one
    private var film = false, shut = false
    private(set) var isAway = false
    private var resting = false                          // in a break of the focus rounds
    private var snoozed: (id: String, until: Double)?, offer: (id: String, until: Double)?

    init(at now: Double) { woke = now; rested = now; seen = now; looked = now }

    var watches: Bool { turns.contains(where: \.rests) }

    /// The rules that are on. One that is new, or has other minutes, joins as if it had been there since the last rest.
    mutating func follow(_ now: [Turn], at time: Double) {
        for t in now where turns.first(where: { $0.id == t.id })?.step != t.step {
            let start = t.rests ? max(woke, rested) : woke
            from[t.id] = start + ((time - start) / t.step).rounded(.down) * t.step
        }
        turns = now
        func gone(_ id: String?) -> Bool { !now.contains { $0.id == id } }
        from = from.filter { !gone($0.key) }
        if gone(snoozed?.id) { snoozed = nil }
        if gone(offer?.id) { offer = nil }
    }

    /// The Mac woke up or was unlocked. Every rule starts again, as it always has.
    mutating func wake(at now: Double) {
        woke = now; seen = now; looked = now; isAway = false; shut = false; snoozed = nil
        for t in turns { from[t.id] = now }
    }

    /// The screen is lit again, without having been locked. If they had gone, they are back now.
    mutating func lit(at now: Double) {
        guard isAway, shut else { return }
        shut = false; looked = now
        rest(at: now)
    }

    /// A break of the focus rounds began or ended. Nothing is due while it lasts, and every rule starts again after it.
    mutating func resting(_ on: Bool, at now: Double) {
        resting = on; offer = nil
        wake(at: now)
    }

    private mutating func rest(at now: Double) {
        rested = now
        for t in turns where t.rests {
            from[t.id] = now
            if snoozed?.id == t.id { snoozed = nil }
        }
    }

    private mutating func look(_ r: Reading, at now: Double) {
        if !r.shut { lit(at: now) }                       // should macOS have skipped that notification
        // Until a minute ago something was still being watched: they haven't been gone for long.
        let watching = (r.film || film) && !r.shut
        seen = max(seen, now - r.idle, watching ? now : seen)
        film = r.film && !r.shut; shut = r.shut; looked = now
        isAway = now - seen >= Self.away
        if isAway { rest(at: now) }
    }

    private func due(_ t: Turn) -> Double { snoozed?.id == t.id ? snoozed!.until : (from[t.id] ?? woke) + t.step }

    /// Looks for the person if some rule cares, then says which rules are due: play the first that can. With a round's break only
    /// moments away none of them has anything to add: the light of that break says it, and they all start again after it.
    mutating func check(at now: Double, breakNear: Bool = false, _ reading: () -> Reading) -> [String] {
        if resting { return [] }
        if watches { look(reading(), at: now) }
        var all: [String] = []
        for t in turns {
            let at = due(t)
            guard at < now + 1 else { continue }          // two a moment apart count as one
            let late = now - at > 60                      // something held Glow up; then the moment has passed
            from[t.id] = late ? now : at
            let asked = snoozed?.id == t.id
            if asked { snoozed = nil }
            if !late { all.insert(t.id, at: asked ? 0 : all.count) }
        }
        return breakNear ? [] : all
    }

    var nextDue: Double? { resting ? nil : turns.map(due).min() }
    /// Someone who last moved at `seen` can't have been away long enough before this, so there is no reason to look sooner.
    var nextLook: Double? {
        guard watches, !resting, !(isAway && shut) else { return nil }
        return isAway || film ? looked + Self.glance : seen + Self.away
    }

    // MARK: putting it off

    mutating func played(_ id: String, at now: Double) { offer = (id, now + Self.later) }
    func offered(at now: Double) -> String? { offer.flatMap { now < $0.until ? $0.id : nil } }
    mutating func snooze(at now: Double) {
        guard let id = offered(at: now) else { return }
        snoozed = (id, now + Self.later); offer = nil
    }
}

@MainActor final class Breaks {
    static let shared = Breaks()
    private var count = BreakCount(at: Breaks.now)
    private var timer: Timer?, lit: NSObjectProtocol?

    /// Stands still in sleep, and doesn't care what time it is.
    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// Whether it counted while nothing could play, or the other way round; then it's time to listen again.
    var isStale: Bool { paused == P.livingLight }
    private var paused = false
    var isCounting: Bool { timer != nil }
    #if TOOLS
    var nextIn: Double? { count.nextDue.map { $0 - Self.now } }
    #endif

    /// Call it again when the rules change, or all effects go off or on. While they're off nothing is counted, and it starts from the beginning.
    func listen() {
        if paused, P.livingLight { count.wake(at: Self.now) }
        paused = !P.livingLight
        count.follow(Rules.shared.all.compactMap { r in
            guard !paused, r.on, r.when.kind == .every, let n = Int(r.when.value), n > 0 else { return nil }
            return BreakCount.Turn(id: r.id, step: Double(n) * 60, rests: r.when.afterAway)
        }, at: Self.now)
        let center = NSWorkspace.shared.notificationCenter
        if count.watches {
            lit = lit ?? center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Breaks.shared.count.lit(at: Self.now); Breaks.shared.plan() }
            }
        } else if let l = lit { center.removeObserver(l); lit = nil }
        plan()
    }

    func woke() { count.wake(at: Self.now); plan() }

    /// The focus rounds are in a break, or not any more.
    var resting = false { didSet { if resting != oldValue { count.resting(resting, at: Self.now); plan() } } }

    func played(_ r: Rule) { if r.when.kind == .every { count.played(r.id, at: Self.now) } }
    /// The rule that played in the last few minutes, and can come again.
    var offer: Rule? { count.offered(at: Self.now).flatMap(Rules.shared.rule) }
    func later() { count.snooze(at: Self.now); plan() }

    private func plan() {
        timer?.invalidate(); timer = nil
        let due = count.nextDue, look = count.nextLook
        guard let next = [due, look].compactMap({ $0 }).min() else { return }
        let t = Timer(timeInterval: max(0, next - Self.now), repeats: false) { _ in MainActor.assumeIsolated { Breaks.shared.check() } }
        t.tolerance = next == due ? 1 : 10
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func check() {
        for id in count.check(at: Self.now, breakNear: Timekeeper.shared.breakIsNear, Self.reading) {
            if let r = Rules.shared.rule(id), Rules.shared.happened(.every, r.when.value, only: id) { break }
        }
        plan()
    }

    // MARK: the person

    /// Neither of these needs a permission. CGEvent.h asks for one to listen to events or to send them, not to say how long ago the last
    /// one was, and IOPMLib.h lets any process read who keeps the display awake.
    private static func reading() -> BreakCount.Reading {
        let shut = LockCards.isLocked || IslandController.shared?.displayAsleep == true
        return BreakCount.Reading(idle: idle, film: !shut && holders().contains(where: \.film), shut: shut)
    }

    static var idle: Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }

    /// Who keeps the display awake now, and whether that means that someone is watching.
    private static func holders() -> [(path: String, film: Bool)] {
        var all: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess, let held = all?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        return held.filter { $0.key.int32Value != getpid() && $0.value.contains(where: keepsDisplay) }.map { pid, _ in
            var buffer = [CChar](repeating: 0, count: 4096)
            let path = proc_pidpath(pid.int32Value, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : ""
            let app = BreakCount.app(path)
            return (path, BreakCount.isFilm(path: path, inDock: app.map { a in NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == a && $0.activationPolicy == .regular } } ?? false))
        }
    }

    /// Apps still use an older name for it; the "true type" is the same for both.
    private static func keepsDisplay(_ a: [String: Any]) -> Bool {
        (a["AssertionTrueType"] ?? a[kIOPMAssertionTypeKey]) as? String == kIOPMAssertPreventUserIdleDisplaySleep && (a[kIOPMAssertionLevelKey] as? Int ?? 0) > 0
    }

    #if TOOLS
    /// What it sees now, and what it costs to look.
    static func list() {
        print(String(format: "last touched: %.0f s ago", idle))
        for h in holders() { print("keeps the display awake:", h.path, h.film ? "(something to watch)" : "(doesn't count)") }
        let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID), start = Self.now
        for _ in 0..<200 { autoreleasepool { _ = reading() } }
        print(String(format: "one look: %.2f ms of processor, %.2f ms in all", Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) / 200e6, (Self.now - start) * 5))
    }
    #endif
}

extension BreakCount {
    /// The app that a program belongs to, also when it is a helper deep inside it.
    static func app(_ path: String) -> String? { path.range(of: ".app/").map { String(path[..<$0.lowerBound]) + ".app" } }

    /// A player, a browser or a call is an app with a Dock icon, or macOS playing on its behalf. What only keeps a Mac awake, such as
    /// caffeinate or a menu bar app, does so all day with nobody there.
    static func isFilm(path: String, inDock: Bool) -> Bool {
        app(path) != nil ? inDock : ["/System/Library/", "/usr/libexec/"].contains { path.hasPrefix($0) }
    }
}
