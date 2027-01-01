// When Glow holds back. Busy decides what that means for each effect.
import SwiftUI

struct QuietPage: View {
    @AppStorage("quietFullScreen") private var quiet = true
    @AppStorage("quietCalls") private var calls = false
    @AppStorage("quietHours") private var hours = false
    @AppStorage("quietFrom") private var from = "22:00"
    @AppStorage("quietTo") private var to = "07:00"

    var body: some View {
        Panel {
            SwitchRow(title: t("Ησυχία σε πλήρη οθόνη", "Quiet in full screen"), note: t("Για ταινίες, παιχνίδια και παρουσιάσεις· το ξύπνημα παίζει πάντα", "For films, games and slides; waking up always plays"), on: $quiet)
            PanelLine()
            SwitchRow(title: t("Ησυχία στις κλήσεις", "Quiet during calls"), note: t("Όσο μια εφαρμογή χρησιμοποιεί την κάμερα ή το μικρόφωνο", "While an app is using the camera or the microphone"), on: $calls)
            PanelLine()
            SwitchRow(title: t("Ώρες ησυχίας", "Quiet hours"), note: hours && from == to ? t("Βάλε δύο διαφορετικές ώρες", "Pick two different times") : t("Παίζουν μόνο το ξύπνημα και ό,τι ζητάς εσύ", "Only waking up and what you ask for still play"), on: $hours, warn: hours && from == to)
            if hours {
                HStack(spacing: 10) {
                    Text(t("Από", "From")); TimeOfDay(title: t("Από", "From"), value: $from)
                    Text(t("έως", "to")); TimeOfDay(title: t("Έως", "To"), value: $to)
                    Spacer()
                }
                .font(.system(size: 13)).padding(.bottom, 14)
            }
        }
    }
}

/// A time kept as "22:00".
private struct TimeOfDay: View {
    let title: String
    @Binding var value: String
    var body: some View {
        DatePicker(title, selection: Binding(get: {
            let m = When(.time, value).clock ?? 0
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); value = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }), displayedComponents: .hourAndMinute).labelsHidden()
    }
}
