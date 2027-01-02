// The settings page for the rules.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RulesPage: View {
    var target: String?                  // the tab that something is being added to; else the whole library
    let open: (_ trigger: String, _ fresh: Bool) -> Void, show: (_ tab: String) -> Void
    @ObservedObject private var rules = Rules.shared
    @ObservedObject private var board = Board.shared
    #if TOOLS
    @State private var draft: Rule? = P.defaults.string(forKey: "draft").flatMap { try? JSONDecoder().decode(Rule.self, from: Data($0.utf8)) }      // for a picture of the form
    @State private var text: (id: String, rule: Rule?)? = P.defaults.string(forKey: "text").map { _ in ("draft", nil) }
    #else
    @State private var draft: Rule?
    @State private var text: (id: String, rule: Rule?)?      // one that is written, new or not
    #endif
    @State private var gone: (rule: Rule, looks: [String: Look], place: Int, tab: String?)?

    var body: some View {
        let all = Trigger.all.filter { target == nil || board.tab(of: $0.id)?.id != target }
        VStack(alignment: .leading, spacing: 14) {
            if let draft { RuleForm(rule: draft, new: rules.rule(draft.id) == nil) { made in self.draft = nil; if let made { if let target { board.place(made.key, in: target) }; open(made.key, true) } }.id(draft.id) }
            else if let text {
                #if TOOLS
                let given = P.defaults.string(forKey: "text").flatMap { $0 == "new" ? nil : $0 }
                #else
                let given: String? = nil
                #endif
                StepsEditor(id: text.id, old: text.rule, text: given) { made in
                    self.text = nil
                    guard let made, text.rule == nil else { return }
                    if let target { board.place(made.key, in: target) }
                    open(made.key, true)
                }
                .id(text.id)
            } else {
                HStack {
                    Button { draft = Rule(id: rules.newID(), name: "", when: When(.app)) } label: { Label(t("Νέος κανόνας", "New rule"), systemImage: "plus") }
                    Button { text = (rules.newID(), nil) } label: { Label(t("Για προχωρημένους…", "Advanced…"), systemImage: "curlybraces") }
                        .help(t("Γραμμένο σαν κείμενο: συνθήκες, πολλές αφορμές, δικές σου καταστάσεις", "Written as text: conditions, several triggers, states of your own"))
                }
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
            if target != nil {
                list(t("Έτοιμα, χωρίς tab", "Ready, in no tab"), all.filter { board.tab(of: $0.id) == nil })
                offers
                list(t("Σε άλλο tab", "In another tab"), all.filter { board.tab(of: $0.id) != nil })
            } else {
                if draft == nil, text == nil { ScriptCards { s in draft = Rule(id: rules.newID(), name: "", when: When(.script, s.id, label: s.name)) }.disabled(rules.all.count >= Rules.most) }
                list(t("Δικά σου", "Yours"), all.filter { $0.rule != nil })
                list(t("Του Glow", "Glow's own"), all.filter { $0.rule == nil })
                offers
            }
        }
    }

    @ViewBuilder private func list(_ title: String, _ some: [Trigger]) -> some View {
        if !some.isEmpty {
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.top, 6)
            Panel { ForEach(Array(some.enumerated()), id: \.element.id) { i, tr in if i > 0 { PanelLine() }; row(tr) } }
        }
    }

    @ViewBuilder private var offers: some View {
        if draft == nil, text == nil, !ideas.isEmpty {
            Text(t("Ιδέες", "Ideas")).font(.system(size: 13, weight: .semibold)).padding(.top, 6)
            Panel {
                ForEach(Array(ideas.enumerated()), id: \.element.name) { i, idea in
                    if i > 0 { PanelLine() }
                    OfferRow(title: idea.name, note: idea.note, symbol: idea.symbol, full: rules.all.count >= Rules.most) { add(idea) }
                }
            }
        }
    }

    /// Why a rule that waits for a script doesn't play.
    private static func held(_ r: Rule) -> String? {
        let ids = r.parts.filter { $0.when.kind == .script }.map(\.when.value)
        if ids.contains(where: { Scripts.shared.script($0) == nil }) { return t("Το script του έχει σβηστεί.", "Its script has been deleted.") }
        return ids.allSatisfy(Scripts.shared.isAllowed) ? nil : t("Δεν παίζει: περιμένει να επιτρέψεις το script.", "Doesn't play: waiting for you to allow the script.")
    }

    private var ideas: [Idea] { Idea.all.filter { $0.rule == nil } }

    private func add(_ i: Idea) {
        guard let key = i.add(), let target else { return }
        board.place(key, in: target); show(target)
    }

    private func delete(_ r: Rule) {
        if draft?.id == r.id { draft = nil }
        if text?.id == r.id { text = nil }
        let keys = [r.key] + Trigger(r).halves.flatMap { [$0.key, $0.key + "#kept"] }
        gone = (r, Dictionary(uniqueKeysWithValues: keys.map { ($0, Looks.shared[$0]) }), rules.all.firstIndex { $0.id == r.id } ?? rules.all.count, board.tab(of: r.key)?.id)
        rules.remove(r.id)
    }

    private func restore() {
        guard let g = gone, (try? rules.set(g.rule, at: g.place)) != nil else { return }
        for (k, look) in g.looks { Looks.shared[k] = look }
        if let tab = g.tab { board.place(g.rule.key, in: tab) }
        gone = nil
    }

    private func row(_ tr: Trigger) -> some View {
        let tab = board.tab(of: tr.id)
        return HStack(spacing: 12) {
            Image(systemName: tr.symbol).font(.system(size: 15)).foregroundStyle(tab != nil && tr.isOn ? tr.tint : .secondary).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if tr.note != tr.title { Text(tr.note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                if let why = tr.rule.flatMap(Self.held) { Text(why).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(1) }
                if tr.halves.count > 1 {
                    Text(tr.id == Trigger.wake ? t("\(tr.states.count) εφέ εναλλάξ", "\(tr.states.count) effects in turn") : (tr.states.count > 1 ? tr.states.enumerated().map { "\($0.offset + 1) \($0.element.name)" } : []).joined(separator: "  ·  ") + (tr.halves.count > tr.states.count ? (tr.states.count > 1 ? "  ·  " : "") + t("μέσα και έξω", "in and out") : ""))
                        .font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                if let r = tr.rule, r.when.kind == .signal, target == nil {
                    HStack(spacing: 12) {
                        CopyLink(title: t("Αντιγραφή εντολής", "Copy the command"), text: MCP.signalCommand(r.when.value))
                        CopyLink(title: t("Hook για το Claude Code", "Hook for Claude Code"), text: MCP.hook(r.when.value, waits: r.untilAnswered))
                    }
                }
                if let signals = tr.rule?.steps?.signals, !signals.isEmpty, target == nil {
                    HStack(spacing: 12) { ForEach(signals.prefix(4), id: \.self) { s in CopyLink(title: t("Εντολή: \(s)", "Command: \(s)"), text: MCP.signalCommand(s)) } }.lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let target {
                Button(tab == nil ? t("Προσθήκη", "Add") : t("Μεταφορά εδώ", "Move here")) { board.place(tr.id, in: target); tab == nil ? open(tr.id, true) : show(target) }.controlSize(.small)
                    .accessibilityLabel(t("Προσθήκη: \(tr.title)", "Add \(tr.title)"))
            } else {
                if let tab {
                    Button { show(tab.id) } label: { Label(tab.title, systemImage: tab.symbol).font(.system(size: 11)).lineLimit(1) }.controlSize(.small).help(t("Πήγαινε στο tab", "Go to the tab"))
                } else {
                    Menu(t("Βάλ' το σε", "Add to")) { ForEach(board.tabs) { o in Button(o.title) { board.place(tr.id, in: o.id) } } }.controlSize(.small).fixedSize()
                }
                Menu {
                    Button(t("Το φως του", "Its light")) { open(tr.id, false) }
                    if let r = tr.rule {
                        Button(t("Πότε παίζει", "When it plays")) { if r.steps == nil { text = nil; draft = r } else { draft = nil; text = (r.id, r) } }
                        ForEach(r.steps?.cleared ?? [], id: \.self) { s in Button(t("Αντιγραφή εντολής για το τέλος: \(s)", "Copy the command that clears \(s)")) { copyText(MCP.clearCommand(s)) } }
                        if r.untilAnswered, r.when.kind == .signal { Button(t("Αντιγραφή εντολής για το τέλος", "Copy the command that clears it")) { copyText(MCP.clearCommand(r.when.value)) } }
                    }
                    if tab != nil { Button(t("Αφαίρεση από το tab και σβήσιμο", "Remove from tab and turn off")) { board.takeOut(tr.id) } }
                    if let r = tr.rule { Divider(); Button(t("Διαγραφή", "Delete")) { delete(r) } }
                } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(tr.title)", "Options for \(tr.title)"))
            }
        }
        .padding(.vertical, 10)
    }
}

/// Rules ready to add, with their look already chosen.
struct Idea {
    let name: String, note: String, symbol: String, when: When, effect: String?, tones: [Tone]; var untilAnswered = false
    static let all = [
        Idea(name: t("Το Claude Code τελείωσε", "Claude Code is done"), note: t("Μετά αντιγράφεις το hook του από τη λίστα", "Then copy its hook from the list"), symbol: "terminal", when: When(.signal, "claude-done"), effect: "pairLight", tones: [Tone(1.0, 0.62, 0.35), Tone(0.95, 0.40, 0.25)]),
        Idea(name: t("Το Claude Code σε χρειάζεται", "Claude Code needs you"), note: t("Ξανά κάθε μισό λεπτό, μέχρι να απαντήσεις. Ίδιο hook", "Again every half a minute until you answer. Same hook"), symbol: "questionmark.bubble", when: When(.signal, "claude-waiting"), effect: BatteryNews.full.key, tones: [Tone(1.0, 0.25, 0.60), Tone(0.60, 0.35, 1.0)], untilAnswered: true),
        Idea(name: t("Ώρα για διάλειμμα", "Take a break"), note: t("Κάθε 50 λεπτά μπροστά στην οθόνη", "Every 50 minutes at the screen"), symbol: "cup.and.saucer", when: When(.every, "50"), effect: Effect.key(.audio), tones: [Tone(0.10, 0.80, 0.85), Tone(0.15, 0.35, 1.0)]),
        Idea(name: t("Η κάμερα είναι ανοιχτή", "The camera is on"), note: t("Μια πράσινη χορδή στην κάτω άκρη", "A green string along the bottom"), symbol: "video", when: When(.camera), effect: nil, tones: [Tone(0.25, 0.95, 0.45)]),
        Idea(name: t("Χάθηκε το ίντερνετ", "The internet is down"), note: t("Κόκκινο φως μόλις πέσει η σύνδεση", "A red light as soon as the connection drops"), symbol: "wifi.slash", when: When(.internet, ends: true), effect: Effect.key(.network), tones: [Tone(1.0, 0.25, 0.25), Tone(1.0, 0.45, 0.15)]),
        Idea(name: t("Τέλος της ημέρας", "End of the day"), note: t("Κάθε μέρα στις 18:00", "Every day at 18:00"), symbol: "sunset", when: When(.time, "18:00"), effect: Effect.key(.audio), tones: [Tone(1.0, 0.45, 0.15), Tone(0.95, 0.20, 0.55)]),
    ]
    /// The one that is there already, if any.
    @MainActor var rule: Rule? { Rules.shared.all.first { $0.when.kind == when.kind && (when.kind != .signal || $0.when.value == when.value) } }
    /// Adds it, and answers with its card.
    @MainActor @discardableResult func add() -> String? {
        var r = Rule(id: Rules.shared.newID(), name: name, when: when); r.untilAnswered = untilAnswered
        guard (try? Rules.shared.set(r)) != nil else { return nil }
        var look = Look(); look.effect = effect; look.colours = tones
        Looks.shared[r.key] = look
        return r.key
    }
}

struct RuleForm: View {
    @State var rule: Rule
    let new: Bool, done: (Rule?) -> Void         // with the rule if it was just made
    @State private var problem: String?
    @State private var devices: [(id: String, name: String)] = []

    /// In groups, each with a line after it.
    nonisolated private static let names: [[(When.Kind, String)]] = [
        [(.app, t("Εφαρμογή ανοίγει ή κλείνει", "App opens or closes")), (.window, t("Παράθυρο εφαρμογής", "App's window")), (.front, t("Εφαρμογή μπροστά", "App in front")), (.plays, t("Εφαρμογή παίζει ήχο", "App plays sound")), (.awake, t("Εφαρμογή κρατάει ξύπνιο το Mac", "App keeps the Mac awake")), (.shortcut, t("Συντόμευση πληκτρολογίου", "Keyboard shortcut")), (.capslock, "Caps Lock")],
        [(.device, t("Συγκεκριμένη συσκευή", "One device")), (.sound, t("Έξοδος ήχου", "Sound output")), (.camera, t("Κάμερα", "Camera")), (.microphone, t("Μικρόφωνο", "Microphone"))],
        [(.internet, t("Ίντερνετ", "Internet")), (.wifi, "Wi‑Fi"), (.vpn, "VPN"), (.lowpower, t("Λειτουργία χαμηλής ενέργειας", "Low Power Mode")), (.heat, t("Ζέστη", "Heat"))],
        [(.time, t("Ώρα της ημέρας", "Time of day")), (.every, t("Κάθε λίγα λεπτά", "Every so often")), (.signal, t("Σήμα ή Συντομεύσεις", "Signal or Shortcuts")), (.script, t("Το λέει ένα script", "A script says so"))],
    ]

    nonisolated static func title(_ kind: When.Kind) -> String { names.joined().first { $0.0 == kind }?.1 ?? kind.rawValue }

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
                    Picker(t("Παίζει", "Plays"), selection: Binding(get: { rule.both ? 2 : rule.when.ends ? 1 : 0 }, set: { rule.both = $0 == 2; rule.when.ends = $0 == 1 })) {
                        Text(Self.starts(rule.when.kind)).tag(0); Text(Self.ends(rule.when.kind)).tag(1); Text(t("Και τα δύο", "Both")).tag(2)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            if rule.when.kind == .plays || rule.when.kind == .script, rule.when.repeats {
                PanelLine()
                SwitchRow(title: t("Μέχρι να σταματήσει", "Until it stops"), note: rule.when.kind == .script ? t("Ξανά κάθε 30 δευτερόλεπτα ώσπου το script να πει off, έως 10 λεπτά", "Again every 30 seconds until the script says off, for up to 10 minutes")
                          : t("Ξανά κάθε 30 δευτερόλεπτα όσο κρατάει ο ήχος, έως 10 λεπτά. Για χρονόμετρο ή ξυπνητήρι", "Again every 30 seconds while the sound goes on, for up to 10 minutes. For a timer or an alarm"), on: $rule.untilAnswered)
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

    private func look() { devices = USB.devices() + Headphones.current().sorted().map { ("bt:" + $0, $0) } }

    private static func fresh(_ k: When.Kind) -> When {
        switch k {
        case .time: When(k, "18:00")
        case .every: When(k, "50")
        case .shortcut: When(k, "option+space")
        case .script: Scripts.shared.all.first.map { When(k, $0.id, label: $0.name) } ?? When(k)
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
        case .plays: t("Το Glow μαθαίνει ότι παίζει, όχι τι παίζει. Ένας ήχος που έρχεται με ειδοποίηση δεν μετράει, γιατί τον παίζει το macOS.", "Glow learns that it plays, not what. A sound that comes with a notification doesn't count, because macOS plays that one.")
        case .script: Scripts.shared.all.isEmpty ? t("Για ό,τι δεν πιάνει αλλιώς το Glow. Τα script τα γράφει το AI σου (σελίδα AI), και τρέχουν μόνο αφού τα επιτρέψεις.", "For what Glow can't wait for otherwise. Your AI writes the scripts (see the AI page), and they run only once you allow them.")
            : Scripts.shared.isAllowed(rule.when.value) ? nil : t("Δεν το έχεις επιτρέψει ακόμα, οπότε ο κανόνας δεν θα παίξει. Το κουμπί είναι στη λίστα των κανόνων.", "You haven't allowed it yet, so the rule won't play. The button is in the list of rules.")
        case .awake: t("Για ό,τι δεν αφήνει το Mac ή την οθόνη να κοιμηθεί. Το τέλος φαίνεται μετά από 4 δευτερόλεπτα.", "For tools that keep a Mac awake, and anything else that doesn't let the Mac or its display sleep. The end is noticed after 4 seconds.")
        case .heat: t("Όταν το macOS αρχίζει να κόβει ταχύτητα για να κρυώσει.", "When macOS starts to slow things down to cool off.")
        default: nil
        }
    }

    nonisolated static func starts(_ kind: When.Kind) -> String {
        switch kind {
        case .window: t("Όταν εμφανίζεται", "When it shows")
        case .plays, .awake, .script: t("Όταν αρχίζει", "When it starts")
        case .front: t("Όταν έρχεται", "When it comes")
        case .device, .wifi, .vpn: t("Στη σύνδεση", "On connecting")
        case .internet: t("Όταν επανέρχεται", "When it is back")
        case .heat: t("Όταν ζεσταίνεται", "When it gets warm")
        case .lowpower, .capslock: t("Όταν ανάβει", "When it comes on")
        default: t("Στο άνοιγμα", "On opening")
        }
    }
    nonisolated static func ends(_ kind: When.Kind) -> String {
        switch kind {
        case .window: t("Όταν κρύβεται", "When it hides")
        case .plays, .awake, .script: t("Όταν σταματά", "When it stops")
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
        case .script: "Script"
        case .device: t("Συσκευή", "Device")
        case .sound: t("Προς", "To")
        case .app, .window, .front, .plays, .awake: t("Εφαρμογή", "App")
        case .shortcut: t("Πλήκτρα", "Keys")
        case .time: t("Ώρα", "Time")
        default: t("Λεπτά", "Minutes")
        }
    }

    @ViewBuilder private var value: some View {
        switch rule.when.kind {
        case .signal: TextField("build-done", text: $rule.when.value).textFieldStyle(.roundedBorder).frame(width: 200)
        case .script:
            if Scripts.shared.all.isEmpty { Text(t("Δεν υπάρχει ακόμα κανένα.", "There is none yet.")).foregroundStyle(.secondary) }
            else {
                Picker("Script", selection: Binding(get: { rule.when.value }, set: { v in rule.when.value = v; rule.when.label = Scripts.shared.script(v)?.name })) {
                    if rule.when.value.isEmpty { Text(t("Διάλεξε…", "Choose…")).tag("") }
                    else if Scripts.shared.script(rule.when.value) == nil { Text(rule.when.label ?? rule.when.value).tag(rule.when.value) }
                    ForEach(Scripts.shared.all) { Text($0.name).tag($0.id) }
                }.labelsHidden().fixedSize()
            }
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
        case .shortcut:
            let now = Shortcut(rule.when.value) ?? Shortcut(["option"], "space")
            ForEach(Shortcut.modifiers, id: \.name) { m in
                Toggle(m.sign, isOn: Binding(get: { now.held.contains(m.name) }, set: { on in var s = now; if on { s.held.insert(m.name) } else { s.held.remove(m.name) }; rule.when.value = s.value }))
                    .toggleStyle(.button).accessibilityLabel(m.name)
            }
            Picker(t("Πλήκτρο", "Key"), selection: Binding(get: { now.key }, set: { rule.when.value = Shortcut(now.held, $0).value })) { ForEach(Shortcut.keys, id: \.name) { Text($0.sign).tag($0.name) } }.labelsHidden().fixedSize()
        case .app, .window, .front, .plays, .awake:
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
