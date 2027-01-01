#if TOOLS
import Foundation

extension Tests {
    /// A day at the Mac, in minutes: when someone's hands were on it, when something was being watched, when the screen was locked or dark.
    private struct Day {
        var here: [ClosedRange<Double>], films: [ClosedRange<Double>] = [], shut: [ClosedRange<Double>] = []
        var turns: [BreakCount.Turn], wakes: [Double] = [], lit: [Double] = [], snoozes: [Double] = []
        var late = 0.0                                                // seconds that every timer comes late

        /// Goes from one timer to the next as Breaks does. What played, in whole minutes, and how often Glow looked.
        func live(until end: Double) -> (played: [String], looks: Int) {
            var count = BreakCount(at: 0), now = 0.0, played: [String] = [], looks = 0
            count.follow(turns, at: 0)
            var events = (wakes.map { ($0 * 60, 0) } + lit.map { ($0 * 60, 1) } + snoozes.map { ($0 * 60, 2) }).sorted { $0.0 < $1.0 }
            for _ in 0..<10_000 {
                let timer = [count.nextDue, count.nextLook].compactMap { $0 }.min().map { max($0 + late, now) } ?? .infinity
                if let e = events.first, e.0 <= timer {
                    events.removeFirst(); now = e.0
                    guard now <= end * 60 else { break }
                    switch e.1 { case 0: count.wake(at: now); case 1: count.lit(at: now); default: count.snooze(at: now) }
                    continue
                }
                now = timer
                guard now <= end * 60 else { break }
                let m = now / 60
                let due = count.check(at: now) {
                    looks += 1
                    let last = here.filter { $0.lowerBound <= m }.map { min($0.upperBound, m) }.max() ?? 0
                    return .init(idle: (m - last) * 60, film: films.contains { $0.contains(m) }, shut: shut.contains { $0.contains(m) })
                }
                if let id = due.first { played.append("\(id) \(Int(m))"); count.played(id, at: now) }
            }
            return (played, looks)
        }
    }

