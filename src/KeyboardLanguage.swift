// Tells when the keyboard changes language, for people who write in two alphabets. macOS sends news of every change, and
// anyone may ask which one is on, so nothing here keeps looking and nothing needs a permission.
import AppKit
import Carbon.HIToolbox

/// Decides which changes are news. Holds no clock and asks nothing of the Mac, so it can be stepped through.
///
/// A change that macOS makes by itself, going from one app or document to another, is news: that is when people type half a
/// sentence in the wrong alphabet. A password field is not. It takes the keyboard to Latin letters and gives it back after,
/// which nobody chose and nobody can change.
struct LanguageRules {
    struct Reading {
        var id: String, latin: Bool
        var secure = false                   // some app is taking in a password
        var byHand = false                   // a key such as ⌃, 🌐 or Caps Lock moved just now, as it does when a person switches
        var awake = Double.infinity          // seconds since the Mac woke up or was unlocked; 0 while it is locked
    }
    private(set) var now: String             // the one in use, as far as anyone has been told
    private var latin: Bool, lent: String?   // what a password field took the keyboard from

    init(_ r: Reading) { now = r.id; latin = r.latin }

    /// True if this is a change worth a light. macOS says the same thing two or three times, and only the first counts.
    mutating func isNews(_ r: Reading) -> Bool {
        guard r.id != now else { return false }
        let from = (id: now, latin: latin)
        now = r.id; latin = r.latin
        // The lock screen has a language of its own, and gives back the one from before.
        if r.awake < 1 || (r.awake < 4 && !r.byHand) { lent = nil; return false }
        if !r.byHand {
            if r.id == lent { lent = nil; return false }
            if r.secure, r.latin, !from.latin { lent = from.id; return false }
        }
        lent = nil
        return true
    }

    /// How long to wait for the last word. Someone going round their languages gets a light for the one they stop at,
    /// and never more than two or three a second, which would be a flicker.
    static func pause(sinceLast: Double) -> Double { max(0.12, 0.4 - sinceLast) }
}

@MainActor final class KeyboardLanguage: NSObject {
    private static weak var current: KeyboardLanguage?
    private var rules: LanguageRules?, waiting: DispatchWorkItem?
    private var woken = -Double.infinity, last = -Double.infinity

    override init() {
        super.init()
        Self.current = self
        rules = reading().map(LanguageRules.init)           // what is on already is not news
        // Without the last part macOS may keep the news back while another app is in front, which for Glow is always.
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed), name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, suspensionBehavior: .deliverImmediately)
    }
    deinit { waiting?.cancel(); DistributedNotificationCenter.default().removeObserver(self) }

    /// The Mac woke up or was unlocked.
    func woke() { woken = Self.clock; changed() }

    @objc private func changed() {
        waiting?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.look() } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LanguageRules.pause(sinceLast: Self.clock - last), execute: work)
    }

    private func look() {
        guard let r = reading() else { return }
        guard rules != nil else { rules = LanguageRules(r); return }
        guard rules!.isNews(r) else { return }
        last = Self.clock
        // With no rule for this one, a light that still says the one before would be wrong.
        if !Rules.shared.happened(.language, r.id) { LivingLight.shared.endLanguage() }
    }

    /// Whether a rule that had to wait for its turn still says the language in use.
    static func isStill(_ r: Rule) -> Bool {
        guard r.when.kind == .language, let now = current?.rules?.now else { return true }
        return Rules.shared.matching(.language, now).first?.id == r.id
    }

    // MARK: what macOS says

    private static var clock: Double { ProcessInfo.processInfo.systemUptime }

    private func reading() -> LanguageRules.Reading? {
        guard let s = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(), let id: String = Self.read(s, kTISPropertyInputSourceID) else { return nil }
        // How long ago, not which key: the same question that the breaks ask.
        let hand = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .flagsChanged) < 1
        return .init(id: id, latin: Self.read(s, kTISPropertyInputSourceIsASCIICapable) ?? true, secure: IsSecureEventInputEnabled(), byHand: hand, awake: LockCards.isLocked ? 0 : Self.clock - woken)
    }

    private static func read<T>(_ s: TISInputSource, _ key: CFString) -> T? {
        TISGetInputSourceProperty(s, key).map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() } as? T
    }

    /// The ones turned on, under the names they have in the menu bar.
    static func all() -> [(id: String, name: String)] {
        let wanted = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any, kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        return (TISCreateInputSourceList(wanted, false)?.takeRetainedValue() as? [TISInputSource] ?? []).compactMap { s in
            guard let id: String = read(s, kTISPropertyInputSourceID) else { return nil }
            return (id, read(s, kTISPropertyLocalizedName) ?? id)
        }
    }

    #if TOOLS
    static func list() {
        let now = KeyboardLanguage().reading()
        for l in all() { print("keyboard language: \(l.name) (\(l.id))\(l.id == now?.id ? ", in use" : "")") }
    }
    #endif
}
