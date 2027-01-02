// What can set a light off, and the states it comes in: a charger on the left or on the right, a stick on a side nobody can tell.
// Each state has its own way in and, where there is one, its own way out.
// A trigger plays one effect in all its states, unless a state has been given one of its own.
import SwiftUI

struct Trigger: Identifiable {
    struct State: Identifiable, Equatable {
        let id: String, title: String
        let event: String                    // the card the engine plays it under
        let key: String                      // where a look of its own is kept
        var own: LightScore.Reaction
        var name = ""                        // of the state itself, whichever way it goes: “Left”
        var out = false, side: Float = 2, poster: Double?
        var bye: Bye?

        struct Bye: Equatable { let title: String, key: String, own: LightScore.Reaction }
        /// The same state on its way out.
        var leaving: State? { bye.map { State(id: id + "-out", title: $0.title, event: event, key: $0.key, own: $0.own, name: name, out: true, side: side) } }
    }

    let id: String                           // also where the look for all its states is kept
    let title: String, note: String, symbol: String, tint: Color
    let gates: [String]                      // its switches in the settings; a rule has its own
    let states: [State]
    var rule: Rule?

    /// Every state with its way out after it, in the order a preview goes through them.
    var halves: [State] { states.flatMap { s in [s] + (s.leaving.map { [$0] } ?? []) } }
    /// Which state a half belongs to.
    func number(_ half: Int) -> Int { states.firstIndex { $0.id == halves[half].id || $0.leaving?.id == halves[half].id } ?? 0 }

    /// The half that is true just now, for the two whose state lasts: the cable that is charging the Mac, and the one that has filled it.
    @MainActor var now: Int? {
        guard let c = Charger.shared.now, let id = id == Self.power ? c.state : id == Self.full ? c.fullBy : nil else { return nil }
        return halves.firstIndex { $0.id == id }
    }

    static let wake = "wake", power = "livingLightPower", level = "light.battery", full = BatteryNews.full.key

    // MARK: the ones Glow comes with

    private static func cable(_ id: String, _ symbol: String, sides: Bool = true) -> Trigger {
        let e = Effect.card(id)!
        func bye(_ title: String, _ key: String) -> State.Bye? { e.out.map { State.Bye(title: title, key: id + key, own: $0) } }
        let states = sides
            ? [State(id: "left", title: t("Μπήκε αριστερά", "In on the left"), event: id, key: id + "#left", own: e.into, name: t("Αριστερά", "Left"), side: 0, poster: e.poster, bye: bye(t("Βγήκε από αριστερά", "Out on the left"), "#left-out")),
               State(id: "right", title: t("Μπήκε δεξιά", "In on the right"), event: id, key: id + "#right", own: e.into, name: t("Δεξιά", "Right"), side: 1, poster: e.poster, bye: bye(t("Βγήκε από δεξιά", "Out on the right"), "#right-out")),
               State(id: "both", title: t("Μπήκε, και από τις δύο πλευρές", "In, on both sides"), event: id, key: id + "#both", own: e.into, name: t("Και οι δύο", "Both"), side: 2, poster: e.poster, bye: bye(t("Βγήκε, και από τις δύο πλευρές", "Out, on both sides"), "#both-out"))]
            : [State(id: "in", title: t("Συνδέθηκε", "Connected"), event: id, key: id + "#in", own: e.into, name: t("Σύνδεση", "Connection"), side: id == Displays.key ? 1 : 2, poster: e.poster, bye: bye(t("Αποσυνδέθηκε", "Disconnected"), "#out"))]
        return Trigger(id: id, title: e.title, note: e.note, symbol: symbol, tint: e.tint, gates: [id], states: states)
    }

    static let connections = [cable("pairLight", "wave.3.right", sides: false), cable(Effect.key(.audio), "headphones"), cable(Effect.key(.device), "computermouse"),
                              cable(Effect.key(.storage), "externaldrive"), cable(Effect.key(.network), "network"), cable(Displays.key, "display", sides: false)]

    /// The charger's own effect, in all it is drawn for. A side nobody can tell plays from both, and isn't a state to pick: nobody plugs it in on both.
    static let current = cable(Trigger.power, "powerplug")

