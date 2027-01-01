// The settings window, its cards and its pages.
import AppKit
import ServiceManagement
import SwiftUI

/// Lit when the effect has been changed.
struct CustomizeButton: View {
    let id: String, title: String, action: () -> Void
    @ObservedObject private var looks = Looks.shared
    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3").font(.system(size: 12)).foregroundStyle(looks.isChanged(id) ? Skin.accent : .secondary)
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(t("Προσαρμογή", "Customise")).accessibilityLabel(t("Προσαρμογή: \(title)", "Customise \(title)") + (looks.isChanged(id) ? t(", αλλαγμένο", ", changed") : ""))
    }
}

/// What holds for every effect, with one of them playing to show it.
private struct GeneralPage: View {
    @AppStorage("intensity") private var intensity = 1.0
    @AppStorage("speed") private var speed = 1.0
    @AppStorage("outLight") private var out = true

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                EffectPreview(effect: Effect.connections[1], playing: true)
                    .frame(width: 300).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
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
                ScreensRow()
                LoginRow()
            }
            Text(t("Ησυχία", "Quiet")).font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            QuietPage()
            Text(t("Νέες εκδόσεις", "New versions")).font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            UpdatesPanel()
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

/// Opening at login, which macOS keeps and may refuse.
private struct LoginRow: View {
    @State private var on = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        SwitchRow(title: t("Άνοιγμα κατά την είσοδο", "Open at login"), note: problem ?? t("Το Glow ξεκινά μαζί με το Mac", "Glow starts with your Mac"), on: Binding(get: { on }, set: set), warn: problem != nil)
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
        + (batteryReading() == nil ? [] : Effect.battery.map { ($0, t("Μπαταρία", "Battery") + ": " + $0.title) })
        + Effect.wakes.map { ($0, t("Ξύπνημα", "Waking up") + ": " + $0.title) }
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
                PanelLine()
                UpdatesSwitch()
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
    enum Place: Equatable { case trigger(String, fresh: Bool), wake(String), add(tab: String) }
    static let shared = Route()
    @Published private(set) var path: [Place] = []          // what was opened on top of the page, the last one in front
    @Published var page = P.defaults.string(forKey: "page") ?? "wake" { didSet { P.defaults.set(page, forKey: "page") } }
    @Published var welcome = false
    @Published var peeking = false                          // the sidebar over the page, where there is no room beside it
    #if TOOLS
    private init() {                                        // for a picture
        if let id = P.defaults.string(forKey: "customize") { open(card: id) }
        if let tab = P.defaults.string(forKey: "adding") { path = [.add(tab: tab)] }
        welcome = P.defaults.bool(forKey: "welcome")
    }
    #endif
    func go(_ page: String) { self.page = page; path = []; peeking = false }
    func push(_ p: Place) { path.append(p) }
    func back() { _ = path.popLast() }
    /// Opens a card by the name the light engine knows it by.
    func open(card: String) {
        let id = Trigger.owner(card)
        path = [.trigger(id, fresh: false)] + (id == Trigger.wake && card != id ? [.wake(card)] : [])
        if let tab = Board.shared.tab(of: id) { page = tab.id }
    }
}

private enum Library: String, CaseIterable {
    case rules, effects, ai, general
    var title: String {
        switch self {
        case .rules: t("Κανόνες", "Rules")
        case .effects: t("Εφέ", "Effects")
        case .ai: "AI"
        case .general: t("Γενικά", "General")
        }
    }
    var symbol: String {
        switch self {
        case .rules: "bolt.fill"
        case .effects: "wand.and.stars"
        case .ai: "sparkles.rectangle.stack"
        case .general: "gearshape"
        }
    }
    var note: String {
        switch self {
        case .rules: t("Πότε παίζει κάτι. Το φως του αλλάζει μέσα στο tab του.", "When something plays. Its light is changed in its tab.")
        case .effects: t("Πώς είναι το κάθε φως, και πού παίζει.", "What each light looks like, and where it plays.")
        case .ai: t("Πες τι θέλεις, και το φτιάχνει ένα AI μέσα στο Glow.", "Say what you want, and an AI makes it in Glow.")
        case .general: t("Ισχύουν για όλα τα εφέ.", "These hold for every effect.")
        }
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 980, height: 740), least = CGSize(width: 420, height: 420)
    private static let side = 200.0, roomy = 680.0          // below that the sidebar goes over the page
    @AppStorage("livingLight") private var on = true
    @AppStorage("sidebar") private var open = true
    @State private var editing = false
    @ObservedObject private var route = Route.shared
    @ObservedObject private var board = Board.shared
    @ObservedObject private var rules = Rules.shared
    @ObservedObject private var plugins = Plugins.shared
    @Environment(\.accessibilityReduceMotion) private var still
    private let battery = batteryReading() != nil

