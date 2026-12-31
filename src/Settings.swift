// The settings window. Every preview is drawn by the same shader as the real effect.
import AppKit
import Metal
import ServiceManagement
import SwiftUI

// MARK: - What there is to show

struct Effect: Identifiable {
    let id: String                       // also its key in the settings
    let title: String, note: String
    let tint: Color
    let poster: Double                   // the moment shown while nothing moves
    let into: LightScore.Reaction, out: LightScore.Reaction?
    var either = false                   // `out` is another form of the same effect, not its end

    static func key(_ kind: CableKind) -> String { "light.\(kind)" }

    static let connections: [Effect] = [
        Effect(id: "pairLight", title: "Bluetooth", note: t("Ασύρματα ακουστικά", "Wireless headphones"), tint: Color(red: 0.15, green: 0.55, blue: 1.0), poster: 1.03, into: .pair, out: nil),
        Effect(id: key(.audio), title: t("Ακουστικά", "Headphones"), note: t("Με βύσμα ή USB", "By jack or USB"), tint: Color(red: 1.0, green: 0.30, blue: 0.68), poster: 1.10, into: .usb(kind: .audio, out: false), out: .usb(kind: .audio, out: true)),
        Effect(id: key(.device), title: t("Συσκευή USB", "USB device"), note: t("Ποντίκι, πληκτρολόγιο", "Mouse, keyboard"), tint: Color(red: 0.05, green: 0.78, blue: 0.76), poster: 0.75, into: .usb(kind: .device, out: false), out: .usb(kind: .device, out: true)),
        Effect(id: key(.storage), title: "USB stick", note: t("Δίσκοι και κινητά", "Drives and phones"), tint: Color(red: 1.0, green: 0.55, blue: 0.16), poster: 0.52, into: .usb(kind: .storage, out: false), out: .usb(kind: .storage, out: true)),
        Effect(id: key(.network), title: "Ethernet", note: t("Καλώδιο ή tethering", "Cable or tethering"), tint: Color(red: 0.20, green: 0.88, blue: 0.42), poster: 0.46, into: .usb(kind: .network, out: false), out: .usb(kind: .network, out: true)),
        Effect(id: Displays.key, title: t("Εξωτερική οθόνη", "External display"), note: t("HDMI ή USB-C", "HDMI or USB-C"), tint: Color(red: 0.55, green: 0.42, blue: 1.0), poster: 0.80, into: .screen(.leave), out: .screen(.back)),
    ]

    static let battery: [Effect] = [
        Effect(id: "livingLightPower", title: t("Φόρτιση", "Charging"), note: t("Μόλις μπει στο ρεύμα", "When power goes in"), tint: Color(red: 0.30, green: 0.85, blue: 0.58), poster: 0.40, into: .plugIn, out: .unplug),
        Effect(id: BatteryNews.low.key, title: t("Χαμηλή", "Low"), note: t("Μόλις πέσει στο 20%", "When it falls to 20%"), tint: Color(red: 1.0, green: 0.55, blue: 0.16), poster: 1.2, into: .battery(.low), out: nil),
        Effect(id: BatteryNews.critical.key, title: t("Πολύ χαμηλή", "Very low"), note: t("Μόλις πέσει στο 10%", "When it falls to 10%"), tint: Color(red: 1.0, green: 0.27, blue: 0.24), poster: 1.2, into: .battery(.critical), out: nil),
        Effect(id: BatteryNews.full.key, title: t("Γεμάτη", "Full"), note: t("Με MagSafe ή USB-C", "By MagSafe or USB-C"), tint: Color(red: 0.20, green: 0.88, blue: 0.42), poster: 1.25, into: .charged(magSafe: true), out: .charged(magSafe: false), either: true),
    ]

    static func card(_ id: String) -> Effect? { (connections + battery).first { $0.id == id } }

