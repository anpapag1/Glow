// The colours of everything Glow plays, chosen once. A palette lies under the looks: it paints only what nobody has
// painted by hand, and it is never written into a look, so that taking it away brings back exactly what was there.
import AppKit
import SwiftUI

struct Palette: Identifiable {
    static let key = "palette", original = "original"

    let id: String, name: String
    let tones: [Tone]                                    // by the cable, and at the far end

    /// Pairs that sit well together. A single card can have one too.
    static let pairs = [
        Palette(id: "sunset", name: t("Ηλιοβασίλεμα", "Sunset"), tones: [Tone(1.0, 0.45, 0.15), Tone(0.95, 0.20, 0.55)]),
        Palette(id: "ocean", name: t("Ωκεανός", "Ocean"), tones: [Tone(0.10, 0.80, 0.85), Tone(0.15, 0.35, 1.0)]),
        Palette(id: "forest", name: t("Δάσος", "Forest"), tones: [Tone(0.65, 0.90, 0.25), Tone(0.10, 0.70, 0.45)]),
        Palette(id: "lavender", name: t("Λεβάντα", "Lavender"), tones: [Tone(0.55, 0.45, 1.0), Tone(0.90, 0.50, 0.95)]),
        Palette(id: "amber", name: t("Κεχριμπάρι", "Amber"), tones: [Tone(1.0, 0.75, 0.25), Tone(1.0, 0.45, 0.10)]),
        Palette(id: "white", name: t("Λευκό", "White"), tones: [Tone(1, 1, 1), Tone(1, 1, 1)]),
    ]
    /// The accent colour of macOS, read each time it is needed, so that it is always the one chosen last.
    static var accent: Palette {
        let c = NSColor.controlAccentColor.usingColorSpace(.displayP3) ?? .white
        return Palette(id: "accent", name: t("Έμφαση Mac", "macOS accent"), tones: [Tone(c.redComponent.kept(in: 0...1), c.greenComponent.kept(in: 0...1), c.blueComponent.kept(in: 0...1))])
    }
    static var all: [Palette] { [accent] + pairs }
    static let ids = ["accent"] + pairs.map(\.id)

    /// The one in use. None is how Glow comes, and also what a palette from a newer Glow counts as.
    static var now: Palette? { P.defaults.string(forKey: key).flatMap(named) }
    static func named(_ id: String) -> Palette? { id == "accent" ? accent : pairs.first { $0.id == id } }

    /// Cards that are about the battery's news say it by their colour, and so do a break and work, whatever they have been set to play.
    static func spares(_ card: String) -> Bool { card == Gadgets.key || Effect.rounds.contains { $0.id == card } || BatteryNews.allCases.contains { $0.key == card } }

    /// So do the battery's own effects on any card, and the warm light of the charger coming out.
    static func mayPaint(_ card: String, _ r: LightScore.Reaction) -> Bool {
        switch r {
        case .battery, .gadget, .charged, .unplug, .rest, .work, .job(done: false), .glow(warm: true): false
        default: !spares(card)
        }
    }
}

extension Look {
    /// This look over the palette in use, for what a card plays just now.
    @MainActor func painted(_ card: String, _ r: LightScore.Reaction) -> Look { painted(card, r, over: Palette.now) }
    func painted(_ card: String, _ r: LightScore.Reaction, over palette: Palette?) -> Look {
        guard let p = palette, colours.isEmpty, own != true, Palette.mayPaint(card, r) else { return self }
        if case .custom(let plugin, _) = r, own == nil, hasTones(plugin.id) { return self }
        var l = self
        l.colours = p.tones
        return l
    }

    /// Whether someone has picked a colour among an added effect's own controls. Those have three numbers; sliders have one.
    private func hasTones(_ plugin: String) -> Bool { controls[plugin]?.values.contains { $0.count == 3 } == true }

    /// Back to no colours of its own: the palette's from now on, or else the effect's own whatever the palette.
    mutating func follow(_ palette: Bool) {
        colours = []
        own = palette ? (controls.keys.contains(where: hasTones) ? false : nil) : true
    }
}

/// Tells the settings when macOS has another accent colour, so that what they show follows. Playing needs no telling.
@MainActor final class Accent: ObservableObject {
    static let shared = Accent()
    private init() {
        NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Accent.shared.objectWillChange.send() }
        }
    }
}

/// A pair of colours to pick.
struct Swatch: View {
    let name: String
    var tones: [Tone]?                                   // none for the colours Glow comes with
    let picked: Bool, action: () -> Void

    var body: some View {
        let own = [Color(red: 0.1, green: 0.8, blue: 0.9), Color(red: 0.4, green: 0.4, blue: 1), Color(red: 1, green: 0.3, blue: 0.6), Color(red: 1, green: 0.6, blue: 0.2)]
        Button(action: action) {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: tones?.map(\.color) ?? own, startPoint: .leading, endPoint: .trailing)).frame(height: 18)
                    .padding(4).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(picked ? Color.white.opacity(0.9) : .clear, lineWidth: 1.5))
                Text(name).font(.system(size: 10)).foregroundStyle(picked ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.8).frame(height: 13)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// On the page with what holds for every effect.
struct PalettePicker: View {
    @AppStorage(Palette.key) private var chosen = Palette.original
    @ObservedObject private var accent = Accent.shared
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t("Παλέτα", "Palette")).font(.system(size: 13))
            HStack(spacing: 8) {
                Swatch(name: t("Αρχικά", "Original"), picked: Palette.named(chosen) == nil) { chosen = Palette.original }
                ForEach(Palette.all) { p in Swatch(name: p.name, tones: p.tones, picked: chosen == p.id) { chosen = p.id } }
            }
            Text(still ? t("Η απαλή λάμψη της «Μείωσης κίνησης» κρατά τα δικά της: ψυχρή όταν κάτι μπαίνει, θερμή όταν βγαίνει.",
                           "The soft glow of Reduce Motion keeps its own colours: cool when something goes in, warm when it comes out.")
                       : t("Ό,τι λέει κάτι με το χρώμα του το κρατά: τα νέα της μπαταρίας, οι γύροι συγκέντρωσης, μια δουλειά που απέτυχε και ο φορτιστής που βγαίνει. Το ίδιο και όσα έβαψες εσύ.",
                           "Light that says something by its colour keeps it: news of the battery, focus rounds, a job that failed, and the charger coming out. So does whatever you've coloured yourself."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
    }
}
