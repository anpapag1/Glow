// What the rules about shortcuts, windows and the app in front listen to. None of it needs a permission:
// a shortcut is registered with macOS by itself, so no other key is ever seen, and of a window only its owner and size are read.
import AppKit
import Carbon.HIToolbox

/// "option+space": the names of the modifiers in one order, then the key's.
struct Shortcut: Equatable {
    static let modifiers: [(name: String, sign: String, carbon: Int, others: [String])] = [
        ("control", "⌃", controlKey, ["ctrl", "ctl", "⌃"]), ("option", "⌥", optionKey, ["alt", "opt", "⌥"]), ("shift", "⇧", shiftKey, ["⇧"]), ("command", "⌘", cmdKey, ["cmd", "⌘"])]
    /// By place on the keyboard, so that they are the same in every language.
    static let keys: [(name: String, sign: String, code: Int)] = {
        let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M,
                       kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
        let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        return [("space", "Space", kVK_Space), ("return", "↩", kVK_Return), ("tab", "⇥", kVK_Tab), ("delete", "⌫", kVK_Delete), ("left", "←", kVK_LeftArrow), ("right", "→", kVK_RightArrow), ("up", "↑", kVK_UpArrow), ("down", "↓", kVK_DownArrow)]
            + zip("abcdefghijklmnopqrstuvwxyz", letters).map { (String($0), $0.uppercased(), $1) } + zip("0123456789", digits).map { (String($0), String($0), $1) }
            + [("grave", "`", kVK_ANSI_Grave), ("minus", "-", kVK_ANSI_Minus), ("equal", "=", kVK_ANSI_Equal), ("comma", ",", kVK_ANSI_Comma), ("period", ".", kVK_ANSI_Period), ("slash", "/", kVK_ANSI_Slash),
               ("semicolon", ";", kVK_ANSI_Semicolon), ("quote", "'", kVK_ANSI_Quote), ("backslash", "\\", kVK_ANSI_Backslash), ("bracket-left", "[", kVK_ANSI_LeftBracket), ("bracket-right", "]", kVK_ANSI_RightBracket)]
            + functions.enumerated().map { ("f\($0 + 1)", "F\($0 + 1)", $1) }
    }()

    var held: Set<String>, key: String
    init(_ held: Set<String>, _ key: String) { self.held = held; self.key = key }
    init?(_ text: String) {
        let parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count <= 5, let last = parts.last, let k = Self.keys.first(where: { $0.name == last || $0.sign.lowercased() == last }) else { return nil }
        key = k.name; held = []
        for p in parts.dropLast() {
            guard let m = Self.modifiers.first(where: { $0.name == p || $0.others.contains(p) }) else { return nil }
            held.insert(m.name)
        }
    }

    var value: String { (Self.modifiers.map(\.name).filter(held.contains) + [key]).joined(separator: "+") }
    var text: String { Self.modifiers.filter { held.contains($0.name) }.map(\.sign).joined() + (Self.keys.first { $0.name == key }?.sign ?? key) }
    var carbon: (code: UInt32, held: UInt32) {
        (UInt32(Self.keys.first { $0.name == key }?.code ?? 0), UInt32(Self.modifiers.filter { held.contains($0.name) }.map(\.carbon).reduce(0, |)))
    }

    /// macOS keeps a registered shortcut from the app in front, so ⌘C or a bare letter would stop working there.
    var problem: Problem? {
        let function = key.first == "f" && key.count > 1
        return function || !held.isDisjoint(with: ["control", "option"]) ? nil
            : Problem("Η συντόμευση θέλει ⌃ ή ⌥, αλλιώς θα σταματούσε να δουλεύει στις άλλες εφαρμογές.", "A shortcut needs ⌃ or ⌥; without them it would stop working in other apps.")
    }
}

/// Tells when one of some shortcuts is pressed. macOS tells every program that asked for it, so another app that uses the same one still gets it.
@MainActor final class Shortcuts {
    fileprivate static weak var current: Shortcuts?
    private var set: [UInt32: (value: String, ref: EventHotKeyRef)] = [:], handler: EventHandlerRef?, last: UInt32 = 0
    private let pressed: @MainActor (String) -> Void

    init(_ pressed: @escaping @MainActor (String) -> Void) {
        self.pressed = pressed
        Self.current = self
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), shortcutPressed, 1, &kind, nil, &handler)
    }

    func listen(_ values: Set<String>) {
        for (id, s) in set where !values.contains(s.value) { UnregisterEventHotKey(s.ref); set[id] = nil }
        for v in values.subtracting(set.values.map(\.value)).sorted() {
            guard let keys = Shortcut(v)?.carbon else { continue }
            var ref: EventHotKeyRef?
            last += 1
            if RegisterEventHotKey(keys.code, keys.held, EventHotKeyID(signature: 0x474C4F57, id: last), GetEventDispatcherTarget(), 0, &ref) == noErr, let ref { set[last] = (v, ref) }
        }
    }

    fileprivate func heard(_ id: UInt32) { if let s = set[id] { pressed(s.value) } }
    deinit { for s in set.values { UnregisterEventHotKey(s.ref) }; if let handler { RemoveEventHandler(handler) } }
}