    static func plugin(_ p: Plugin) -> Effect {
        Effect(id: p.key, title: p.manifest.name, note: p.manifest.author ?? "", tint: p.manifest.tone.color, poster: p.poster,
               into: .custom(p, out: false), out: p.manifest.leaving == nil ? nil : .custom(p, out: true))
    }

    /// Every way to wake up, the plugins last.
    @MainActor static var wakes: [Effect] { WakeStyle.allCases.map(wake) + Plugins.shared.wakes.map(plugin) }

    /// Any card there is, by its id.
    @MainActor static func any(_ id: String) -> Effect? { card(id) ?? wakes.first { $0.id == id } ?? Rules.shared.all.first { $0.key == id }?.effect }

    /// The same card with what it has been set to play.
    @MainActor var shown: Effect {
        guard let pick = Looks.shared[id].effect else { return self }
        let first = Shown.of(id, into).reaction
        guard first != into else { return self }
        let still = Plugins.shared.plugin(pick)?.poster ?? Self.card(pick)?.poster ?? poster
        return Effect(id: id, title: title, note: note, tint: tint, poster: still, into: first, out: either ? nil : out.map { Shown.of(id, $0, out: true).reaction })
    }

    /// Plays it on the real screen, as it has been set. `second` asks for the other form, if there is one.
    @MainActor func play(second: Bool = false) {
        if into.isWake { LivingLight.shared.previewWake(id); return }
        if case .screen = into { Displays.shared.demo(); return }
        LivingLight.shared.show(id, either && second ? out ?? into : into)
    }

    static func wake(_ s: WakeStyle) -> Effect {
        Effect(id: s.rawValue, title: s.name, note: "", tint: Color(red: 0.62, green: 0.66, blue: 1.0), poster: [.ripple: 0.55, .neon: 0.75, .pixel: 0.70, .aurora: 0.72][s] ?? 0.42, into: .wake(s), out: nil)
    }

    /// What a looping preview shows `t` seconds in; nil is an empty desktop.
    func moment(at t: Double) -> (LightScore.Reaction, Double)? {
        let lead = into.isWake ? 0.45 : 0.15, first = LightScore.duration(into), pause = 0.6
        let out = P.outLight || either ? out : nil
        let second = out.map(LightScore.duration) ?? 0, total = lead + first + pause + (out == nil ? 0.3 : second + pause)
        var s = t.truncatingRemainder(dividingBy: total) - lead
        if s < 0 { return into.isWake ? (into, 0) : nil }
        if s < first { return (into, s) }
        s -= first + pause
        if let out, s >= 0, s < second { return (out, s) }
        return nil
    }
}

// MARK: - Previews

/// Draws an effect on a small made-up screen.
@MainActor final class PreviewStage: ObservableObject {
    static let shared = PreviewStage()
    static let size = CGSize(width: 640, height: 380), pill = CGSize(width: 104, height: 19)
    private static let pixels = (w: 512, h: 304)
    @Published private var renderer: LightRenderer?
    private var texture: MTLTexture?
    private var loading = false
    var ready: Bool { renderer != nil }

