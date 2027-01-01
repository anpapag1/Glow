// The settings window, its cards and its pages.
import AppKit
import ServiceManagement
import SwiftUI

struct Card: View {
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
    @ObservedObject private var mover = SettingsMover.shared
    @AppStorage("quietCalls") private var calls = false
    @AppStorage("quietHours") private var hours = false
    @AppStorage("quietFrom") private var from = "22:00"
    @AppStorage("quietTo") private var to = "07:00"

    var body: some View {
        if let q = mover.question { SettingsFileQuestion(question: q) } else { all }
    }

    private var all: some View {
        VStack(spacing: 14) {
            SettingsFileNews()
            Panel {
                EffectPreview(effect: Effect.connections[1], playing: true)
                    .frame(width: 300).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                PanelLine()
                PalettePicker()
                PanelLine()
                PanelRow(title: t("Ένταση", "Strength")) {
                    Slider(value: $intensity, in: P.intensities).controlSize(.small).tint(Skin.accent).frame(width: 190).accessibilityLabel(t("Ένταση", "Strength"))
                    Percent(value: $intensity)
                }
                PanelLine()
                PanelRow(title: t("Ταχύτητα", "Speed")) {
                    Picker(t("Ταχύτητα", "Speed"), selection: $speed) {
                        Text(t("Αργά", "Slow")).tag(P.speeds[0]); Text(t("Κανονικά", "Normal")).tag(P.speeds[1]); Text(t("Γρήγορα", "Fast")).tag(P.speeds[2])
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            Panel {
                SwitchRow(title: t("Εφέ και στην αποσύνδεση", "Also when disconnecting"), note: t("Μια μικρή κίνηση όταν βγάζεις κάτι", "A small movement when you pull something out"), on: $out)
                PanelLine()
                SwitchRow(title: t("Παύση σε πλήρη οθόνη", "Pause in full screen"), note: t("Για ταινίες, παιχνίδια και παρουσιάσεις· το ξύπνημα παίζει πάντα", "For films, games and slides; waking up always plays"), on: $quiet)
                PanelLine()
                SwitchRow(title: t("Ησυχία στις κλήσεις", "Quiet during calls"), note: t("Όσο μια εφαρμογή χρησιμοποιεί την κάμερα ή το μικρόφωνο", "While an app is using the camera or the microphone"), on: $calls)
                PanelLine()
                SwitchRow(title: t("Ώρες ησυχίας", "Quiet hours"), note: hours && from == to ? t("Βάλε δύο διαφορετικές ώρες", "Pick two different times") : t("Παίζουν μόνο το ξύπνημα και ό,τι ζητάς εσύ", "Only waking up and what you ask for still play"), on: $hours, warn: hours && from == to)
                if hours {
                    HStack(spacing: 10) {
                        Text(t("Από", "From")); TimeOfDay(title: t("Από", "From"), value: $from)
                        Text(t("έως", "to")); TimeOfDay(title: t("Έως", "To"), value: $to)
                        Spacer()
                    }
                    .font(.system(size: 13)).padding(.bottom, 14)
                }
                PanelLine()
                ScreensRow()
                LoginRow()
            }
            SettingsFilePanel()
            HStack {
                Spacer()
                Button(t("Επαναφορά έντασης και ταχύτητας", "Reset strength and speed")) { intensity = 1; speed = 1 }
                    .controlSize(.small).disabled(intensity == 1 && speed == 1)
            }
        }
    }
}

/// Only there when there is something to choose, or something that was chosen earlier.
private struct ScreensRow: View {
    @AppStorage(P.screensKey) private var choice = Screens.Choice.own
    @State private var several = Screens.connected.count > 1
    private let builtin = Screens.hasBuiltin

    var body: some View {
        Group {
            if several || choice != .own {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("Το φως εμφανίζεται", "Show the light on")).font(.system(size: 13))
                        Text(note).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(t("Το φως εμφανίζεται", "Show the light on"), selection: $choice) {
                        Text(builtin ? t("Στην οθόνη του Mac", "The Mac's own screen") : t("Στην κύρια οθόνη", "The main screen")).tag(Screens.Choice.own)
                        Text(t("Στην οθόνη σε χρήση", "The screen in use")).tag(Screens.Choice.pointer)
                        Text(t("Σε όλες τις οθόνες", "Every screen")).tag(Screens.Choice.all)
                    }
                    .labelsHidden().fixedSize()
                }
                .frame(minHeight: 54)
                PanelLine()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in several = Screens.connected.count > 1 }
    }

    private var note: String {
        choice == .pointer ? t("Εκεί που είναι ο δείκτης· το ξύπνημα δεν αλλάζει", "Where the pointer is; waking up doesn't change")
            : t("Για συνδέσεις, μπαταρία και κανόνες", "For connections, battery and rules")
    }
}

/// A time kept as "22:00".
private struct TimeOfDay: View {
    let title: String
    @Binding var value: String
    var body: some View {
        DatePicker(title, selection: Binding(get: {
            let m = When(.time, value).clock ?? 0
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); value = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }), displayedComponents: .hourAndMinute).labelsHidden()
    }
}

/// Opening at login, which macOS keeps and may refuse.
private struct LoginRow: View {
    @State private var on = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        SwitchRow(title: t("Άνοιγμα στην εκκίνηση", "Open at login"), note: problem ?? t("Το Glow ξεκινά μαζί με το Mac", "Glow starts with your Mac"), on: Binding(get: { on }, set: set), warn: problem != nil)
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in on = SMAppService.mainApp.status == .enabled }
    }

    private func set(_ wanted: Bool) {
        do {
            if wanted { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
            if wanted, SMAppService.mainApp.status == .requiresApproval {
                problem = t("Άναψέ το και στις Ρυθμίσεις συστήματος.", "Turn it on in System Settings too.")
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { problem = error.localizedDescription }
        on = SMAppService.mainApp.status == .enabled
    }
}

/// The first thing anyone sees: what Glow does, where it lives, and the one setting that is easy to miss.
private struct Welcome: View {
    /// Everything Glow plays, one after the other.
    private let all = Effect.connections.map { ($0, $0.title) }
        + Effect.battery(here: batteryReading() != nil).map { ($0, Page.battery.title + ": " + $0.title) }
        + Effect.wakes.map { ($0, Page.wake.title + ": " + $0.title) }
    @State private var turn = 0

    var body: some View {
        let (effect, name) = all[turn % all.count]
        VStack(spacing: 0) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72).accessibilityHidden(true)
            Text(t("Το Glow είναι έτοιμο", "Glow is ready")).font(.system(size: 26, weight: .bold)).padding(.top, 10).accessibilityAddTraits(.isHeader)
            Text(t("Σύνδεσε κάτι, άνοιξε το καπάκι, και λίγο φως τρέχει στην άκρη της οθόνης.", "Plug something in or open the lid, and a little light runs along the edge of the screen."))
                .font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 6)
            EffectPreview(effect: effect, playing: true).frame(width: 420).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.line)).padding(.top, 24)
                .task(id: turn) {
                    do { try await Task.sleep(for: .seconds(effect.shown.loop / (P.speed * Looks.shared[effect.id].speed))) } catch { return }
                    turn += 1
                }
            Text(name).font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 8).padding(.bottom, 14)
            Panel {
                HStack(spacing: 10) {
                    Image(nsImage: menuBarIcon()).renderingMode(.template).foregroundStyle(Skin.accent).frame(width: 22).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("Μένει στη γραμμή μενού", "It lives in the menu bar")).font(.system(size: 13))
                        Text(t("Από εκεί ανοίγουν οι ρυθμίσεις και η παύση", "Settings and pause are there")).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .frame(minHeight: 54)
                PanelLine()
                LoginRow()
            }
            .frame(width: 420)
            HStack(spacing: 12) {
                Button { effect.play() } label: { Label(t("Δείξ' το στην οθόνη μου", "Show me on my screen"), systemImage: "play.fill") }
                Button(t("Ξεκίνα", "Get started")) { Route.shared.welcome = false }.buttonStyle(.borderedProminent).tint(Skin.accent).keyboardShortcut(.defaultAction)
            }
            .controlSize(.large).padding(.top, 24)
            Text(t("Δεν χρειάζεται καμία άδεια του macOS.", "It needs no macOS permissions.")).font(.system(size: 11)).foregroundStyle(.tertiary).padding(.top, 14)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Where in the settings someone is, so that the menu can send them to a card.
