// The settings page for the rules.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RulesPage: View {
    let customize: (Rule) -> Void
    @ObservedObject private var rules = Rules.shared
    @State private var draft: Rule?
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let draft { RuleForm(rule: draft, new: rules.rule(draft.id) == nil) { self.draft = nil }.id(draft.id) }
            else {
                Button { draft = Rule(id: rules.newID(), name: "", when: When(.app)) } label: { Label(t("Νέος κανόνας", "New rule"), systemImage: "plus") }
                    .disabled(rules.all.count >= Rules.most)
            }
            if rules.all.isEmpty, draft == nil {
                Text(t("Κανένας κανόνας ακόμα. Για παράδειγμα: άλλο φως για τον δικό σου δίσκο, ένα διάλειμμα κάθε 50 λεπτά, ή ένα σήμα όταν τελειώσει κάτι στο Terminal.",
                       "No rules yet. For example: a light of its own for your own drive, a break every 50 minutes, or a signal when something in Terminal is done."))
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !rules.all.isEmpty { Panel { ForEach(Array(rules.all.enumerated()), id: \.element.id) { i, r in if i > 0 { PanelLine() }; row(r) } } }
        }
    }

    private func row(_ r: Rule) -> some View {
        HStack(spacing: 12) {
            EffectPreview(effect: r.effect, playing: false).frame(width: 84).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).saturation(r.on ? 1 : 0).opacity(r.on ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.effect.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !r.name.isEmpty { Text(r.when.text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                if r.when.kind == .signal {
                    Button {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(MCP.signalCommand(r.when.value), forType: .string)
                        copied = r.id; DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copied == r.id { copied = nil } }
                    } label: { Text(copied == r.id ? t("Αντιγράφηκε", "Copied") : t("Αντιγραφή εντολής", "Copy the command")).font(.system(size: 11)) }
                        .buttonStyle(.link)
                }
            }
            Spacer(minLength: 4)
            Button { r.effect.play() } label: { Image(systemName: "play.fill").font(.system(size: 11)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(t("Παίξε στην οθόνη", "Play on the screen")).accessibilityLabel(t("Παίξε: \(r.effect.title)", "Play \(r.effect.title)"))
            CustomizeButton(id: r.key, title: r.effect.title) { customize(r) }
            Menu {
                Button(t("Επεξεργασία", "Edit")) { draft = r }
                Button(t("Διαγραφή", "Delete")) { if draft?.id == r.id { draft = nil }; rules.remove(r.id) }
            } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(r.effect.title)", "Options for \(r.effect.title)"))
            Toggle(r.effect.title, isOn: Binding(get: { r.on }, set: { var n = r; n.on = $0; try? rules.set(n) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Skin.accent)
        }
        .padding(.vertical, 10)
    }
}

private struct RuleForm: View {
    @State var rule: Rule
    let new: Bool, done: () -> Void
    @State private var problem: String?
    @State private var devices: [(id: String, name: String)] = []

    private static let names: [(When.Kind, String)] = [(.app, t("Εφαρμογή", "App")), (.device, t("Συγκεκριμένη συσκευή", "One device")), (.camera, t("Κάμερα", "Camera")), (.microphone, t("Μικρόφωνο", "Microphone")),
        (.wifi, "Wi‑Fi"), (.vpn, "VPN"), (.time, t("Ώρα της ημέρας", "Time of day")), (.every, t("Κάθε λίγα λεπτά", "Every so often")), (.signal, t("Σήμα από έξω", "Signal from outside"))]

    var body: some View {
        Panel {
            line(t("Όταν", "When")) {
                Picker(t("Όταν", "When"), selection: Binding(get: { rule.when.kind }, set: { rule.when = Self.fresh($0); problem = nil })) { ForEach(Self.names, id: \.0) { Text($0.1).tag($0.0) } }.labelsHidden().fixedSize()
            }
            if ![.camera, .microphone, .wifi, .vpn].contains(rule.when.kind) { PanelLine(); line(valueTitle) { value } }
            if rule.when.kind == .signal {
                Text(t("Οτιδήποτε μπορεί να τρέξει μια εντολή στέλνει το σήμα. Θα την αντιγράψεις από τη λίστα.", "Anything that can run a command sends it. You can copy the command from the list."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
            }
            if rule.when.hasEnd {
                PanelLine()
                line(t("Παίζει", "Plays")) {
                    Picker(t("Παίζει", "Plays"), selection: $rule.when.ends) { Text(starts).tag(false); Text(ends).tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            PanelLine()
            line(t("Όνομα", "Name")) { TextField(rule.when.text, text: $rule.name).textFieldStyle(.roundedBorder).frame(width: 280) }
            PanelLine()
            HStack {
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange) }
                Spacer()
                Button(t("Άκυρο", "Cancel"), action: done)
                Button(new ? t("Προσθήκη", "Add") : t("Αποθήκευση", "Save"), action: save).buttonStyle(.borderedProminent).tint(Skin.accent)
            }
            .controlSize(.small).frame(height: 46)
        }
        .onAppear(perform: look)
    }

    private func look() { devices = USB.devices() + Headphones.current().sorted().map { ("bt:" + $0, $0) } }

    private static func fresh(_ k: When.Kind) -> When {
        switch k {
        case .time: When(k, "18:00")
        case .every: When(k, "50")
        default: When(k)
        }
    }

    private func save() {
        rule.name = String(rule.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        do {
            // The switch in the list, or an AI, may have changed the rest of it meanwhile.
            Rules.shared.reload()
            var r = rule
            if !new {
                guard let now = Rules.shared.rule(rule.id) else { throw Problem("Ο κανόνας έχει διαγραφεί.", "This rule has been deleted.") }
                r.on = now.on
            }
            try Rules.shared.set(r); done()
        } catch { problem = (error as? Problem)?.text ?? error.localizedDescription }
    }

    private func line(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 10) { Text(title); Spacer(); control() }.font(.system(size: 13)).frame(height: 44)
    }

    private var starts: String {
        switch rule.when.kind {
        case .device, .wifi, .vpn: t("Στη σύνδεση", "On connecting")
        default: t("Στο άνοιγμα", "On opening")
        }
    }
    private var ends: String {
        switch rule.when.kind {
        case .device, .wifi, .vpn: t("Στην αποσύνδεση", "On disconnecting")
        default: t("Στο κλείσιμο", "On closing")
        }
    }

    private var valueTitle: String {
        switch rule.when.kind {
        case .signal: t("Όνομα σήματος", "Signal name")
        case .device: t("Συσκευή", "Device")
        case .app: t("Εφαρμογή", "App")
        case .time: t("Ώρα", "Time")
        default: t("Λεπτά", "Minutes")
        }
    }

    @ViewBuilder private var value: some View {
        switch rule.when.kind {
        case .signal: TextField("build-done", text: $rule.when.value).textFieldStyle(.roundedBorder).frame(width: 200)
        case .device:
            let known = devices.contains { $0.id == rule.when.value } || rule.when.value.isEmpty
            if devices.isEmpty, known { Text(t("Σύνδεσε πρώτα τη συσκευή.", "Connect the device first.")).foregroundStyle(.secondary) }
            else {
                Picker(t("Συσκευή", "Device"), selection: Binding(get: { rule.when.value }, set: { v in rule.when.value = v; rule.when.label = devices.first { $0.id == v }?.name ?? rule.when.label })) {
                    if rule.when.value.isEmpty { Text(t("Διάλεξε…", "Choose…")).tag("") }
                    if !known { Text(rule.when.label ?? rule.when.value).tag(rule.when.value) }
                    ForEach(devices, id: \.id) { Text($0.name).tag($0.id) }
                }.labelsHidden().fixedSize()
            }
            Button(action: look) { Image(systemName: "arrow.clockwise") }.controlSize(.small).help(t("Ανανέωση", "Refresh")).accessibilityLabel(t("Ανανέωση", "Refresh"))
        case .app:
            Menu(rule.when.label ?? (rule.when.value.isEmpty ? t("Διάλεξε…", "Choose…") : rule.when.value)) {
                ForEach(Self.running, id: \.id) { a in Button(a.name) { rule.when.value = a.id; rule.when.label = a.name } }
                Divider()
                Button(t("Άλλη…", "Another…"), action: choose)
            }.fixedSize()
        case .time:
            DatePicker(t("Ώρα", "Time"), selection: Binding(get: {
                Calendar.current.date(bySettingHour: (rule.when.clock ?? 0) / 60, minute: (rule.when.clock ?? 0) % 60, second: 0, of: Date()) ?? Date()
            }, set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); rule.when.value = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }), displayedComponents: .hourAndMinute).labelsHidden()
        default:
            Stepper(value: Binding(get: { Int(rule.when.value) ?? 50 }, set: { rule.when.value = "\($0)" }), in: When.minutes, step: 5) { Text(rule.when.value).monospacedDigit() }
        }
    }

    static var running: [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap { a in a.bundleIdentifier.map { ($0, a.localizedName ?? $0) } }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func choose() {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowedContentTypes = [.application]
        guard p.runModal() == .OK, let u = p.url, let id = Bundle(url: u)?.bundleIdentifier else { return }
        rule.when.value = id; rule.when.label = FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
    }
}
