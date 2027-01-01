#if TOOLS
// The levels of the Mac's battery, and the batteries of mice and keyboards.
import Foundation

extension Tests {
    static func batteryLevels() {
        typealias R = BatteryRules.Reading
        typealias L = BatteryRules.Levels
        func down(_ p: [Int]) -> [R] { p.map { R(percent: $0, plugged: false, charged: false) } }
        func up(_ p: [Int]) -> [R] { p.map { R(percent: $0, plugged: true, charged: $0 >= 100, charging: $0 < 100) } }
        /// Plugged in, and macOS has stopped charging before the battery is full.
        func held(_ p: [Int]) -> [R] { p.map { R(percent: $0, plugged: true, charged: false) } }
        func play(_ rules: inout BatteryRules, _ steps: [R]) -> [String] {
            steps.compactMap { r in rules.news(r).map { rules.shown($0, r); return "\($0)@\(r.percent)" } }
        }
        func expect(_ name: String, _ l: L, from start: R, _ steps: [R], _ wanted: [String]) {
            var rules = BatteryRules(start, l)
            let got = play(&rules, steps)
            check(got == wanted, "battery levels, \(name): \(got), not \(wanted)")
        }
        let early = L(low: 30, critical: 15, full: 80), plain = L()
        check(plain == L(low: 20, critical: 10, full: 100) && plain == L(low: nil, critical: nil, full: nil), "the levels it comes with")
        check(L(low: 10, critical: 20, full: 80) == L(low: nil, critical: nil, full: 80) && L(low: 15, critical: 15, full: 0) == plain && L(low: 99, critical: -5, full: 300) == plain, "levels that make no sense")
        check(L.lows.contains(20) && L.criticals.contains(10) && L.fulls.contains(100), "its own levels aren't offered")

        expect("others", early, from: down([40])[0], down(Array((5...39).reversed())), ["low@30", "critical@15"])
        expect("others, back and forth", early, from: down([40])[0], down([30, 31, 30, 32, 29]), ["low@30"])
        expect("others, opened below", early, from: down([25])[0], down([24, 20, 15]), ["critical@15"])

        // A charge limit. macOS stops there, at times a little before, and never says that it has charged.
        expect("up to the limit", early, from: up([60])[0], up([70, 79, 80]) + held([80, 80, 79, 78]), ["full@80"])
        expect("stopping short of the limit", early, from: up([60])[0], up([70, 78]) + held([78, 78, 77]), ["full@78"])
        expect("stopping long before it", early, from: up([60])[0], up([70]) + held([70, 70]), [])
        expect("plugged in just under it", early, from: down([79])[0], held([78]) + up([78, 79, 80]), ["full@80"])
        expect("opened at the limit", early, from: held([80])[0], held([80, 79, 80]), [])
        expect("opened just under the limit", early, from: held([78])[0], held([78, 79, 78]), [])
        expect("going on past it, once", early, from: up([70])[0], up([80, 90, 100]), ["full@80"])
        expect("the next charge", early, from: up([70])[0], up([80]) + down([60]) + up([61, 80]), ["full@80", "full@80"])
        expect("held at a limit Glow wasn't told of", plain, from: up([70])[0], up([80]) + held([80, 80, 98]), [])
        expect("macOS calls it charged early", plain, from: up([90])[0], [R(percent: 97, plugged: true, charged: true)], ["full@97"])

        let early96 = R(percent: 96, plugged: true, charged: true)          // as an Intel Mac has it
        expect("opened charged, but not at 100", plain, from: early96, [early96, early96], [])

        /// Changes the levels between two stretches.
        func change(_ name: String, from start: R, _ before: [R], to l: L, _ after: [R], _ wanted: [String]) {
            var rules = BatteryRules(start, plain), got = play(&rules, before)
            rules.use(l); got += play(&rules, after)
            check(got == wanted, "battery levels, changed \(name): \(got), not \(wanted)")
        }
        change("to above where it is", from: down([40])[0], down([28]), to: early, down([28, 27, 20, 15]), ["critical@15"])
        change("to both above", from: down([40])[0], down([14]), to: L(low: 50, critical: 15, full: 100), down([14, 13, 5]), ["low@14"])
        change("to below, after the first", from: down([40])[0], down([20, 18]), to: L(low: 15, critical: 5, full: 100), down([17, 15, 10, 5]), ["low@20", "low@15", "critical@5"])
        change("just before it gets there", from: down([40])[0], down([31]), to: early, down([30]), ["low@30"])
        change("to the same", from: down([40])[0], down([20]), to: plain, down([19, 10]), ["low@20", "critical@10"])
        change("to a limit it's past", from: up([60])[0], up([85]), to: early, up([85, 90, 100]), [])
        change("back from a limit", from: up([60])[0], up([85]), to: plain, up([100]), ["full@100"])
        change("and charged afterwards", from: down([40])[0], down([28]), to: early, up([60]) + down([30]), ["low@30"])

        let notes = Effect.battery.map(\.note)
        for n in [P.levels.low, P.levels.critical, GadgetRules.low] { check(notes.contains { $0.contains("\(n)%") }, "no card says \(n)%") }
        check(Effect.battery(here: false).map(\.id) == [Gadgets.key], "a Mac without a battery has the wrong cards")
    }

