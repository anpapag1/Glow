#if TOOLS
// What can be checked without a screen, a cable or an empty battery. Run by test.sh.
import AppKit
import Metal

@MainActor enum Tests {
    private static var failed = 0, passed = 0

    private static func check(_ ok: Bool, _ what: @autoclosure () -> String) {
        if ok { passed += 1 } else { failed += 1; print("FAILED:", what()) }
    }

    static let everything: [LightScore.Reaction] = WakeStyle.allCases.map { .wake($0) }
        + [.plugIn, .unplug, .pair, .glow(warm: false), .glow(warm: true)]
        + [CableKind.device, .storage, .network, .audio].flatMap { [.usb(kind: $0, out: false), .usb(kind: $0, out: true)] }
        + BatteryNews.allCases.map { .battery($0) } + [.charged(magSafe: true), .charged(magSafe: false)]
        + [.screen(.leave), .screen(.arrive), .screen(.back)]

    static func run() -> Never {
        battery(); seams(); settings(); drawing()
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    // MARK: battery

    private static func battery() {
        typealias R = BatteryRules.Reading
        func down(_ p: [Int]) -> [R] { p.map { R(percent: $0, plugged: false, charged: false) } }
        func up(_ p: [Int]) -> [R] { p.map { R(percent: $0, plugged: true, charged: $0 >= 100) } }
        func expect(_ name: String, from start: R, _ steps: [R], missing: Set<Int> = [], _ wanted: [String]) {
            var rules = BatteryRules(start), got: [String] = []
            for (i, r) in steps.enumerated() {
                guard let n = rules.news(r), !missing.contains(i) else { continue }
                rules.shown(n, r); got.append("\(n)@\(r.percent)")
            }
            check(got == wanted, "battery, \(name): \(got), not \(wanted)")
        }
        expect("draining", from: down([25])[0], down(Array((5...24).reversed())), ["low@20", "critical@10"])
        expect("back and forth", from: down([25])[0], down([21, 20, 21, 20, 22, 20, 19]), ["low@20"])
        expect("asleep past both", from: down([30])[0], down([8, 7]), ["critical@8"])
        expect("opened at 15", from: down([15])[0], down([14, 12, 10, 9]), ["critical@10"])
        expect("filling and staying", from: up([90])[0], up([95, 99, 100, 100, 99, 100]), ["full@100"])
        expect("opened full", from: up([100])[0], up([100, 99, 100]), [])
        expect("two rounds", from: down([30])[0], down([20, 10]) + up([40, 100]) + down([60, 20, 10]) + up([100]),
               ["low@20", "critical@10", "full@100", "low@20", "critical@10", "full@100"])
        expect("missed behind a film", from: down([25])[0], down([20, 19, 18, 17]), missing: [0, 1], ["low@18"])
        expect("low but plugged in", from: up([25])[0], up([19, 9, 12]), [])
    }

    // MARK: screens

    private static func seams() {
        let mac = CGRect(x: 0, y: 0, width: 1512, height: 982)
        func expect(_ name: String, _ other: CGRect, _ mine: Seam, _ theirs: Seam) {
            check(Seam.on(mac, towards: other) == mine, "seam \(name): \(Seam.on(mac, towards: other))")
            check(Seam.on(other, towards: mac) == theirs, "seam \(name), other side: \(Seam.on(other, towards: mac))")
        }
        expect("right", CGRect(x: 1512, y: -200, width: 2560, height: 1440), Seam(x: 1512, y: 491, half: 491), Seam(x: 0, y: 749, half: 491))
        expect("left", CGRect(x: -1920, y: 100, width: 1920, height: 1080), Seam(x: 0, y: 441, half: 441), Seam(x: 1920, y: 639, half: 441))
        expect("above", CGRect(x: -500, y: 982, width: 2560, height: 1440), Seam(x: 756, y: 0, half: 756), Seam(x: 1256, y: 1440, half: 756))
        expect("below", CGRect(x: 200, y: -1080, width: 1920, height: 1080), Seam(x: 856, y: 982, half: 656), Seam(x: 656, y: 0, half: 656))
    }

    // MARK: settings

    private static func settings() {
        let cards = Effect.connections + Effect.battery
        check(Set(cards.map(\.id)).count == cards.count, "two cards share a switch")
        for kind in [CableKind.device, .storage, .network, .audio] { check(cards.contains { $0.id == Effect.key(kind) }, "no card for \(kind)") }
        for n in BatteryNews.allCases { check(cards.contains { $0.id == n.key }, "no card for battery \(n)") }
        for e in cards + WakeStyle.allCases.map(Effect.wake) {
            for i in 0..<900 {
                guard let (r, t) = e.moment(at: Double(i) / 60) else { continue }
                if t < 0 || t >= LightScore.duration(r) { check(false, "\(e.id): preview shows \(r) at \(t)"); break }
            }
            check(e.poster < LightScore.duration(e.into), "\(e.id): the still picture is past the end")
        }
    }

    // MARK: drawing

    private static func drawing() {
        let names = Mirror(reflecting: LightUniforms()).children.compactMap(\.label).joined(separator: ",")
        check(LightRenderer.source.contains("struct U { float \(names); };"), "LightUniforms and the shader's U differ")
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return check(false, "the shader does not compile") }

        // At one setting everything gives about as much light; what leaves, a little less than what arrives.
        for r in everything {
            var fullest = 0.0
            for t in stride(from: 0, to: LightScore.duration(r), by: 0.05) {
                fullest = max(fullest, Picture(renderer, r, t, CGSize(width: 1512, height: 982), side: 0, notch: true).light.total)
            }
            let wanted: ClosedRange<Double> = switch r {
            case .wake: 14...34
            case .glow: 1...2
            case .unplug, .usb(_, out: true), .screen(.back): 2...3.8
            default: 3.4...5.5
            }
            check(wanted.contains(fullest), "\(r): its light is \(fullest), not in \(wanted)")
        }
        // The app keeps one set of values from frame to frame, so nothing in it may pile up.
        for r in everything {
            let end = LightScore.duration(r) * 0.6
            var kept = LightUniforms()
            for t in [0.1, 0.2, end] { LightScore.apply(r, at: t, to: &kept) }
            var fresh = LightUniforms(); LightScore.apply(r, at: end, to: &fresh)
            check(kept.level == fresh.level && kept.gain == fresh.gain, "\(r): grows from frame to frame")
        }

        for (w, h, notch) in [(1512, 982, true), (1920, 1080, false)] {
            let size = CGSize(width: w, height: h)
            for r in everything {
                for side in [Float(0), 1, 2] {
                    func frame(_ t: Double) -> Picture { Picture(renderer, r, t, size, side: side, notch: notch) }
                    let end = LightScore.duration(r), name = "\(r) side \(Int(side)) \(w)x\(h)"
                    let middle = stride(from: 0.1, through: 0.8, by: 0.1).map { frame(end * $0) }
                    check(middle.contains { $0.brightest > 60 }, "\(name): nothing to see")
                    let last = frame(end - 0.004)
                    check(last.brightest <= 10 && last.darkest <= 10, "\(name): still there when it is taken away (light \(last.brightest), cover \(last.darkest))")
                    if r.isWake {
                        let first = frame(0)
                        check(first.clearest >= 245, "\(name): the desktop shows before it starts (\(first.clearest))")
                        break                              // the side makes no difference to these
                    }
                    // Outside the strips nothing is drawn, so light there would be cut off with a hard edge.
                    let strips = LightScore.strips(for: r, size: size, side: side)
                    for (i, a) in strips.enumerated() { for b in strips[(i + 1)...] { check(a.intersection(b).isEmpty, "\(name): strips overlap") } }
                    let cut = middle.map { $0.outside(strips) }.max() ?? 0
                    check(cut <= 8, "\(name): cut off at the edge of its strips (\(cut))")
                }
            }
        }
    }