    static func breaks() {
        func turn(_ id: String, _ minutes: Double, rests: Bool = true) -> BreakCount.Turn { .init(id: id, step: minutes * 60, rests: rests) }
        let b = turn("b", 50), old = turn("b", 50, rests: false)
        func expect(_ what: String, _ day: Day, until end: Double, _ wanted: [String], looks: Int? = nil) {
            let got = day.live(until: end)
            check(got.played == wanted, "\(what): \(got.played), not \(wanted)")
            if let most = looks { check(got.looks <= most, "\(what): looked \(got.looks) times") }
        }

        expect("working all day", Day(here: [0...160], turns: [b]), until: 160, ["b 50", "b 100", "b 150"], looks: 36)
        expect("timers that come late", Day(here: [0...160], turns: [b], late: 1), until: 160, ["b 50", "b 100", "b 150"])
        expect("as in 0.1.0", Day(here: [0...10], turns: [old]), until: 110, ["b 50", "b 100"], looks: 0)
        expect("nothing to count", Day(here: [0...100], turns: []), until: 100, [], looks: 0)

        // Back at 30: known by 30 at the latest, and a minute before at the earliest.
        expect("away in the middle", Day(here: [0...20, 30...100], turns: [b]), until: 100, ["b 79"])
        expect("five minutes and a bit, between two looks", Day(here: [0...21, 26.2...100], turns: [b]), until: 75, [])
        expect("four minutes of reading", Day(here: [0...20, 24...60], turns: [b]), until: 60, ["b 50"])
        expect("away when it's due", Day(here: [0...44, 60...120], turns: [b]), until: 120, ["b 109"])
        expect("away at the end, the old way", Day(here: [0...44, 60...120], turns: [old]), until: 120, ["b 50", "b 100"])
        expect("gone for good", Day(here: [0...10], turns: [b]), until: 600, [])

        expect("a film", Day(here: [0...5], films: [5...130], turns: [b]), until: 130, ["b 50", "b 100"])
        expect("leaving after a film", Day(here: [0...5, 50...100], films: [5...40], turns: [b]), until: 105, ["b 99"])
        expect("a film that has just ended isn't time away", Day(here: [0...5, 51...60], films: [5...49.5], turns: [b]), until: 60, ["b 50"])
        expect("a film behind a locked screen", Day(here: [0...5], films: [0...300], shut: [6...300], turns: [b]), until: 300, [], looks: 8)

        expect("sleep", Day(here: [0...100], turns: [b, turn("o", 40, rests: false)], wakes: [30]), until: 82, ["o 70", "b 80"])
        expect("locked, then unlocked", Day(here: [0...10, 90...150], shut: [11...90], turns: [b], wakes: [90]), until: 150, ["b 140"], looks: 16)
        expect("a dark screen that is lit again", Day(here: [0...10, 90...150], shut: [12...90], turns: [b], lit: [90]), until: 150, ["b 140"], looks: 17)
        expect("a dark screen that nobody said was lit", Day(here: [0...10, 90...170], shut: [12...90], turns: [b]), until: 170, ["b 165"])
        expect("a screen that was dark for a moment", Day(here: [0...10, 13...60], shut: [12...13], turns: [b], lit: [13]), until: 60, ["b 50"])

        expect("put off", Day(here: [0...120], turns: [b], snoozes: [51]), until: 120, ["b 50", "b 56", "b 106"])
        expect("put off twice", Day(here: [0...70], turns: [b], snoozes: [51, 57]), until: 70, ["b 50", "b 56", "b 62"])
        expect("put off too late", Day(here: [0...70], turns: [b], snoozes: [55.5]), until: 70, ["b 50"])
        expect("put off before anything played", Day(here: [0...60], turns: [b], snoozes: [10]), until: 60, ["b 50"])
        expect("put off, the old way", Day(here: [0...120], turns: [old], snoozes: [51]), until: 120, ["b 50", "b 56", "b 106"])
        expect("put off, then away", Day(here: [0...51, 70...100], turns: [b], snoozes: [51]), until: 100, ["b 50"])
        expect("put off, then asleep", Day(here: [0...100], turns: [b], wakes: [53], snoozes: [51]), until: 100, ["b 50"])
        expect("one at a time", Day(here: [0...60], turns: [turn("a", 50), turn("c", 52)], snoozes: [51, 53]), until: 60, ["a 50", "c 52", "c 58"])

        expect("several at once", Day(here: [0...110], turns: [turn("a", 25), b]), until: 110, ["a 25", "a 50", "a 75", "a 100"])
        expect("one that rests and one that doesn't", Day(here: [0...20, 30...100], turns: [b, turn("o", 45, rests: false)]), until: 100, ["o 45", "b 79", "o 90"])

        // The count hears nothing of the time of day; only a clock that stands still in sleep. After an hour of being held up, the moment has passed.
        var count = BreakCount(at: 1000)
        count.follow([old], at: 1000)
        check(count.check(at: 1000 + 110 * 60) { .init(idle: 0) } == [] && count.nextDue == 1000 + 160 * 60, "a moment that passed long ago still plays")
        count = BreakCount(at: 0)
        count.follow([old], at: 70 * 60)
        check(count.nextDue == 100 * 60, "a new rule isn't counted from the last wake")
        count.follow([turn("b", 30, rests: false)], at: 70 * 60)
        check(count.nextDue == 90 * 60, "other minutes don't count from the last wake")
        count.follow([b], at: 71 * 60)
        check(count.watches && count.nextDue == 100 * 60, "other minutes again")
        count.played("b", at: 72 * 60)
        check(count.offered(at: 76 * 60) == "b" && count.offered(at: 77 * 60) == nil, "how long it can be put off")
        count.follow([], at: 73 * 60)
        check(count.offered(at: 73 * 60) == nil && count.nextDue == nil && count.nextLook == nil, "a rule that was deleted is still offered")

        for (path, dock, film) in [("/Applications/Safari.app/Contents/MacOS/Safari", true, true), ("/Applications/Amphetamine.app/Contents/MacOS/Amphetamine", false, false), ("/usr/bin/caffeinate", false, false), ("/opt/homebrew/bin/stay-awake", false, false),
                                   ("/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU", false, true), ("", false, false)] {
            check(BreakCount.isFilm(path: path, inDock: dock) == film, "who keeps the display awake: \(path)")
        }
        check(BreakCount.app("/Applications/A.app/Contents/Frameworks/A Helper.app/Contents/MacOS/A Helper") == "/Applications/A.app", "the app of a helper")

        func when(_ json: String) -> When? { try? JSONDecoder().decode(When.self, from: Data(json.utf8)) }
        check(when(#"{"kind":"every","value":"50","ends":false}"#)?.afterAway == false, "a rule from 0.1.0 has changed")
        var plain = When(.every, "50")
        check(plain.afterAway && !When(.camera).afterAway, "what a new rule does")
        for on in [true, false] { plain.afterAway = on; check((try? JSONDecoder().decode(When.self, from: JSONEncoder().encode(plain))) == plain, "the option isn't saved") }
    }
}
#endif
