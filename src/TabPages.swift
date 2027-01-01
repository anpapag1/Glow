// A tab with its cards, and the page where one of them is changed.
import SwiftUI

/// The states of a trigger as numbers. Pressing one shows it; pressing it again lets them go round.
struct Numbers: View {
    let names: [String], current: Int, picked: Int?
    var silent: (Int) -> Bool = { _ in false }
    let pick: (Int?) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(names.indices, id: \.self) { i in
                Button { pick(picked == i ? nil : i) } label: {
                    Text("\(i + 1)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(.white.opacity(current == i ? 1 : silent(i) ? 0.35 : 0.75))
                        .frame(width: 21, height: 21)
                        .background(picked == i ? Skin.accent : current == i ? Color.white.opacity(0.28) : Color.black.opacity(0.45), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(current == i ? 0.5 : 0.18)))
                        .overlay { if silent(i) { Capsule().fill(.white.opacity(0.7)).frame(width: 19, height: 1.5).rotationEffect(.degrees(-45)) } }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain).help(names[i]).accessibilityLabel("\(i + 1), \(names[i])").accessibilityAddTraits(picked == i ? .isSelected : [])
            }
        }
    }
}

/// The marks over a picture: a number for each state, and then its way in and its way out.
struct Marks: View {
    let halves: [(name: String, number: Int, out: Bool)], current: Int, picked: Int?
    var silent: (Int) -> Bool = { _ in false }
    var shown = true                     // on a card, only under the pointer
    let pick: (Int?) -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken

    var body: some View {
        let now = halves[current].number, pair = halves.indices.filter { halves[$0].number == now }, firsts = halves.indices.filter { !halves[$0].out }
        HStack(spacing: 10) {
            if firsts.count > 1 {
                Numbers(names: firsts.map { halves[$0].name }, current: now, picked: picked.map { halves[$0].number }, silent: { n in halves.indices.filter { halves[$0].number == n }.allSatisfy(silent) }) { n in pick(n.map { firsts[$0] }) }
            }
            if pair.count > 1 {
                HStack(spacing: 0) {
                    ForEach(pair, id: \.self) { i in
                        Button { pick(i) } label: {
                            Image(systemName: halves[i].out ? "arrow.up.right" : "arrow.down.left").font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(silent(i) ? 0.35 : current == i ? 1 : 0.7)).frame(width: 25, height: 21)
                                .overlay { if silent(i) { Capsule().fill(.white.opacity(0.7)).frame(width: 18, height: 1.5).rotationEffect(.degrees(45)) } }
                                .background(picked == i ? Skin.accent : current == i ? Color.white.opacity(0.28) : .clear, in: Capsule()).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help(halves[i].name).accessibilityLabel(halves[i].name).accessibilityValue(silent(i) ? t("Σβηστό", "Off") : "").accessibilityAddTraits(picked == i ? .isSelected : [])
                    }
                }
                .background(Color.black.opacity(0.45), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.18)))
            }
        }
        // Always there for VoiceOver and for the keyboard; not quite 0, so that nothing else that reads the screen misses them.
        .opacity(shown || spoken || NSApp.isFullKeyboardAccessEnabled ? 1 : 0.001)
    }
}

