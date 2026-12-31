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
        Effect(id: "livingLightPower", title: t("Φόρτιση", "Charging"), note: t("Με καλώδιο ρεύματος", "When power goes in"), tint: Color(red: 0.30, green: 0.85, blue: 0.58), poster: 0.40, into: .plugIn, out: .unplug),
        Effect(id: "pairLight", title: "Bluetooth", note: t("Ασύρματα ακουστικά", "Wireless headphones"), tint: Color(red: 0.15, green: 0.55, blue: 1.0), poster: 1.03, into: .pair, out: nil),
        Effect(id: key(.audio), title: t("Ακουστικά", "Headphones"), note: t("Με βύσμα ή USB", "By jack or USB"), tint: Color(red: 1.0, green: 0.30, blue: 0.68), poster: 1.10, into: .usb(kind: .audio, out: false), out: .usb(kind: .audio, out: true)),
        Effect(id: key(.device), title: t("Συσκευή USB", "USB device"), note: t("Ποντίκι, πληκτρολόγιο", "Mouse, keyboard"), tint: Color(red: 0.05, green: 0.78, blue: 0.76), poster: 0.75, into: .usb(kind: .device, out: false), out: .usb(kind: .device, out: true)),
        Effect(id: key(.storage), title: "USB stick", note: t("Δίσκοι και κινητά", "Drives and phones"), tint: Color(red: 1.0, green: 0.55, blue: 0.16), poster: 0.52, into: .usb(kind: .storage, out: false), out: .usb(kind: .storage, out: true)),
        Effect(id: key(.network), title: "Ethernet", note: t("Καλώδιο ή tethering", "Cable or tethering"), tint: Color(red: 0.20, green: 0.88, blue: 0.42), poster: 0.46, into: .usb(kind: .network, out: false), out: .usb(kind: .network, out: true)),
        Effect(id: Displays.key, title: t("Εξωτερική οθόνη", "External display"), note: t("HDMI ή USB-C", "HDMI or USB-C"), tint: Color(red: 0.55, green: 0.42, blue: 1.0), poster: 0.80, into: .screen(.leave), out: .screen(.back)),
    ]

    static let battery: [Effect] = [
        Effect(id: BatteryNews.low.key, title: t("Χαμηλή", "Low"), note: t("Μόλις πέσει στο 20%", "When it falls to 20%"), tint: Color(red: 1.0, green: 0.55, blue: 0.16), poster: 1.2, into: .battery(.low), out: nil),
        Effect(id: BatteryNews.critical.key, title: t("Πολύ χαμηλή", "Very low"), note: t("Μόλις πέσει στο 10%", "When it falls to 10%"), tint: Color(red: 1.0, green: 0.27, blue: 0.24), poster: 1.2, into: .battery(.critical), out: nil),
        Effect(id: BatteryNews.full.key, title: t("Γεμάτη", "Full"), note: t("Με MagSafe ή USB-C", "By MagSafe or USB-C"), tint: Color(red: 0.20, green: 0.88, blue: 0.42), poster: 1.25, into: .charged(magSafe: true), out: .charged(magSafe: false), either: true),
    ]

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

    func image(_ reaction: LightScore.Reaction, at t: Double) -> CGImage? {
        guard let renderer, let texture, let buffer = renderer.queue.makeCommandBuffer() else { return nil }
        var u = LightUniforms()
        u.W = Float(Self.size.width); u.H = Float(Self.size.height)
        u.pillX = u.W / 2; u.pillW = Float(Self.pill.width); u.pillH = Float(Self.pill.height); u.pillR = 7
        u.scale = Float(Self.pixels.w) / u.W
        let touch = Seam.right(of: Self.size)
        u.seamX = Float(touch.x); u.seamY = Float(touch.y); u.seamL = Float(touch.half)
        LightScore.apply(reaction, at: t, to: &u)
        renderer.encode(u, into: texture, buffer)
        buffer.commit(); buffer.waitUntilCompleted()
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
    @ObservedObject private var stage = PreviewStage.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began = Date()
    @AppStorage("intensity") private var intensity = 1.0          // redraws the still picture as the slider moves

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.23), Color(red: 0.17, green: 0.11, blue: 0.24), Color(red: 0.08, green: 0.06, blue: 0.13)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if playing, !still {
                TimelineView(.animation(minimumInterval: 1 / 60)) { now in frame(effect.moment(at: now.date.timeIntervalSince(began) * P.speed)) }
            } else {
                frame((effect.into, effect.poster)).id(intensity)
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

    @ViewBuilder private func frame(_ moment: (LightScore.Reaction, Double)?) -> some View {
        if let moment, let image = stage.image(moment.0, at: moment.1) {
            Image(decorative: image, scale: 1).resizable()
        } else {
            Color.clear
        }
    }
}

