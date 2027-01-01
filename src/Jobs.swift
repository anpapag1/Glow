// The arithmetic of jobs that say how far they are: which there are, which one the line shows, what there is to tell, and when
// one has been silent for too long. Holds no clock and asks nothing of the Mac, so it can be stepped through.
import Foundation

struct Jobs {
    /// Seconds: one that stands still while the Mac sleeps, as the jobs do, and one that goes on, for how old news is.
    struct Moment: Equatable { var awake: Double, real: Double }
    struct Job: Equatable {
        let name: String                                // empty for one that didn't give any
        fileprivate(set) var part: Double?              // 0 to 1; nil while nobody knows
        fileprivate(set) var since: Double, heard: Moment
        fileprivate(set) var failed = false, hidden = false
    }

    /// A job that died can't say so: after this long without a word its light goes. If it was only slow, its next word brings it back.
    static let silence = 600.0
    /// After this long an end is old news, as with the timer.
    static let recent = Countdown.recent
    /// How long a failure goes before the jobs that still run.
    static let fresh = 60.0
    /// Between two effects, however many jobs end.
    static let rest = 5.0
    static let most = 10

    private(set) var all: [Job] = []
    private var end: (well: Bool, at: Moment)?          // what hasn't been told yet; several ends are told as one
    private var whole: Double?                          // since when the line of a job that is done is whole
    private var last: (name: String, at: Double)?, told = -Double.infinity

    /// Nothing to show, to tell or to remember.
    var isEmpty: Bool { all.isEmpty && end == nil && whole == nil }
    /// For the menu, the one on the line first.
    func listed(at now: Moment) -> [Job] {
        let first = shown(at: now)
        return (first.map { [$0] } ?? []) + all.filter { !$0.hidden && $0.name != first?.name }
    }

    // MARK: news

    mutating func heard(_ news: News, _ name: String, at now: Moment) {
        tidy(at: now)
        let i = all.firstIndex { $0.name == name }
        // A script may say how it ended twice: there, and once more as it leaves.
        let again = last.map { $0.name == name && now.awake - $0.at < Self.rest } ?? false
        switch news {
        case .at, .busy:
            let part: Double? = if case .at(let p) = news { p } else { nil }
            guard let i, !all[i].failed else {
                if let i { dropFailure(i) }             // it is being tried again
                add(Job(name: name, part: part, since: now.awake, heard: now)); return
            }
            all[i].part = part; all[i].heard = now
        case .done:
            if i == nil, again { return }
            last = (name, now.awake)
            let onLine = i != nil && shown(at: now)?.name == name
            if let i, all.remove(at: i).hidden { return }
            if onLine { whole = now.awake }
            end = (end?.well ?? true, now)
        case .fail:
            if let i {
                guard !all[i].failed else { return }
                if all[i].hidden { all.remove(at: i); last = (name, now.awake); return }
                all[i].failed = true; all[i].heard = now
            } else {
                if again { return }
                add(Job(name: name, part: nil, since: now.awake, heard: now, failed: true))
            }
            end = (false, now)
        case .stop: if let i { all.remove(at: i) }
        }
    }

    private mutating func add(_ job: Job) {
        // Names that were left behind make room, the one that has been silent the longest first.
        if all.count >= Self.most, let old = all.indices.min(by: { all[$0].heard.awake < all[$1].heard.awake }) { all.remove(at: old) }
        all.append(job)
    }

    /// The person doesn't want to see it: nothing more of this job until it ends, its end included.
    mutating func hide(_ name: String) {
        guard let i = all.firstIndex(where: { $0.name == name }) else { return }
        if all[i].failed { dropFailure(i) } else { all[i].hidden = true }
    }

    /// If nobody has been told of it yet, there is no more reason to.
    private mutating func dropFailure(_ i: Int) {
        all.remove(at: i)
        if end?.well == false, !all.contains(where: \.failed) { end = nil }
    }

    /// Lets go of what is over.
    mutating func tidy(at now: Moment) {
        all.removeAll { $0.failed ? now.real - $0.heard.real >= Self.recent : now.awake - $0.heard.awake >= Self.silence }
        if let e = end, now.real - e.at.real >= Self.recent { end = nil }
        if let w = whole, now.awake - w >= Self.stay { whole = nil }
    }

    // MARK: what to show

    enum Line: Equatable { case part(Double), busy, broken }