/// A trigger's light, going through its states one after the other, or staying with the one that was picked.
struct StatesPreview: View {
    let trigger: Trigger
    @Binding var picked: Int?
    @Binding var current: Int
    var playing = true, calm = true
    var marked = true                    // on a card, the numbers show under the pointer
    var chooses = false                  // on the trigger's own page: its states are picked below, and here the one of the effect that plays
    var follows = false                  // lets go of a pressed number when the charger moves
    @ObservedObject private var charger = Charger.shared
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared
    @AppStorage("speed") private var speed = 1.0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let states = trigger.halves, i = min(current, states.count - 1), s = states[i], silent = trigger.isSilent(s), scene = trigger.scene(s), forms = chooses && trigger.states.count == 1 ? trigger.forms(s) : []
        Button { trigger.play(s) } label: {
            EffectPreview(effect: scene.effect, playing: playing && !silent, scene: scene, calm: calm)
                .saturation(silent ? 0 : 1).opacity(silent ? 0.3 : 1)
                .overlay { if silent { Image(systemName: "moon.zzz").font(.system(size: 20)).foregroundStyle(.secondary) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(t("Κλικ για να παίξει στην οθόνη", "Click to play it on the screen"))
        .accessibilityLabel(t("Παίξε στην οθόνη: \(trigger.title), \(s.title)", "Play on the screen: \(trigger.title), \(s.title)"))
        .overlay(alignment: .topLeading) {
            HStack(spacing: 10) {
                if !forms.isEmpty {
                    let now = trigger.form(s, in: forms)
                    Marks(halves: forms.map { ($0.name, $0.number, $0.out) }, current: now, picked: now) { if let n = $0 { trigger.setForm(s, forms[n]) } }
                }
                if states.count > 1, !chooses {
                    Marks(halves: states.indices.map { (states[$0].title, trigger.number($0), states[$0].out) }, current: i, picked: picked, silent: { trigger.isSilent(states[$0]) }, shown: marked) { picked = $0; if let n = $0 { current = n } }
                }
            }
            .padding(8).padding(.top, trigger.states.count > 4 ? 10 : 0)       // a long row goes under the notch
        }
        .onChange(of: charger.now) { old, new in
            guard trigger.id == Trigger.power else { return }
            if follows { picked = nil }
            // Out: its way out first, and then all of them again.
            if new == nil, picked == nil, let id = old?.state ?? nil, let out = states.firstIndex(where: { $0.id == id + "-out" }) { current = out }
        }
        .task(id: "\(i) \(picked ?? -1) \(playing) \(states.count) \(speed) \(trigger.now ?? -1)") {
            guard playing, picked == nil, states.count > 1 else { return }
            if let now = trigger.now { current = now; return }              // stays with what is true
            guard !still else { return }
            do { try await Task.sleep(for: .seconds(silent ? 0.1 : scene.round)) } catch { return }
            // The next one that plays something.
            let next = (1...states.count).map { (i + $0) % states.count }
            current = next.first { !trigger.isSilent(states[$0]) } ?? next[0]
        }
    }
}

// MARK: - A card

private struct TriggerCard: View {
    let trigger: Trigger, tab: Tab, edit: () -> Void
    @ObservedObject private var board = Board.shared
    @ObservedObject private var charger = Charger.shared
    @State private var picked: Int?
    @State private var current = 0
    @State private var over = false

    var body: some View {
        let on = trigger.isOn, states = trigger.halves, s = states[min(current, states.count - 1)]
        VStack(spacing: 0) {
            StatesPreview(trigger: trigger, picked: $picked, current: $current, playing: on, calm: !over, marked: over, follows: true)
                .saturation(on ? 1 : 0).opacity(on ? 1 : 0.45)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(trigger.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(states.count > 1 ? (trigger.states.count > 1 ? "\(trigger.number(min(current, states.count - 1)) + 1) · " : "") + s.title + (trigger.now == current ? t(" · τώρα", " · now") : "") : trigger.note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 2)
                Button(action: edit) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 12)).foregroundStyle(trigger.isChanged ? Skin.accent : .secondary).frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(t("Επεξεργασία", "Edit")).accessibilityLabel(t("Επεξεργασία: \(trigger.title)", "Edit \(trigger.title)"))
                Menu { CardMenu(trigger: trigger, tab: tab, edit: edit) } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(trigger.title)", "Options for \(trigger.title)"))
                Toggle(trigger.title, isOn: Binding(get: { trigger.isOn }, set: { trigger.turn($0) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(trigger.tint)
            }
            .padding(.horizontal, 12).frame(height: 50)
        }
        .background(Skin.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(over ? trigger.tint.opacity(0.55) : Skin.line))
        .onHover { over = $0 }
        .contextMenu { CardMenu(trigger: trigger, tab: tab, edit: edit) }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}

private struct CardMenu: View {
    let trigger: Trigger, tab: Tab, edit: () -> Void
    var body: some View {
        let board = Board.shared, at = tab.cards.firstIndex(of: trigger.id) ?? 0
        Button(t("Επεξεργασία", "Edit"), action: edit)
        Menu(t("Μεταφορά σε", "Move to")) { ForEach(board.tabs.filter { $0.id != tab.id }) { other in Button(other.title) { board.place(trigger.id, in: other.id) } } }
        Button(t("Πιο μπροστά", "Move earlier")) { board.move(trigger.id, by: -1) }.disabled(at == 0)
        Button(t("Πιο πίσω", "Move later")) { board.move(trigger.id, by: 1) }.disabled(at >= tab.cards.count - 1)
        Divider()
        Button(t("Αφαίρεση από το tab και σβήσιμο", "Remove from tab and turn off")) { board.takeOut(trigger.id) }
    }
}

// MARK: - The tab

struct TabPage: View {
    let tab: Tab, edit: (String) -> Void, add: () -> Void
    @ObservedObject private var board = Board.shared
    @ObservedObject private var rules = Rules.shared

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 14)], spacing: 14) {
            ForEach(tab.cards.compactMap(Trigger.find)) { trigger in TriggerCard(trigger: trigger, tab: tab) { edit(trigger.id) } }
            Button(action: add) {
                VStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(Skin.accent)
                    Text(t("Προσθήκη", "Add")).font(.system(size: 13, weight: .semibold))
                    Text(t("Ένας κανόνας και το εφέ του", "A rule and its effect")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 190, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A tab's name and symbol.
struct TabEditor: View {
    let tab: Tab, removed: () -> Void
    @State private var name = ""
    @ObservedObject private var board = Board.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(t("Όνομα", "Name"), text: $name).textFieldStyle(.roundedBorder).onSubmit { board.edit(tab.id, name: name) }
                .onChange(of: name) { board.edit(tab.id, name: name == Tab(id: tab.id, symbol: "", cards: []).title ? "" : name) }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 4), count: 8), spacing: 4) {
                ForEach(Tab.symbols, id: \.self) { s in
                    Button { board.edit(tab.id, symbol: s) } label: {
                        Image(systemName: s).font(.system(size: 13)).frame(width: 28, height: 28)
                            .background(tab.symbol == s ? Skin.accent.opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(s).accessibilityAddTraits(tab.symbol == s ? .isSelected : [])
                }
            }
            if tab.id != Tab.custom {
                Button(role: .destructive) { board.remove(tab.id); removed() } label: { Label(t("Διαγραφή tab", "Delete tab"), systemImage: "trash") }.controlSize(.small)
                Text(t("Οι κάρτες του πάνε στο «\(board.tab(Tab.custom)?.title ?? "")».", "Its cards go to “\(board.tab(Tab.custom)?.title ?? "")”.")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(16).frame(width: 288).onAppear { name = tab.title }
    }
}

// MARK: - One card, opened

struct TriggerPage: View {
    @ObservedObject private var charger = Charger.shared
    let trigger: Trigger, openWake: (String) -> Void
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared
    @ObservedObject private var board = Board.shared
    @State private var picked: Int?
    @State private var current = 0

    private var state: Trigger.State? { picked.flatMap { trigger.halves.indices.contains($0) ? trigger.halves[$0] : nil } }

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                StatesPreview(trigger: trigger, picked: $picked, current: $current, calm: false, chooses: true)
                    .frame(maxWidth: 400).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, chosen == nil ? 14 : 8)
                if let chosen { Text(chosen).font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.bottom, 12) }
                PanelLine()
                HStack {
                    Button(t("Επαναφορά", "Reset")) { looks.clear(trigger.id); for s in trigger.halves where s.key != trigger.id { looks[s.key] = Look(); looks[s.key + "#kept"] = Look() }; picked = nil }.disabled(!trigger.isChanged)
                    Spacer()
                    if let tab = board.tab(of: trigger.id) {
                        Menu { ForEach(board.tabs) { o in Button(o.title) { board.place(trigger.id, in: o.id) } } } label: { Label(tab.title, systemImage: tab.symbol) }.fixedSize()
                    }
                    Button { trigger.play(trigger.halves[min(current, trigger.halves.count - 1)]) } label: { Label(t("Παίξε στην οθόνη", "Play on the screen"), systemImage: "play.fill") }
                }
                .controlSize(.small).frame(height: 42)
            }
            if trigger.id == Trigger.wake { wakes } else {
                if let r = trigger.rule, r.when.hasEnd, !r.when.ends || r.both {
                    Panel { SwitchRow(title: t("Έχει και έξοδο", "Has a way out too"), note: RuleForm.ends(r.when.kind), on: Binding(get: { r.both }, set: { var now = r; now.both = $0; picked = nil; current = 0; try? Rules.shared.set(now) })) }
                }
                if trigger.halves.count > 1 { states }
                if let state {
                    Panel {
                        if let p = picked, let other = trigger.halves.indices.first(where: { $0 != p && trigger.number($0) == trigger.number(p) }) {
                            PanelRow(title: state.name) {
                                Picker(state.name, selection: Binding(get: { p }, set: { picked = $0; current = $0 })) {
                                    ForEach([p, other].sorted(), id: \.self) { Label(trigger.halves[$0].out ? t("Έξοδος", "Out") : t("Είσοδος", "In"), systemImage: trigger.halves[$0].out ? "arrow.up.right" : "arrow.down.left").tag($0) }
                                }
                                .pickerStyle(.segmented).labelsHidden().fixedSize()
                            }
                            PanelLine()
                        }
                        SwitchRow(title: t("Παίζει", "Plays"), note: state.title, on: Binding(get: { !trigger.isSilent(state) }, set: { trigger.setSilent(state, !$0) }))
                        PanelLine()
                        SwitchRow(title: t("Δικό του εφέ", "An effect of its own"), note: state.out ? t("Αλλιώς ακολουθεί την είσοδό του", "Otherwise it follows its way in") : t("Αλλιώς παίζει το βασικό", "Otherwise it plays the main one"),
                                  on: Binding(get: { trigger.hasOwn(state) && !trigger.isSilent(state) }, set: { trigger.setOwn(state, $0) })).disabled(trigger.isSilent(state))
                    }
                    if trigger.hasOwn(state), !trigger.isSilent(state) { LookEditor(id: state.key, own: state.own, ownName: ownName(state.event), poster: trigger.scene(state).poster, marker: Look.own).id(state.key) }
                } else {
                    let first = trigger.states[0]
                    LookEditor(id: trigger.id, own: first.own, ownName: ownName(first.event), poster: first.poster ?? 0.4, needs: trigger.needs, marker: nil).id(trigger.id)
                }
            }
        }
    }