    /// When each effect is seen and gone, and how strong it is: `light` is all of it at its fullest,
    /// `lit` how bright the lit part is then, `line` the same for the brightest part of it.
    static func timings() {
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return }
        for r in everything {
            var seen: Double?, gone = 0.0, jump = (0.0, 0.0), before: Double?, best = Picture.Light(), at = 0.0
            for t in stride(from: 0, to: LightScore.duration(r), by: 1.0 / 60) {
                let f = Picture(renderer, r, t, CGSize(width: 1512, height: 982), side: 0, notch: true), l = f.light
                if l.line > 40, seen == nil { seen = t }
                if l.line > 16 || (r.isWake && f.darkest > 16) { gone = t }
                if l.total > best.total { best = l; at = t }
                if let before, abs(l.total - before) > jump.0 { jump = (abs(l.total - before), t) }
                before = l.total
            }
            let name = "\(r)".replacingOccurrences(of: "Glow.", with: "").replacingOccurrences(of: "LightScore.Reaction.", with: "")
            print(name.padding(toLength: 34, withPad: " ", startingAt: 0),
                  String(format: "seen %.2f gone %.2f of %.2f | fullest %.2f light %5.2f lit %3.0f line %3.0f area %4.1f%% | step %.2f at %.2f",
                         seen ?? -1, gone, LightScore.duration(r), at, best.total, best.lit, best.line, best.area * 100, jump.0, jump.1))
        }
    }

    /// One frame, read back.
    struct Picture {
        private let px: [UInt8], w: Int, h: Int
        init(_ renderer: LightRenderer, _ r: LightScore.Reaction, _ t: Double, _ size: CGSize, side: Float, notch: Bool) {
            // A quarter of the pixels is plenty for this.
            w = Int(size.width) / 2; h = Int(size.height) / 2
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            d.usage = .renderTarget; d.storageMode = .shared
            var data = [UInt8](repeating: 0, count: w * h * 4)
            if let tex = renderer.device.makeTexture(descriptor: d), let b = renderer.queue.makeCommandBuffer() {
                var u = LightUniforms()
                u.gain = 1; u.side = side; u.scale = 0.5
                u.W = Float(size.width); u.H = Float(size.height)
                u.pillX = u.W / 2; u.pillW = 185; u.pillH = notch ? 32 : 24; u.pillR = 10
                let s = Seam.right(of: size); u.seamX = Float(s.x); u.seamY = Float(s.y); u.seamL = Float(s.half)
                LightScore.apply(r, at: t, to: &u)
                renderer.encode(u, into: tex, b); b.commit(); b.waitUntilCompleted()
                tex.getBytes(&data, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            }
            px = data
        }
        private func most(_ keep: (Int) -> Bool) -> Int {
            var m = 0
            for i in stride(from: 0, to: px.count, by: 4) where keep(i / 4) { m = max(m, Int(px[i]), Int(px[i + 1]), Int(px[i + 2])) }
            return m
        }
        var brightest: Int { most { _ in true } }
        struct Light { var total = 0.0, lit = 0.0, line = 0.0, area = 0.0 }
        /// By the strongest colour of each pixel, so that red counts as much as green.
        var light: Light {
            var count = [Int](repeating: 0, count: 256)
            for i in stride(from: 0, to: px.count, by: 4) { count[Int(max(px[i], px[i + 1], px[i + 2]))] += 1 }
            let all = Double(w * h), n = count[25...].reduce(0, +)
            var l = Light(area: Double(n) / all)
            for (v, k) in count.enumerated() { l.total += Double(v * k) / all; if v > 24, n > 0 { l.lit += Double(v * k) / Double(n) } }
            var left = w * h / 500
            for v in (0...255).reversed() where left > 0 { let k = min(left, count[v]); l.line += Double(v * k) / Double(w * h / 500); left -= k }
            return l
        }
        /// The most and the least the desktop is covered anywhere.
        var darkest: Int { stride(from: 3, to: px.count, by: 4).reduce(0) { max($0, Int(px[$1])) } }
        var clearest: Int { stride(from: 3, to: px.count, by: 4).reduce(255) { min($0, Int(px[$1])) } }
        func outside(_ strips: [CGRect]) -> Int {
            most { i in
                let p = CGPoint(x: (i % w) * 2 + 1, y: (i / w) * 2 + 1)
                return !strips.contains { $0.contains(p) }
            }
        }
    }
}
#endif