    /// There is one line. A failure has it for a minute. Then comes the job that started first, which keeps it until it ends, so the
    /// line never jumps from one job to another while both go on; one that knows how far it is goes before one that doesn't.
    func shown(at now: Moment) -> Job? {
        let seen = all.filter { !$0.hidden }
        func first(_ f: (Job) -> Bool) -> Job? { seen.filter(f).min { $0.since < $1.since } }
        let failed = seen.filter(\.failed).max { $0.heard.awake < $1.heard.awake }
        if let failed, now.awake - failed.heard.awake < Self.fresh { return failed }
        return first { !$0.failed && $0.part != nil } ?? first { !$0.failed } ?? failed
    }

    /// How long a whole line waits for its effect, and for how long it stays if there isn't any.
    static let pause = 0.5, stay = 1.5

    func line(at now: Moment) -> Line? {
        if let whole, now.awake - whole < Self.stay { return .part(1) }
        return shown(at: now).map { $0.failed ? .broken : $0.part.map(Line.part) ?? .busy }
    }

    // MARK: what to tell

    private var due: Double? { end.map { max($0.well ? (whole ?? -.infinity) + Self.pause : -.infinity, told + Self.rest) } }
    /// Whether it went well, once it is time to say so.
    func news(at now: Moment) -> Bool? { due.map { $0 <= now.awake } == true ? end?.well : nil }
    /// The effect has been played, or never will be.
    mutating func tell(at now: Moment, played: Bool) { end = nil; if played { whole = nil; told = now.awake } }

    /// Seconds until something here changes by itself. What is waiting to be told is not in it: that is up to who can see it.
    func next(at now: Moment) -> Double? {
        var all = self.all.map { $0.failed ? $0.heard.real + Self.recent - now.real : $0.heard.awake + Self.silence - now.awake }
        all += self.all.filter(\.failed).map { $0.heard.awake + Self.fresh - now.awake }.filter { $0 > 0 }
        if let whole { all.append(whole + Self.stay - now.awake) }
        if let end { all.append(end.at.real + Self.recent - now.real) }
        if let due, due > now.awake { all.append(due - now.awake) }
        return all.min().map { max($0, 0) }
    }

    // MARK: words

    /// What a job can say: how far it is, "busy" when it can't tell, or how it ended.
    enum News: Equatable {
        case at(Double), busy, done, fail, stop

        init(_ text: String) throws {
            guard text.utf8.count <= 40 else { throw Self.odd }
            var s = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let word = ["busy": News.busy, "done": .done, "fail": .fail, "stop": .stop][s] { self = word; return }
            if s.hasSuffix("%") { s.removeLast() }
            guard s.first?.isNumber == true, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }), let n = Double(s) else { throw Self.odd }
            guard n <= 100 else { throw Problem("Το ποσοστό είναι από 0 έως 100.", "A percentage is from 0 to 100.") }
            self = .at(n / 100)
        }
        private static var odd: Problem { Problem("Η πρόοδος γράφεται σαν 40, ή busy, done, fail, stop.", "Progress is written like 40, or busy, done, fail, stop.") }
    }

    /// Any program can send a name and it is shown in the menu, so it stays short and plain: letters, digits, spaces, dots and dashes.
    static func name(_ text: String) throws -> String {
        guard text.utf8.count <= 400 else { throw long }
        let s = text.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespaces)
        guard (1...40).contains(s.unicodeScalars.count) else { throw long }
        guard s.unicodeScalars.allSatisfy({ c in
            switch c.properties.generalCategory { case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .otherLetter, .decimalNumber: true; default: " ._-".unicodeScalars.contains(c) }
        }) else { throw Problem("Το όνομα θέλει μόνο γράμματα, αριθμούς, κενά, τελείες και παύλες.", "A name takes only letters, digits, spaces, dots and dashes.") }
        return s
    }
    private static var long: Problem { Problem("Το όνομα θέλει από 1 έως 40 χαρακτήρες.", "A name takes 1 to 40 characters.") }

    /// What came from another program, if it can be read. Something odd in any of it leaves all of it out.
    static func received(_ word: Any?, _ info: [AnyHashable: Any]?) -> (news: News, name: String)? {
        guard let word = word as? String, let news = try? News(word) else { return nil }
        guard let given = info?["name"] else { return (news, "") }
        return (given as? String).flatMap { try? Jobs.name($0) }.map { (news, $0) }
    }
}

extension Jobs.Job {
    /// "build: 40%".
    var text: String {
        let how = failed ? t("απέτυχε", "failed") : part.map { "\(Int($0 * 100 + 0.000_001))%" } ?? t("σε εξέλιξη", "working")
        return name.isEmpty ? how : "\(name): \(how)"
    }
}
