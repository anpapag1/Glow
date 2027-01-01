// "Not now": the effects go off for a while and come back by themselves.
import AppKit

@MainActor final class Pause {
    static let shared = Pause()
    private var timer: Timer?

    nonisolated static var until: Date? {
        let s = P.defaults.double(forKey: "pausedUntil")
        return s > 0 && !P.livingLight ? Date(timeIntervalSince1970: s) : nil
    }

    /// The next seven in the morning.
    nonisolated static func morning(after now: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now, matching: DateComponents(hour: 7, minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(8 * 3600)
    }

    /// Without a date it lasts until someone turns them on again.
    func start(until end: Date?) {
        P.defaults.set(end?.timeIntervalSince1970 ?? 0, forKey: "pausedUntil")
        P.defaults.set(false, forKey: "livingLight")
        check()
    }

    func end() { P.defaults.set(true, forKey: "livingLight"); check() }

    /// Call it when the settings change, and after sleep, which timers don't count, or when the clock is set.
    func check() {
        guard let end = Self.until else {
            timer?.invalidate(); timer = nil
            if P.defaults.object(forKey: "pausedUntil") != nil, P.livingLight { P.defaults.removeObject(forKey: "pausedUntil") }
            return
        }
        guard end > Date() else { self.end(); return }
        timer?.invalidate()                                   // also when it is for the same time: one from before sleep would come late
        let t = Timer(fire: end, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { Pause.shared.timer = nil; Pause.shared.check() } }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

func clock(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
