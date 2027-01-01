// The settings where an effect is made one's own, and where effects made by others come in.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension Tone {
    var color: Color { Color(.displayP3, red: r, green: g, blue: b) }
    init(_ c: Color) {
        let n = NSColor(c).usingColorSpace(.displayP3) ?? .white
        self.init(n.redComponent.kept(in: 0...1), n.greenComponent.kept(in: 0...1), n.blueComponent.kept(in: 0...1))
    }
}

/// Pairs that sit well together.
let palettes: [(name: String, tones: [Tone])] = [
    (t("Ηλιοβασίλεμα", "Sunset"), [Tone(1.0, 0.45, 0.15), Tone(0.95, 0.20, 0.55)]),
    (t("Ωκεανός", "Ocean"), [Tone(0.10, 0.80, 0.85), Tone(0.15, 0.35, 1.0)]),
    (t("Δάσος", "Forest"), [Tone(0.65, 0.90, 0.25), Tone(0.10, 0.70, 0.45)]),
    (t("Λεβάντα", "Lavender"), [Tone(0.55, 0.45, 1.0), Tone(0.90, 0.50, 0.95)]),
    (t("Κεχριμπάρι", "Amber"), [Tone(1.0, 0.75, 0.25), Tone(1.0, 0.45, 0.10)]),
    (t("Λευκό", "White"), [Tone(1, 1, 1), Tone(1, 1, 1)]),
]

// MARK: - One effect

/// A way of waking up, which always plays itself.
struct CustomizerPage: View {
    let card: Effect
    @ObservedObject private var looks = Looks.shared

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                EffectPreview(effect: card, playing: true)
                    .frame(maxWidth: 400).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                PanelLine()
                HStack {
                    Button(t("Επαναφορά", "Reset")) { looks[card.id] = Look() }.disabled(!looks.isChanged(card.id))
                    Spacer()
                    Button { card.play() } label: { Label(t("Παίξε στην οθόνη", "Play on the screen"), systemImage: "play.fill") }
                }
                .controlSize(.small).frame(height: 42)
            }
            LookEditor(id: card.id, own: card.into, ownName: card.title, poster: card.poster, marker: nil)
        }
    }
}

/// Which effect plays, its colours, strength, speed and controls, for whatever keeps its look under `id`.
struct LookEditor: View {
    let id: String, own: LightScore.Reaction, ownName: String, poster: Double
    var needs = 1                        // the states it has to have; one with fewer is there but can't be picked
    let marker: String?                  // what says "its own effect" here; nothing is enough where there is nothing else to fall back on
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared

    private var look: Binding<Look> { Binding(get: { looks[id] }, set: { looks[id] = $0 }) }

    /// The plugin that plays, if one does.
    private var plugin: Plugin? {
        if case .custom(let p, _) = own { return p }
        return looks[id].effect.flatMap(plugins.plugin)
    }

    var body: some View {
        VStack(spacing: 14) {
            if !own.isWake { choice }
            Panel {
                colours
                PanelLine()
                slider(t("Ένταση", "Strength"), look.strength, Look.strengths, percent: true)
                PanelLine()
                slider(t("Ταχύτητα", "Speed"), look.speed, Look.speeds, percent: true)
            }
            if let plugin, let controls = plugin.manifest.controls, !controls.isEmpty {
                Panel {
                    ForEach(Array(controls.enumerated()), id: \.element.id) { i, c in
                        if i > 0 { PanelLine() }
                        control(c, plugin)
                    }
                }
            }
        }
    }

    // MARK: which effect

