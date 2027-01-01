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

// MARK: - One effect

struct CustomizerPage: View {
    let card: Effect
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared
    @ObservedObject private var accent = Accent.shared
    @AppStorage(Palette.key) private var palette = Palette.original

    private var look: Binding<Look> { Binding(get: { looks[card.id] }, set: { looks[card.id] = $0 }) }

    /// The plugin that plays, if one does.
    private var plugin: Plugin? {
        if case .custom(let p, _) = card.shown.into { return p }
        return nil
    }

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                EffectPreview(effect: card, playing: true).id(card.shown.into.isWake ? card.id : looks[card.id].effect ?? "")
                    .frame(width: 340).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                PanelLine()
                HStack {
                    Button(t("Επαναφορά", "Reset")) { looks[card.id] = Look() }.disabled(!looks.isChanged(card.id))
                    Spacer()
                    Button { card.play() } label: { Label(t("Παίξε στην οθόνη", "Play on the screen"), systemImage: "play.fill") }
                }
                .controlSize(.small).frame(height: 42)
            }
            if !card.into.isWake { choice }
            Panel {
                colours
                if let paletteNote { Text(paletteNote).font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12) }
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
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    thumb(nil, card.title, card)
                    ForEach(plugins.edges) { thumb($0.key, $0.manifest.name, .plugin($0)) }
                    ForEach(Effect.cards.filter { $0.id != card.id }) { thumb($0.id, $0.title, $0) }
                }
                .padding(2)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func thumb(_ key: String?, _ title: String, _ effect: Effect) -> some View {
        let picked = looks[card.id].effect == key || (key == nil && card.shown.into == card.into)
        return Button { looks[card.id].effect = key } label: {
            VStack(spacing: 0) {
                Thumb(effect: effect, ownColours: Palette.spares(card.id) || looks[card.id].own == true || !looks[card.id].colours.isEmpty)
                Text(title).font(.system(size: 11, weight: picked ? .semibold : .regular)).lineLimit(1).padding(.horizontal, 6).frame(height: 24)
            }
            .frame(width: 118).background(Skin.card)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(picked ? Skin.accent : Skin.line, lineWidth: picked ? 2 : 1))
        }
        .buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(picked ? .isSelected : [])
    }

    // MARK: colours

    private var colours: some View {
        let now = looks[card.id].colours
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(t("Χρώματα", "Colours")).font(.system(size: 13))
                Spacer()
                if let a = now.first {
                    picker(t("Χρώμα κοντά στο καλώδιο", "Colour by the cable"), a) { looks[card.id].colours = [$0, now.last ?? $0] }
                    picker(t("Χρώμα στην άλλη άκρη", "Colour at the far end"), now.last ?? a) { looks[card.id].colours = [a, $0] }
                }
            }
            .frame(height: 24)
            HStack(spacing: 8) {
                if let p = Palette.named(palette), paletted {
                    Swatch(name: t("Της παλέτας", "Palette"), tones: p.tones, picked: follows) { looks[card.id].follow(true) }
                    Swatch(name: t("Του εφέ", "Its own"), picked: now.isEmpty && !follows) { looks[card.id].follow(false) }
                } else {
                    Swatch(name: t("Του εφέ", "Its own"), picked: now.isEmpty) { looks[card.id].colours = [] }
                }
                ForEach(Palette.pairs) { p in Swatch(name: p.name, tones: p.tones, picked: now == p.tones) { looks[card.id].colours = p.tones; looks[card.id].own = nil } }
            }
        }
        .padding(.vertical, 12)
    }

    /// Whether the palette in use could paint this card.
    private var paletted: Bool { Palette.named(palette) == nil || Palette.mayPaint(card.id, card.shown.into) }

    /// Whether it does.
    private var follows: Bool { looks[card.id].colours.isEmpty && !looks[card.id].painted(card.id, card.shown.into).colours.isEmpty }

    private var paletteNote: String? {
        guard Palette.named(palette) != nil else { return nil }
        if !paletted { return t("Εδώ το χρώμα λέει κάτι, γι' αυτό η παλέτα δεν το αλλάζει. Εσύ μπορείς.", "The colour says something here, so the palette leaves it alone. You can still change it.") }
        if case .unplug? = card.shown.out { return t("Όταν βγαίνει ο φορτιστής, το φως μένει πορτοκαλί με κάθε παλέτα.", "When the charger comes out, the light stays orange with any palette.") }
        if follows, plugin?.manifest.controls?.contains(where: { $0.color != nil }) == true {
            return t("Η παλέτα βάφει και αυτό το εφέ. Αν διαλέξεις πιο κάτω ένα δικό του χρώμα, κρατά τα δικά του.", "The palette paints this effect too. Pick one of its own colours below, and it keeps its own.")
        }
        return nil
    }

    private func picker(_ name: String, _ tone: Tone, _ set: @escaping (Tone) -> Void) -> some View {
        ColorPicker(name, selection: Binding(get: { tone.color }, set: { set(Tone($0)) }), supportsOpacity: false).labelsHidden().help(name)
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
        let set = looks[card.id].controls[p.id]?[c.id], now = set?.count == c.start.count ? set! : c.start
        if c.color != nil {
            HStack { Text(c.name).font(.system(size: 13)); Spacer(); picker(c.name, Tone(now[0], now[1], now[2])) { keep([$0.r, $0.g, $0.b], c, p) } }.frame(height: 44)
        } else {
            slider(c.name, Binding(get: { now[0].kept(in: c.min!...c.max!) }, set: { keep([$0], c, p) }), c.min!...c.max!, percent: false)
        }
    }

    private func keep(_ v: [Double], _ c: Manifest.Control, _ p: Plugin) {
        var l = looks[card.id]
        l.controls[p.id, default: [:]][c.id] = v
        if c.color != nil { l.own = nil }                    // picked by hand, so a palette keeps off
        looks[card.id] = l
    }
}