// MARK: - Window

private enum Look {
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

    init(_ effect: Effect) {
        self.effect = effect
        _on = AppStorage(wrappedValue: true, effect.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                if case .screen = effect.into { Displays.shared.demo(); return }
                let other = effect.either && second            // each click shows the other form
                LivingLight.shared.play(other ? effect.out ?? effect.into : effect.into)
                second.toggle()
            } label: {
                EffectPreview(effect: effect, playing: over)
                    .saturation(on ? 1 : 0).opacity(on ? 1 : 0.45)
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
                PlayHint().opacity(over ? 1 : 0)
                Toggle(effect.title, isOn: $on).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(effect.tint)
            }
            .padding(.horizontal, 12).frame(height: 50)
        }
        .background(Look.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(over ? effect.tint.opacity(0.55) : Look.line))
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}

private struct PlayHint: View {
    var body: some View { Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(.secondary).accessibilityHidden(true) }
}

private struct WakeCard: View {
    let style: WakeStyle
    @Binding var chosen: String
    @State private var over = false

    var body: some View {
        let effect = Effect.wake(style), picked = chosen == style.rawValue || WakeStyle(rawValue: chosen) == nil
        VStack(spacing: 0) {
            // Playing it doesn't pick it: that's the row below.
            Button { LivingLight.shared.previewWake(style) } label: { EffectPreview(effect: effect, playing: over).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help(t("Κλικ για να παίξει στην οθόνη", "Click to play it on the screen"))
                .accessibilityLabel(t("Παίξε το \(style.name) στην οθόνη", "Play \(style.name) on the screen"))
            HStack(spacing: 6) {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle").foregroundStyle(picked ? effect.tint : .secondary)
                Text(style.name).fontWeight(.semibold)
                Spacer()
                PlayHint().opacity(over ? 1 : 0)
            }
            .font(.system(size: 13)).padding(.horizontal, 12).frame(height: 36)
            .contentShape(Rectangle()).onTapGesture { chosen = style.rawValue }
            .accessibilityElement(children: .ignore).accessibilityLabel(style.name)
            .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton).accessibilityAction { chosen = style.rawValue }
        }
        .background(Look.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(picked ? effect.tint.opacity(0.8) : Look.line, lineWidth: picked ? 1.5 : 1))
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}

/// What holds for every effect.
private struct GeneralCard: View {
    @AppStorage("intensity") private var intensity = 1.0
    @AppStorage("speed") private var speed = 1.0
    @AppStorage("outLight") private var out = true
    @AppStorage("quietFullScreen") private var quiet = true

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(spacing: 14) {
                row(t("Ένταση", "Strength")) {
                    HStack(spacing: 8) {
                        Slider(value: $intensity, in: P.intensities).controlSize(.small).tint(Look.accent).accessibilityLabel(t("Ένταση", "Strength"))
                        Text("\(Int((intensity * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary).frame(width: 38, alignment: .trailing)
                    }
                }
                row(t("Ταχύτητα", "Speed")) {
                    Picker(t("Ταχύτητα", "Speed"), selection: $speed) {
                        Text(t("Αργά", "Slow")).tag(P.speeds[0]); Text(t("Κανονικά", "Normal")).tag(P.speeds[1]); Text(t("Γρήγορα", "Fast")).tag(P.speeds[2])
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 14) {
                toggle(t("Εφέ και στην αποσύνδεση", "Also when disconnecting"), $out)
                toggle(t("Παύση σε πλήρη οθόνη", "Pause in full screen"), $quiet)
                    .help(t("Το ξύπνημα παίζει πάντα.", "Waking up always plays."))
            }
            .frame(maxWidth: .infinity)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Look.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Look.line))
    }

    private func row(_ title: String, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 10) { Text(title).frame(width: 70, alignment: .leading); control().frame(maxWidth: .infinity) }.frame(height: 24)
    }

    private func toggle(_ title: String, _ on: Binding<Bool>) -> some View {
        HStack { Text(title); Spacer(); Toggle(title, isOn: on).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Look.accent) }.frame(height: 24)
    }
}