    private var choice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t("Εφέ", "Effect")).font(.system(size: 13, weight: .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) {
                thumb(marker, ownName, Effect(id: id + "?", title: ownName, note: "", tint: .white, poster: poster, into: own, out: nil))
                ForEach(plugins.edges) { thumb($0.key, $0.manifest.name, .plugin($0)) }
                ForEach(Effect.cards.filter { $0.into != own }) { thumb($0.id, Effect.names[$0.id] ?? $0.title, $0) }
            }
        }
    }

    private func thumb(_ key: String?, _ title: String, _ effect: Effect) -> some View {
        let now = looks[id].effect, gone = now.map { plugins.plugin($0) == nil && Effect.card($0) == nil } ?? true
        let picked = key == marker ? gone : now == key, has = key == marker ? needs : Form.count(effect), few = has < needs
        return Button { var l = looks[id]; if l.effect != key { l.effect = key; l.form = nil; looks[id] = l } } label: {
            VStack(spacing: 0) {
                Thumb(effect: effect)
                Text(title).font(.system(size: 11, weight: picked ? .semibold : .regular)).lineLimit(1).padding(.horizontal, 6).frame(height: 24)
            }
            .background(Skin.card)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(picked ? Skin.accent : Skin.line, lineWidth: picked ? 2 : 1))
        }
        .buttonStyle(.plain).saturation(few ? 0 : 1).opacity(few ? 0.35 : 1).disabled(few)
        .help(few ? t("Έχει \(has) από τις \(needs) καταστάσεις που χρειάζονται εδώ. Μπορείς να το βάλεις σε μία κατάσταση μόνη της.", "It has \(has) of the \(needs) states needed here. You can still give it to a single state.") : "")
        .accessibilityLabel(title).accessibilityAddTraits(picked ? .isSelected : [])
    }

    // MARK: colours

    private var colours: some View {
        let now = looks[id].colours
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(t("Χρώματα", "Colours")).font(.system(size: 13))
                Spacer()
                if let a = now.first {
                    picker(t("Χρώμα κοντά στο καλώδιο", "Colour by the cable"), a) { looks[id].colours = [$0, now.last ?? $0] }
                    picker(t("Χρώμα στην άλλη άκρη", "Colour at the far end"), now.last ?? a) { looks[id].colours = [a, $0] }
                }
            }
            .frame(height: 24)
            HStack(spacing: 8) {
                swatch(t("Του εφέ", "Its own"), nil, now.isEmpty)
                ForEach(palettes, id: \.name) { p in swatch(p.name, p.tones, now == p.tones) }
            }
        }
        .padding(.vertical, 12)
    }

    private func picker(_ name: String, _ tone: Tone, _ set: @escaping (Tone) -> Void) -> some View {
        ColorPicker(name, selection: Binding(get: { tone.color }, set: { set(Tone($0)) }), supportsOpacity: false).labelsHidden().help(name)
    }

    private func swatch(_ name: String, _ tones: [Tone]?, _ picked: Bool) -> some View {
        let own = [Color(red: 0.1, green: 0.8, blue: 0.9), Color(red: 0.4, green: 0.4, blue: 1), Color(red: 1, green: 0.3, blue: 0.6), Color(red: 1, green: 0.6, blue: 0.2)]
        return Button { looks[id].colours = tones ?? [] } label: {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: tones?.map(\.color) ?? own, startPoint: .leading, endPoint: .trailing)).frame(height: 18)
                    .padding(4).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(picked ? Color.white.opacity(0.9) : .clear, lineWidth: 1.5))
                Text(name).font(.system(size: 10)).foregroundStyle(picked ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(picked ? .isSelected : [])
    }

    // MARK: sliders

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, percent: Bool) -> some View {
        HStack(spacing: 10) {
            Text(title).lineLimit(1)
            Spacer()
            Slider(value: value, in: range).controlSize(.small).tint(Skin.accent).frame(width: 220).accessibilityLabel(title)
            if percent { Percent(value: value) } else { Text(value.wrappedValue.formatted(.number.precision(.significantDigits(1...3)))).monospacedDigit().foregroundStyle(.secondary).frame(width: 46, alignment: .trailing) }
        }
        .font(.system(size: 13)).frame(height: 44)
    }

    @ViewBuilder private func control(_ c: Manifest.Control, _ p: Plugin) -> some View {
        let set = looks[id].controls[p.id]?[c.id], now = set?.count == c.start.count ? set! : c.start
        if c.color != nil {
            HStack { Text(c.name).font(.system(size: 13)); Spacer(); picker(c.name, Tone(now[0], now[1], now[2])) { keep([$0.r, $0.g, $0.b], c, p) } }.frame(height: 44)
        } else {
            slider(c.name, Binding(get: { now[0].kept(in: c.min!...c.max!) }, set: { keep([$0], c, p) }), c.min!...c.max!, percent: false)
        }
    }

    private func keep(_ v: [Double], _ c: Manifest.Control, _ p: Plugin) { looks[id].controls[p.id, default: [:]][c.id] = v }
}

