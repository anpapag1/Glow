#if TOOLS
// A screen without a notch: nothing may look as if there were one.
import AppKit
import Metal

extension Tests {
    /// What the effects are told.
    static func notchless() {
        func told(_ r: LightScore.Reaction, notch: Float) -> LightUniforms {
            var u = LightUniforms()
            u.W = 1920; u.H = 1080; u.pillX = 960; u.pillW = 185; u.pillH = 24; u.pillR = 10; u.notch = notch
            LightScore.apply(r, at: LightScore.arrival, to: &u); return u
        }
        check(LightUniforms().notch == 1, "without being told, there is a notch")
        for r in everything {
            let with = told(r, notch: 1), without = told(r, notch: 0)
            check(with.pillW == 185 && with.pillH == 24 && with.pillR == 10, "\(r): the notch changed size")
            check(without.pillW == 0 && without.pillH == 0 && without.pillY == 0 && without.pillR == 0 && without.pillX == 960, "\(r): there is still an island")
            check(r == .plugIn || with.level == without.level, "\(r): another level without a notch")
        }
        check(told(.plugIn, notch: 0).plug - told(.plugIn, notch: 1).plug == 92.5, "the charger's light stops short of the middle")
    }

    /// What is drawn, by Glow's own effects and by those that come with it.
    static func noIsland() {
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return check(false, "the shader does not compile") }
        let mac = CGSize(width: 1512, height: 982)
        func draw(_ r: LightScore.Reaction, _ t: Double, notch: Bool = false) -> Picture { Picture(renderer, r, t, mac, side: 0, notch: notch) }

        // With a notch the same measure has to see the light that fills it, or it proves nothing without one.
        func box(_ r: LightScore.Reaction, notch: Bool) -> (most: Int, at: Double) {
            stride(from: 0, to: LightScore.duration(r), by: 0.04).map { (draw(r, $0, notch: notch).box(height: notch ? 32 : 24), $0) }.max { $0.0 < $1.0 }!
        }
        for r in [LightScore.Reaction.wake(.silk), .wake(.ripple), .wake(.sunrise), .wake(.aurora), .plugIn, .unplug, .pair, .glow(warm: false), .battery(.full)] {
            let seen = box(r, notch: true).most
            check(seen > 60, "\(r): the test itself can't see a box (\(seen))")
        }
        for r in everything {
            let b = box(r, notch: false)
            check(b.most <= 35, "\(r): a box where the notch would be (\(b.most), at \(b.at))")
        }
        // The light from both sides meets; no gap is left for a notch.
        for (r, t) in [(LightScore.Reaction.pair, 1.0), (.pair, 1.2), (.pair, 1.5), (.battery(.full), 1.45), (.battery(.full), 1.7)] {
            let edge = draw(r, t).topEdge, middle = edge[(edge.count / 2 - 60)...(edge.count / 2 + 60)].min()!, beside = edge[edge.count / 2 - 110]
            check(middle * 10 >= beside * 7, "\(r) at \(t): a gap in the middle (\(middle), beside it \(beside))")
        }
        // At least as much light as is seen round a notch, and no more than is drawn there with what it hides.
        for r in [LightScore.Reaction.plugIn, .unplug, .pair, .glow(warm: false), .glow(warm: true), .battery(.full)] {
            var bare = 0.0, seen = 0.0, drawn = 0.0
            for t in stride(from: 0, to: LightScore.duration(r), by: 0.05) {
                let with = draw(r, t, notch: true)
                bare = max(bare, draw(r, t).light.total); drawn = max(drawn, with.light.total); seen = max(seen, with.light.total - with.hidden)
            }
            check((seen * 0.97...drawn).contains(bare), "\(r): its light without a notch is \(bare), not in \(seen)...\(drawn)")
        }
        // Someone else's effect keeps a place to start from either way, and can ask which it is.
        let about = #"{"format":1,"id":"a.b","name":"A","kind":"edge","edges":["top"],"duration":1.5}"#
        let code = "float4 effect(float2 p, Glow glow, Controls my) { bool same = glow.notchSize.x == 185.0 && glow.notch.x * 2.0 == glow.size.x; return float4(same ? 0.8 : 0.0, glow.hasNotch ? 0.8 : 0.0, 0, 0); }"
        guard let m = try? Manifest.read(Data(about.utf8)), let p = try? Plugin.make(m, code, mark: "", folder: URL(fileURLWithPath: "/")) else { return check(false, "hasNotch doesn't compile") }
        for notch in [true, false] {
            let s = draw(.custom(p, out: false), 0.7, notch: notch).sums
            check(s.r > 0 && (s.g > 0) == notch, "an added effect is told the wrong thing about the notch (\(s))")
        }
    }
}

extension Tests.Picture {
    private func value(_ x: Int, _ y: Int) -> Int { let i = (y * w + x) * 4; return Int(max(px[i], px[i + 1], px[i + 2])) }
    /// The row at the very top.
    var topEdge: [Int] { (0..<w).map { value($0, 0) } }
    /// How sharply it gets darker just outside a notch of 185 points, on its weakest side: high only if all of its shape is there.
    func box(height: Int) -> Int {
        let mid = w / 2, low = height / 2
        func mean(_ v: [Int]) -> Int { v.reduce(0, +) / v.count }
        let under = mean(stride(from: mid - 38, through: mid + 38, by: 2).map { value($0, low - 2) - value($0, low + 2) })
        let left = mean((2..<low - 4).map { value(mid - 44, $0) - value(mid - 49, $0) }), right = mean((2..<low - 4).map { value(mid + 43, $0) - value(mid + 48, $0) })
        return min(under, left, right)
    }
    /// The light a real notch covers, counted as `light.total` does.
    var hidden: Double {
        var s = 0
        for y in 0..<16 { for x in (w / 2 - 46)..<(w / 2 + 46) { s += value(x, y) } }
        return Double(s) / Double(w * h)
    }
}
#endif
