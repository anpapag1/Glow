#if TOOLS
import Foundation

extension Tests {
    static func freeSpace() {
        let twenty = SpaceRules.Limit(id: "a", gigabytes: 20), fifty = SpaceRules.Limit(id: "b", gigabytes: 50)
        /// Looks at one reading after another, and plays whatever is due.
        func live(_ all: [SpaceRules.Limit], _ free: [Double], _ rules: inout SpaceRules) -> [String] {
            free.map { f in let due = rules.due(all, free: f); rules.played(due); return due.map(\.id).joined(separator: "+") }
        }
        func fresh(_ all: [SpaceRules.Limit], _ free: [Double]) -> [String] { var r = SpaceRules(); return live(all, free, &r) }
        check(fresh([twenty], [30, 20, 19.99, 19, 5]) == ["", "", "a", "", ""], "once per fall")
        check(fresh([twenty], [19, 20.5, 19.9, 21.9, 19]) == ["a", "", "", "", ""], "it repeats at the edge")
        check(fresh([twenty], [19, 22, 19]) == ["a", "", "a"], "a second fall")
        check(fresh([fifty, twenty], [60, 45, 15]) == ["", "b", "a"] && fresh([fifty, twenty], [60, 15, 15]) == ["", "a+b", ""], "two amounts, the lowest first")
        check(SpaceRules.enough(5) == 7 && SpaceRules.enough(20) == 22 && SpaceRules.enough(500) == 550, "how much has to come back")

        // Offered again until it has been seen: in full screen, in a call, while locked.
        var rules = SpaceRules()
        check(rules.due([twenty], free: 10) == [twenty] && rules.due([twenty], free: 10) == [twenty], "one that couldn't be seen is lost")
        rules.played([twenty])
        // Closed and opened again: nothing twice, unless it has risen and fallen meanwhile or the amount is another.
        var again = SpaceRules(rules.told)
        check(again == rules && again.due([twenty], free: 10).isEmpty, "it plays at every start")
        check(again.due([.init(id: "a", gigabytes: 15)], free: 10).count == 1, "another amount")
        check(again.told.isEmpty && again.due([], free: 10).isEmpty, "a rule that is gone is still remembered")

        for v in ["5", "20", "37", "1000"] { check(When(.diskspace, v).problem == nil, "\(v) GB is refused") }
        for v in ["", "4", "1001", "+20", "020", "20.5", "x", "-5"] { check(When(.diskspace, v).problem != nil, "\(v) GB is accepted") }
        check(!When(.diskspace, "20").hasEnd && When(.diskspace, "20").text.contains("20 GB"), "what a rule for free space says")

        // The real disk. What can be purged counts as free, so it is never less than what is empty now.
        let free = FreeSpace.available(), empty = (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityKey]))?.volumeAvailableCapacity.map { Double($0) / 1e9 }
        check(free != nil && empty != nil && free! > 0 && free! >= empty! - 1, "free space: \(free ?? -1), empty: \(empty ?? -1)")
    }
}
#endif