/// Moves while the pointer is on it.
struct Thumb: View {
    let effect: Effect
    @State private var over = false
    var body: some View { EffectPreview(effect: effect, playing: over, plain: true).onHover { over = $0 } }
}

// MARK: - The effects of others

struct EffectsPage: View {
    let open: (String) -> Void           // the page of a trigger
    let ask: () -> Void                  // the page about AI
    @ObservedObject private var plugins = Plugins.shared
    @ObservedObject private var importer = Importer.shared
    @State private var aimed = false
    private let columns = [GridItem(.adaptive(minimum: 220), spacing: 14)]
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var board = Board.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button { Importer.shared.choose() } label: { Label(t("Προσθήκη…", "Add…"), systemImage: "plus") }
                Button { Importer.shared.create() } label: { Label(t("Νέο εφέ", "New effect"), systemImage: "wand.and.stars") }
                Button(action: ask) { Label(t("Με AI", "With AI"), systemImage: "sparkles") }
                Button { Importer.shared.reveal() } label: { Label(t("Φάκελος", "Folder"), systemImage: "folder") }
                Spacer()
                Link(t("Οδηγός", "Guide"), destination: URL(string: "https://github.com/anpapag1/Glow/blob/main/docs/making-effects.md")!).font(.system(size: 12))
                if importer.busy { ProgressView().controlSize(.small) }
            }
            if let m = importer.message {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: m.bad ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(m.bad ? .orange : .green)
                    Text(m.text).font(.system(size: 12)).textSelection(.enabled)
                    Spacer()
                    Button { importer.message = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(t("Κλείσιμο", "Dismiss"))
                }
                .newsBox()
            }
            ForEach(plugins.broken) { b in
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.folder.deletingPathExtension().lastPathComponent).font(.system(size: 13, weight: .semibold))
                        Text(b.reason).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    options(b.folder, b.folder.deletingPathExtension().lastPathComponent)
                }
                .newsBox()
            }
            if !plugins.all.isEmpty {
                heading(t("Πρόσθετα", "Added"))
                LazyVGrid(columns: columns, spacing: 14) { ForEach(plugins.all) { p in EffectTile(effect: .plugin(p), name: p.manifest.name, by: p.manifest.author, open: open) { options(p.folder, p.manifest.name) } } }
            }
            heading(t("Του Glow", "Glow's own"))
            LazyVGrid(columns: columns, spacing: 14) { ForEach(Effect.cards) { e in EffectTile(effect: e, name: Effect.names[e.id] ?? e.title, by: nil, open: open) { EmptyView() } } }
            heading(t("Για το ξύπνημα", "For waking up"))
            LazyVGrid(columns: columns, spacing: 14) { ForEach(WakeStyle.allCases.map(Effect.wake)) { e in EffectTile(effect: e, name: e.title, by: nil, open: open) { EmptyView() } } }
            if !offers.isEmpty {
                Text(t("Μαζί με το Glow", "Comes with Glow")).font(.system(size: 13, weight: .semibold)).padding(.top, 6)
                Panel {
                    ForEach(Array(offers.enumerated()), id: \.element.url) { i, o in
                        if i > 0 { PanelLine() }
                        OfferRow(title: o.m.name, note: o.m.about ?? "", full: importer.busy) { Importer.shared.add(o.url) }
                    }
                }
            }
            drop
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            DispatchQueue.main.async { Importer.shared.add(urls) }; return true
        } isTargeted: { aimed = $0 }
    }

    private var offers: [(url: URL, m: Manifest)] {
        Plugins.offers.filter { o in !plugins.all.contains { $0.id == o.m.id } }
    }

    private var drop: some View {
        VStack(spacing: 4) {
            Text(t("Σύρε εδώ έναν φάκελο .gloweffect", "Drop a .gloweffect folder here")).font(.system(size: 13))
            Text(t("Το Glow το ελέγχει πρώτα. Ένα εφέ μόνο ζωγραφίζει: δεν βλέπει αρχεία, δίκτυο ή την οθόνη σου.",
                   "Glow checks it first. An effect only draws: it can't see files, the network or your screen.")).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(aimed ? Skin.accent : Color.white.opacity(0.18), style: StrokeStyle(lineWidth: aimed ? 2 : 1, dash: [6, 5])))
    }

    private func heading(_ s: String) -> some View { Text(s).font(.system(size: 13, weight: .semibold)).padding(.top, 6) }

    private func options(_ folder: URL, _ name: String) -> some View {
        Menu {
            Button(t("Εμφάνιση στο Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
            if plugins.broken.contains(where: { $0.folder == folder }) { Button(t("Δοκίμασε ξανά", "Try again")) { Plugins.shared.retry(folder) } }
            Button(t("Μεταφορά στον Κάδο", "Move to Bin")) { Plugins.shared.remove(folder) }
        } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(name)", "Options for \(name)"))
    }
}

/// One of the states an effect is drawn for, as it comes.
struct Form {
    let id: String, name: String, reaction: LightScore.Reaction, side: Float, poster: Double
    var number = 0, out = false

    /// Those of Glow's own are the states of what they were made for. Full is a state of charging too, but with another effect.
    static func all(of e: Effect) -> [Form] {
        if e.either, let other = e.out {
            let sides = [("usb-left", t("USB-C αριστερά", "USB-C on the left")), ("usb-right", t("USB-C δεξιά", "USB-C on the right")), ("usb-both", t("USB-C, και από τις δύο πλευρές", "USB-C, on both sides"))]
            return [Form(id: "magsafe", name: "MagSafe", reaction: e.into, side: 0, poster: e.poster)]
                + sides.enumerated().map { Form(id: $1.0, name: $1.1, reaction: other, side: Float($0), poster: LightScore.duration(other) * 0.4, number: $0 + 1) }
        }
        if let tr = (Trigger.connections + [Trigger.current]).first(where: { $0.id == e.id }) {
            return tr.halves.enumerated().filter { $1.event == e.id }.map { i, s in Form(id: s.id, name: s.title, reaction: s.own, side: s.side, poster: s.out ? LightScore.duration(s.own) * 0.4 : s.poster ?? e.poster, number: tr.number(i), out: s.out) }
        }
        if case .custom(let p, _) = e.into, !e.into.isWake {
            return [("left", t("Μπήκε αριστερά", "In on the left"), t("Βγήκε από αριστερά", "Out on the left")), ("right", t("Μπήκε δεξιά", "In on the right"), t("Βγήκε από δεξιά", "Out on the right")), ("both", t("Μπήκε, και από τις δύο πλευρές", "In, on both sides"), t("Βγήκε, και από τις δύο πλευρές", "Out, on both sides"))].enumerated().flatMap { i, way in
                [Form(id: way.0, name: way.1, reaction: e.into, side: Float(i), poster: p.poster, number: i)]
                    + (e.out.map { [Form(id: way.0 + "-out", name: way.2, reaction: $0, side: Float(i), poster: LightScore.duration($0) * 0.4, number: i, out: true)] } ?? [])
            }
        }
        return [Form(id: "in", name: e.title, reaction: e.into, side: 2, poster: e.poster)]
    }

    /// How many states an effect has, leaving aside that each may go in and out.
    static func count(_ e: Effect) -> Int { Set(all(of: e).map(\.number)).count }

    /// Those to choose from for an effect that was picked. None for one that looks the same from everywhere.
    @MainActor static func choices(_ pick: String?) -> [Form] {
        guard let pick, let e = Plugins.shared.plugin(pick).map({ $0.manifest.kind == .edge ? Effect.plugin($0) : nil }) ?? Effect.card(pick) else { return [] }
        let all = all(of: e)
        return Set(all.map(\.number)).count > 1 ? all : []
    }
    @MainActor static func at(_ number: Int, of pick: String) -> String? { choices(pick).first { $0.number == number && !$0.out }?.id }
    /// On the way out it is the same one going out, if the effect has that.
    @MainActor static func named(_ id: String?, of pick: String, out: Bool) -> Form? {
        guard let id, case let all = choices(pick), let f = all.first(where: { $0.id == id }) else { return nil }
        return out && !f.out ? all.first { $0.out && $0.number == f.number } ?? f : f
    }
}

/// An effect in the library: its own states as numbers, where it plays, and a way to put it somewhere.
private struct EffectTile<Options: View>: View {
    let effect: Effect, name: String, by: String?      // whoever made it
    let open: (String) -> Void
    @ViewBuilder let options: Options
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var board = Board.shared
    @State private var over = false
    @State private var picked = 0

    private var states: [Form] { Form.all(of: effect) }
    /// The triggers in use that play it, in any of their states.
    private var used: [Trigger] {
        Trigger.all.filter { tr in
            guard board.tab(of: tr.id) != nil, tr.isOn else { return false }
            if tr.id == Trigger.wake { return Wakes.has(effect.id) }
            return tr.halves.contains { s in !tr.isSilent(s) && { let p = looks.look(s.event, out: s.out, side: s.side).effect; return p == effect.id || (s.event == effect.id && (p == nil || p == Look.own)) }() }
        }
    }

    var body: some View {
        let s = states[min(picked, states.count - 1)], used = used, many = states.contains { $0.number > 0 }
        VStack(spacing: 0) {
            EffectPreview(effect: effect, playing: over, scene: Scene(id: "\(effect.id) \(picked)", reaction: s.reaction, look: Look(), from: s.side, poster: s.poster))
                .overlay(alignment: .topLeading) { if states.count > 1 { Marks(halves: states.map { ($0.name, $0.number, $0.out) }, current: min(picked, states.count - 1), picked: picked, shown: over) { picked = $0 ?? picked }.padding(8) } }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1).help(by.map { t("Από: \($0)", "By \($0)") } ?? "")
                    if states.count > 1 { Text((many ? "\(s.number + 1) · " : "") + s.name).font(.system(size: 11)).lineLimit(1) }
                    Text(used.isEmpty ? t("Δεν παίζει κάπου", "Not in use") : t("Παίζει σε: ", "Plays for: ") + used.map(\.title).joined(separator: ", ")).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 2)
                if effect.into.isWake {
                    Toggle(name, isOn: Binding(get: { Wakes.has(effect.id) }, set: { _ in Wakes.toggle(effect.id) })).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Skin.accent)
                } else {
                    Menu(t("Βάλε σε", "Use for")) {
                        ForEach(board.tabs) { tab in
                            let inside = tab.cards.filter { $0 != Trigger.wake }.compactMap(Trigger.find)
                            if !inside.isEmpty { Section(tab.title) { ForEach(inside) { tr in Button(tr.title) { use(tr) }.disabled(Form.count(effect) < tr.needs) } } }
                        }
                    }
                    .controlSize(.small).fixedSize()
                }
                options
            }
            .padding(.horizontal, 12).frame(height: 64)
        }
        .background(Skin.card).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.line))
        .onHover { over = $0 }
    }

    private func use(_ tr: Trigger) { var l = looks[tr.id]; l.effect = tr.states.contains { $0.event == effect.id } ? nil : effect.id; l.form = nil; looks[tr.id] = l; open(tr.id) }
}