private func shortcutPressed(_: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    var id = EventHotKeyID()
    guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr else { return OSStatus(eventNotHandledErr) }
    let n = id.id
    DispatchQueue.main.async { MainActor.assumeIsolated { Shortcuts.current?.heard(n) } }
    return noErr
}

/// Which programs have a window in sight, from one look to the next.
struct Sight: Equatable {
    private var known: [pid_t: Bool], changing: [pid_t: Date] = [:]
    init(_ now: [pid_t: Bool]) { known = now }

    /// Programs with a window on this screen's desktop, and whether one of them floats above the ordinary ones, as a launcher's does.
    /// Menus, menu bar icons, tooltips and small signs aren't windows here.
    static func windows(_ list: [[String: Any]]) -> [pid_t: Bool] {
        var found: [pid_t: Bool] = [:]
        for w in list {
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, let layer = w[kCGWindowLayer as String] as? Int, (0..<Int(CGWindowLevelForKey(.popUpMenuWindow))).contains(layer), layer != Int(CGWindowLevelForKey(.mainMenuWindow)), layer != Int(CGWindowLevelForKey(.statusWindow)),
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05, let b = w[kCGWindowBounds as String] as? [String: Any], (b["Width"] as? Double ?? 0) >= 240, (b["Height"] as? Double ?? 0) >= 50 else { continue }
            found[pid] = found[pid] == true || layer > 0
        }
        return found
    }

    /// Who came into sight and who went. A floating window is news at once; an ordinary one after a moment,
    /// because going to another desktop brings and takes windows too, and that isn't news.
    mutating func look(_ now: [pid_t: Bool], at t: Date, desktop: Date) -> [(pid: pid_t, gone: Bool)] {
        var news: [(pid: pid_t, gone: Bool)] = []
        for pid in Set(now.keys).union(known.keys).sorted() {
            guard (now[pid] == nil) != (known[pid] == nil) else { changing[pid] = nil; if let f = now[pid] { known[pid] = f }; continue }
            let since = changing[pid] ?? t
            changing[pid] = since
            guard now[pid] ?? known[pid] ?? false || t.timeIntervalSince(since) >= 0.4 else { continue }
            if !(-0.1..<1).contains(t.timeIntervalSince(desktop)) { news.append((pid, now[pid] == nil)) }
            known[pid] = now[pid]; changing[pid] = nil
        }
        return news
    }
}

/// Whether the window server's news can be relied on. Three finds of our own in a row, with not a word about these windows between them, and it can't.
struct Trust {
    private(set) var told: Bool
    private var missed = 0
    init(_ told: Bool) { self.told = told }
    /// `first` is the news of any window at all opening, which says nothing about the rest of the news.
    mutating func heard(first: Bool) { if !first { missed = 0 } }
    mutating func foundAlone() { missed += 1; if missed >= 3 { told = false } }
}

/// The window server's own news about windows. It isn't public, so nothing depends on it: see Windows.
@MainActor private enum WindowNews {
    typealias Proc = @convention(c) (UInt32, UnsafeMutableRawPointer?, Int, UnsafeMutableRawPointer?, Int32) -> Void
    private typealias Change = @convention(c) (Proc, UInt32, UnsafeMutableRawPointer?) -> Int32
    private typealias Ask = @convention(c) (Int32, UnsafePointer<UInt32>, Int32) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW | RTLD_LOCAL)
    private static func find<T>(_ name: String, _: T.Type) -> T? { library.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: T.self) } }

    /// 1325: a window is there for the first time, anyone's. The rest only for windows asked about: 815 shown, 816 hidden, 804 gone.
    static let first: UInt32 = 1325
    private static let kinds: [UInt32] = [804, 815, 816, first]

    static func start() -> Bool {
        guard let add = find("SLSRegisterNotifyProc", Change.self), find("SLSRequestNotificationsForWindows", Ask.self) != nil else { return false }
        return kinds.map { add(windowNews, $0, nil) }.allSatisfy { $0 == 0 }
    }
    static func stop() { if let remove = find("SLSRemoveNotifyProc", Change.self) { for k in kinds { _ = remove(windowNews, k, nil) } } }
    /// The whole list each time; a new one takes the place of the last.
    static func ask(_ windows: [UInt32]) {
        guard let c = find("SLSMainConnectionID", (@convention(c) () -> Int32).self), let ask = find("SLSRequestNotificationsForWindows", Ask.self) else { return }
        _ = ask(c(), windows, Int32(windows.count))
    }
}

private func windowNews(_ kind: UInt32, _ data: UnsafeMutableRawPointer?, _ size: Int, _: UnsafeMutableRawPointer?, _: Int32) {
    let window: UInt32? = kind == 1325 && size >= 12 ? data?.loadUnaligned(fromByteOffset: 8, as: UInt32.self) : nil
    DispatchQueue.main.async { MainActor.assumeIsolated { Windows.current?.heard(first: window) } }
}