/// Moves while the pointer is on it.
private struct Thumb: View {
    let effect: Effect
    var ownColours = false
    @State private var over = false
    var body: some View { EffectPreview(effect: effect, playing: over, plain: true, ownColours: ownColours).onHover { over = $0 } }
}

// MARK: - The effects of others

struct EffectsPage: View {
    @ObservedObject private var plugins = Plugins.shared
    @ObservedObject private var importer = Importer.shared
    @State private var aimed = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
    /// What the effects that come with Glow say about themselves. Their own files have one language, as everyone's do.
    private static let greek = ["glow.blinds": "Οι γρίλιες γυρίζουν από πάνω ως κάτω και μπαίνει το πρωί", "glow.curtain": "Το σκοτάδι ανοίγει από την εγκοπή προς τις δύο πλευρές",
                                "glow.fireflies": "Μικρά φώτα που ανεβαίνουν από την άκρη και σβήνουν", "glow.frost": "Νιφάδες από φως που μεγαλώνουν στην άκρη και λιώνουν",
                                "glow.meadow": "Φύλλα από φως που ξεπετάγονται και γέρνουν στον άνεμο", "glow.tide": "Ένα αργό κύμα που έρχεται από το καλώδιο"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button { Importer.shared.choose() } label: { Label(t("Προσθήκη…", "Add…"), systemImage: "plus") }
                Button { Importer.shared.create() } label: { Label(t("Νέο εφέ", "New effect"), systemImage: "wand.and.stars") }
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
            if !plugins.all.isEmpty { LazyVGrid(columns: columns, spacing: 14) { ForEach(plugins.all) { installed($0) } } }
            AskAI()
            if !offers.isEmpty {
                Text(t("Μαζί με το Glow", "Comes with Glow")).font(.system(size: 13, weight: .semibold)).padding(.top, 6)
                Panel {
                    ForEach(Array(offers.enumerated()), id: \.element.url) { i, o in
                        if i > 0 { PanelLine() }
                        OfferRow(title: o.m.name, note: Self.greek[o.m.id].map { t($0, o.m.about ?? "") } ?? o.m.about ?? "", full: importer.busy) { Importer.shared.add(o.url) }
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

    private func installed(_ p: Plugin) -> some View {
        VStack(spacing: 0) {
            Button { Effect.plugin(p).play() } label: { Thumb(effect: .plugin(p)).contentShape(Rectangle()) }
                .buttonStyle(.plain).help(t("Κλικ για να παίξει στην οθόνη", "Click to play it on the screen"))
                .accessibilityLabel(t("Παίξε το εφέ \(p.manifest.name) στην οθόνη", "Play the \(p.manifest.name) effect on the screen"))
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.manifest.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text([p.manifest.kind == .wake ? t("Ξύπνημα", "Waking up") : t("Συνδέσεις και μπαταρία", "Connections and battery"), p.manifest.author].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                options(p.folder, p.manifest.name)
            }
            .padding(.horizontal, 12).frame(height: 50)
        }
        .background(Skin.card).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.line))
    }

    private func options(_ folder: URL, _ name: String) -> some View {
        Menu {
            Button(t("Εμφάνιση στο Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
            if plugins.broken.contains(where: { $0.folder == folder }) { Button(t("Δοκίμασε ξανά", "Try again")) { Plugins.shared.retry(folder) } }
            Button(t("Μεταφορά στον Κάδο", "Move to Bin")) { Plugins.shared.remove(folder) }
        } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Επιλογές: \(name)", "Options for \(name)"))
    }
}

/// Hands an AI everything it needs to make an effect or change a setting.
private struct AskAI: View {
    @State private var wish = ""
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(t("Φτιάξ' το με AI", "Make it with AI"), systemImage: "wand.and.rays").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 10) {
                TextField(t("Τι θέλεις; π.χ. βροχή από φως όταν βάζω USB", "What would you like? Say, a rain of light when I plug in a USB stick"), text: $wish)
                    .textFieldStyle(.roundedBorder).font(.system(size: 12)).onSubmit(copyPrompt)
                Button(action: copyPrompt) { Label(copied == "prompt" ? t("Αντιγράφηκε", "Copied") : t("Αντιγραφή prompt", "Copy prompt"), systemImage: copied == "prompt" ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.borderedProminent).tint(Skin.accent)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(t("Κάνε επικόλληση σε όποιο AI θέλεις. Αν μπορεί να τρέχει εντολές στο Mac σου, φτιάχνει το εφέ, το βάζει στο Glow και αλλάζει ρυθμίσεις.",
                       "Paste it to any AI. One that can run commands on your Mac makes the effect, adds it to Glow and changes settings too."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Menu {
                    Button(t("Εντολή για το Claude Code", "Command for Claude Code")) { copy(MCP.claudeCode, "mcp") }
                    Button(t("Ρύθμιση JSON για άλλες εφαρμογές", "JSON for other apps")) { copy(MCP.config, "mcp") }
                } label: { Text(copied == "mcp" ? t("Αντιγράφηκε", "Copied") : t("Σύνδεση MCP", "Connect by MCP")) }
                    .controlSize(.small).fixedSize()
            }
        }
        .padding(14).background(Skin.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.accent.opacity(0.35)))
    }

    private func copyPrompt() { copy(MCP.prompt(wish), "prompt") }

    private func copy(_ s: String, _ what: String) {
        copyText(s)
        copied = what
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copied == what { copied = nil } }
    }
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
                let how = p.manifest.kind == .wake ? t("Θα το βρεις στο «Ξύπνημα».", "It's under “Waking up”.")
                    : t("Διάλεξέ το από το κουμπί με τις ρυθμίσεις σε όποια κάρτα θες.", "Pick it with the sliders button on any card.")
                self.message = Message(text: t("Προστέθηκε το «\(p.manifest.name)». ", "Added “\(p.manifest.name)”. ") + how, bad: false)
            case .failure(let e): self.message = Message(text: e.text, bad: true)
            }
            if let m = self.message { self.said.append(m) }
            self.next()
        }
    }

    /// A folder opened from the Finder: it may have come from anywhere, so ask first.
    func open(_ url: URL) {
        if url.pathExtension.lowercased() == SettingsFile.ending { SettingsMover.shared.open(url); return }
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