/// Brings effects in and says how it went.
@MainActor final class Importer: ObservableObject {
    static let shared = Importer()
    struct Message { let text: String, bad: Bool }
    @Published var message: Message?
    @Published private(set) var busy = false
    private var rest: [() -> Void] = []

    /// Several at once come in one after the other, and then it says how all of them went.
    func add(_ urls: [URL]) { queue(urls) { u in { self.add(u) } } }
    func open(_ urls: [URL]) { queue(urls) { u in { self.open(u) } } }
    private var said: [Message] = []
    private func queue(_ urls: [URL], _ work: (URL) -> () -> Void) {
        rest += urls.map(work)
        if !busy { next() }
    }
    private func next() {
        guard !rest.isEmpty else {
            if said.count > 1 { message = Message(text: said.map(\.text).joined(separator: "\n"), bad: said.contains(where: \.bad)) }
            said = []; return
        }
        rest.removeFirst()()
        if !busy { next() }                                  // that one was turned down
    }

    /// `asked` when the person has already said yes to this very one.
    func add(_ url: URL, asked: Bool = false) {
        guard !busy else { return }
        if !asked, let m = try? Manifest.read(Plugin.read(url).json), let old = Plugins.home(of: m.id), old.standardizedFileURL.path != url.standardizedFileURL.path, !confirm(m, old) { return }
        busy = true; message = nil
        Plugins.shared.add(url) { result in
            self.busy = false
            switch result {
            case .success(let p):
                let how = p.manifest.kind == .wake ? t("Βάλε το στο ξύπνημα με τον διακόπτη του.", "Its switch adds it to waking up.")
                    : t("Με το «Βάλε σε» διαλέγεις πού παίζει.", "“Use for” picks where it plays.")
                self.message = Message(text: t("Προστέθηκε το «\(p.manifest.name)». ", "Added “\(p.manifest.name)”. ") + how, bad: false)
            case .failure(let e): self.message = Message(text: e.text, bad: true)
            }
            if let m = self.message { self.said.append(m) }
            self.next()
        }
    }

