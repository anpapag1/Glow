// The battery's page in the settings: its cards, and the levels they wait for.
import SwiftUI

struct BatteryPage: View {
    let battery: Bool, customize: (String) -> Void
    @AppStorage(P.batteryLow) private var low = 20
    @AppStorage(P.batteryCritical) private var critical = 10
    @AppStorage(P.batteryFull) private var full = 100

    var body: some View {
        let now = P.levels                       // what really holds, should something odd have been saved
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 2), spacing: 14) {
            ForEach(Effect.battery(here: battery)) { e in Card(e) { customize(e.id) } }
            if battery {
                Panel {
                    Text(t("Σε ποιο ποσοστό παίζουν", "When they play")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
                    row(t("Χαμηλή", "Low"), BatteryRules.Levels.lows.filter { $0 > now.critical }, now.low) { low = $0 }
                    PanelLine()
                    row(t("Πολύ χαμηλή", "Very low"), BatteryRules.Levels.criticals.filter { $0 < now.low }, now.critical) { critical = $0 }
                    PanelLine()
                    row(t("Γεμάτη", "Full"), BatteryRules.Levels.fulls, now.full) { full = $0 }
                    PanelLine()
                    Text(t("Αν φορτίζεις ως ένα όριο, βάλε το ίδιο στο «Γεμάτη».", "If you charge to a limit, set Full to the same."))
                        .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                }
            }
        }
    }

    private func row(_ title: String, _ steps: [Int], _ now: Int, _ set: @escaping (Int) -> Void) -> some View {
        PanelRow(title: title) {
            Picker(title, selection: Binding(get: { now }, set: set)) { ForEach(steps, id: \.self) { Text("\($0)%").tag($0) } }
                .labelsHidden().controlSize(.small).fixedSize()
        }
    }
}
