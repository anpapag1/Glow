// The scripts, on the rules page: what each one is, the button that lets it run, and how it is doing.
import SwiftUI

struct ScriptCards: View {
    let rule: (Script) -> Void           // make a rule with this one
    @ObservedObject private var scripts = Scripts.shared
    @ObservedObject private var rules = Rules.shared
    @State private var deleting: Script?

    var body: some View {
        if !scripts.all.isEmpty {
            Text("Scripts").font(.system(size: 13, weight: .semibold)).padding(.top, 6)
            // The newest first, and none moves when it is allowed.
            ForEach(scripts.all.reversed()) { s in
                Card(script: s, used: rules.parts.contains { $0.when.kind == .script && $0.when.value == s.id }, rule: { rule(s) }, delete: { deleting = s })
            }
            .confirmationDialog(t("Να σβηστεί το script «\(deleting?.name ?? "")»;", "Delete the script “\(deleting?.name ?? "")”?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { s in
                Button(t("Διαγραφή", "Delete"), role: .destructive) { scripts.remove(s.id) }
            } message: { _ in Text(t("Οι κανόνες του μένουν, χωρίς να παίζουν.", "Its rules stay, and don't play.")) }
        }
    }

    private struct Card: View {
        let script: Script, used: Bool, rule: () -> Void, delete: () -> Void
        @ObservedObject private var scripts = Scripts.shared
        #if TOOLS
        @State private var code = P.defaults.bool(forKey: "opened")        // for a picture of it
        #else
        @State private var code = false
        #endif
        @State private var notes = false
        @State private var seen: String?                 // of the text whose code was opened; only that one can be allowed
        @State private var moved = false                 // it changed while it was open

        private var allowed: Bool { scripts.isAllowed(script.id) }
        private var now: Scripts.Status? { scripts.status[script.id] }

        var body: some View {
            Panel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "scroll").font(.system(size: 14)).foregroundStyle(allowed ? AnyShapeStyle(Skin.accent) : AnyShapeStyle(.orange)).accessibilityHidden(true)
                        Text(script.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        if !allowed {
                            Text(scripts.changed(script.id) ? t("Άλλαξε", "Changed") : t("Νέο script", "New script")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                        } else {
                            Menu {
                                Button(t("Νέος κανόνας με αυτό", "New rule with it"), action: rule)
                                Button(t("Μην το επιτρέπεις πια", "Stop allowing it")) { scripts.forbid(script.id) }
                                Divider()
                                Button(t("Διαγραφή", "Delete"), action: delete)
                            } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(script.name)", "Options for \(script.name)"))
                        }
                    }
                    note(script.about, .primary)
                    if allowed { state } else {
                        note(t("Έτσι το περιγράφει αυτός που το έγραψε.", "That is how whoever wrote it describes it."), .secondary)
                        note(scripts.changed(script.id) ? t("Άλλαξε από τότε που το επέτρεψες, και δεν τρέχει μέχρι να το ξαναδείς.", "It has changed since you allowed it, and doesn't run until you look again.")
                             : t("Δεν έχει τρέξει. Ένα script μπορεί να κάνει ό,τι κι εσύ σε αυτό το Mac: να διαβάσει και να σβήσει αρχεία, και να βγει στο ίντερνετ. Επίτρεψέ το αν ξέρεις από πού ήρθε.",
                                 "It hasn't run. A script can do anything you can on this Mac: read and delete files, and go online. Allow it if you know where it came from."), .orange)
                    }
                    DisclosureGroup(isExpanded: $code) {
                        text(marked(script.code.trimmingCharacters(in: .newlines)))
                        if script.code.unicodeScalars.contains(where: odd) {
                            note(t("Ό,τι έχει πορτοκαλί φόντο δεν είναι απλός χαρακτήρας, όσο κι αν του μοιάζει.", "Anything on an orange background is not a plain character, however much it looks like one."), .secondary)
                        }
                    } label: { Text(t("Δες τον κώδικα (\(lines) γραμμές)", "Read the code (\(lines) lines)")).font(.system(size: 12)) }
                    if allowed, let n = now?.notes, !n.isEmpty {
                        DisclosureGroup(isExpanded: $notes) { text(AttributedString(n.joined(separator: "\n"))) } label: { Text(t("Σημειώσεις", "Notes")).font(.system(size: 12)) }
                    }
                    if !allowed {
                        HStack {
                            if seen != script.hash {
                                note(moved ? t("Άλλαξε όσο το κοίταζες. Άνοιξε ξανά τον κώδικα.", "It changed while you were looking. Open the code again.")
                                     : t("Άνοιξε τον κώδικα για να το επιτρέψεις.", "Open the code to allow it."), moved ? .orange : .secondary)
                            }
                            Spacer()
                            Button(t("Διαγραφή", "Delete"), action: delete)
                            // Of the text that was opened here, and of no other.
                            Button(t("Επίτρεψέ το", "Allow")) { if let seen { scripts.allow(script.id, hash: seen) } }.buttonStyle(.borderedProminent).tint(Skin.accent).disabled(seen != script.hash)
                        }
                        .controlSize(.small)
                    } else if !used || now?.state == .failed {
                        HStack {
                            Spacer()
                            if now?.state == .failed { Button(t("Δοκίμασε ξανά", "Try again")) { scripts.again(script.id) } }
                            if !used { Button(t("Νέος κανόνας με αυτό", "New rule with it"), action: rule) }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.vertical, 12)
                .onAppear { if code { seen = script.hash } }
                .onChange(of: code) { _, open in seen = open ? script.hash : nil; if open { moved = false } }
                .onChange(of: script.hash) { _, _ in moved = moved || code; code = false; seen = nil }
            }
        }

        private func odd(_ c: Unicode.Scalar) -> Bool { !c.isASCII && !c.properties.isAlphabetic && c.properties.numericType == nil }

        /// Signs that aren't the plain ones can pass for them, so they stand out.
        private func marked(_ s: String) -> AttributedString {
            var out = AttributedString(), run = "", strange = false
            func add() {
                var piece = AttributedString(run)
                if strange { piece.backgroundColor = .orange.opacity(0.45) }
                out.append(piece); run = ""
            }
            for c in s {
                let now = c.unicodeScalars.contains(where: odd) && !c.isLetter
                if now != strange { add(); strange = now }
                run.append(c)
            }
            add()
            return out
        }

        private var lines: Int { script.code.split(separator: "\n", omittingEmptySubsequences: false).count - (script.code.hasSuffix("\n") ? 1 : 0) }

        @ViewBuilder private var state: some View {
            if let now, now.state == .failed {
                note(t("Σταμάτησε. ", "Stopped. ") + (now.error ?? "") + (now.notes.last.map { "\n" + $0 } ?? ""), .orange)
            } else if let now {
                note([t("Τρέχει", "Running"), now.said.map { on in t("τελευταίο: \(on ? "on" : "off"), \(clock(now.at ?? Date()))", "last: \(on ? "on" : "off"), \(clock(now.at ?? Date()))") },
                      now.cpu.map { t("επεξεργαστής \($0.formatted())%", "processor \($0.formatted())%") }].compactMap { $0 }.joined(separator: " · "), .secondary)
                if now.heavy == true { note(t("Καίει πολύ επεξεργαστή. Ζήτα από το AI να κοιτάζει πιο αραιά.", "It uses a lot of the processor. Ask the AI to look less often."), .orange) }
            } else {
                note(!P.livingLight ? t("Δεν τρέχει όσο τα εφέ είναι σε παύση.", "Doesn't run while the effects are paused.")
                     : t("Δεν τρέχει: κανένας ανοιχτός κανόνας δεν το περιμένει.", "Not running: no rule that is on waits for it."), .secondary)
            }
        }

        private func note(_ s: String, _ colour: Color) -> some View {
            Text(s).font(.system(size: 11)).foregroundStyle(colour).fixedSize(horizontal: false, vertical: true)
        }

        private func text(_ s: AttributedString) -> some View {
            ScrollView {
                Text(s).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(8)
            }
            .frame(maxHeight: 280).background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).padding(.top, 4)
        }
    }
}