    /// A folder opened from the Finder: it may have come from anywhere, so ask first.
    func open(_ url: URL) {
        SettingsWindow.shared.show(page: "effects")
        guard let m = try? Manifest.read(Plugin.read(url).json) else { add(url); return }      // says what is wrong with it
        if confirm(m, Plugins.home(of: m.id)) { add(url, asked: true) }
    }

    private func confirm(_ m: Manifest, _ old: URL?) -> Bool {
        let a = NSAlert()
        a.messageText = old == nil ? t("Να προστεθεί το εφέ «\(m.name)»;", "Add the effect “\(m.name)”?") : t("Να αντικατασταθεί το εφέ που έχεις;", "Replace the effect you have?")
        a.informativeText = [m.author.map { t("Από: \($0)", "By \($0)") }, m.about,
                             old.map { t("Το «\(m.name)» έχει το ίδιο id με το «\($0.lastPathComponent)», που θα πάει στον Κάδο.", "“\(m.name)” has the same id as “\($0.lastPathComponent)”, which will go to the Bin.") }].compactMap { $0 }.joined(separator: "\n")
        a.addButton(withTitle: old == nil ? t("Προσθήκη", "Add") : t("Αντικατάσταση", "Replace")); a.addButton(withTitle: t("Άκυρο", "Cancel"))
        return a.runModal() == .alertFirstButtonReturn
    }

    func choose() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = true
        p.allowedContentTypes = [.folder] + (UTType("io.github.anpapag1.gloweffect").map { [$0] } ?? [])
        if p.runModal() == .OK, let u = p.url { add(u) }
    }

    func create() {
        do { try Plugins.shared.create() } catch { message = Message(text: error.localizedDescription, bad: true) }
    }

    func reveal() {
        try? FileManager.default.createDirectory(at: Plugins.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Plugins.folder)
    }
}
