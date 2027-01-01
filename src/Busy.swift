// Holds the effects back by itself: in a call, and in the quiet hours. Both are off until someone turns them on.
// Nothing here keeps looking at the clock: the question is asked at the moment something would play.
import Foundation

/// Decides what may play. Holds no clock and asks nothing of the Mac, so it can be stepped through.
enum Quiet {
    /// What is asking. Waking up and a click in the settings never ask: they always play.
    enum Asker {
        case wanted                      // a shortcut, and a rule about the camera or the microphone itself; the timer, too, never asks
        case warning                     // the battery is running out, which matters in a call most of all
        case lasting                     // still worth seeing a little later: a time, a signal, a full battery
        case passing                     // means something only as it happens: a cable, an app, the sound
    }
    enum Answer { case play, hold, drop }

    /// From one time of day to another, past midnight too.
    struct Hours: Equatable {
        var from: Int, to: Int           // minutes after midnight

        /// As "22:00". What can't be read is as it came first.
        init(from: String?, to: String?) {
            func minutes(_ s: String?, _ first: Int) -> Int { s.flatMap { When(.time, $0).clock } ?? first }
            self.from = minutes(from, 22 * 60); self.to = minutes(to, 7 * 60)
        }

        /// When the quiet of this moment ends, by the clock on the wall. None if it isn't quiet.
        func end(at now: Date, calendar: Calendar = .current) -> Date? {
            let c = calendar.dateComponents([.hour, .minute], from: now), m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            guard from <= to ? (from..<to).contains(m) : m >= from || m < to else { return nil }
            return calendar.nextDate(after: now, matching: DateComponents(hour: to / 60, minute: to % 60, second: 0), matchingPolicy: .nextTime)
        }
    }

    static func answer(_ who: Asker, call: Bool, hours: Hours?, now: Date, calendar: Calendar = .current) -> Answer {
        if who == .wanted { return .play }
        if hours?.end(at: now, calendar: calendar) != nil { return .drop }       // nothing from the night comes in the morning
        guard call else { return .play }
        return switch who {
        case .wanted, .warning: .play
        case .lasting: .hold
        case .passing: .drop
        }
    }
}

/// The latest rule that a call held back.
struct Held {
    static let recent = 15.0 * 60        // after that it's no longer news
    private var last: (rule: Rule, hue: Int?, at: Date)?

    mutating func keep(_ r: Rule, hue: Int? = nil, at now: Date) { last = (r, hue, now) }
    /// Gives it once, if it is still recent.
    mutating func take(at now: Date) -> (rule: Rule, hue: Int?)? {
        defer { last = nil }
        return last.flatMap { (0..<Self.recent).contains(now.timeIntervalSince($0.at)) ? ($0.rule, $0.hue) : nil }
    }
    /// Its signal was cleared during the call: to one project, or without a hue to all of them.
    mutating func clear(_ signal: String, _ hue: Int?) {
        if let l = last, l.rule.when.kind == .signal, l.rule.when.value == signal, hue == nil || l.hue == hue { last = nil }
    }
}

extension When.Kind {
    var asker: Quiet.Asker {
        switch self {
        case .shortcut, .camera, .microphone: .wanted
        case .time, .every, .signal: .lasting
        default: .passing
        }
    }
}

extension P {
    static var quietCalls: Bool { bool("quietCalls", false) }
    static var quietSpan: Quiet.Hours { .init(from: defaults.string(forKey: "quietFrom"), to: defaults.string(forKey: "quietTo")) }
    static var quietHours: Quiet.Hours? { bool("quietHours", false) ? quietSpan : nil }
}

@MainActor final class Busy {
    static let shared = Busy()
    private var held = Held(), ending: DispatchWorkItem?

    /// An app is using the camera or the microphone. That is as much as macOS says: not whether it's a call, or what is shared.
    private var call: Bool { P.quietCalls && Senses.shared.inUse }

    func answer(_ who: Quiet.Asker) -> Quiet.Answer { Quiet.answer(who, call: call, hours: P.quietHours, now: Date()) }

    /// True if the rule has to wait for the end of the call. Only the latest one does. One that waits for an answer comes
    /// again by itself, for as long as nobody has answered; see Answers.
    func keeps(_ r: Rule, hue: Int? = nil) -> Bool {
        guard P.livingLight, !r.untilAnswered, answer(r.when.kind.asker) == .hold else { return false }
        held.keep(r, hue: hue, at: Date())
        return true
    }
    func clear(_ signal: String, hue: Int?) { held.clear(signal, hue) }

    /// The camera or the microphone went on or off. Some apps let go of the microphone for a moment when muted, so it waits a little.
    func callChanged() {
        ending?.cancel(); ending = nil
        guard !Senses.shared.inUse else { return }
        let work = DispatchWorkItem { MainActor.assumeIsolated { if let (r, hue) = Busy.shared.held.take(at: Date()) { Rules.shared.playLate(r, hue: hue) }; Jobkeeper.shared.callEnded() } }
        ending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    /// For the menu.
    var reason: String? {
        if let end = P.quietHours?.end(at: Date()) { return t("Ησυχία μέχρι \(clock(end))", "Quiet until \(clock(end))") }
        return call ? t("Ησυχία όσο διαρκεί η κλήση", "Quiet during a call") : nil
    }
}
