// The settings page for the rules.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RulesPage: View {
    let customize: (Rule, _ fresh: Bool) -> Void
    @ObservedObject private var rules = Rules.shared
    #if TOOLS
    @State private var draft: Rule? = P.defaults.string(forKey: "draft").flatMap { try? JSONDecoder().decode(Rule.self, from: Data($0.utf8)) }      // for a picture of the form
    #else
    @State private var draft: Rule?
    #endif
    @State private var gone: (rule: Rule, look: Look, place: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let draft { RuleForm(rule: draft, new: rules.rule(draft.id) == nil) { made in self.draft = nil; if let made { customize(made, true) } }.id(draft.id) }
            else {
                Button { draft = Rule(id: rules.newID(), name: "", when: When(.app)) } label: { Label(t("Νέος κανόνας", "New rule"), systemImage: "plus") }
                    .disabled(rules.all.count >= Rules.most)
            }
            if let gone {
                HStack {
                    Text(t("Διαγράφηκε: \(gone.rule.effect.title)", "Deleted: \(gone.rule.effect.title)")).font(.system(size: 12)).lineLimit(1)
                    Spacer()
                    Button(t("Αναίρεση", "Undo"), action: restore).controlSize(.small).disabled(rules.all.count >= Rules.most)
                }
                .newsBox()
            }
            if !rules.all.isEmpty { Panel { ForEach(Array(rules.all.enumerated()), id: \.element.id) { i, r in if i > 0 { PanelLine() }; row(r) } } }
            if draft == nil, !ideas.isEmpty {
                Text(t("Ιδέες", "Ideas")).font(.system(size: 13, weight: .semibold)).padding(.top, 6)
                Panel {
                    ForEach(Array(ideas.enumerated()), id: \.element.name) { i, idea in
                        if i > 0 { PanelLine() }
                        OfferRow(title: idea.name, note: idea.note, symbol: idea.symbol, full: rules.all.count >= Rules.most) { add(idea) }
                    }
                }
            }
        }
    }

    /// Rules ready to add, with their look already chosen.
    private struct Idea { let name: String, note: String, symbol: String, when: When, effect: String?, tones: [Tone]; var untilAnswered = false }
    private static let all = [
        Idea(name: t("Το Claude Code τελείωσε", "Claude Code is done"), note: t("Μετά αντιγράφεις το hook του από τη λίστα", "Then copy its hook from the list"), symbol: "terminal", when: When(.signal, "claude-done"), effect: "pairLight", tones: [Tone(1.0, 0.62, 0.35), Tone(0.95, 0.40, 0.25)]),
        Idea(name: t("Το Claude Code σε χρειάζεται", "Claude Code needs you"), note: t("Ξανά κάθε μισό λεπτό, μέχρι να απαντήσεις. Ίδιο hook", "Again every half a minute until you answer. Same hook"), symbol: "questionmark.bubble", when: When(.signal, "claude-waiting"), effect: BatteryNews.full.key, tones: [Tone(1.0, 0.25, 0.60), Tone(0.60, 0.35, 1.0)], untilAnswered: true),
        Idea(name: t("Ώρα για διάλειμμα", "Take a break"), note: t("Κάθε 50 λεπτά μπροστά στην οθόνη", "Every 50 minutes at the screen"), symbol: "cup.and.saucer", when: When(.every, "50"), effect: Effect.key(.audio), tones: [Tone(0.10, 0.80, 0.85), Tone(0.15, 0.35, 1.0)]),
        Idea(name: t("Η κάμερα είναι ανοιχτή", "The camera is on"), note: t("Μια πράσινη λάμψη στην εγκοπή", "A green glow at the notch"), symbol: "video", when: When(.camera), effect: nil, tones: [Tone(0.25, 0.95, 0.45)]),
        Idea(name: t("Χάθηκε το ίντερνετ", "The internet is down"), note: t("Κόκκινο φως μόλις πέσει η σύνδεση", "A red light as soon as the connection drops"), symbol: "wifi.slash", when: When(.internet, ends: true), effect: Effect.key(.network), tones: [Tone(1.0, 0.25, 0.25), Tone(1.0, 0.45, 0.15)]),
        Idea(name: t("Ένα χρώμα για κάθε γλώσσα", "A colour for each language"), note: t("Για να ξέρεις σε ποια γράφεις, μόλις αλλάξει", "So you know which one you're typing in"), symbol: "keyboard", when: When(.language), effect: nil, tones: []),
        Idea(name: t("Ο δίσκος γεμίζει", "The disk is filling up"), note: t("Μόλις μείνουν λιγότερα από 20 GB", "When less than 20 GB is left"), symbol: "internaldrive", when: When(.diskspace, "20"), effect: Effect.key(.storage), tones: [Tone(1.0, 0.45, 0.15), Tone(1.0, 0.25, 0.25)]),
        Idea(name: t("Τέλος της ημέρας", "End of the day"), note: t("Κάθε μέρα στις 18:00", "Every day at 18:00"), symbol: "sunset", when: When(.time, "18:00"), effect: Effect.key(.audio), tones: [Tone(1.0, 0.45, 0.15), Tone(0.95, 0.20, 0.55)]),
    ]
    private var ideas: [Idea] { Self.all.filter { i in (i.when.kind != .language || KeyboardLanguage.all().count > 1) && !rules.all.contains { $0.when.kind == i.when.kind && (i.when.kind != .signal || $0.when.value == i.when.value) } } }

    private func add(_ i: Idea) {
        if i.when.kind == .language, i.when.value.isEmpty {                  // a rule for each, in colours as far apart as can be
            let all = KeyboardLanguage.all()
            for (n, l) in all.enumerated() { add(Idea(name: l.name, note: "", symbol: "", when: When(.language, l.id, label: l.name), effect: nil, tones: Project.tones(30 + 360 * n / all.count))) }
            return
        }
        var r = Rule(id: rules.newID(), name: i.name, when: i.when); r.untilAnswered = i.untilAnswered
        guard (try? rules.set(r)) != nil else { return }
        var look = Look(); look.effect = i.effect; look.colours = i.tones
        Looks.shared[r.key] = look
    }

    private func delete(_ r: Rule) {
        if draft?.id == r.id { draft = nil }
        gone = (r, Looks.shared[r.key], rules.all.firstIndex { $0.id == r.id } ?? rules.all.count)
        rules.remove(r.id)
    }

    private func restore() {
        guard let g = gone, (try? rules.set(g.rule, at: g.place)) != nil else { return }
        Looks.shared[g.rule.key] = g.look
        gone = nil
    }

    private func row(_ r: Rule) -> some View {
        HStack(spacing: 12) {
            EffectPreview(effect: r.effect, playing: false).frame(width: 84).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).saturation(r.on ? 1 : 0).opacity(r.on ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.effect.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !r.name.isEmpty { Text(r.untilAnswered ? t("Σήμα «\(r.when.value)», μέχρι να απαντήσω", "Signal “\(r.when.value)”, until I answer") : r.when.text).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                if r.when.kind == .signal {
                    HStack(spacing: 12) {
                        CopyLink(title: t("Αντιγραφή εντολής", "Copy the command"), text: MCP.signalCommand(r.when.value))
                        CopyLink(title: t("Hook για το Claude Code", "Hook for Claude Code"), text: MCP.hook(r.when.value, waits: r.untilAnswered))
                    }
                }
            }
            Spacer(minLength: 4)
            Button { r.effect.play() } label: { Image(systemName: "play.fill").font(.system(size: 11)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(t("Παίξε στην οθόνη", "Play on the screen")).accessibilityLabel(t("Παίξε: \(r.effect.title)", "Play \(r.effect.title)"))
            CustomizeButton(id: r.key, title: r.effect.title) { customize(r, false) }
            Menu {
                Button(t("Επεξεργασία", "Edit")) { draft = r }
                if r.untilAnswered { Button(t("Αντιγραφή εντολής για το τέλος", "Copy the command that clears it")) { copyText(MCP.clearCommand(r.when.value)) } }
                Button(t("Διαγραφή", "Delete")) { delete(r) }
            } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(r.effect.title)", "Options for \(r.effect.title)"))
            Toggle(r.effect.title, isOn: Binding(get: { r.on }, set: { var n = r; n.on = $0; try? rules.set(n) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Skin.accent)
        }
        .padding(.vertical, 10)
    }
}

struct RuleForm: View {
    @State var rule: Rule
    let new: Bool, done: (Rule?) -> Void         // with the rule if it was just made
    @State private var problem: String?
    @State private var devices: [(id: String, name: String)] = []
    @State private var languages: [(id: String, name: String)] = []
    @State private var free: Int?                // GB

    /// In groups, each with a line after it.
    private static let names: [[(When.Kind, String)]] = [
        [(.app, t("Εφαρμογή ανοίγει ή κλείνει", "App opens or closes")), (.window, t("Παράθυρο εφαρμογής", "App's window")), (.front, t("Εφαρμογή μπροστά", "App in front")), (.shortcut, t("Συντόμευση πληκτρολογίου", "Keyboard shortcut")), (.capslock, "Caps Lock"), (.language, t("Γλώσσα πληκτρολογίου", "Keyboard language"))],
        [(.device, t("Συγκεκριμένη συσκευή", "One device")), (.sound, t("Έξοδος ήχου", "Sound output")), (.camera, t("Κάμερα", "Camera")), (.microphone, t("Μικρόφωνο", "Microphone"))],
        [(.internet, t("Ίντερνετ", "Internet")), (.wifi, "Wi‑Fi"), (.vpn, "VPN"), (.lowpower, t("Λειτουργία χαμηλής ενέργειας", "Low Power Mode")), (.heat, t("Ζέστη", "Heat")), (.diskspace, t("Ελεύθερος χώρος", "Free space"))],
        [(.time, t("Ώρα της ημέρας", "Time of day")), (.every, t("Κάθε λίγα λεπτά", "Every so often")), (.signal, t("Σήμα ή Συντομεύσεις", "Signal or Shortcuts"))],
    ]

    var body: some View {
        Panel {
            PanelRow(title: t("Όταν", "When")) {
                Picker(t("Όταν", "When"), selection: Binding(get: { rule.when.kind }, set: { rule.when = Self.fresh($0); problem = nil })) { ForEach(Array(Self.names.enumerated()), id: \.offset) { i, group in if i > 0 { Divider() }; ForEach(group, id: \.0) { Text($0.1).tag($0.0) } } }.labelsHidden().fixedSize()
            }
            if rule.when.kind.takesValue { PanelLine(); PanelRow(title: valueTitle) { value } }
            if let help {
                Text(help).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
            }
            if rule.when.kind == .every {
                PanelLine()
                SwitchRow(title: t("Από την αρχή όταν λείψω", "Start again after I've been away"),
                          note: t("Αν δεν αγγίξεις τίποτα για 5 λεπτά. Όσο βλέπεις βίντεο, είσαι εδώ", "After 5 minutes without a key or a movement. Watching a video isn't away"), on: $rule.when.afterAway)
            }
            if rule.when.hasEnd {
                PanelLine()
                PanelRow(title: t("Παίζει", "Plays")) {
                    Picker(t("Παίζει", "Plays"), selection: $rule.when.ends) { Text(starts).tag(false); Text(ends).tag(true) }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            if rule.when.kind == .signal {
                PanelLine()
                SwitchRow(title: t("Μέχρι να απαντήσω", "Until I answer"), note: t("Ξανά κάθε 30 δευτερόλεπτα, έως 10 λεπτά, ή ώσπου να τρέξει η εντολή για το τέλος (μενού ⋯)", "Again every 30 seconds, for up to 10 minutes, or until the command that clears it runs (⋯ menu)"), on: $rule.untilAnswered)
                PanelLine()
                SwitchRow(title: t("Ένα χρώμα για κάθε project", "A colour for each project"), note: t("Αντί για τα χρώματα του κανόνα, όταν η εντολή λέει το project με --project", "Instead of the rule's colours, when the command names the project with --project"), on: $rule.byProject)
            }
            PanelLine()
            PanelRow(title: t("Όνομα", "Name")) { TextField(rule.when.text, text: $rule.name).textFieldStyle(.roundedBorder).frame(width: 280) }
            PanelLine()
            HStack {
                if let problem { Label(problem, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.orange) }
                Spacer()
                Button(t("Άκυρο", "Cancel")) { done(nil) }.keyboardShortcut(.cancelAction)
                Button(new ? t("Επόμενο", "Next") : t("Αποθήκευση", "Save"), action: save).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).tint(Skin.accent)
            }
            .controlSize(.small).frame(height: 46)
        }
        .onAppear(perform: look)
    }

    private func look() {
        devices = USB.devices() + Headphones.current().sorted().map { ("bt:" + $0, $0) }
        languages = KeyboardLanguage.all()
        DispatchQueue.global(qos: .userInitiated).async { let now = FreeSpace.available().map { Int($0) }; DispatchQueue.main.async { free = now } }
    }

    private static func fresh(_ k: When.Kind) -> When {
        switch k {
        case .time: When(k, "18:00")
        case .every: When(k, "50")
        case .diskspace: When(k, "20")
        case .shortcut: When(k, "option+space")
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
            try Rules.shared.set(r); done(new ? r : nil)
        } catch { problem = (error as? Problem)?.text ?? error.localizedDescription }
    }

    private var help: String? {
        switch rule.when.kind {
        case .window: t("Για εφαρμογές που τρέχουν συνέχεια και εμφανίζονται με μια συντόμευση, όπως ένας launcher.", "For apps that are always running and show up when you call them, such as a launcher.")
        case .shortcut: t("Αν τη χρησιμοποιεί και άλλη εφαρμογή, συνεχίζει να δουλεύει κι εκεί. Αλλιώς την κρατάει το Glow.", "If another app has the same global shortcut, it keeps working there. Otherwise Glow keeps the keys to itself.")
        case .signal: t("Το στέλνει η εφαρμογή Συντομεύσεις, με την ενέργεια «Στείλε ένα σήμα», ή οποιαδήποτε εντολή. Την εντολή την αντιγράφεις από τη λίστα.", "Send it from Apple's Shortcuts, with the action “Send a signal”, or by running a command. You can copy the command from the list.")
        case .capslock: t("Αν το Caps Lock αλλάζει γλώσσα στο Mac σου, παίζει μόνο όταν το κρατάς πατημένο και ανάβουν τα κεφαλαία.", "If Caps Lock switches languages on your Mac, this plays only when you hold it down and capitals come on.")
        case .heat: t("Όταν το macOS αρχίζει να κόβει ταχύτητα για να κρυώσει.", "When macOS starts to slow things down to cool off.")
        case .language: t("Παίζει κι όταν την αλλάζει το macOS, καθώς πας από εφαρμογή σε εφαρμογή. Στα πεδία κωδικών, που γυρίζουν μόνα τους στα λατινικά, όχι.", "It also plays when macOS changes it, as you go from app to app. Password fields, which turn to Latin letters by themselves, don't count.")
        case .diskspace: free.map { t("Τώρα έχεις \($0) GB διαθέσιμα. Παίζει μία φορά, και ξανά μόνο αν ελευθερώσεις χώρο και ξαναπέσει.", "You have \($0) GB available now. It plays once, and again only if you free some space and it falls again.") }
        default: nil
        }
    }

    private var starts: String {
        switch rule.when.kind {
        case .window: t("Όταν εμφανίζεται", "When it shows")
        case .front: t("Όταν έρχεται", "When it comes")
        case .device, .wifi, .vpn: t("Στη σύνδεση", "On connecting")
        case .internet: t("Όταν επανέρχεται", "When it is back")
        case .heat: t("Όταν ζεσταίνεται", "When it gets warm")
        case .lowpower, .capslock: t("Όταν ανάβει", "When it comes on")
        default: t("Στο άνοιγμα", "On opening")
        }
    }
    private var ends: String {
        switch rule.when.kind {
        case .window: t("Όταν κρύβεται", "When it hides")
        case .front: t("Όταν φεύγει", "When it leaves")
        case .device, .wifi, .vpn: t("Στην αποσύνδεση", "On disconnecting")
        case .internet: t("Όταν χάνεται", "When it drops")
        case .heat: t("Όταν κρυώνει", "When it cools down")
        case .lowpower, .capslock: t("Όταν σβήνει", "When it goes off")
        default: t("Στο κλείσιμο", "On closing")
        }
    }

    private var valueTitle: String {
        switch rule.when.kind {
        case .signal: t("Όνομα σήματος", "Signal name")
        case .device: t("Συσκευή", "Device")
        case .sound: t("Προς", "To")
        case .app, .window, .front: t("Εφαρμογή", "App")
        case .shortcut: t("Πλήκτρα", "Keys")
        case .time: t("Ώρα", "Time")
        case .language: t("Γλώσσα", "Language")
        case .diskspace: t("Λιγότερα από", "Less than")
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
        case .sound:
            let outputs = Set(Headphones.outputs().map(\.name)).union(rule.when.value.isEmpty ? [] : [rule.when.value]).sorted()
            Picker(t("Προς", "To"), selection: $rule.when.value) {
                Text(t("Οποιαδήποτε συσκευή", "Any device")).tag("")
                ForEach(outputs, id: \.self) { Text($0).tag($0) }
            }.labelsHidden().fixedSize()
        case .language:
            Picker(t("Γλώσσα", "Language"), selection: Binding(get: { rule.when.value }, set: { v in rule.when.label = languages.first { $0.id == v }?.name ?? (v == rule.when.value ? rule.when.label : nil); rule.when.value = v })) {
                Text(t("Οποιαδήποτε", "Any")).tag("")
                // Turned off in System Settings since; the rule waits for it to come back.
                if !rule.when.value.isEmpty, !languages.contains(where: { $0.id == rule.when.value }) { let name = rule.when.label ?? rule.when.value; Text(t("\(name) (κλειστή στο macOS)", "\(name) (turned off in macOS)")).tag(rule.when.value) }
                ForEach(languages, id: \.id) { Text($0.name).tag($0.id) }
            }.labelsHidden().fixedSize()
        case .diskspace:
            Picker(t("Λιγότερα από", "Less than"), selection: $rule.when.value) {
                ForEach(Set([5, 10, 15, 20, 30, 50, 75, 100, 150, 200, 300, 500] + [Int(rule.when.value)].compactMap { $0 }).sorted(), id: \.self) { Text("\($0) GB").tag("\($0)") }
            }.labelsHidden().fixedSize()
        case .shortcut:
            let now = Shortcut(rule.when.value) ?? Shortcut(["option"], "space")
            ForEach(Shortcut.modifiers, id: \.name) { m in
                Toggle(m.sign, isOn: Binding(get: { now.held.contains(m.name) }, set: { on in var s = now; if on { s.held.insert(m.name) } else { s.held.remove(m.name) }; rule.when.value = s.value }))
                    .toggleStyle(.button).accessibilityLabel(m.name)
            }
            Picker(t("Πλήκτρο", "Key"), selection: Binding(get: { now.key }, set: { rule.when.value = Shortcut(now.held, $0).value })) { ForEach(Shortcut.keys, id: \.name) { Text($0.sign).tag($0.name) } }.labelsHidden().fixedSize()
        case .app, .window, .front:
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
            Stepper(value: Binding(get: { Int(rule.when.value) ?? 50 }, set: { rule.when.value = "\($0)" }), in: When.minutes, step: 5) { Text(rule.when.value).monospacedDigit().accessibilityLabel(t("Λεπτά: \(rule.when.value)", "Minutes: \(rule.when.value)")) }
        }
    }

    static var running: [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited && $0.bundleURL?.path.hasPrefix("/System/Library/") == false && $0.bundleURL?.pathExtension == "app" }.compactMap { a in a.bundleIdentifier.map { ($0, a.bundleURL.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? $0) } }
            .reduce(into: [(id: String, name: String)]()) { l, a in if !l.contains(where: { $0.id == a.0 }) { l.append((a.0, a.1)) } }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func choose() {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowedContentTypes = [.application]
        guard p.runModal() == .OK, let u = p.url, let id = Bundle(url: u)?.bundleIdentifier else { return }
        rule.when.value = id; rule.when.label = FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
    }
}
