// Where jobs turn up in the menu, and the one setting their line has of its own.
import AppKit
import SwiftUI

struct ProgressPanel: View {
    @AppStorage("progressLine") private var line = true
    var body: some View {
        Panel { SwitchRow(title: t("Γραμμή όσο προχωρά μια δουλειά", "A line while a job gets on"), note: t("Γεμίζει στο κάτω μέρος της οθόνης, όταν ένα script ή ένα AI λέει πόσο προχώρησε", "It fills along the bottom of the screen when a script or an AI says how far it is"), on: $line) }
    }
}

extension App {
    /// Their part of the menu: what runs, and a way not to see it. There is nothing of it while nothing runs.
    func progressMenu(in menu: NSMenu) {
        let all = Jobkeeper.shared.listed
        guard let first = all.first else { return }
        let inner = NSMenu()
        func add(_ title: String, _ name: String?) {
            let i = inner.addItem(withTitle: title, action: #selector(hideJob), keyEquivalent: "")
            i.target = self; i.representedObject = name
            i.toolTip = t("Κρύβει μόνο το φως της. Η δουλειά συνεχίζει.", "Hides only its light. The job goes on.")
        }
        for j in all { add(t("Απόκρυψη: \(j.text)", "Hide \(j.text)"), j.name) }
        if all.count > 1 { inner.addItem(.separator()); add(t("Απόκρυψη όλων", "Hide all"), nil) }
        menu.addItem(withTitle: all.count == 1 ? t("Πρόοδος: \(first.text)", "Progress: \(first.text)") : t("Πρόοδος: \(all.count) δουλειές", "Progress: \(all.count) jobs"), action: nil, keyEquivalent: "").submenu = inner
    }

    @objc func hideJob(_ i: NSMenuItem) { Jobkeeper.shared.hide(i.representedObject as? String) }
}
