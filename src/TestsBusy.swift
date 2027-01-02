#if TOOLS
// Who may play in a call and in the quiet hours, stepped through without a camera or a clock.
import Foundation

extension Tests {
    static func busy() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Athens")!
        func at(_ d: Int, _ h: Int, _ m: Int = 0, _ s: Int = 0, month: Int = 6) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m, second: s))! }
        typealias Hours = Quiet.Hours
        let night = Hours(from: "22:00", to: "07:00"), lunch = Hours(from: "13:00", to: "14:30")

        // The hours: the first minute counts, the last doesn't, and midnight changes nothing.
        for (now, end) in [(at(1, 21, 59, 59), nil), (at(1, 22), at(2, 7)), (at(1, 23, 59, 59), at(2, 7)), (at(2, 0), at(2, 7)), (at(2, 6, 59, 59), at(2, 7)), (at(2, 7), nil), (at(2, 12), nil)] {
            check(night.end(at: now, calendar: cal) == end, "quiet at night, \(now): \(String(describing: night.end(at: now, calendar: cal)))")
        }
        for (now, end) in [(at(1, 12, 59), nil), (at(1, 13), at(1, 14, 30)), (at(1, 14, 29, 59), at(1, 14, 30)), (at(1, 14, 30), nil), (at(1, 23), nil), (at(1, 3), nil)] {
            check(lunch.end(at: now, calendar: cal) == end, "quiet at lunch, \(now)")
        }
        check(Hours(from: "00:00", to: "08:00").end(at: at(1, 0), calendar: cal) == at(1, 8) && Hours(from: "18:00", to: "00:00").end(at: at(1, 23, 59), calendar: cal) == at(2, 0), "quiet hours that touch midnight")
        check(Hours(from: "09:00", to: "09:00").end(at: at(1, 9), calendar: cal) == nil, "no time at all counts as quiet hours")
        check(Hours(from: nil, to: "late") == night && Hours(from: "7:05", to: "08:00").from == 425, "reading quiet hours")
        // The same moment in another time zone, as after a flight.
        var york = cal; york.timeZone = TimeZone(identifier: "America/New_York")!
        check(night.end(at: at(1, 23), calendar: cal) != nil && night.end(at: at(1, 23), calendar: york) == nil && night.end(at: at(2, 6), calendar: york) != nil, "quiet hours don't follow the time zone")
        // On this night the clocks go from 3 to 4, so 3:30 doesn't exist.
        let early = Hours(from: "23:00", to: "03:30")
        check(early.end(at: at(29, 2, 59, month: 3), calendar: cal) == at(29, 4, month: 3) && early.end(at: at(29, 4, month: 3), calendar: cal) == nil, "an end that is skipped by the clocks")

        // Who plays, in and out of a call, by day and by night.
        func answers(_ who: Quiet.Asker) -> [Quiet.Answer] {
            [(false, at(1, 12)), (true, at(1, 12)), (false, at(1, 23)), (true, at(1, 23))].map { Quiet.answer(who, call: $0.0, hours: night, now: $0.1, calendar: cal) }
        }
        for (who, wanted) in [(.wanted, [.play, .play, .play, .play]), (.warning, [.play, .play, .drop, .drop]), (.lasting, [.play, .hold, .drop, .drop]), (.passing, [.play, .drop, .drop, .drop])] as [(Quiet.Asker, [Quiet.Answer])] {
            check(answers(who) == wanted, "quiet, \(who): \(answers(who)), not \(wanted)")
            check(Quiet.answer(who, call: false, hours: nil, now: at(1, 23), calendar: cal) == .play, "\(who) is held back with both switches off")
        }
        for k in When.Kind.allCases {
            let wanted: Quiet.Asker = switch k { case .shortcut, .camera, .microphone: .wanted; case .time, .every, .signal, .script: .lasting; default: .passing }
            check(k.asker == wanted, "a rule about \(k) asks as \(k.asker)")
        }

        // After a call: the latest one, once, and only if it isn't old.
        let tea = Rule(id: "tea", name: "", when: When(.every, "50")), build = Rule(id: "build", name: "", when: When(.signal, "build-done"))
        var held = Held()
        check(held.take(at: at(1, 12)) == nil, "something plays after a call that held nothing")
        held.keep(tea, at: at(1, 12)); held.keep(build, at: at(1, 12, 5))
        check(held.take(at: at(1, 12, 10))?.rule == build && held.take(at: at(1, 12, 10)) == nil, "the latest one, once")
        held.keep(tea, at: at(1, 12))
        check(held.take(at: at(1, 12, 15)) == nil && held.take(at: at(1, 12, 1)) == nil, "an old one plays after the call")
        held.keep(tea, at: at(1, 12))
        check(held.take(at: at(1, 11)) == nil, "the clock was put back and one from later plays")
        for (signal, hue, stays) in [("sig", 20, true), ("other", nil, true), ("sig", 10, false), ("sig", nil, false)] as [(String, Int?, Bool)] {
            held.keep(Rule(id: "s", name: "", when: When(.signal, "sig")), hue: 10, at: at(1, 12)); held.clear(signal, hue)
            let then = held.take(at: at(1, 12, 1))
            check((then != nil) == stays && (then == nil || then?.hue == 10), "clearing \(signal) \(hue ?? -1) during a call")
        }
    }

    /// The same through the real gates. Changes the settings, so it runs after `adding`, in the same part.
    /// Nothing can come on the screen: no graphics are loaded, and everything here is held back before that.
    static func quietly() {
        let senses = Senses.shared, rules = Rules.shared, light = LivingLight.shared
        func set(_ v: [String: Any]) { for k in ["quietCalls", "quietHours", "quietFrom", "quietTo"] { P.defaults.set(v[k], forKey: k) } }
        set([:]); P.defaults.removeObject(forKey: "rules"); rules.reload()
        defer { Tools.inCall = false; set([:]); P.defaults.removeObject(forKey: "rules"); rules.reload(); senses.listen() }

        // One listener each, only while something needs it.
        senses.listen()
        check(senses.ears == [nil, nil] && !senses.forCalls, "it listens to the camera or the microphone for nobody")
        try! rules.set(Rule(id: "cam", name: "", when: When(.camera)))
        let first = senses.ears
        check(first[0] != nil && first[1] == nil, "a rule about the camera")
        set(["quietCalls": true]); senses.listen()
        let both = senses.ears
        check(both[0] == first[0] && both[1] != nil, "quiet during calls has a listener of its own, next to the rule's")
        rules.remove("cam")
        check(senses.ears == both, "the rule takes the listener with it")
        set([:]); senses.listen()
        check(senses.ears == [nil, nil], "it goes on listening after it was turned off")

        // Breaks are counted only while something can play.
        try! rules.set(Rule(id: "rest", name: "", when: When(.every, "50"))); senses.listen()
        let counted = Breaks.shared.isCounting
        P.defaults.set(false, forKey: "livingLight")
        check(counted && Breaks.shared.isStale, "breaks aren't counted, or a pause goes unnoticed")
        Breaks.shared.listen()
        check(!Breaks.shared.isCounting && !Breaks.shared.isStale, "breaks are counted while Glow is paused")
        usleep(200_000)
        P.defaults.removeObject(forKey: "livingLight"); Breaks.shared.listen()
        check(Breaks.shared.nextIn.map { abs($0 - 3000) < 0.1 } == true, "after a pause breaks count from somewhere before its end: \(Breaks.shared.nextIn ?? 0)")
        // In a call: a signal waits, an app opening doesn't matter, a full battery is offered again.
        try! rules.set(Rule(id: "sig", name: "", when: When(.signal, "done"))); try! rules.set(Rule(id: "app", name: "", when: When(.app, "a.b")))
        Tools.inCall = true
        check(Busy.shared.answer(.passing) == .play && Busy.shared.reason == nil, "a call counts with the switch off")
        set(["quietCalls": true])
        check(rules.happened(.signal, "done") && !rules.happened(.app, "a.b"), "rules in a call")
        check(!light.hearsRules && !light.battery(.full) && IslandController.shared?.quietForLight == true && Busy.shared.reason != nil, "the gates in a call")
        check([.wanted, .warning].allSatisfy { Busy.shared.answer($0) == .play }, "what plays in a call")

        // One that waits for an answer isn't kept a second time: it comes again by itself, unless it is answered.
        var ask = Rule(id: "ask", name: "", when: When(.signal, "ask")); ask.untilAnswered = true
        check(Busy.shared.keeps(Rule(id: "x", name: "", when: ask.when)) && !Busy.shared.keeps(ask), "a question is kept for after the call as well")
        Busy.shared.clear("ask", hue: nil)
        // An app's sound waits the same way, and silence is its answer. Another app's silence isn't.
        var rings = Rule(id: "rings", name: "", when: When(.plays, "a.timer")); rings.untilAnswered = true
        try! rules.set(rings)
        Senses.shared.app(.plays, "a.timer", true); check(Answers.shared.waiting, "a sound that goes on doesn't wait")
        Senses.shared.app(.plays, "b.timer", false); Answers.shared.clear("a.timer", hue: nil); check(Answers.shared.waiting, "something else ends a sound")
        Senses.shared.app(.plays, "a.timer", false); check(!Answers.shared.waiting, "a sound that stopped still waits")
        rings.untilAnswered = false; try! rules.set(rings)
        Senses.shared.app(.plays, "a.timer", true); check(!Answers.shared.waiting, "a sound that plays once waits")
        rules.remove("rings")

        // In the quiet hours, in a call or not, nothing waits and the battery's news counts as shown.
        let hour = { (d: Double) -> String in let c = Calendar.current.dateComponents([.hour, .minute], from: Date() + d * 3600); return String(format: "%02d:%02d", c.hour!, c.minute!) }
        set(["quietCalls": true, "quietHours": true, "quietFrom": hour(-1), "quietTo": hour(1)])
        try! rules.set(ask)
        for call in [true, false] {
            Tools.inCall = call
            check(!Answers.shared.heard("ask") && !Answers.shared.waiting, "a question from the quiet hours waits for the morning")
            check(!rules.happened(.signal, "done") && BatteryNews.allCases.allSatisfy(light.battery) && !light.hearsRules && IslandController.shared?.quietForLight == true, "the gates in the quiet hours")
        }
        check(Busy.shared.answer(.wanted) == .play && Busy.shared.reason?.contains(clock(P.quietHours!.end(at: Date())!)) == true, "what plays in the quiet hours")
    }
}
#endif
