// What an AI can do with Glow, and the three ways to let it: a message to paste, a connection, and lights for when it works.
import SwiftUI

struct AIPage: View {
    let open: (_ trigger: String) -> Void
    @ObservedObject private var rules = Rules.shared
    @State private var wish = ""
    @State private var copied = false

    /// What people ask for most; pressing one writes it in the box.
    private static let wishes = [
        t("Φτιάξε ένα εφέ με βροχή από φως για όταν βάζω USB", "Make an effect like a rain of light for when I plug in a USB stick"),
        t("Άλλο φως όταν βγαίνει ο φορτιστής από δεξιά", "A different light when the charger comes out on the right"),
        t("Ένα tab «Δουλειά» με φως όταν ανοίγει το Slack", "A tab “Work” with a light when Slack opens"),
        t("Πιο ήρεμα χρώματα σε όλες τις συνδέσεις", "Calmer colours for all the connections"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ask
            heading(t("Μόνιμη σύνδεση", "Stay connected"))
            Panel {
                row("Claude Code", t("Τρέξε την εντολή μία φορά στο Terminal", "Run the command once in Terminal"), "terminal") { CopyButton(title: t("Αντιγραφή εντολής", "Copy the command"), text: MCP.claudeCode) }
                PanelLine()
                row(t("Άλλες εφαρμογές με MCP", "Other apps with MCP"), t("Μπαίνει στο αρχείο ρυθμίσεών τους", "Goes in their settings file"), "puzzlepiece.extension") { CopyButton(title: t("Αντιγραφή JSON", "Copy JSON"), text: MCP.config) }
            }
            heading(t("Φως όταν δουλεύει το Claude Code", "A light while Claude Code works"))
            Panel {
                let ideas = Idea.all.filter { $0.when.kind == .signal }
                ForEach(Array(ideas.enumerated()), id: \.element.name) { i, idea in
                    if i > 0 { PanelLine() }
                    if let r = idea.rule {
                        row(idea.name, t("Βάλε το hook στο ~/.claude/settings.json. Το ίδιο κάνει και για τα δύο", "Put the hook in ~/.claude/settings.json. One does for both"), idea.symbol) {
                            CopyButton(title: t("Αντιγραφή hook", "Copy the hook"), text: MCP.hook(r.when.value, waits: r.untilAnswered))
                            Button(t("Το φως του", "Its light")) { open(r.key) }.controlSize(.small)
                        }
                    } else {
                        row(idea.name, idea.untilAnswered ? t("Ξανά κάθε μισό λεπτό, μέχρι να απαντήσεις", "Again every half a minute until you answer") : t("Μία φορά, μόλις τελειώσει", "Once, as soon as it finishes"), idea.symbol) {
                            Button(t("Προσθήκη", "Add")) { idea.add() }.controlSize(.small).disabled(rules.all.count >= Rules.most).accessibilityLabel(t("Προσθήκη: \(idea.name)", "Add \(idea.name)"))
                        }
                    }
                }
            }
            Text(t("Ένα συνδεδεμένο AI βλέπει και αλλάζει μόνο το Glow: εφέ, κανόνες, tabs, καταστάσεις και ρυθμίσεις. Το Glow δεν στέλνει τίποτα από αυτά στο ίντερνετ. Αν το AI γράψει script, δεν τρέχει πριν το διαβάσεις και το επιτρέψεις.",
                   "A connected AI sees and changes only Glow: effects, rules, tabs, states and settings. Glow sends none of it online. A script it writes doesn't run until you have read and allowed it."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t("Τι θέλεις να φτιάξει;", "What should it make?")).font(.system(size: 13, weight: .semibold))
            TextField(t("Γράψ' το με δικά σου λόγια", "Say it in your own words"), text: $wish, axis: .vertical).lineLimit(2...5).textFieldStyle(.roundedBorder).font(.system(size: 13))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 8)], spacing: 8) {
                ForEach(Self.wishes, id: \.self) { w in
                    Button { wish = w } label: {
                        Text(w).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack {
                Text(t("Μετά κάνε επικόλληση σε όποιο AI θέλεις.", "Then paste it to any AI.")).font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button { copyText(MCP.prompt(wish)); copied = true; DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false } } label: { Label(copied ? t("Αντιγράφηκε", "Copied") : t("Αντιγραφή prompt", "Copy prompt"), systemImage: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.borderedProminent).tint(Skin.accent)
            }
        }
        .padding(14).background(Skin.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.accent.opacity(0.35)))
    }

    private func heading(_ s: String) -> some View { Text(s).font(.system(size: 13, weight: .semibold)).padding(.top, 6) }

    private func row<Control: View>(_ title: String, _ note: String, _ symbol: String, @ViewBuilder _ control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Skin.accent).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13)).lineLimit(1)
                Text(note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            control()
        }
        .padding(.vertical, 9).frame(minHeight: 50)
    }
}

/// Copies, and says so for a moment.
private struct CopyButton: View {
    let title: String, text: String
    @State private var done = false
    var body: some View {
        Button(done ? t("Αντιγράφηκε", "Copied") : title) { copyText(text); done = true; DispatchQueue.main.asyncAfter(deadline: .now() + 2) { done = false } }.controlSize(.small).fixedSize()
    }
}