    static let battery: [Trigger] = {
        let power = current, full = Effect.card(BatteryNews.full.key)!, low = Effect.card(BatteryNews.low.key)!, critical = Effect.card(BatteryNews.critical.key)!
        return [
            Trigger(id: power.id, title: t("Σύνδεση φορτιστή", "Charger connected"), note: t("Το καλώδιο μπαίνει ή βγαίνει", "The cable goes in or comes out"), symbol: power.symbol, tint: power.tint, gates: [power.id], states: Array(power.states.prefix(2))),
            Trigger(id: full.id, title: t("Γεμάτη μπαταρία", "Battery full"), note: t("Μόλις γεμίσει", "As soon as it has filled up"), symbol: "battery.100percent.bolt", tint: full.tint, gates: [full.id],
                    states: [State(id: "magsafe", title: t("Γέμισε με MagSafe", "Full by MagSafe"), event: full.id + "#magsafe", key: full.id + "#magsafe", own: full.into, name: "MagSafe", side: 0, poster: full.poster),
                             State(id: "usb", title: t("Γέμισε με USB-C", "Full by USB-C"), event: full.id + "#usb", key: full.id + "#usb", own: full.out!, name: "USB-C", side: 0, poster: LightScore.duration(full.out!) * 0.4)]),
            Trigger(id: level, title: t("Στάθμη μπαταρίας", "Battery level"), note: t("Πέφτει στο 20% και στο 10%", "Falls to 20% and to 10%"), symbol: "battery.25percent", tint: low.tint, gates: [low.id, critical.id],
                    states: [State(id: "low", title: t("Στο 20%", "At 20%"), event: low.id, key: low.id, own: low.into, name: "20%", poster: low.poster),
                             State(id: "critical", title: t("Στο 10%", "At 10%"), event: critical.id, key: critical.id, own: critical.into, name: "10%", poster: critical.poster)]),
        ]
    }()

    /// Waking up has no states. Its numbers are the effects that take turns.
    @MainActor private static var waking: Trigger {
        Trigger(id: wake, title: t("Ξύπνημα", "Waking up"), note: t("Ανοίγει το καπάκι ή ξεκλειδώνεις", "You open the lid or unlock"), symbol: "sunrise", tint: Color(red: 0.62, green: 0.66, blue: 1.0), gates: ["livingLightWake"],
                states: Wakes.chosen.map { State(id: $0.id, title: $0.title, event: $0.id, key: $0.id, own: $0.into, poster: $0.poster) })
    }

    // MARK: the ones people make

    init(id: String, title: String, note: String, symbol: String, tint: Color, gates: [String], states: [State]) {
        self.id = id; self.title = title; self.note = note; self.symbol = symbol; self.tint = tint; self.gates = gates; self.states = states
    }

    init(_ r: Rule) {
        let e = r.effect, k = r.key, kind = r.when.kind
        if let steps = r.steps {
            self.init(id: k, title: e.title, note: r.says, symbol: kind.symbol, tint: Skin.accent, gates: [], states: steps.states.map { s in
                let card = k + "#" + s.id
                return State(id: s.id, title: s.id, event: card, key: card, own: e.into, name: s.id, poster: 0.35, bye: s.hasOut ? State.Bye(title: t("\(s.id), έξοδος", "\(s.id), out"), key: card + "#out", own: .glow(warm: true)) : nil)
            })
            rule = r
            return
        }
        let first = r.when.ends && !r.both
        let bye = r.both && r.when.hasEnd
        func state(_ id: String, _ title: String, _ name: String, side: Float = 2, _ end: String, _ key: String) -> State {
            State(id: id, title: title, event: k, key: k + "#" + id, own: e.into, name: name, side: side, poster: 0.35, bye: bye ? State.Bye(title: end, key: k + key, own: .glow(warm: true)) : nil)
        }
        let all = kind == .device && !first
            ? [state("left", t("Μπήκε αριστερά", "In on the left"), t("Αριστερά", "Left"), side: 0, t("Βγήκε από αριστερά", "Out on the left"), "#left-out"),
               state("right", t("Μπήκε δεξιά", "In on the right"), t("Δεξιά", "Right"), side: 1, t("Βγήκε από δεξιά", "Out on the right"), "#right-out"),
               state("both", t("Μπήκε, και από τις δύο πλευρές", "In, on both sides"), t("Και οι δύο", "Both"), side: 2, t("Βγήκε, και από τις δύο πλευρές", "Out, on both sides"), "#both-out")]
            : [state("in", first ? RuleForm.ends(kind) : RuleForm.starts(kind), e.title, RuleForm.ends(kind), "#out")]
        self.init(id: k, title: e.title, note: r.says, symbol: kind.symbol, tint: Skin.accent, gates: [], states: all)
        rule = r
    }