@MainActor private final class Route: ObservableObject {
    static let shared = Route()
    @Published private(set) var card: String?
    @Published private(set) var fresh = false              // the card is a rule made a moment ago
    @Published var welcome = false
    #if TOOLS
    private init() { card = P.defaults.string(forKey: "customize"); welcome = P.defaults.bool(forKey: "welcome") }      // for a picture
    #endif
    func go(_ id: String?, fresh: Bool = false) { card = id; self.fresh = fresh }
}

private enum Page: String, CaseIterable {
    case wake, connections, battery, timer, rules, effects, general

    var title: String {
        switch self {
        case .wake: t("Ξύπνημα", "Waking up")
        case .connections: t("Συνδέσεις", "Connections")
        case .battery: t("Μπαταρία", "Battery")
        case .timer: Effect.timer.title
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
        case .timer: "timer"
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
    @ObservedObject private var route = Route.shared
    @ObservedObject private var plugins = Plugins.shared
    @Environment(\.accessibilityReduceMotion) private var still
    private let battery = batteryReading() != nil
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)

    var body: some View {
        Group { if route.welcome { Welcome().transition(.opacity) } else { pages.transition(.opacity) } }
            .animation(still ? nil : .easeOut(duration: 0.25), value: route.welcome)
            .frame(width: Self.size.width)
            .background(Skin.back)
            .ignoresSafeArea()
            .environment(\.colorScheme, .dark)
            .onAppear { plugins.watch(true) }
    }

    private var pages: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().overlay(Skin.line)
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 14)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !on { paused }
                        if still {
                            Label(t("Η «Μείωση κίνησης» του macOS είναι ανοιχτή, οπότε παίζει μόνο μια απαλή λάμψη στην εγκοπή, και τίποτα στο ξύπνημα.",
                                    "Reduce Motion is on in macOS, so there is only a soft glow at the notch, and nothing on waking."), systemImage: "figure.walk.motion")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        if let card { CustomizerPage(card: card) } else { switch shown {
                        case .wake: grid { ForEach(Effect.wakes) { e in WakeCard(effect: e, chosen: $style) { route.go(e.id) } } }.disabled(!wake).opacity(wake ? 1 : 0.4)
                        case .connections: grid { ForEach(Effect.connections) { e in Card(e) { route.go(e.id) } } }
                        case .battery: BatteryPage(battery: battery) { route.go($0) }
                        case .timer: grid { Card(.timer) { route.go(Effect.timer.id) } }; TimerPanel()
                        case .rules: RulesPage { route.go($0.key, fresh: $1) }
                        case .effects: EffectsPage()
                        case .general: GeneralPage()
                        } }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
                .id(card?.id ?? shown.rawValue).transition(.opacity)                                  // each page starts from its top
                .scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)     // a visible bar would push the cards aside
            }
            .animation(still ? nil : .easeOut(duration: 0.16), value: card?.id ?? shown.rawValue)
        }
    }

    /// Nothing plays by itself now, but everything can still be tried and changed.
    private var paused: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill").foregroundStyle(.orange)
            Text(Pause.until.map { t("Σε παύση μέχρι τις \(clock($0))", "Paused until \(clock($0))") } ?? t("Σε παύση. Κανένα εφέ δεν παίζει μόνο του.", "Paused. No effect plays by itself.")).font(.system(size: 12))
            Spacer()
            Button(t("Συνέχεια", "Resume")) { Pause.shared.end() }.controlSize(.small)
        }
        .newsBox(.orange.opacity(0.12))
    }

    private var card: Effect? { route.card.flatMap(Effect.any) }
    private var shown: Page { page }

    private func grid(@ViewBuilder _ cards: () -> some View) -> some View { LazyVGrid(columns: columns, spacing: 14, content: cards) }

    private var header: some View {
        HStack(spacing: 14) {
            if card != nil {
                Button { route.go(nil) } label: { Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30).background(Skin.card, in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel(t("Πίσω", "Back"))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(card?.title ?? shown.title).font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text(note).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if shown == .wake, card == nil {
                Toggle(t("Εναλλάξ όλα", "Take turns"), isOn: Binding(get: { style == "rotate" }, set: { style = $0 ? "rotate" : WakeStyle.silk.rawValue }))
                    .toggleStyle(.checkbox).font(.system(size: 12)).disabled(!wake)
                Toggle(t("Ξύπνημα", "Waking up"), isOn: $wake).toggleStyle(.switch).controlSize(.small).labelsHidden().tint(Skin.accent)
            }
            if card != nil, route.fresh { Button(t("Τέλος", "Done")) { route.go(nil) }.buttonStyle(.borderedProminent).tint(Skin.accent) }
        }
        .frame(height: 42)
    }

    private var note: String {
        if card != nil { return route.fresh ? t("Ο κανόνας μπήκε. Διάλεξε το φως του.", "The rule is on. Now pick its light.") : t("Ό,τι αλλάζεις κρατιέται αμέσως.", "Changes are kept as you make them.") }
        return switch shown {
        case .wake: t("Διάλεξε ένα. Κλικ στην εικόνα για δοκιμή.", "Pick one. Click a picture to try it.")
        case .connections, .battery: t("Κλικ σε μια εικόνα για δοκιμή στην οθόνη σου.", "Click a picture to try it on your screen.")
        case .timer: t("Ξεκινά από το εικονίδιο του Glow στη γραμμή μενού.", "Start it from Glow's icon in the menu bar.")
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
            ForEach(Array(Page.allCases.enumerated()), id: \.element) { i, p in
                Button { page = p; route.go(nil) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: p.symbol).font(.system(size: 13)).frame(width: 20).foregroundStyle(shown == p ? Color.white : Skin.accent)
                        Text(p.title).font(.system(size: 13, weight: shown == p ? .semibold : .regular))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).frame(height: 32)
                    .background(shown == p ? Skin.accent.opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command).accessibilityAddTraits(shown == p ? .isSelected : [])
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
        defer { PreviewStage.shared.load() }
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
        if let place, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(place) }) { w.setFrame(place, display: false) }
        w.delegate = self
        window = w
        return w
    }

    private var place: CGRect?

    func windowWillClose(_ n: Notification) {
        Plugins.shared.watch(false)
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
        // The settings are open for a minute and Glow runs for weeks, so nothing of them stays behind.
        place = window?.frame
        Route.shared.go(nil); Route.shared.welcome = false
        SettingsMover.shared.cancel()
        DispatchQueue.main.async { MainActor.assumeIsolated {
            guard let w = self.window, !w.isVisible else { return }
            w.contentView = nil; w.delegate = nil; self.window = nil
            PreviewStage.shared.unload()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        } }
    }

    func show(page: String? = nil, card: String? = nil, welcome: Bool = false) {
        let page = page ?? card.map { id in (id.hasPrefix("rule:") ? .rules : Effect.connections.contains { $0.id == id } ? .connections : id == Effect.timer.id ? .timer : Effect.card(id) != nil ? .battery : Page.wake).rawValue }
        if let page { P.defaults.set(page, forKey: "page"); Route.shared.go(card) }
        Route.shared.welcome = welcome
        Plugins.shared.watch(true); Plugins.shared.load()
        make().makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    #if TOOLS
    /// Saves a picture of the window without putting it on screen. `-page general` picks the page.
    func snapshot(to path: String) {
        PreviewStage.shared.posing = true; PreviewStage.shared.notched = P.bool("notch", true)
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
