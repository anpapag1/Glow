// How someone has made an effect their own: which one plays, its colours, strength and speed.
import Foundation

struct Tone: Codable, Equatable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    /// "#FF8800".
    init?(hex: String) {
        let s = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard s.count == 6, s.allSatisfy(\.isHexDigit), let v = Int(s, radix: 16) else { return nil }
        self.init(Double(v >> 16) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255)
    }
}

struct Look: Codable, Equatable {
    static let strengths = 0.4...1.6, speeds = 0.5...2.0
    /// In place of an effect: the card's own, where leaving it out would mean what the other states play; and no light at all.
    static let own = "own", nothing = "none"

    var effect: String?                                  // nil is the card's own; else another card's id, or a plugin's key
    var form: String?                                    // which of the effect's own states plays, where what sets it off has none; see Form
    var colours: [Tone] = []                             // none keeps the effect's own; the second is for the far end
    var strength = 1.0, speed = 1.0
    var controls: [String: [String: [Double]]] = [:]     // by plugin, then by control

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        effect = try c.decodeIfPresent(String.self, forKey: .effect)
        form = try c.decodeIfPresent(String.self, forKey: .form)
        colours = Array(try c.decodeIfPresent([Tone].self, forKey: .colours)?.prefix(2) ?? [])
        strength = (try c.decodeIfPresent(Double.self, forKey: .strength) ?? 1).kept(in: Self.strengths)
        speed = (try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1).kept(in: Self.speeds)
        controls = try c.decodeIfPresent([String: [String: [Double]]].self, forKey: .controls) ?? [:]
    }

    /// As a card wears it. A rule that has no effect and no colours of its own plays in the ones a rule starts with, which are never saved.
    func worn(by card: String) -> Look {
        guard card.hasPrefix("rule:"), effect == nil, colours.isEmpty else { return self }
        var look = self
        look.colours = Rule.colours
        return look
    }

    func apply(to u: inout LightUniforms) {
        u.gain = Float(P.intensity * strength)
        guard let a = colours.first else { u.tint = 0; return }
        let b = colours.last ?? a
        u.tint = 1
        u.aR = Float(a.r); u.aG = Float(a.g); u.aB = Float(a.b); u.bR = Float(b.r); u.bG = Float(b.g); u.bB = Float(b.b)
    }
}

extension Comparable {
    func kept(in r: ClosedRange<Self>) -> Self { min(max(self, r.lowerBound), r.upperBound) }
}

/// Every look that isn't the plain one, by card.
@MainActor final class Looks: ObservableObject {
    static let shared = Looks()
    @Published private var all: [String: Look]

    private init() {
        all = Self.saved()
    }

    private static func saved() -> [String: Look] {
        // One that can't be read doesn't take the rest with it.
        struct Maybe: Decodable { let look: Look?; init(from d: Decoder) throws { look = try? Look(from: d) } }
        return P.defaults.string(forKey: "looks").flatMap { try? JSONDecoder().decode([String: Maybe].self, from: Data($0.utf8)) }?.compactMapValues(\.look) ?? [:]
    }

    /// Another copy of Glow, one that an AI is using, may have changed them.
    func reload() {
        P.defaults.synchronize()
        let now = Self.saved()
        if now != all { all = now }
    }

    subscript(id: String) -> Look {
        get { all[id] ?? Look() }
        set {
            guard newValue != self[id] else { return }
            reload()                     // so that a change an AI made a moment ago stays
            all[id] = newValue == Look() ? nil : newValue
            if let s = Newer.text(Newer.looks(Newer.read(P.defaults.string(forKey: "looks")), all)) { P.defaults.set(s, forKey: "looks") }
        }
    }

    // MARK: states

    /// Where the look for all the states of a card's trigger is. The two low levels are one trigger. A state that plays as a card of
    /// its own, of a full battery or of a rule that is written as text, has its name after a #.
    nonisolated static func base(_ card: String) -> String {
        card == BatteryNews.low.key || card == BatteryNews.critical.key ? Trigger.level : card.firstIndex(of: "#").map { String(card[..<$0]) } ?? card
    }
    /// What plays in one state: its own look if it has one, or else the one for all of them. The way out of a state follows its way in.
    func look(_ card: String, out: Bool = false, side: Float = 2) -> Look { self[source(card, out: out, side: side)] }
    /// Where that look is kept.
    func source(_ card: String, out: Bool = false, side: Float = 2) -> String {
        let base = Self.base(card), here = side == 1 ? "#right" : side == 2 ? "#both" : "#left", two = base == card && card != Displays.key && Effect.card(card) != nil
        if out {
            let ways = base != card ? [card + "#out"] : two ? [card + here + "-out"] : [card + here + "-out", card + "#out"]
            if let own = ways.first(where: isChanged) { return own }
        }
        let way = (base != card ? [card] : card == Trigger.power && side == 2 ? [] : [card + here, card + "#in"]).first(where: isChanged) ?? base
        guard out, self[way].effect == Look.nothing else { return way }
        return isChanged(way + "#kept") ? way + "#kept" : base          // turning off the way in leaves the way out
    }
    /// Takes a card back to how it came, in all its states.
    func clear(_ id: String) { for k in all.keys where k == id || k.hasPrefix(id + "#") { self[k] = Look() } }

    var changedIDs: [String] { Array(all.keys) }
    func isChanged(_ id: String) -> Bool { all[id] != nil }
}

/// What plays for a card just now.
@MainActor struct Shown {
    var reaction: LightScore.Reaction, look: Look
    var form: Form?                                      // the one that was picked, which also says from which side

    /// `own` is what the card plays when nobody has picked something else, or when that is gone.
    static func of(_ id: String, _ own: LightScore.Reaction, out: Bool = false, side: Float = 2) -> Shown {
        let look = Looks.shared.look(id, out: out, side: side).worn(by: id)
        guard let pick = look.effect else { return Shown(reaction: own, look: look) }
        // In a rule with several states, each plays the effect's state with the same number.
        if side == 2, let f = Form.named(look.form ?? Rules.shared.number(id).flatMap { Form.at($0, of: pick) }, of: pick, out: out) { return Shown(reaction: f.reaction, look: look, form: f) }
        if let p = Plugins.shared.plugin(pick), p.manifest.kind == .edge {
            return Shown(reaction: .custom(p, out: out && p.manifest.leaving != nil), look: look)       // one with no goodbye plays as it is
        }
        if let card = Effect.card(pick) {
            if card.either, !out, let other = card.out, case .usbC? = Charger.shared.now?.port { return Shown(reaction: other, look: look) }      // the lap of the charger that is in
            return Shown(reaction: out ? (card.either ? nil : card.out) ?? card.into : card.into, look: look)
        }
        return Shown(reaction: own, look: look)
    }
}