    // MARK: all of them

    @MainActor static var builtin: [Trigger] { [waking] + connections + (batteryReading() == nil ? [] : battery) }
    @MainActor static var all: [Trigger] { builtin + Rules.shared.all.map { Trigger($0) } }
    @MainActor static func find(_ id: String) -> Trigger? {
        if id.hasPrefix("rule:") { return Rules.shared.all.first { $0.key == id }.map { Trigger($0) } }
        return id == wake ? waking : (connections + battery).first { $0.id == id }
    }
    /// The trigger that a card of the engine belongs to.
    static func owner(_ event: String) -> String { WakeStyle(rawValue: event) != nil || event.hasPrefix("plugin:") ? wake : Looks.base(event) }

    // MARK: on and off

    @MainActor var isOn: Bool {
        if let rule { return Rules.shared.rule(rule.id)?.on == true }
        return gates.contains { P.bool($0, true) }
    }
    @MainActor func turn(_ on: Bool) {
        if let rule { if var r = Rules.shared.rule(rule.id), r.on != on { r.on = on; try? Rules.shared.set(r) } }
        else { for g in gates { P.defaults.set(on, forKey: g) } }
        Board.shared.objectWillChange.send()
    }

    // MARK: what its states play

    @MainActor func hasOwn(_ s: State) -> Bool { id != Self.wake && Looks.shared.isChanged(s.key) }
    @MainActor func isSilent(_ s: State) -> Bool { (s.out && rule == nil && id != Self.wake && !P.outLight) || Looks.shared.look(s.event, out: s.out, side: s.side).effect == Look.nothing || (!s.out && isOn && gates.contains(s.event) && !P.bool(s.event, true)) }
    @MainActor var isChanged: Bool { Looks.shared.isChanged(id) || halves.contains { Looks.shared.isChanged($0.key) } }

    /// Gives a state an effect of its own, to begin with the one it played; or takes it back.
    @MainActor func setOwn(_ s: State, _ own: Bool) {
        var look = Look()
        if own { look = Looks.shared.look(s.event, out: s.out, side: s.side); look.effect = look.effect ?? Look.own }
        Looks.shared[s.key] = look
    }
    /// Turns one state off, or on again with the look it had.
    @MainActor func setSilent(_ s: State, _ silent: Bool) {
        guard silent != isSilent(s) else { return }
        let looks = Looks.shared, kept = s.key + "#kept"
        if silent {
            looks[kept] = looks[s.key]
            var none = Look(); none.effect = Look.nothing
            looks[s.key] = none
        } else {
            if !s.out, gates.contains(s.event) { P.defaults.set(true, forKey: s.event) }
            if s.out, rule == nil, !P.outLight {                            // off for all of them until now: only this one comes on
                for tr in Self.connections + Self.battery { for o in tr.halves where o.out && o.key != s.key && looks[o.key].effect != Look.nothing {
                    looks[o.key + "#kept"] = looks[o.key]
                    var none = Look(); none.effect = Look.nothing
                    looks[o.key] = none
                } }
                P.defaults.set(true, forKey: "outLight")
            }
            if looks[s.key].effect == Look.nothing { looks[s.key] = looks[kept] }
            looks[kept] = Look()
        }
        Board.shared.objectWillChange.send()
    }

    /// Full by USB-C comes from where the cable is, or was the last time.
    @MainActor private func real(_ s: State) -> State {
        guard id == Self.full, s.id == "usb", case .usbC(let side)? = (Charger.shared.now ?? Charger.shared.last)?.port else { return s }
        var s = s
        s.side = side
        return s
    }

    @MainActor func scene(_ s: State) -> Scene {
        let s = real(s)
        if id == Self.wake { return Scene(id: s.event, reaction: s.own, look: Looks.shared[s.event], from: 2, poster: s.poster ?? 0.42) }
        let shown = Shown.of(s.event, s.own, out: s.out, side: s.side), length = LightScore.duration(shown.reaction)
        var poster = shown.reaction == s.own ? s.poster ?? length * 0.35 : length * 0.42
        if case .custom(let p, out: false) = shown.reaction { poster = p.poster }
        else if let pick = shown.look.effect, let e = Effect.card(pick), e.into == shown.reaction { poster = e.poster }
        return Scene(id: s.key + (shown.form.map { " " + $0.id } ?? ""), reaction: shown.reaction, look: shown.look, from: shown.form?.side ?? s.side, poster: shown.form?.poster ?? poster)
    }

