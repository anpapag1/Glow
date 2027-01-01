// Where the timer is started, and the one setting it has of its own.
import AppKit
import SwiftUI

struct TimerPanel: View {
    @AppStorage("timerLine") private var line = true
    var body: some View {
        Panel { SwitchRow(title: t("Γραμμή όσο τρέχει", "A line while it runs"), note: t("Ένα αχνό φως στην άκρη της οθόνης που μικραίνει όσο περνά η ώρα", "A faint light round the screen's edge that gets shorter as time passes"), on: $line) }
    }
}

extension App {
    /// Its part of the menu: lengths to start with, or what is left.
    func timerMenu(in menu: NSMenu) {
        if let r = Timekeeper.shared.rounds { roundsMenu(r, in: menu); return }
        let inner = NSMenu(), left = Timekeeper.shared.left
        func add(_ title: String, _ action: Selector?, _ order: String? = nil) {
            let i = inner.addItem(withTitle: title, action: action, keyEquivalent: "")
            i.target = self; i.representedObject = order
        }
        if let end = Timekeeper.shared.end {
            add(t("Τέλος: \(clock(end))", "Ends at \(clock(end))"), nil)
            add(t("5 λεπτά ακόμα", "Add 5 minutes"), #selector(orderTimer), "+5m")
            add(t("Σταμάτημα", "Stop"), #selector(orderTimer), "stop")
        } else {
            for m in Countdown.usual { add(t("\(m) λεπτά", "\(m) minutes"), #selector(orderTimer), "\(m)m") }
            inner.addItem(.separator())
            add(t("Άλλη διάρκεια…", "Another length…"), #selector(askTimer))
            add(t("Γύροι συγκέντρωσης (\(P.rounds.work)/\(P.rounds.rest))", "Focus rounds (\(P.rounds.work)/\(P.rounds.rest))"), #selector(orderTimer), "rounds")
        }
        let title = left.map { t("Χρονοδιακόπτης: \(Countdown.words($0))", "Timer: \(Countdown.words($0)) left") } ?? t("Χρονοδιακόπτης", "Timer")
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = inner
    }

    @objc func orderTimer(_ i: NSMenuItem) { (i.representedObject as? String).flatMap { try? Countdown.Order($0) }.map(Timekeeper.shared.obey) }

    /// Asks again, saying why, until it can be read.
    @objc func askTimer() {
        let a = NSAlert(), field = NSTextField(frame: CGRect(x: 0, y: 0, width: 220, height: 24))
        a.messageText = t("Για πόση ώρα;", "For how long?")
        a.informativeText = t("Λεπτά, ή κάτι σαν 1h30m ή 90s.", "Minutes, or something like 1h30m or 90s.")
        a.addButton(withTitle: t("Έναρξη", "Start")); a.addButton(withTitle: t("Άκυρο", "Cancel"))
        field.placeholderString = "15"; field.setAccessibilityLabel(a.messageText)
        a.accessoryView = field
        NSApp.activate(ignoringOtherApps: true)
        a.window.initialFirstResponder = field
        while a.runModal() == .alertFirstButtonReturn {
            do {
                let order = try Countdown.Order(field.stringValue)
                if case .start = order { Timekeeper.shared.obey(order); return }
            } catch { a.informativeText = (error as? Problem)?.text ?? "" }
        }
    }
}
