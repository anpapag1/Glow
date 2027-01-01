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

    var effect: String?                                  // nil is the card's own; else another card's id, or a plugin's key
    var colours: [Tone] = []                             // none keeps the effect's own; the second is for the far end
    var own: Bool?                                       // true keeps those when a palette is on, false takes the palette; else see `painted`
    var strength = 1.0, speed = 1.0
    var controls: [String: [String: [Double]]] = [:]     // by plugin, then by control

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        effect = try c.decodeIfPresent(String.self, forKey: .effect)
        colours = Array(try c.decodeIfPresent([Tone].self, forKey: .colours)?.prefix(2) ?? [])
        own = try c.decodeIfPresent(Bool.self, forKey: .own)
        strength = (try c.decodeIfPresent(Double.self, forKey: .strength) ?? 1).kept(in: Self.strengths)
        speed = (try c.decodeIfPresent(Double.self, forKey: .speed) ?? 1).kept(in: Self.speeds)
        controls = try c.decodeIfPresent([String: [String: [Double]]].self, forKey: .controls) ?? [:]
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

    var changedIDs: [String] { Array(all.keys) }
    func isChanged(_ id: String) -> Bool { all[id] != nil }
}

/// What plays for a card just now.
@MainActor struct Shown {
    var reaction: LightScore.Reaction, look: Look

    private init(_ id: String, _ reaction: LightScore.Reaction, _ look: Look) { self.reaction = reaction; self.look = look.painted(id, reaction) }

    /// `own` is what the card plays when nobody has picked something else, or when that is gone.
    static func of(_ id: String, _ own: LightScore.Reaction, out: Bool = false) -> Shown {
        let look = Looks.shared[id]
        guard let pick = look.effect else { return Shown(id, own, look) }
        if let p = Plugins.shared.plugin(pick), p.manifest.kind == .edge, !out || p.manifest.leaving != nil {
            return Shown(id, .custom(p, out: out), look)
        }
        if let card = Effect.card(pick) {
            return Shown(id, out ? (card.either ? nil : card.out) ?? own : card.into, look)
        }
        return Shown(id, own, look)
    }
}