    /// How many states an effect needs to play in all of this one's: one for each side a cable can be on, each charger, and each state of a rule.
    var needs: Int { rule?.steps != nil || id == Self.full ? states.count : max(states.filter { ["left", "right", "both"].contains($0.id) }.count, 1) }

    /// Whether the states of an effect can be picked for it: what has a side of its own plays from there.
    @MainActor var takesForm: Bool { id != Self.wake && id != Self.full && states.allSatisfy { $0.side == 2 } }
    /// The states to pick from, for the effect that plays in one of its own. With a way out of its own, the other ways out are for that.
    @MainActor func forms(_ s: State) -> [Form] {
        guard takesForm, !isSilent(s) else { return [] }
        let all = Form.choices(Looks.shared.look(s.event, out: s.out, side: s.side).effect)
        guard halves.count > 1 else { return all }
        let same = all.filter { $0.out == s.out }
        return same.isEmpty ? all : same
    }
    /// Which of them plays.
    @MainActor func form(_ s: State, in all: [Form]) -> Int {
        let now = Shown.of(s.event, s.own, out: s.out, side: s.side)
        return all.firstIndex { f in now.form.map { $0.id == f.id } ?? (f.reaction == now.reaction && f.side == 2) } ?? all.firstIndex { $0.reaction == now.reaction } ?? 0
    }
    @MainActor func setForm(_ s: State, _ f: Form) {
        // One that goes out by itself is kept by its way in, so that the way in can share it.
        let id = halves.count > 1 && f.out ? Form.choices(Looks.shared.look(s.event, out: s.out, side: s.side).effect).first { !$0.out && $0.number == f.number }?.id ?? f.id : f.id
        Looks.shared[Looks.shared.source(s.event, out: s.out, side: s.side)].form = id
    }

    /// On the real screen, as it has been set.
    @MainActor func play(_ s: State) {
        let s = real(s)
        if id == Self.wake { LivingLight.shared.previewWake(s.event) }
        else if s.event == Displays.key, !s.out, !isSilent(s) { Displays.shared.demo() }
        else { LivingLight.shared.show(s.event, s.own, out: s.out, side: s.side) }
    }
}

/// One light in a preview: what plays, how, and from which side.
struct Scene {
    let id: String, reaction: LightScore.Reaction, look: Look, from: Float, poster: Double
    var effect: Effect { Effect(id: id, title: "", note: "", tint: .white, poster: poster, into: reaction, out: nil) }
    /// How long one round of it takes, in seconds.
    @MainActor var round: Double { effect.loop / LightScore.pace(reaction, look.speed) }
}

/// The effects for waking up that take turns.
@MainActor enum Wakes {
    static var chosen: [Effect] {
        let all = Effect.wakes
        if P.wakeStyle == "rotate" { return all }
        let some = P.wakeStyle.split(separator: ",").map(String.init), now = all.filter { some.contains($0.id) }
        return now.isEmpty ? [Effect.wake(.silk)] : now              // a plugin that is gone
    }
    static func has(_ id: String) -> Bool { chosen.contains { $0.id == id } }
    /// The last one stays.
    static func toggle(_ id: String) {
        let all = Effect.wakes.map(\.id), now = chosen.map(\.id), next = all.filter { now.contains($0) != ($0 == id) }
        guard !next.isEmpty else { return }
        P.defaults.set(next == all ? "rotate" : next.joined(separator: ","), forKey: "wakeStyle")
        Board.shared.objectWillChange.send()
    }
}

extension When.Kind {
    var symbol: String {
        switch self {
        case .signal: "terminal"
        case .script: "scroll"
        case .device: "cable.connector"
        case .app: "app"
        case .window: "macwindow"
        case .front: "square.stack.3d.up"
        case .plays: "speaker.wave.2"
        case .awake: "cup.and.saucer"
        case .shortcut: "command"
        case .camera: "video"
        case .microphone: "mic"
        case .sound: "hifispeaker"
        case .internet: "globe"
        case .wifi: "wifi"
        case .vpn: "lock.shield"
        case .lowpower: "leaf"
        case .heat: "thermometer.medium"
        case .capslock: "capslock"
        case .time: "clock"
        case .every: "timer"
        case .steps: "curlybraces"
        }
    }
}
