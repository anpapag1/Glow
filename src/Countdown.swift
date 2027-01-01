// The arithmetic of the timer: how long, how much is left, and when to look again.
// Holds no clock and asks nothing of the Mac, so it can be stepped through.
import Foundation

struct Countdown: Codable, Equatable {
    var end: Date, length: Double                       // seconds; the line is whole at `length`
    var rounds: Rounds?                                 // which part of the focus rounds this is, if it is one

    static let lengths = 10.0...86_400, usual = [5, 10, 25, 50]
    /// After this long the news is old, and nobody is told.
    static let recent = 600.0

    func left(at now: Date) -> Double { min(end.timeIntervalSince(now), length) }     // more than all of it means that the clock was put back

    /// The line gets warmer towards the end: the last minute, or the last fifth of a short one.
    static func warmFor(_ length: Double) -> Double { min(60, length / 5) }
    /// 0 to 1, slowly, and then it stays.
    static func warmth(left: Double, length: Double) -> Double {
        let w = warmFor(length), k = ((w - left) / (w / 3)).kept(in: 0...1)
        return k * k * (3 - 2 * k)
    }

    // MARK: what to do now

    /// Whether the person can see a light now.
    enum Sight { case clear, busy, fullScreen, away }   // busy: another effect is on, or the Mac has just woken; away: locked, asleep or paused
    enum Next: Equatable {
        case wait(Double?)                              // nil: until macOS says that they are back
        case tell, drop
    }

    /// `path` is how far the line's end travels, in points; nil without a line.
    static func next(left: Double, length: Double, _ sight: Sight, path: Double?) -> Next {
        if left <= 0 {
            if -left > recent { return .drop }
            switch sight {
            case .clear: return .tell
            case .busy: return .wait(0.5)
            case .fullScreen: return .wait(5)           // not every film tells macOS when it is over
            case .away: return .wait(nil)
            }
        }
        guard let path else { return .wait(left) }
        switch sight {
        case .away: return .wait(left)
        case .fullScreen: return .wait(min(5, left))
        case .clear, .busy: return .wait(min(pause(left: left, length: length, path: path), left))
        }
    }

    /// Until the line has moved enough to be worth drawing: four points, which its soft end hides.
    static func pause(left: Double, length: Double, path: Double) -> Double {
        let step = (4 * length / path).kept(in: 1...10), warm = warmFor(length)
        if left <= warm { return min(step, 2) }         // its colour changes too
        return left - warm < step ? max(left - warm, 0.5) : step
    }

    // MARK: words

    /// "25m", "1h30m", "90s", or minutes alone.
    static func seconds(_ text: String) -> Double? {
        let s = text.lowercased().filter { $0 != " " }
        guard !s.isEmpty, s.utf8.count <= 12 else { return nil }
        if let n = number(s[...]) { return n * 60 }
        var sum = 0.0, units = [(Character("h"), 3600.0), ("m", 60), ("s", 1)][...], digits = ""
        for c in s {
            if c.isASCII, c.isNumber { digits.append(c); continue }
            guard let n = number(digits[...]), let i = units.firstIndex(where: { $0.0 == c }) else { return nil }
            sum += n * units[i].1; digits = ""
            units = units[(i + 1)...]                   // each once, the largest first
        }
        return digits.isEmpty ? sum : nil
    }
    private static func number(_ s: Substring) -> Double? { !s.isEmpty && s.allSatisfy { $0.isASCII && $0.isNumber } ? Double(s) : nil }

    /// Rounded up, so that it never says 0 while it runs.
    static func words(_ left: Double) -> String {
        let m = Int((left / 60).rounded(.up))
        if left < 60 { return t("λιγότερο από 1 λεπτό", "less than a minute") }
        if m < 60 { return t(m == 1 ? "1 λεπτό" : "\(m) λεπτά", "\(m) min") }
        return m % 60 == 0 ? t("\(m / 60) ώρ.", "\(m / 60) h") : t("\(m / 60) ώρ. \(m % 60) \(m % 60 == 1 ? "λεπτό" : "λεπτά")", "\(m / 60) h \(m % 60) min")
    }

    /// What can be asked of the timer: a length, "+5m", or "stop"; "rounds", or "skip" to the next part of them.
    enum Order: Equatable {
        case start(Double), add(Double), stop, rounds, skip

        init(_ text: String) throws {
            let s = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), more = s.hasPrefix("+")
            if let plain = ["stop": Order.stop, "rounds": .rounds, "skip": .skip][s] { self = plain; return }
            guard let n = Countdown.seconds(more ? String(s.dropFirst()) : s) else {
                throw Problem("Η διάρκεια γράφεται σαν 25m, 1h30m ή 90s.", "A length is written like 25m, 1h30m or 90s.")
            }
            guard more ? n > 0 && n <= Countdown.lengths.upperBound : Countdown.lengths.contains(n) else { throw Problem("Από 10 δευτερόλεπτα έως 24 ώρες.", "From 10 seconds to 24 hours.") }
            self = more ? .add(n) : .start(n)
        }
    }

    /// What is left after an order; nil when there is no timer any more. Adding to one that isn't running does nothing.
    static func obey(_ o: Order, left: Double?, length: Double) -> (left: Double, length: Double)? {
        switch o {
        case .stop, .rounds, .skip: return nil           // the last two are for Timekeeper
        case .start(let n): return (n, n)
        case .add(let n):
            guard let left else { return nil }
            let now = left <= 0 ? left : min(left + n, lengths.upperBound)
            return (now, max(length, now))
        }
    }
}

/// The edge of a screen with rounded corners, from the notch down one side to the middle of the bottom. The other side is its mirror.
struct EdgePath: Equatable {
    var width: Double, height: Double, gap: Double      // gap: half the notch
    static let corner = 12.0, depth = 14.0, fade = 90.0 // fade: how long the line's soft end is

    private var bend: Double { .pi / 2 * Self.corner }
    private var top: Double { width / 2 - gap - Self.corner }
    private var side: Double { height - 2 * Self.corner }
    var length: Double { top + bend + side + bend + width / 2 - Self.corner }
    /// How far the line's end travels.
    var travel: Double { length + Self.fade }

    /// How far a point of the left half is from the edge, and how far along. From the top left.
    func place(_ x: Double, _ y: Double) -> (off: Double, along: Double) {
        let r = Self.corner
        if x < r, y < r { let a = r - x, b = r - y; return (r - (a * a + b * b).squareRoot(), top + atan2(a, b) * r) }
        if x < r, y > height - r { let a = r - x, b = y - height + r; return (r - (a * a + b * b).squareRoot(), top + bend + side + atan2(b, a) * r) }
        if y <= x, y < height / 2 { return (y, top + r - x) }
        if x < height - y { return (x, top + bend + y - r) }
        return (height - y, top + bend + side + bend + x - r)
    }

    /// How lit it is there, 0 to 1, when this part of the time is left.
    func lit(_ along: Double, part: Double) -> Double {
        let end = part * travel
        guard along >= 0, along < end else { return 0 }
        let k = min((end - along) / min(Self.fade, end), 1)              // what is left at the very end is short, but not dim
        return k * k * (3 - 2 * k)
    }
}
