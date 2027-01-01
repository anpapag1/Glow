// Where focus rounds are started and seen in the menu, and what can be chosen about them.
import AppKit
import SwiftUI

extension Rounds {
    private func of(_ plan: Plan) -> String { t("\(round) από \(max(plan.count, round))", "\(round) of \(max(plan.count, round))") }

    /// What it is now, for the menu: "Work 2 of 4: 18 min left". Without `left` this part is over.
    func title(left: Double?, _ plan: Plan) -> String {
        switch (part, left.map(Countdown.words)) {
        case (.work, let n?): t("Δουλειά \(of(plan)): \(n)", "Work \(of(plan)): \(n) left")
        case (.rest, let n?): t("Διάλειμμα: \(n)", "Break: \(n) left")
        case (.long, let n?): t("Μεγάλο διάλειμμα: \(n)", "Long break: \(n) left")
        case (.work, nil): t("Ώρα για διάλειμμα", "Time for a break")
        case (_, nil): t("Τέλος διαλείμματος", "The break is over")
        }
    }

    /// What comes next: "then round 3 of 4".
    private func then(_ plan: Plan) -> String {
        guard let n = next(plan) else { return t("μετά τέλος", "then it's done") }
        return n.part == .work ? t("μετά γύρος \(n.of(plan))", "then round \(n.of(plan))") : t("μετά διάλειμμα \(plan.minutes(n.part)) λεπτά", "then a break of \(plan.minutes(n.part)) min")
    }

    /// When it ends, or what the next part is waiting for.
    func note(end: Date?, paused: Bool, _ plan: Plan) -> String {
        if let end { return t("Τέλος: \(clock(end)), \(then(plan))", "Ends at \(clock(end)), \(then(plan))") }
        if paused { return t("Συνεχίζει μόλις ανάψουν τα εφέ", "Goes on once the effects are on again") }
        return part == .work ? t("Το διάλειμμα ξεκινά μόλις βγεις από την πλήρη οθόνη", "The break starts when you leave full screen") : t("Ο γύρος ξεκινά μόλις επιστρέψεις", "The round starts when you're back")
    }

    /// The way on to the next part; nil after the last, where stopping does the same.
    func skip(_ plan: Plan) -> String? {
        next(plan).map { $0.part == .work ? t("Έναρξη γύρου \($0.round)", "Start round \($0.round)") : t("Διάλειμμα τώρα", "Take the break now") }
    }
}

extension App {
    /// The timer's part of the menu while focus rounds run.
    func roundsMenu(_ r: Rounds, in menu: NSMenu) {
        let inner = NSMenu(), keeper = Timekeeper.shared, plan = P.rounds
        func add(_ title: String, _ order: String?) {
            let i = inner.addItem(withTitle: title, action: order == nil ? nil : #selector(orderTimer), keyEquivalent: "")
            i.target = self; i.representedObject = order
        }
        add(r.note(end: keeper.end, paused: !P.livingLight, plan), nil)
        if keeper.left != nil { add(t("5 λεπτά ακόμα", "Add 5 minutes"), "+5m") }
        if let s = r.skip(plan) { add(s, "skip") }
        add(t("Σταμάτημα", "Stop"), "stop")
        menu.addItem(withTitle: r.title(left: keeper.left, plan), action: nil, keyEquivalent: "").submenu = inner
    }
}

struct RoundsPanel: View {
    @AppStorage("roundWork") private var work = Rounds.Plan().work
    @AppStorage("roundBreak") private var rest = Rounds.Plan().rest
    @AppStorage("roundLong") private var long = Rounds.Plan().long
    @AppStorage("roundCount") private var count = Rounds.Plan().count
    @AppStorage("roundsGoOn") private var goesOn = false

    var body: some View {
        Panel {
            minutes(t("Δουλειά", "Work"), $work, Rounds.Plan.works, step: 5)
            PanelLine()
            minutes(t("Διάλειμμα", "Break"), $rest, Rounds.Plan.rests, step: 1)
            PanelLine()
            minutes(t("Μεγάλο διάλειμμα", "Long break"), $long, Rounds.Plan.longs, step: 5)
            PanelLine()
            row(t("Γύροι ως το μεγάλο διάλειμμα", "Rounds before the long break"), $count, Rounds.Plan.counts, step: 1) { "\($0)" }
            PanelLine()
            SwitchRow(title: t("Συνέχεια μετά το μεγάλο διάλειμμα", "Go on after the long break"), note: t("Αλλιώς σταματούν εκεί, με το εφέ του χρονοδιακόπτη", "Otherwise they stop there, with the timer's effect"), on: $goesOn)
        }
    }

    private func minutes(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int) -> some View {
        row(title, value, range, step: step) { t($0 == 1 ? "1 λεπτό" : "\($0) λεπτά", "\($0) min") }
    }

    private func row(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, step: Int, _ words: (Int) -> String) -> some View {
        let now = value.wrappedValue.kept(in: range)
        return PanelRow(title: title) {
            Stepper(value: Binding(get: { now }, set: { value.wrappedValue = $0 }), in: range, step: step) { Text(words(now)).monospacedDigit().foregroundStyle(.secondary) }
                .accessibilityLabel(title).accessibilityValue(words(now))
        }
    }
}