    func load() {
        guard renderer == nil, !loading else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let r = LightRenderer(format: .bgra8Unorm)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.adopt(r) } }
        }
    }

    func adopt(_ r: LightRenderer?) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Self.pixels.w, height: Self.pixels.h, mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared
        texture = r?.device.makeTexture(descriptor: d)
        renderer = r
    }

    func image(_ reaction: LightScore.Reaction, at t: Double, look: Look = Look(), from: Float = 0) -> CGImage? {
        guard let renderer, let texture, let buffer = renderer.queue.makeCommandBuffer() else { return nil }
        var u = LightUniforms()
        u.W = Float(Self.size.width); u.H = Float(Self.size.height)
        u.pillX = u.W / 2; u.pillW = Float(Self.pill.width); u.pillH = Float(Self.pill.height); u.pillR = 7
        u.scale = Float(Self.pixels.w) / u.W
        let touch = Seam.right(of: Self.size)
        u.seamX = Float(touch.x); u.seamY = Float(touch.y); u.seamL = Float(touch.half)
        look.apply(to: &u); u.from = from
        LightScore.apply(reaction, at: t, to: &u)
        var values: [Float] = [0]
        if case .custom(let p, _) = reaction { values = p.values(look) }
        renderer.encode(u, reaction, values, into: texture, buffer)
        let done = DispatchSemaphore(value: 0)
        buffer.addCompletedHandler { _ in done.signal() }
        buffer.commit()
        // A plugin that never ends mustn't take the settings with it.
        guard done.wait(timeout: .now() + 1) == .success, buffer.status == .completed else {
            adopt(LightRenderer(format: .bgra8Unorm))
            if case .custom(let p, _) = reaction { DispatchQueue.main.async { Plugins.shared.heldUp(p, badly: true) } }
            return nil
        }
        let row = Self.pixels.w * 4
        var data = Data(count: row * Self.pixels.h)
        data.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, Self.pixels.w, Self.pixels.h), mipmapLevel: 0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: Self.pixels.w, height: Self.pixels.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.displayP3)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// A little Mac screen with the effect on it. Still until `playing`.
struct EffectPreview: View {
    let effect: Effect
    let playing: Bool
    var plain = false                    // as it comes, not as it has been set
    @ObservedObject private var stage = PreviewStage.shared
    @ObservedObject private var looks = Looks.shared
    @ObservedObject private var plugins = Plugins.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began = Date()
    @AppStorage("intensity") private var intensity = 1.0          // redraws the still picture as the slider moves

    var body: some View {
        let e = plain ? effect : effect.shown, look = plain ? Look() : looks[effect.id]
        return ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.23), Color(red: 0.17, green: 0.11, blue: 0.24), Color(red: 0.08, green: 0.06, blue: 0.13)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if playing, !still {
                TimelineView(.animation(minimumInterval: 1 / 60)) { now in frame(e.moment(at: now.date.timeIntervalSince(began) * P.speed * look.speed), look, e) }
            } else {
                frame((e.into, e.poster), look, e).id(intensity)
            }
            GeometryReader { g in
                let k = g.size.width / PreviewStage.size.width
                UnevenRoundedRectangle(bottomLeadingRadius: 7 * k, bottomTrailingRadius: 7 * k)
                    .fill(.black)
                    .frame(width: PreviewStage.pill.width * k, height: PreviewStage.pill.height * k)
                    .frame(maxWidth: .infinity)
            }
        }
        .aspectRatio(PreviewStage.size.width / PreviewStage.size.height, contentMode: .fit)
        .onChange(of: playing) { _, on in if on { began = Date() } }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func frame(_ moment: (LightScore.Reaction, Double)?, _ look: Look, _ e: Effect) -> some View {
        if let moment, let image = stage.image(moment.0, at: moment.1, look: look, from: effect.id == Displays.key ? 1 : e.into.isWake || effect.id.hasPrefix("rule:") || (Effect.card(effect.id) != nil && !LightScore.hasCable(effect.id)) ? 2 : 0) {
            Image(decorative: image, scale: 1).resizable()
        } else {
            Color.clear
        }
    }
}

// MARK: - Window

enum Skin {
    static let back = Color(red: 0.063, green: 0.067, blue: 0.090)
    static let card = Color.white.opacity(0.055)
    static let line = Color.white.opacity(0.09)
    static let accent = Color(red: 0.45, green: 0.50, blue: 1.0)
}

private struct Card: View {
    let effect: Effect
    @AppStorage private var on: Bool
    @State private var over = false
    @State private var second = false

    private let customize: () -> Void