    static func gadgets() {
        typealias G = GadgetRules.Reading
        func mouse(_ p: Int, charging: Bool = false) -> G { G(id: "m", name: "Magic Mouse", percent: p, charging: charging) }
        func keys(_ p: Int) -> G { G(id: "k", name: "Magic Keyboard", percent: p, charging: false) }
        func expect(_ name: String, from start: [G], _ steps: [[G]], missing: Set<Int> = [], _ wanted: [String]) {
            var rules = GadgetRules(start), got: [String] = []
            for (i, now) in steps.enumerated() {
                let due = rules.news(now)
                guard !due.isEmpty, !missing.contains(i) else { continue }
                rules.shown(due); got.append(due.map { "\($0.id)\($0.percent)" }.joined(separator: "+"))
            }
            check(got == wanted, "mouse and keyboard, \(name): \(got), not \(wanted)")
        }
        expect("running down", from: [mouse(40)], [[mouse(20)], [mouse(15)], [mouse(14)], [mouse(3)]], ["m15"])
        expect("back and forth", from: [mouse(40)], [[mouse(15)], [mouse(17)], [mouse(15)], [mouse(19)], [mouse(14)]], ["m15"])
        expect("charged and down again", from: [mouse(40)], [[mouse(12)], [mouse(13, charging: true)], [mouse(100, charging: true)], [mouse(60)], [mouse(15)]], ["m12", "m15"])
        expect("low on its cable", from: [mouse(40)], [[mouse(10, charging: true)], [mouse(12, charging: true)]], [])
        expect("coming and going", from: [mouse(40)], [[mouse(12)], [], [mouse(12)], [], [mouse(11)]], ["m12"])
        expect("connected later", from: [], [[], [mouse(9)], [mouse(9)]], ["m9"])
        expect("low when Glow opens", from: [mouse(9)], [[mouse(9)], [], [mouse(8)]], [])
        expect("two of them", from: [mouse(40), keys(40)], [[mouse(15), keys(30)], [mouse(14), keys(15)]], ["m15", "k15"])
        expect("two at once", from: [mouse(40), keys(40)], [[mouse(14), keys(12)], [mouse(14), keys(12)]], ["k12+m14"])
        expect("one of them there twice", from: [mouse(40)], [[mouse(14), mouse(14)], [mouse(14), mouse(60)]], ["m14"])
        expect("there twice, once by cable", from: [mouse(40)], [[mouse(14), mouse(14, charging: true)]], [])
        expect("no reading yet", from: [mouse(0)], [[mouse(0)], [mouse(-1)], [mouse(200)], [mouse(50)], [mouse(0)], [mouse(15)]], ["m15"])
        expect("missed behind a film", from: [mouse(40)], [[mouse(15)], [mouse(15)], [mouse(14)]], missing: [0, 1], ["m14"])
        expect("missed, then put on its cable", from: [mouse(40)], [[mouse(15)], [mouse(16, charging: true)], [mouse(80)]], missing: [0], [])
    }
}
#endif