struct SettingsView: View {
    static let width: CGFloat = 780
    @AppStorage("livingLight") private var on = true
    @AppStorage("livingLightWake") private var wake = true
    @AppStorage("wakeStyle") private var style = "rotate"
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var problem: String?
    @Environment(\.accessibilityReduceMotion) private var still
    private let battery = batteryReading() != nil
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60, height: 60).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Glow").font(.system(size: 22, weight: .bold))
                    Text(on ? t("Φως στην άκρη της οθόνης, κάθε φορά που συνδέεις κάτι.", "Light at the edge of the screen when you connect something.") : t("Σε παύση. Κανένα εφέ δεν παίζει.", "Paused. No effect plays."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle(t("Όλα τα εφέ", "All effects"), isOn: $on).toggleStyle(.switch).labelsHidden().tint(Color(red: 0.35, green: 0.45, blue: 1.0))
            }
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if still {
                        Label(t("Η «Μείωση κίνησης» του macOS είναι ανοιχτή, οπότε παίζει μόνο μια απαλή λάμψη στην εγκοπή, και τίποτα στο ξύπνημα.",
                                "Reduce Motion is on in macOS, so there is only a soft glow at the notch, and nothing on waking."), systemImage: "figure.walk.motion")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    heading(t("Γενικά", "General"))
                    GeneralCard()
                    HStack(spacing: 14) {
                        heading(t("Ξύπνημα", "Waking up"))
                        Spacer()
                        Toggle(t("Εναλλάξ όλα", "Take turns"), isOn: Binding(get: { WakeStyle(rawValue: style) == nil }, set: { style = $0 ? "rotate" : WakeStyle.silk.rawValue }))
                            .toggleStyle(.checkbox).font(.system(size: 12)).disabled(!wake)
                        Toggle(t("Ξύπνημα", "Waking up"), isOn: $wake).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Look.accent)
                    }
                    .padding(.top, 10)
                    LazyVGrid(columns: columns, spacing: 14) { ForEach(WakeStyle.allCases, id: \.self) { WakeCard(style: $0, chosen: $style) } }
                        .disabled(!wake).opacity(wake ? 1 : 0.4)
                    heading(t("Συνδέσεις", "Connections")).padding(.top, 10)
                    LazyVGrid(columns: columns, spacing: 14) { ForEach(Effect.connections.filter { battery || $0.id != "livingLightPower" }) { Card($0) } }
                    if battery {
                        heading(t("Μπαταρία", "Battery")).padding(.top, 10)
                        LazyVGrid(columns: columns, spacing: 14) { ForEach(Effect.battery) { Card($0) } }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
                .disabled(!on).opacity(on ? 1 : 0.35)
            }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)      // a visible bar would push the cards aside

            Divider().overlay(Look.line)
            HStack {
                Toggle(t("Άνοιγμα στην εκκίνηση", "Open at login"), isOn: Binding(get: { login }, set: setLogin)).toggleStyle(.checkbox)
                if let problem { Text(problem).foregroundStyle(.orange).lineLimit(1) }
                Spacer()
                Text(t("Έκδοση \(version) · Βασισμένο στο Veylit", "Version \(version) · Based on Veylit")).foregroundStyle(.tertiary)
            }
            .font(.system(size: 12)).padding(.horizontal, 24).frame(height: 44)
        }
        .frame(width: Self.width)
        .background(Look.back)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in login = SMAppService.mainApp.status == .enabled }
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    private func heading(_ s: String) -> some View { Text(s).font(.system(size: 15, weight: .semibold)) }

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

@MainActor final class SettingsWindow {
    static let shared = SettingsWindow()
    private(set) var window: NSWindow?

    func make() -> NSWindow {
        if let window { return window }
        PreviewStage.shared.load()
        let room = (NSScreen.main?.visibleFrame.height ?? 900) - 40
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: SettingsView.width, height: min(1160, room)),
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
        w.contentMinSize = CGSize(width: SettingsView.width, height: 420)
        w.contentMaxSize = CGSize(width: SettingsView.width, height: 1160)
        w.center()
        window = w
        return w
    }

    func show() {
        make().makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Saves a picture of the window without putting it on screen.
    func snapshot(to path: String) {
        PreviewStage.shared.adopt(LightRenderer(format: .bgra8Unorm))
        let w = make(), view = w.contentView!
        w.contentMaxSize.height = 1640; w.setContentSize(CGSize(width: SettingsView.width, height: 1640))      // all of it, without scrolling
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        // How heavy a moving preview is: every effect, through a whole loop.
        for e in Effect.connections + Effect.battery + WakeStyle.allCases.map(Effect.wake) {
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