/// Tells when one of some apps shows a window after having none, or hides its last one.
/// It sleeps until the window server has news, then looks for itself for a moment. Now and then it also looks unasked;
/// should it find something it wasn't told about, as after a macOS that changed this, it goes on looking ten times a second instead.
@MainActor final class Windows {
    fileprivate static weak var current: Windows?
    private var sight = Sight([:]), names: [pid_t: String?] = [:], asked: Set<UInt32> = [], wanted: Set<String> = []
    private var desktop = Date.distantPast, moved: NSObjectProtocol?
    private var rare: Timer?, quick: Timer?, until = Date.distantPast, trust = Trust(false)
    private let changed: @MainActor (_ id: String, _ gone: Bool) -> Void
    #if TOOLS
    private(set) var looks = 0
    #endif

    init(_ changed: @escaping @MainActor (_ id: String, _ gone: Bool) -> Void) {
        self.changed = changed
        Self.current = self
        trust = Trust(WindowNews.start())
        moved = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.desktop = Date(); self?.stir() }
        }
        rare = timer(30, slack: 15) { [weak self] in self?.check() }
    }

    /// The apps to look after, by bundle id.
    func listen(_ ids: Set<String>) {
        guard ids != wanted else { return }
        wanted = ids; names = [:]
        sight = Sight(now()); ask()
        if !trust.told { stir() }
    }

    private func timer(_ every: Double, slack: Double, _ f: @escaping @MainActor () -> Void) -> Timer {
        let t = Timer(timeInterval: every, repeats: true) { _ in MainActor.assumeIsolated { f() } }
        t.tolerance = slack
        RunLoop.main.add(t, forMode: .common)
        return t
    }

    private func isWanted(_ pid: pid_t) -> Bool {
        if names[pid] == nil { names[pid] = .some(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier) }
        return names[pid]??.isEmpty == false && wanted.contains(names[pid]!!)
    }

    private func list(_ o: CGWindowListOption, _ w: CGWindowID = kCGNullWindowID) -> [[String: Any]] {
        (CGWindowListCopyWindowInfo(o, w) as? [[String: Any]] ?? []).filter { ($0[kCGWindowOwnerPID as String] as? pid_t).map(isWanted) == true }
    }
    private func now() -> [pid_t: Bool] { Sight.windows(list([.optionOnScreenOnly, .excludeDesktopElements])) }

    /// Asks to be told about every window these apps have, hidden ones too.
    private func ask() {
        guard trust.told else { return }
        let all = Set(list(.optionAll).compactMap { $0[kCGWindowNumber as String] as? UInt32 })
        if all != asked { asked = all; WindowNews.ask(all.sorted()) }
    }

    fileprivate func heard(first window: UInt32?) {
        trust.heard(first: window != nil)
        // Most new windows are other people's: menus, tooltips.
        if let window, list(.optionIncludingWindow, window).isEmpty { return }
        stir()
        if window != nil { ask() }
    }

    /// Looks now, and for as long after as a window needs to settle.
    private func stir() {
        until = Date().addingTimeInterval(0.7)
        look()
        if quick == nil { quick = timer(0.1, slack: 0.02) { [weak self] in self?.again() } }
    }
    private func again() {
        look()
        if trust.told, Date() > until { quick?.invalidate(); quick = nil }
    }

    @discardableResult private func look() -> Bool {
        guard IslandController.shared?.displayAsleep != true else { return false }
        #if TOOLS
        looks += 1
        #endif
        let news = sight.look(now(), at: Date(), desktop: desktop)
        for n in news { if let id = names[n.pid] ?? nil { changed(id, n.gone) } }
        return !news.isEmpty
    }

    private func check() {
        guard quick == nil else { return }
        // A number may be used again by another program, and one that had no name may only have been starting.
        names = names.filter { $0.value != nil && (kill($0.key, 0) == 0 || errno == EPERM) }
        let before = sight
        guard look() || sight != before else { return }
        trust.foundAlone(); ask()
        stir()
    }

    deinit {
        rare?.invalidate(); quick?.invalidate()
        if let moved { NSWorkspace.shared.notificationCenter.removeObserver(moved) }
        DispatchQueue.main.async { MainActor.assumeIsolated { if Windows.current == nil { WindowNews.stop() } } }
    }
}

/// Tells when an app comes to the front, and when it no longer is.
@MainActor final class Front {
    private var observers: [NSObjectProtocol] = []
    init(_ changed: @escaping @MainActor (_ id: String, _ left: Bool) -> Void) {
        for (n, left) in [(NSWorkspace.didActivateApplicationNotification, false), (NSWorkspace.didDeactivateApplicationNotification, true)] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { note in
                guard let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier else { return }
                MainActor.assumeIsolated { changed(id, left) }
            })
        }
    }
    deinit { observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver) }
}