    var body: some View {
        Group { if route.welcome { Welcome().transition(.opacity) } else { pages.transition(.opacity) } }
            .animation(still ? nil : .easeOut(duration: 0.25), value: route.welcome)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Skin.back)
            .ignoresSafeArea()
            .environment(\.colorScheme, .dark)
            .onAppear { plugins.watch(true) }
    }

    private var pages: some View {
        GeometryReader { g in
            let wide = g.size.width >= Self.roomy, beside = wide && open
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    if beside { sidebar.transition(.move(edge: .leading)); Divider().overlay(Skin.line) }
                    content
                }
                if !wide, route.peeking {
                    Color.black.opacity(0.45).onTapGesture { route.peeking = false }.transition(.opacity).accessibilityHidden(true)
                    sidebar.background(Skin.back).shadow(radius: 18).transition(.move(edge: .leading))
                }
                Button("") { toggle(wide) }.keyboardShortcut("s", modifiers: [.command, .control]).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
            }
            .animation(still ? nil : .easeOut(duration: 0.2), value: beside)
            .animation(still ? nil : .easeOut(duration: 0.2), value: route.peeking)
            .onReceive(NotificationCenter.default.publisher(for: SettingsWindow.sidebar)) { _ in toggle(wide) }
            .onChange(of: wide) { route.peeking = false }
        }
    }

    private func toggle(_ wide: Bool) { if wide { open.toggle() } else { route.peeking.toggle() } }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 24).padding(.top, 38).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !on { paused }
                    if still {
                        Label(t("Η «Μείωση κίνησης» του macOS είναι ανοιχτή, οπότε παίζει μόνο μια απαλή λάμψη στην εγκοπή, και τίποτα στο ξύπνημα.",
                                "Reduce Motion is on in macOS, so there is only a soft glow at the notch, and nothing on waking."), systemImage: "figure.walk.motion")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    page
                }
                .frame(maxWidth: readable ? 760 : .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: readable ? .center : .leading)
            }
            .id(place).transition(.opacity)                                 // each page starts from its top
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.never)     // a visible bar would push the cards aside
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(still ? nil : .easeOut(duration: 0.16), value: place)
    }

    /// Rows are hard to follow across a wide window; cards just become more.
    private var readable: Bool { !route.path.isEmpty || library == .rules || library == .ai || library == .general }
    private var place: String { shownPage + "\(route.path)" }
    private var tabs: [Tab] { board.tabs.filter { battery || $0.id != "battery" } }
    private var library: Library? { Library(rawValue: route.page == "quiet" ? "general" : route.page) }
    private var tab: Tab? { library != nil ? nil : tabs.first { $0.id == route.page } ?? tabs.first }
    private var shownPage: String { library?.rawValue ?? tab?.id ?? "" }

    @ViewBuilder private var page: some View {
        switch route.path.last {
        case .trigger(let id, _): if let tr = Trigger.find(id) { TriggerPage(trigger: tr) { route.push(.wake($0)) } }
        case .wake(let id): if let e = Effect.any(id) { CustomizerPage(card: e) }
        case .add(let id): RulesPage(target: id, open: { route.go(id); route.push(.trigger($0, fresh: $1)) }, show: { route.go($0) })
        case nil:
            if let tab { TabPage(tab: tab, edit: { route.push(.trigger($0, fresh: false)) }, add: { route.push(.add(tab: tab.id)) }) }
            else {
                switch library {
                case .rules: RulesPage(open: { route.push(.trigger($0, fresh: $1)) }, show: { route.go($0) })
                case .effects: EffectsPage(open: { route.push(.trigger($0, fresh: false)) }, ask: { route.go(Library.ai.rawValue) })
                case .ai: AIPage { route.push(.trigger($0, fresh: false)) }
                default: GeneralPage()
                }
            }
        }
    }

    /// Nothing plays by itself now, but everything can still be tried and changed.
    private var paused: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill").foregroundStyle(.orange)
            Text(Pause.until.map { t("Σε παύση έως \(clock($0))", "Paused until \(clock($0))") } ?? t("Σε παύση. Κανένα εφέ δεν παίζει μόνο του.", "Paused. No effect plays by itself.")).font(.system(size: 12))
            Spacer()
            Button(t("Συνέχεια", "Resume")) { Pause.shared.end() }.controlSize(.small)
        }
        .newsBox(.orange.opacity(0.12))
    }

    // MARK: the top of a page

    private var title: String {
        switch route.path.last {
        case .trigger(let id, _): Trigger.find(id)?.title ?? ""
        case .wake(let id): Effect.any(id)?.title ?? ""
        case .add(let id): t("Νέο στο «\(board.tab(id)?.title ?? "")»", "New in “\(board.tab(id)?.title ?? "")”")
        case nil: library?.title ?? tab?.title ?? ""
        }
    }

    private var note: String {
        switch route.path.last {
        case .trigger(let id, let fresh): fresh ? t("Μπήκε. Διάλεξε το φως του.", "It's in. Now pick its light.") : Trigger.find(id)?.note ?? ""
        case .wake: t("Ό,τι αλλάζεις κρατιέται αμέσως.", "Changes are kept as you make them.")
        case .add: t("Διάλεξε πότε θα παίζει. Μετά διαλέγεις το φως.", "Pick when it plays. Its light comes next.")
        case nil: library?.note ?? (tab?.cards.isEmpty == true ? t("Άδειο ακόμα.", "Empty so far.") : t("Πάτα μια εικόνα για να παίξει στην οθόνη. Με το ποντίκι πάνω της βλέπεις και τις καταστάσεις.", "Press a picture to play it on the screen. Point at it to see its states."))
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            if !route.path.isEmpty {
                Button { route.back() } label: { Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold)).frame(width: 30, height: 30).background(Skin.card, in: Circle()).contentShape(Circle()) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel(t("Πίσω", "Back"))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.system(size: 20, weight: .bold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    if route.path.isEmpty, let tab {
                        Button { editing = true } label: { Image(systemName: "pencil").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 22, height: 22).contentShape(Rectangle()) }
                            .buttonStyle(.plain).help(t("Όνομα και σύμβολο", "Name and symbol")).accessibilityLabel(t("Επεξεργασία tab", "Edit tab"))
                            .popover(isPresented: $editing, arrowEdge: .bottom) { TabEditor(tab: tab) { editing = false }.id(tab.id) }
                    }
                }
                Text(note).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if case .trigger(_, fresh: true) = route.path.last { Button(t("Τέλος", "Done")) { route.back() }.buttonStyle(.borderedProminent).tint(Skin.accent) }
        }
        .frame(height: 46)
    }

    // MARK: the sidebar

    private func item(_ id: String, _ title: String, _ symbol: String, key: Int?) -> some View {
        let here = shownPage == id
        return Button { route.go(id) } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 13)).frame(width: 20).foregroundStyle(here ? Color.white : Skin.accent)
                Text(title).font(.system(size: 13, weight: here ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 32)
            .background(here ? Skin.accent.opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).keyboardShortcut(key.map { KeyboardShortcut(KeyEquivalent(Character("\($0)"))) }).accessibilityAddTraits(here ? .isSelected : [])
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(tabs.enumerated()), id: \.element.id) { i, tab in
                        item(tab.id, tab.title, tab.symbol, key: i < 6 ? i + 1 : nil).contextMenu {
                            Button(t("Όνομα και σύμβολο…", "Name and symbol…")) { route.go(tab.id); editing = true }
                            Button(t("Πιο πάνω", "Move up")) { board.moveTab(tab.id, by: -1) }.disabled(i == 0)
                            Button(t("Πιο κάτω", "Move down")) { board.moveTab(tab.id, by: 1) }.disabled(i == tabs.count - 1)
                            if tab.id != Tab.custom { Divider(); Button(t("Διαγραφή tab", "Delete tab")) { board.remove(tab.id) } }
                        }
                    }
                    Button { if let new = board.add(t("Νέο tab", "New tab")) { route.go(new.id); editing = true } } label: {
                        HStack(spacing: 9) { Image(systemName: "plus").font(.system(size: 12)).frame(width: 20); Text(t("Νέο tab", "New tab")).font(.system(size: 13)); Spacer(minLength: 0) }
                            .foregroundStyle(.secondary).padding(.horizontal, 8).frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(board.tabs.count >= Board.most)
                    Divider().overlay(Skin.line).padding(.vertical, 8).padding(.horizontal, 8)
                    ForEach(Array(Library.allCases.enumerated()), id: \.element) { i, l in item(l.rawValue, l.title, l.symbol, key: (7 + i) % 10) }
                }
            }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
            HStack {
                Text(t("Όλα τα εφέ", "All effects")).font(.system(size: 13))
                Spacer()
                Toggle(t("Όλα τα εφέ", "All effects"), isOn: $on).toggleStyle(.switch).controlSize(.small).labelsHidden().tint(Skin.accent)
            }
            .padding(.horizontal, 8).padding(.top, 8)
            Text(t("Glow \(version), βασισμένο στο Veylit", "Glow \(version), based on Veylit")).font(.system(size: 10)).foregroundStyle(.tertiary)
                .padding(.horizontal, 8).padding(.top, 6)
        }
        .padding(.horizontal, 12).padding(.top, 46).padding(.bottom, 16)
        .frame(width: Self.side).background(Color.white.opacity(0.025))
    }

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

