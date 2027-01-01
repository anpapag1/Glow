// Every effect there is a card for, and how it is played or previewed.
import SwiftUI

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

    /// The notes follow the levels someone has chosen.
    static var battery: [Effect] { let l = P.levels; return [
        Effect(id: "livingLightPower", title: t("Φόρτιση", "Charging"), note: t("Μόλις μπει στο ρεύμα", "When power goes in"), tint: Color(red: 0.30, green: 0.85, blue: 0.58), poster: 0.40, into: .plugIn, out: .unplug),
        Effect(id: BatteryNews.low.key, title: t("Χαμηλή", "Low"), note: t("Μόλις πέσει στο \(l.low)%", "When it falls to \(l.low)%"), tint: Color(red: 1.0, green: 0.55, blue: 0.16), poster: 1.2, into: .battery(.low), out: nil),
        Effect(id: BatteryNews.critical.key, title: t("Πολύ χαμηλή", "Very low"), note: t("Μόλις πέσει στο \(l.critical)%", "When it falls to \(l.critical)%"), tint: Color(red: 1.0, green: 0.27, blue: 0.24), poster: 1.2, into: .battery(.critical), out: nil),
        Effect(id: BatteryNews.full.key, title: t("Γεμάτη", "Full"), note: l.full < 100 ? t("Μόλις φτάσει στο \(l.full)%", "When it reaches \(l.full)%") : t("Με MagSafe ή USB-C", "By MagSafe or USB-C"), tint: Color(red: 0.20, green: 0.88, blue: 0.42), poster: 1.25, into: .charged(magSafe: true), out: .charged(magSafe: false), either: true),
        Effect(id: Gadgets.key, title: t("Ποντίκι και πληκτρολόγιο", "Mouse and keyboard"), note: t("Μόλις πέσουν στο \(GadgetRules.low)%", "When one falls to \(GadgetRules.low)%"), tint: Color(red: 1.0, green: 0.74, blue: 0.20), poster: 1.2, into: .gadget, out: nil),
    ] }
    /// A Mac without a battery can still have a mouse with one.
    static func battery(here: Bool) -> [Effect] { battery.filter { here || $0.id == Gadgets.key } }

    static let timer = Effect(id: "light.timer", title: t("Χρονοδιακόπτης", "Timer"), note: t("Μόλις τελειώσει ο χρόνος", "When the time is up"), tint: Color(red: 0.50, green: 0.66, blue: 1.0), poster: 0.95, into: .timeUp, out: nil)

    static let rest = Effect(id: "light.break", title: t("Διάλειμμα", "Break"), note: t("Μόλις αρχίσει το διάλειμμα", "When a break begins"), tint: Color(red: 0.27, green: 0.88, blue: 0.52), poster: 1.1, into: .rest, out: nil)
    static let work = Effect(id: "light.work", title: t("Ξανά δουλειά", "Back to work"), note: t("Μόλις αρχίσει νέος γύρος", "When the next round begins"), tint: timer.tint, poster: 0.75, into: .work, out: nil)
    static let rounds = [rest, work]

    static let progress = Effect(id: "light.progress", title: t("Πρόοδος", "Progress"), note: t("Μόλις τελειώσει ή αποτύχει", "When a job ends or fails"), tint: Color(red: 0.36, green: 0.90, blue: 0.70), poster: 0.52, into: .job(done: true), out: .job(done: false), either: true)

    static var cards: [Effect] { connections + battery + [timer] + rounds + [progress] }
    static func card(_ id: String) -> Effect? { cards.first { $0.id == id } }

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

    /// Whether `play` leaves the other displays out of it, whichever ones are chosen.
    var onOwnScreen: Bool { if case .screen = into { true } else { into.isWake } }

    static func wake(_ s: WakeStyle) -> Effect {
        Effect(id: s.rawValue, title: s.name, note: "", tint: Color(red: 0.62, green: 0.66, blue: 1.0), poster: [.ripple: 0.55, .neon: 0.75, .pixel: 0.70, .aurora: 0.72][s] ?? 0.42, into: .wake(s), out: nil)
    }

    private static let pause = 0.6
    private var lead: Double { into.isWake ? 0.45 : 0.15 }
    private var leaving: LightScore.Reaction? { P.outLight || either ? out : nil }
    /// How long a preview takes to come round again, in seconds.
    var loop: Double { lead + LightScore.duration(into) + Self.pause + (leaving.map { LightScore.duration($0) + Self.pause } ?? 0.3) }

    /// What a looping preview shows `t` seconds in; nil is an empty desktop.
    func moment(at t: Double) -> (LightScore.Reaction, Double)? {
        let first = LightScore.duration(into), out = leaving
        var s = t.truncatingRemainder(dividingBy: loop) - lead
        if s < 0 { return into.isWake ? (into, 0) : nil }
        if s < first { return (into, s) }
        s -= first + Self.pause
        if let out, s >= 0, s < LightScore.duration(out) { return (out, s) }
        return nil
    }
}
