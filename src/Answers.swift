// "Until I answer": a signal that plays again, calmly, until somebody says it has been dealt with. An app's sound can too, until it stops.
// Between two times nothing is drawn and nothing runs but one timer, which is there only while something waits.
import Foundation

/// Tells projects apart by colour. Every process can read what a signal carries, so a project's name or folder stays
/// in the program that sends it, and only a hue goes out.
enum Project {
    /// The same one every time, 0 to 359, for a folder or any other name.
    static func hue(_ project: String) -> Int? {
        var name = project.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.contains("/") || name == "." { name = URL(fileURLWithPath: name).standardizedFileURL.path }
        guard !name.isEmpty else { return nil }
        // FNV-1a. Swift's own hash is another one each time a program runs.
        return Int(name.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 } % 360)
    }

    static func sent(_ project: String?) -> [String: Int]? { project.flatMap(hue).map { ["hue": $0] } }
    static func received(_ info: [AnyHashable: Any]?) -> Int? { (info?["hue"] as? Int).flatMap { (0..<360).contains($0) ? $0 : nil } }

    /// The hue, and a paler one of it for the far end.
    static func tones(_ hue: Int) -> [Tone] {
        func tone(_ strong: Double) -> Tone {
            func part(_ n: Double) -> Double { let k = (n + Double(hue) / 60).truncatingRemainder(dividingBy: 6); return 1 - strong * max(0, min(k, 4 - k, 1)) }
            return Tone(part(5), part(3), part(1))
        }
        return [tone(0.85), tone(0.6)]
    }
}

/// Decides what plays again and when. Holds no clock, so it can be stepped through.
struct Waits {
    struct One: Equatable { let rule: Rule, hue: Int?; fileprivate(set) var since: Date, next: Date }
    /// Seconds between two times, until it gives up, and between two projects that both wait.
    static let gap = 30.0, most = 600.0, apart = 10.0
    private(set) var all: [One] = []
    private var played = Date.distantPast

    /// When to look again, if anything waits.
    var next: Date? { all.map(\.next).min().map { max($0, played + Self.apart) } }

    /// A question. Asked again, it gets its ten minutes anew, but it doesn't play twice in a row.
    mutating func came(_ rule: Rule, _ hue: Int?, at now: Date) {
        if played > now { played = .distantPast }            // the clock was set back
        guard let i = all.firstIndex(where: { $0.rule.id == rule.id && $0.hue == hue }) else { all.append(One(rule: rule, hue: hue, since: now, next: now)); return }
        all[i].since = now
        if now >= all[i].next - Self.gap + Self.apart { all[i].next = min(all[i].next, now) }
    }

    /// What plays now: whoever has waited longest for a turn.
    mutating func due(at now: Date) -> One? {
        all.removeAll { !(0..<Self.most).contains(now.timeIntervalSince($0.since)) }
        guard now >= played + Self.apart, let i = all.indices.filter({ all[$0].next <= now }).min(by: { all[$0].next < all[$1].next }) else { return nil }
        all[i].next = now + Self.gap; played = now
        return all[i]
    }

    /// An answer: to one project, or without a hue to all of them.
    mutating func clear(_ value: String, _ hue: Int?, kind: When.Kind = .signal) { all.removeAll { $0.rule.when.kind == kind && $0.rule.when.value == value && (hue == nil || $0.hue == hue) } }
    /// Drops the ones whose rule is off, changed or gone.
    mutating func keep(_ rules: [Rule]) { all.removeAll { one in !rules.contains { $0.id == one.rule.id && $0.on && $0.untilAnswered && $0.when == one.rule.when } } }
    mutating func stop() { all = [] }
}

@MainActor final class Answers {
    static let shared = Answers()
    private var waits = Waits(), timer: Timer?
    var waiting: Bool { !waits.all.isEmpty }

    /// A signal came. A rule that doesn't wait for an answer plays once, as any other does.
    /// True if a rule has it in hand, even if it has to wait.
    @discardableResult
    func heard(_ signal: String, hue: Int? = nil) -> Bool { heard(.signal, signal, hue: hue) }
    /// The same for anything else that can play until it's over.
    @discardableResult
    func heard(_ kind: When.Kind, _ value: String, hue: Int? = nil) -> Bool {
        guard let r = Rules.shared.matching(kind, value).first, r.untilAnswered else { return Rules.shared.happened(kind, value, hue: hue) }
        Rules.shared.count(kind, value, ends: false)                 // here and not each time it plays

        guard P.livingLight, !LockCards.isLocked, Busy.shared.answer(.lasting) != .drop else { return false }      // nothing from the night comes in the morning
        waits.came(r, hue, at: Date())
        play()
        return true
    }

    func clear(_ value: String, hue: Int?, kind: When.Kind = .signal) {
        waits.clear(value, hue, kind: kind)
        if kind == .signal { Busy.shared.clear(value, hue: hue) }
        plan()
    }
    /// The screen was locked, or the person has had enough.
    func stop() { waits.stop(); plan() }
    /// Call it when the settings or the rules change.
    func check() {
        guard waiting else { return }
        if P.livingLight { waits.keep(Rules.shared.parts) } else { waits.stop() }
        plan()
    }

    private func play() {
        if let one = waits.due(at: Date()) { Rules.shared.happened(one.rule.when.kind, one.rule.when.value, hue: one.hue, only: one.rule.when.kind == .signal ? nil : one.rule.id) }
        plan()
    }

    private func plan() {
        timer?.invalidate(); timer = nil
        guard let next = waits.next else { return }
        let t = Timer(fire: next, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { Answers.shared.play() } }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
