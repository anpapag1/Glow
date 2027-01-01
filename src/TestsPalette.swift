#if TOOLS
// What a palette may paint and what it has to leave alone.
import AppKit

extension Tests {
    static func palettes() {
        check(Set([Palette.original] + Palette.ids).count == Palette.all.count + 1 && Palette.ids == Palette.all.map(\.id), "two palettes share a name")
        check(Palette.ids.allSatisfy { Palette.named($0)?.tones.isEmpty == false } && Palette.named(Palette.original) == nil && Palette.named("from the future") == nil, "finding a palette")
        let ocean = Palette.named("ocean")!, card = "light.storage"
        func tones(_ l: Look, _ r: LightScore.Reaction, on c: String = "light.storage") -> [Tone] { l.painted(c, r, over: ocean).colours }

        var mine = Look(); mine.colours = [Tone(1, 0, 0)]
        for r in everything {
            check(Look().painted(card, r, over: nil) == Look() && mine.painted(card, r, over: nil) == mine, "\(r): something changes without a palette")
            check(mine.painted(card, r, over: ocean) == mine, "\(r): a palette covers colours picked by hand")
            let says = switch r { case .battery, .gadget, .charged, .unplug, .rest, .work, .job(done: false), .glow(warm: true): true; default: false }
            check(tones(Look(), r) == (says ? [] : ocean.tones), "\(r): \(says ? "painted, though its colour says something" : "not painted")")
            for k in BatteryNews.allCases.map(\.key) + [Gadgets.key] + Effect.rounds.map(\.id) { check(tones(Look(), r, on: k).isEmpty, "\(r): painted on the card \(k)") }
        }

        // One card that keeps the effect's colours, and back.
        var l = Look(); l.follow(false)
        check(l != Look() && tones(l, .pair).isEmpty, "a card can't keep the effect's colours")
        l.follow(true); check(l == Look(), "following the palette again leaves something behind")
        l = mine; l.follow(true); check(tones(l, .pair) == ocean.tones, "a card can't go back to the palette")

        // A look is saved as it was before there were palettes, unless it has something to say about them.
        check(!String(decoding: try! JSONEncoder().encode(mine), as: UTF8.self).contains("own"), "a look says more than it did")
        l = Look(); l.follow(false)
        check((try? JSONDecoder().decode(Look.self, from: JSONEncoder().encode(l))) == l, "keeping its own colours isn't saved")

        // An added effect, with and without a colour of its own picked by hand.
        guard let p = try? Plugin.make(Manifest.read(Data(##"{"format":1,"id":"t.t","name":"T","kind":"edge","duration":1.5,"controls":[{"id":"k","name":"K","min":0,"max":1,"value":0.5},{"id":"c","name":"C","color":"#FF0000"}]}"##.utf8)),
                                       "float4 effect(float2 p, Glow glow, Controls my) { return float4(my.c * my.k, 0); }", mark: "", folder: URL(fileURLWithPath: "/")) else { return check(false, "the effect for the palette doesn't compile") }
        let r = LightScore.Reaction.custom(p, out: false)
        l = Look(); l.controls["t.t"] = ["k": [0.7]]
        check(tones(l, r) == ocean.tones, "moving a slider keeps the palette off")
        l.controls["t.t"]!["c"] = [0, 1, 0]
        check(tones(l, r).isEmpty && tones(l, .pair) == ocean.tones, "a colour picked among the controls")
        l.follow(true); check(tones(l, r) == ocean.tones, "a card with a colour among its controls can't take the palette")

        // And on the picture itself: very low is red, whatever is chosen.
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return }
        for p in Palette.all {
            let r = LightScore.Reaction.battery(.critical), sum = Picture(renderer, r, LightScore.duration(r) * 0.4, CGSize(width: 1512, height: 982), side: 0, notch: true, look: Look().painted(BatteryNews.critical.key, r, over: p)).sums
            check(sum.r > sum.g * 2 && sum.r > sum.b * 2, "very low isn't red with \(p.id) (\(sum))")
        }
    }
}
#endif