    init(_ effect: Effect, customize: @escaping () -> Void) {
        self.effect = effect; self.customize = customize
        _on = AppStorage(wrappedValue: true, effect.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                effect.play(second: second)                    // each click shows the other form
                second.toggle()
            } label: {
                EffectPreview(effect: effect, playing: over)
                    .saturation(on ? 1 : 0).opacity(on ? 1 : 0.45)
                    .overlay(alignment: .bottomTrailing) { PlayHint().opacity(over ? 1 : 0) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(t("Κλικ για να παίξει στην οθόνη", "Click to play it on the screen"))
            .accessibilityLabel(t("Παίξε το εφέ \(effect.title) στην οθόνη", "Play the \(effect.title) effect on the screen"))
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(effect.title).font(.system(size: 13, weight: .semibold))
                    Text(effect.note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                CustomizeButton(id: effect.id, title: effect.title, action: customize)
                Toggle(effect.title, isOn: $on).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(effect.tint)
            }
            .padding(.horizontal, 12).frame(height: 50)
        }
        .background(Skin.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(over ? effect.tint.opacity(0.55) : Skin.line))
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}

private struct PlayHint: View {
    var body: some View { Image(systemName: "play.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.85)).padding(10).accessibilityHidden(true) }
}

/// Lit when the effect has been changed.
struct CustomizeButton: View {
    let id: String, title: String, action: () -> Void
    @ObservedObject private var looks = Looks.shared
    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3").font(.system(size: 12)).foregroundStyle(looks.isChanged(id) ? Skin.accent : .secondary)
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(t("Προσαρμογή", "Customise")).accessibilityLabel(t("Προσαρμογή: \(title)", "Customise \(title)"))
    }
}

private struct WakeCard: View {
    let effect: Effect
    @Binding var chosen: String
    let customize: () -> Void
    @State private var over = false

    var body: some View {
        let gone = chosen != "rotate" && Effect.any(chosen) == nil          // a plugin that was taken away: silk plays instead
        let picked = chosen == effect.id || chosen == "rotate" || (gone && effect.id == WakeStyle.silk.rawValue)
        return VStack(spacing: 0) {
            // Playing it doesn't pick it: that's the row below.
            Button { effect.play() } label: { EffectPreview(effect: effect, playing: over).overlay(alignment: .bottomTrailing) { PlayHint().opacity(over ? 1 : 0) }.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help(t("Κλικ για να παίξει στην οθόνη", "Click to play it on the screen"))
                .accessibilityLabel(t("Παίξε το \(effect.title) στην οθόνη", "Play \(effect.title) on the screen"))
            HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle").foregroundStyle(picked ? effect.tint : .secondary)
                Text(effect.title).fontWeight(.semibold).lineLimit(1)
                Spacer()
            }
            .font(.system(size: 13)).padding(.leading, 12).frame(height: 36)
            .contentShape(Rectangle()).onTapGesture { chosen = effect.id }
            .accessibilityElement(children: .ignore).accessibilityLabel(effect.title)
            .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton).accessibilityAction { chosen = effect.id }
            CustomizeButton(id: effect.id, title: effect.title, action: customize).padding(.trailing, 8)
            }
        }
        .background(Skin.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(picked ? effect.tint.opacity(0.8) : Skin.line, lineWidth: picked ? 1.5 : 1))
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}

/// What holds for every effect, with one of them playing to show it.
private struct GeneralPage: View {
    @AppStorage("intensity") private var intensity = 1.0
    @AppStorage("speed") private var speed = 1.0
    @AppStorage("outLight") private var out = true
    @AppStorage("quietFullScreen") private var quiet = true
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                EffectPreview(effect: Effect.connections[1], playing: true)
                    .frame(width: 300).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                PanelLine()
                row(t("Ένταση", "Strength")) {
                    Slider(value: $intensity, in: P.intensities).controlSize(.small).tint(Skin.accent).frame(width: 190).accessibilityLabel(t("Ένταση", "Strength"))
                    Text("\(Int((intensity * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                }
                PanelLine()
                row(t("Ταχύτητα", "Speed")) {
                    Picker(t("Ταχύτητα", "Speed"), selection: $speed) {
                        Text(t("Αργά", "Slow")).tag(P.speeds[0]); Text(t("Κανονικά", "Normal")).tag(P.speeds[1]); Text(t("Γρήγορα", "Fast")).tag(P.speeds[2])
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            Panel {
                toggle(t("Εφέ και στην αποσύνδεση", "Also when disconnecting"), t("Μια μικρή κίνηση όταν βγάζεις κάτι", "A small movement when you pull something out"), $out)
                PanelLine()
                toggle(t("Παύση σε πλήρη οθόνη", "Pause in full screen"), t("Για ταινίες, παιχνίδια και παρουσιάσεις· το ξύπνημα παίζει πάντα", "For films, games and slides; waking up always plays"), $quiet)
                PanelLine()
                toggle(t("Άνοιγμα στην εκκίνηση", "Open at login"), problem ?? t("Το Glow ξεκινά μαζί με το Mac", "Glow starts with your Mac"), Binding(get: { login }, set: setLogin), warn: problem != nil)
            }
            HStack {
                Spacer()
                Button(t("Επαναφορά έντασης και ταχύτητας", "Reset strength and speed")) { intensity = 1; speed = 1 }
                    .controlSize(.small).disabled(intensity == 1 && speed == 1)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in login = SMAppService.mainApp.status == .enabled }
    }

    private func row(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 10) { Text(title); Spacer(); control() }.font(.system(size: 13)).frame(height: 44)
    }

    private func toggle(_ title: String, _ note: String, _ on: Binding<Bool>, warn: Bool = false) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                Text(note).font(.system(size: 11)).foregroundStyle(warn ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
            Spacer()
            Toggle(title, isOn: on).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Skin.accent)
        }
        .frame(minHeight: 54)
    }

    private func setLogin(_ wanted: Bool) {
        do {
            if wanted { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
            if wanted, SMAppService.mainApp.status == .requiresApproval {
                problem = t("Άναψέ το και στις Ρυθμίσεις συστήματος.", "Turn it on in System Settings too.")
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { problem = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
}

private enum Page: String, CaseIterable {
    case wake, connections, battery, rules, effects, general

    var title: String {
        switch self {
        case .wake: t("Ξύπνημα", "Waking up")
        case .connections: t("Συνδέσεις", "Connections")
        case .battery: t("Μπαταρία", "Battery")
        case .rules: t("Κανόνες", "Rules")
        case .effects: t("Πρόσθετα εφέ", "More effects")
        case .general: t("Γενικά", "General")
        }
    }
    var symbol: String {
        switch self {
        case .wake: "sunrise.fill"
        case .connections: "cable.connector"
        case .battery: "battery.75percent"
        case .rules: "bolt.fill"
        case .effects: "sparkles"
        case .general: "gearshape"
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 800, height: 772)
    @AppStorage("page") private var page = Page.wake
    @AppStorage("livingLight") private var on = true
    @AppStorage("livingLightWake") private var wake = true
    @AppStorage("wakeStyle") private var style = "rotate"
    @State private var editing = P.defaults.string(forKey: "customize")         // a card's id; only ever set from the command line
    @ObservedObject private var plugins = Plugins.shared
    @Environment(\.accessibilityReduceMotion) private var still
    private let battery = batteryReading() != nil
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().overlay(Skin.line)
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 14)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if still {
                            Label(t("Η «Μείωση κίνησης» του macOS είναι ανοιχτή, οπότε παίζει μόνο μια απαλή λάμψη στην εγκοπή, και τίποτα στο ξύπνημα.",
                                    "Reduce Motion is on in macOS, so there is only a soft glow at the notch, and nothing on waking."), systemImage: "figure.walk.motion")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        if let card { CustomizerPage(card: card) } else { switch shown {
                        case .wake: grid { ForEach(Effect.wakes) { e in WakeCard(effect: e, chosen: $style) { editing = e.id } } }.disabled(!wake).opacity(wake ? 1 : 0.4)
                        case .connections: grid { ForEach(Effect.connections) { e in Card(e) { editing = e.id } } }
                        case .battery: grid { ForEach(Effect.battery) { e in Card(e) { editing = e.id } } }
                        case .rules: RulesPage { editing = $0.key }
                        case .effects: EffectsPage()
                        case .general: GeneralPage()
                        } }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
                .id(card?.id ?? shown.rawValue)                                                       // each page starts from its top
                .scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)     // a visible bar would push the cards aside
                .disabled(!on && !always).opacity(on || always ? 1 : 0.35)
            }
        }
        .frame(width: Self.size.width)
        .background(Skin.back)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onChange(of: page) { _, _ in editing = nil }
        .onAppear { plugins.watch(true) }
    }

    private var card: Effect? { editing.flatMap(Effect.any) }
    private var always: Bool { shown == .general || shown == .effects }
    private var shown: Page { page == .battery && !battery ? .wake : page }

    private func grid(@ViewBuilder _ cards: () -> some View) -> some View { LazyVGrid(columns: columns, spacing: 14, content: cards) }

    private var header: some View {
        HStack(spacing: 14) {
            if card != nil {
                Button { editing = nil } label: { Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30).background(Skin.card, in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel(t("Πίσω", "Back"))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(card?.title ?? shown.title).font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text(note).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if shown == .wake, card == nil {
                Toggle(t("Εναλλάξ όλα", "Take turns"), isOn: Binding(get: { style == "rotate" }, set: { style = $0 ? "rotate" : WakeStyle.silk.rawValue }))
                    .toggleStyle(.checkbox).font(.system(size: 12)).disabled(!wake || !on)
                Toggle(t("Ξύπνημα", "Waking up"), isOn: $wake).toggleStyle(.switch).controlSize(.small).labelsHidden().tint(Skin.accent).disabled(!on)
            }
        }
        .frame(height: 42)
    }

    private var note: String {
        if !on, !always { return t("Σε παύση. Κανένα εφέ δεν παίζει.", "Paused. No effect plays.") }
        if card != nil { return t("Ό,τι αλλάζεις κρατιέται αμέσως.", "Changes are kept as you make them.") }
        return switch shown {
        case .wake: t("Διάλεξε ένα. Κλικ στην εικόνα για δοκιμή.", "Pick one. Click a picture to try it.")
        case .connections, .battery: t("Κλικ σε μια εικόνα για δοκιμή στην οθόνη σου.", "Click a picture to try it on your screen.")
        case .rules: t("Όταν γίνει κάτι, παίξε ένα εφέ.", "When something happens, play an effect.")
        case .effects: t("Εφέ που έφτιαξαν άλλοι, ή εσύ.", "Effects made by others, or by you.")
        case .general: t("Ισχύουν για όλα τα εφέ.", "These hold for every effect.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                Text("Glow").font(.system(size: 17, weight: .bold))
            }
            .padding(.leading, 4).padding(.bottom, 16)
            ForEach(Page.allCases.filter { battery || $0 != .battery }, id: \.self) { p in
                Button { page = p; editing = nil } label: {
                    HStack(spacing: 9) {
                        Image(systemName: p.symbol).font(.system(size: 13)).frame(width: 20).foregroundStyle(shown == p ? Color.white : Skin.accent)
                        Text(p.title).font(.system(size: 13, weight: shown == p ? .semibold : .regular))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).frame(height: 32)
                    .background(shown == p ? Skin.accent.opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(shown == p ? .isSelected : [])
            }
            Spacer()
            HStack {
                Text(t("Όλα τα εφέ", "All effects")).font(.system(size: 13))
                Spacer()
                Toggle(t("Όλα τα εφέ", "All effects"), isOn: $on).toggleStyle(.switch).controlSize(.small).labelsHidden().tint(Skin.accent)
            }
            .padding(.horizontal, 8)
            Text(t("Έκδοση \(version)\nΒασισμένο στο Veylit", "Version \(version)\nBased on Veylit")).font(.system(size: 11)).foregroundStyle(.tertiary)
                .padding(.horizontal, 8).padding(.top, 8)
        }
        .padding(.horizontal, 12).padding(.top, 44).padding(.bottom, 18)
        .frame(width: 186).background(Color.white.opacity(0.025))
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private(set) var window: NSWindow?

    func make() -> NSWindow {
        if let window { return window }
        PreviewStage.shared.load()
        let room = (NSScreen.main?.visibleFrame.height ?? 900) - 40
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: SettingsView.size.width, height: min(SettingsView.size.height, room)),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Glow"
        w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(red: 0.063, green: 0.067, blue: 0.090, alpha: 1)
        let host = NSHostingView(rootView: SettingsView())
        host.sizingOptions = []
        w.contentView = host
        w.contentMinSize = CGSize(width: SettingsView.size.width, height: 420)
        w.contentMaxSize = SettingsView.size
        w.center()
        w.delegate = self
        window = w
        return w
    }

    func windowWillClose(_ n: Notification) { Plugins.shared.watch(false); NSColorPanel.shared.orderOut(nil) }

    func show(page: String? = nil) {
        if let page { P.defaults.set(page, forKey: "page") }
        Plugins.shared.watch(true); Plugins.shared.load()
        make().makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    #if TOOLS
    /// Saves a picture of the window without putting it on screen. `-page general` picks the page.
    func snapshot(to path: String) {
        PreviewStage.shared.adopt(LightRenderer(format: .bgra8Unorm))
        Plugins.shared.loadNow()
        let w = make(), view = w.contentView!
        w.setContentSize(SettingsView.size)
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // How heavy a moving preview is: every effect, through a whole loop.
        for e in Effect.connections + Effect.battery + Effect.wakes + Plugins.shared.edges.map(Effect.plugin) {
            var drawn = 0, worst = 0.0, sum = 0.0
            for i in 0..<360 {
                guard let m = e.moment(at: Double(i) / 60) else { continue }
                let a = CACurrentMediaTime()
                guard PreviewStage.shared.image(m.0, at: m.1) != nil else { print(e.title, "FAILED"); break }
                let ms = (CACurrentMediaTime() - a) * 1000
                drawn += 1; sum += ms; worst = max(worst, ms)
            }
            print(e.title, "frames \(drawn)", String(format: "avg %.1f ms, worst %.1f ms", sum / Double(max(drawn, 1)), worst))
        }
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    #endif
}

/// The menu bar mark: a screen with its lower edge lit.
func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        let r = CGRect(x: 1.75, y: 3.25, width: 14.5, height: 11.5)
        let screen = NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3)
        NSColor.black.withAlphaComponent(0.45).setStroke(); screen.lineWidth = 1.2; screen.stroke()
        let lit = NSBezierPath()
        lit.move(to: CGPoint(x: r.minX, y: r.minY + 5))
        lit.line(to: CGPoint(x: r.minX, y: r.minY + 3))
        lit.appendArc(withCenter: CGPoint(x: r.minX + 3, y: r.minY + 3), radius: 3, startAngle: 180, endAngle: 270)
        lit.line(to: CGPoint(x: r.maxX - 3, y: r.minY))
        lit.appendArc(withCenter: CGPoint(x: r.maxX - 3, y: r.minY + 3), radius: 3, startAngle: 270, endAngle: 360)
        lit.line(to: CGPoint(x: r.maxX, y: r.minY + 5))
        lit.lineWidth = 2.2; lit.lineCapStyle = .round
        NSColor.black.setStroke(); lit.stroke()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Glow"
    return image
}