    /// Under the picture: the state it shows, or for a trigger with a single one, which state of the effect plays.
    private var chosen: String? {
        let i = min(current, trigger.halves.count - 1), s = trigger.halves[i], all = trigger.states.count == 1 ? trigger.forms(s) : []
        if trigger.states.count > 1 { return "\(trigger.number(i) + 1) · \(s.title)" }
        guard !all.isEmpty, case let f = all[trigger.form(s, in: all)] else { return nil }
        return t("Παίζει το ", "Plays ") + "\(f.number + 1) · \(f.name)"
    }

    private func ownName(_ event: String) -> String { Effect.names[event] ?? Effect.names[Looks.base(event)] ?? t("Λάμψη", "Glow") }

    /// What an effect is called, for the small print under a state.
    private func plays(_ s: Trigger.State) -> String {
        if trigger.isSilent(s) { return t("σβηστή", "off") }
        guard trigger.hasOwn(s) else { return t("όπως όλες", "like the rest") }
        let pick = looks[s.key].effect ?? Look.own
        return pick == Look.own ? ownName(s.event) : Effect.name(pick) ?? ownName(s.event)
    }

    private var states: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 8)], spacing: 8) {
            choice(nil, t("Όλες", "All"), t("το βασικό εφέ", "the main effect"))
            ForEach(Array(trigger.states.enumerated()), id: \.element.id) { n, s in choice(n, s.name, (trigger.now.map { trigger.number($0) } == n ? t("τώρα · ", "now · ") : "") + plays(s)) }
        }
    }

    private func choice(_ n: Int?, _ title: String, _ note: String) -> some View {
        let here = picked.map { trigger.number($0) } == n
        return Button { picked = n.flatMap { n in trigger.halves.indices.first { trigger.number($0) == n } }; if let picked { current = picked } } label: {
            HStack(spacing: 8) {
                if let n, trigger.states.count > 1 { Text("\(n + 1)").font(.system(size: 11, weight: .semibold)).frame(width: 21, height: 21).background(Color.white.opacity(0.14), in: Circle()) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: here ? .semibold : .regular)).lineLimit(1)
                    Text(note).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let n { ways(n) }
            }
            .padding(.horizontal, 10).frame(height: 42).background(Skin.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(here ? Skin.accent : Skin.line, lineWidth: here ? 1.5 : 1)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(here ? .isSelected : [])
    }

    /// Lit for a way in or out that plays.
    private func ways(_ n: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(trigger.halves.indices.filter { trigger.number($0) == n }, id: \.self) { i in
                let s = trigger.halves[i], off = trigger.isSilent(s)
                Image(systemName: s.out ? "arrow.up.right" : "arrow.down.left").font(.system(size: 9, weight: .bold)).foregroundStyle(off ? Color.white.opacity(0.25) : trigger.tint)
                    .accessibilityLabel(s.title + (off ? t(", σβηστό", ", off") : ""))
            }
        }
    }

    private var wakes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t("Ποια παίζουν, εναλλάξ", "Which ones play, in turn")).font(.system(size: 13, weight: .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(Effect.wakes) { e in
                    let on = Wakes.has(e.id)
                    VStack(spacing: 0) {
                        Thumb(effect: e)
                        HStack(spacing: 6) {
                            Button { Wakes.toggle(e.id); picked = nil; current = 0 } label: {
                                HStack(spacing: 6) { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Skin.accent : .secondary); Text(e.title).lineLimit(1); Spacer(minLength: 0) }.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                            CustomizeButton(id: e.id, title: e.title) { openWake(e.id) }
                        }
                        .font(.system(size: 12)).padding(.leading, 10).padding(.trailing, 4).frame(height: 32)
                    }
                    .background(Skin.card).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Skin.accent.opacity(0.8) : Skin.line))
                }
            }
        }
    }
}
