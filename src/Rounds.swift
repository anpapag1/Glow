// Focus rounds: work, break, work, break, and a longer break after some of them. Here is the order they come in, and when one
// gives way to the next. Holds no clock and asks nothing of the Mac, so it can be stepped through; Timekeeper keeps the time.
//
// A break that nobody notices is no break, and a round nobody is there for is no round. So:
//   - a break starts on time, also behind a locked screen: being away is resting. Full screen is the exception: there the person
//     is still at it and can't be told, so the break waits for the end of it and is then whole.
//   - work starts only when it can be seen and someone is there. Its light plays when the break is over, for those who sit and
//     wait for it, and the time runs from the first touch.
//   - what has waited for an hour is over, and nothing is said about it.
import Foundation

struct Rounds: Codable, Equatable {
    enum Part: String, Codable { case work, rest, long }

    /// What the person has chosen, in minutes.
    struct Plan: Equatable {
        static let works = 5...180, rests = 1...60, longs = 5...120, counts = 1...12
        var work = 25, rest = 5, long = 15, count = 4, goesOn = false
        func minutes(_ p: Part) -> Int { switch p { case .work: work; case .rest: rest; case .long: long } }
        func length(_ p: Part) -> Double { Double(minutes(p)) * 60 }
    }

    var part = Part.work, round = 1
    /// Whether the light of this part has played. The first round needs none: the person has just asked for it.
    var told = true
    private(set) var held: Double?                       // when the work that goes on in full screen was last seen to
    var called: Double?                                  // when the light for work played to an empty chair

    enum CodingKeys: String, CodingKey { case part, round, told }

    static let patience = 3600.0
    /// Someone who touched the Mac this recently is there. Looked at every five seconds, so that no touch is missed.
    static let there = 15.0, glance = 5.0

    /// What comes after this; nil when it was the last. What was changed meanwhile counts from here on.
    func next(_ plan: Plan) -> Rounds? {
        switch part {
        case .work: Rounds(part: round >= plan.count ? .long : .rest, round: round, told: false)
        case .rest: Rounds(round: round + 1, told: false)
        case .long: plan.goesOn ? Rounds(told: false) : nil
        }
    }

    /// Whether its light is still worth playing. At the very end of a break it would only be in the way of the next one.
    func tells(left: Double) -> Bool { !told && left > 30 }

    enum Act: Equatable {
        case wait(Double?)                               // nil: until macOS says that they are back
        case call                                        // play the light for work, and go on waiting
        case begin(late: Double)                         // this is the next part now, and it began so long ago
        case finish(loudly: Bool)
    }

    /// This part has been over for `over` seconds. `idle` is how long ago the Mac was last touched.
    mutating func over(by over: Double, at now: Double, _ sight: Countdown.Sight, idle: Double, _ plan: Plan) -> Act {
        if part == .work {
            let stayed = held != nil, late = held.map { now - $0 } ?? over
            if sight == .fullScreen, late < 60 {         // more than that and the Mac has been asleep since
                held = now
                return over > Self.patience ? .finish(loudly: false) : .wait(Self.glance)
            }
            self = next(plan)!
            return .begin(late: late < 60 && stayed ? 0 : late)
        }
        if over > Self.patience { return .finish(loudly: false) }
        switch sight {
        case .away: return .wait(nil)
        case .fullScreen: return .wait(Self.glance)
        case .busy: return .wait(0.5)
        case .clear: break
        }
        guard var next = next(plan) else { return .finish(loudly: over <= Countdown.recent) }
        guard idle < Self.there else {
            if called != nil { return .wait(Self.glance) }
            called = now
            return .call
        }
        next.told = called.map { now - $0 < 60 } ?? false              // they may have seen it, and then sat down
        self = next
        return .begin(late: 0)
    }
}

extension P {
    static var rounds: Rounds.Plan {
        func n(_ key: String, _ d: Int, _ r: ClosedRange<Int>) -> Int { defaults.object(forKey: key) == nil ? d : defaults.integer(forKey: key).kept(in: r) }
        let d = Rounds.Plan()
        return .init(work: n("roundWork", d.work, Rounds.Plan.works), rest: n("roundBreak", d.rest, Rounds.Plan.rests), long: n("roundLong", d.long, Rounds.Plan.longs),
                     count: n("roundCount", d.count, Rounds.Plan.counts), goesOn: bool("roundsGoOn", false))
    }
}

extension Rounds {
    /// Where its light and the colour of its line are set.
    var card: Effect { part == .work ? .work : .rest }
}
extension Countdown { var card: Effect { rounds?.card ?? .timer } }