/// Beside the window's own three buttons, where it stays when the sidebar is closed.
private struct SidebarButton: View {
    var body: some View {
        Button { NotificationCenter.default.post(name: SettingsWindow.sidebar, object: nil) } label: { Image(systemName: "sidebar.left").font(.system(size: 14)).foregroundStyle(.secondary).frame(width: 30, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.plain).padding(.leading, 6).help(t("Πλαϊνή στήλη (⌃⌘S)", "Sidebar (⌃⌘S)")).accessibilityLabel(t("Πλαϊνή στήλη", "Sidebar")).environment(\.colorScheme, .dark)
    }
}

@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    nonisolated static let sidebar = Notification.Name("sidebar")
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
        w.contentMinSize = SettingsView.least
        let button = NSTitlebarAccessoryViewController()
        button.layoutAttribute = .leading
        button.view = NSHostingView(rootView: SidebarButton()); button.view.frame.size = CGSize(width: 40, height: 28)
        w.addTitlebarAccessoryViewController(button)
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
        Route.shared.go(Route.shared.page); Route.shared.welcome = false
        DispatchQueue.main.async { MainActor.assumeIsolated {
            guard let w = self.window, !w.isVisible else { return }
            w.contentView = nil; w.delegate = nil; self.window = nil
            PreviewStage.shared.unload()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        } }
    }

    func show(page: String? = nil, card: String? = nil, welcome: Bool = false) {
        Board.shared.tidy()
        if let page { Route.shared.go(page) }
        if let card { Route.shared.open(card: card) }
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
        if let c = P.defaults.string(forKey: "charger") { Charger.shared.set(.init(full: c.hasPrefix("full"), port: c == "full" ? .magSafe : .usbC(side: c.hasSuffix("right") ? 1 : c.hasSuffix("both") ? 2 : 0))) }
        let w = make(), view = w.contentView!
        w.setContentSize(CGSize(width: P.defaults.object(forKey: "wide") == nil ? SettingsView.size.width : P.defaults.double(forKey: "wide"), height: P.defaults.object(forKey: "tall") == nil ? SettingsView.size.height : P.defaults.double(forKey: "tall")))
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        // Presses first, if any: places from the top left, with spaces between them, or “side” for the sidebar's button.
        if let presses = P.defaults.string(forKey: "press") {
            w.setFrameOrigin(CGPoint(x: -20000, y: 0)); w.orderFrontRegardless(); w.makeKey()     // off every screen, but a real window
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            for press in presses.split(separator: " ") {
                let at = press.split(separator: ",").compactMap { Double($0) }
                if at.count == 2 {
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: at[0], y: view.bounds.height - at[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(e, atStart: false) }
                    }
                    while let e = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.3), inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
                } else { NotificationCenter.default.post(name: Self.sidebar, object: nil) }
                RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            }
        }
        let whole = view.superview ?? view                                   // with the title bar
        guard let rep = whole.bitmapImageRepForCachingDisplay(in: whole.bounds) else { return }
        whole.cacheDisplay(in: whole.bounds, to: rep)
        if P.defaults.bool(forKey: "brief") { try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)); return }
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
