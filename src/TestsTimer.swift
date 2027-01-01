#if TOOLS
// The timer, stepped through without waiting for it.
import AppKit

extension Tests {
    static func timer() {
        // What people write.
        for (text, wanted) in [("25m", 1500), ("1h30m", 5400), ("90s", 90), ("25", 1500), ("1h", 3600), ("2H 5M 10s", 7510), ("1h5s", 3605), ("0m", 0)] as [(String, Double)] {
            check(Countdown.seconds(text) == wanted, "timer, \(text): \(Countdown.seconds(text).map { "\($0)" } ?? "not read")")
        }
        for text in ["", " ", "m", "h5", "5m1h", "5m5m", "1h30", "-5m", "1.5h", "5x", "٥m", "stop", "25m;ls", "99999999999999999999m"] { check(Countdown.seconds(text) == nil, "timer, “\(text)” is read as a length") }
        func order(_ s: String) -> Countdown.Order? { try? Countdown.Order(s) }
        check(order("25m") == .start(1500) && order(" Stop\n") == .stop && order("+5m") == .add(300) && order("10s") == .start(10) && order("24h") == .start(86_400), "timer, orders")
        for text in ["9s", "0", "25h", "+0m", "+25h", "+", "", "99999999999m"] { check(order(text) == nil, "timer, “\(text)” is an order") }

        // One at a time, with more time added.
        func obey(_ s: String, _ left: Double?, _ length: Double) -> [Double]? { Countdown.obey(order(s)!, left: left, length: length).map { [$0.left, $0.length] } }
        check(obey("10m", 300, 1500) == [600, 600] && obey("stop", 300, 1500) == nil && obey("stop", nil, 0) == nil && obey("+5m", nil, 0) == nil, "timer, starting and stopping")
        check(obey("+5m", 300, 1500) == [600, 1500] && obey("+5m", 1400, 1500) == [1700, 1700] && obey("+5m", 86_390, 86_400) == [86_400, 86_400], "timer, adding time")

        // A deadline: what matters is the time now, not how often it was looked at.
        let t0 = Date(timeIntervalSince1970: 1_000_000), c = Countdown(end: t0 + 1500, length: 1500)
        check(c.left(at: t0) == 1500 && c.left(at: t0 + 1200) == 300 && c.left(at: t0 + 1600) == -100, "timer, how much is left")
        check(c.left(at: t0 - 7200) == 1500, "timer, a clock put back while Glow was closed makes it longer")
        check((try? JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(c))) == c, "timer, it doesn't survive being saved")

        // What happens next.
        func next(_ left: Double, _ sight: Countdown.Sight, line: Bool = true, length: Double = 1500) -> Countdown.Next { Countdown.next(left: left, length: length, sight, path: line ? 2400 : nil) }
        check(next(1000, .clear) == .wait(2.5) && next(1000, .clear, line: false) == .wait(1000), "timer, when to draw again")
        check(next(1000, .away) == .wait(1000) && next(1000, .fullScreen) == .wait(5) && next(3, .fullScreen) == .wait(3), "timer, while nobody can see the line")
        check(next(0, .clear) == .tell && next(-599, .clear) == .tell && next(-601, .clear) == .drop && next(-601, .away) == .drop, "timer, telling about the end")
        check(next(-1, .away) == .wait(nil) && next(-1, .busy) == .wait(0.5) && next(-1, .fullScreen) == .wait(5), "timer, an end that nobody can see yet")

        // A whole timer: it always reaches the end on time, moves too little to notice and isn't drawn more often than it needs.
        for (length, most) in [(10.0, 12), (90, 100), (300, 340), (1500, 640), (3000, 640), (86_400, 8700)] {
            var left = length, drawn = 0, leap = 0.0
            while left > 0, drawn < 20_000 {
                guard case .wait(let w?) = Countdown.next(left: left, length: length, .clear, path: 2400), w > 0 else { check(false, "timer of \(length): stops at \(left)"); break }
                leap = max(leap, w / length * 2400); left -= w; drawn += 1
            }
            check(abs(left) < 0.001 && drawn <= most, "timer of \(length): drawn \(drawn) times, ends at \(left)")
            check(length < 300 || leap <= 8.01, "timer of \(length): moves \(leap) points at once")
        }
        check(Countdown.warmth(left: 61, length: 1500) == 0 && Countdown.warmth(left: 60, length: 1500) == 0 && Countdown.warmth(left: 40, length: 1500) == 1 && Countdown.warmth(left: 0, length: 1500) == 1, "timer, the last minute")
        check(Countdown.warmth(left: 20, length: 90) == 0 && Countdown.warmth(left: 10, length: 90) == 1, "timer, the last part of a short one")
        check(Countdown.words(1) == Countdown.words(59) && Countdown.words(61).hasPrefix("2 ") && Countdown.words(3600).hasPrefix("1 ") && Countdown.words(1500).hasPrefix("25 "), "timer, how much is left in words")

        // The way round the edge.
        let p = EdgePath(width: 1512, height: 982, gap: 92.5)
        check(p.place(756 - 92.5, 0).along == 0 && abs(p.place(755.99, 981.99).along - p.length) < 0.1, "timer, where the line starts and ends")
        var before = -1.0, jump = 0.0
        typealias Point = (x: Double, y: Double)
        func turn(_ a: Int) -> (Double, Double) { let r = Double(a) * .pi / 180; return (11.5 * sin(r), 11.5 * cos(r)) }
        var way: [Point] = (12...663).reversed().map { (Double($0), 0.5) }
        for a in 0...90 { let v = turn(a); way.append((12 - v.0, 12 - v.1)) }
        for y in 12...970 { way.append((0.5, Double(y))) }
        for a in 0...90 { let v = turn(a); way.append((12 - v.1, 970 + v.0)) }
        for x in 12...755 { way.append((Double(x), 981.5)) }
        for (x, y) in way {
            let at = p.place(x, y)
            jump = max(jump, at.along - before, before - at.along - 0.01); before = at.along
            if abs(at.off - 0.5) > 0.01 { check(false, "timer, \(x) \(y) is \(at.off) from the edge"); break }
        }
        check(jump < 2, "timer, the line has a gap of \(jump)")
        check(p.lit(0, part: 1) == 1 && p.lit(p.length, part: 1) == 1 && p.lit(0, part: 0) == 0 && p.lit(p.length, part: 0.9) == 0 && p.lit(-5, part: 1) == 0, "timer, how much of it is lit")

        // The card.
        check(Effect.card(Effect.timer.id) != nil && MCP.cards.contains { $0.id == Effect.timer.id }, "timer, no card")
        timerLine()
    }

    /// The timer itself, with the effects paused, so that it never shows anything. Run after `adding`, because it saves things.
    static func keeping() {
        let args = P.defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        P.defaults.setVolatileDomain(args.merging(["livingLight": false]) { $1 }, forName: UserDefaults.argumentDomain)
        defer { P.defaults.setVolatileDomain(args, forName: UserDefaults.argumentDomain); P.timer = nil }
        let k = Timekeeper.shared
        func about(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 2 } ?? false }
        func saved() -> Double? { P.timer?.end.timeIntervalSinceNow }
        k.obey(.add(300)); check(k.left == nil && P.timer == nil, "timer, time added to nothing")
        k.obey(.start(1500)); check(about(k.left, 1500) && about(saved(), 1500), "timer, it doesn't start")
        check(!k.line.isShown && LivingLight.shared.isIdle && LivingLight.shared.coveredAt == nil, "timer, it shows while paused, or gets in the way of the effects")
        k.obey(.add(300)); check(about(k.left, 1800) && P.timer?.length.rounded() == 1800, "timer, five more minutes")
        k.obey(.start(600)); check(about(k.left, 600) && P.timer?.length == 600, "timer, a second one takes its place")
        // Someone sets the clock an hour ahead: what was saved is wrong then, and what is left isn't.
        P.timer = Countdown(end: Date() - 3000, length: 600)
        NotificationCenter.default.post(name: .NSSystemClockDidChange, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        check(about(k.left, 600) && about(saved(), 600), "timer, setting the clock changes it")
        // Glow is closed and opened again: half way, a little after the end, and long after it.
        P.timer = Countdown(end: Date() + 100, length: 1500); k.resume()
        check(about(k.left, 100), "timer, it doesn't go on after Glow was closed")
        P.timer = Countdown(end: Date() - 300, length: 1500); k.resume()
        check(k.left == nil && P.timer != nil, "timer, an end that nobody has seen is forgotten")
        k.obey(.add(300)); check(k.left == nil, "timer, one that is over starts again")
        P.timer = Countdown(end: Date() - 1200, length: 1500); k.resume()
        check(k.left == nil && P.timer == nil, "timer, old news is kept")
        k.obey(.start(600)); k.obey(.stop); check(k.left == nil && P.timer == nil, "timer, it doesn't stop")
    }

    /// The pictures themselves, both halves put together as on the screen.
    private static func timerLine() {
        let line = TimerLine(), root = CALayer(), size = CGSize(width: 1512, height: 982), path = EdgePath(width: 1512, height: 982, gap: 92.5)
        func draw(_ part: Double, gain: Double = 1) -> Screenful { line.draw(in: root, path, part: part, tone: Tone(0.5, 0.66, 1), gain: gain, scale: 2); return Screenful(root, size) }
        let whole = draw(1)
        var round: [(Double, Double)] = []
        for x in stride(from: 20.0, to: 650, by: 1) { round += [(x, 0.5), (1512 - x, 0.5)] }
        for x in stride(from: 20.0, to: 1490, by: 1) { round.append((x, 981.5)) }
        for y in stride(from: 20.0, to: 960, by: 1) { round += [(0.5, y), (1511.5, y)] }
        check(round.allSatisfy { whole.cover($0.0, $0.1) > 90 }, "timer, the line has a hole in it")
        check(whole.cover(756, 0.5) == 0, "timer, the line goes on behind the notch")
        check(round.allSatisfy { whole.cover($0.0, $0.1) < 205 } && whole.most(from: EdgePath.depth) == 0, "timer, the line is too strong or too wide")
        check(draw(1, gain: P.intensities.upperBound * Look.strengths.upperBound).most(from: 0) < 232, "timer, at full strength the line hides what is behind it")
        var before = whole.sum
        for part in stride(from: 0.95, through: 0.05, by: -0.05) {
            let now = draw(part)
            check(now.sum < before, "timer, the line doesn't get shorter at \(part)")
            var apart = 0
            for x in stride(from: 0.5, to: 756, by: 7) { for y in [0.5, 981.5] { apart = max(apart, abs(now.cover(x, y) - now.cover(1511.5 - x, y))) } }
            for y in stride(from: 0.5, to: 982, by: 7) { apart = max(apart, abs(now.cover(0.5, y) - now.cover(1511, y))) }
            check(apart <= 3, "timer, the two halves differ by \(apart) at \(part)")
            before = now.sum
        }
        check(draw(0).sum == 0, "timer, something is left of the line at the end")
        _ = draw(0.5); let drawn = line.drawings
        _ = draw(0.5); check(line.drawings == drawn, "timer, a line that hasn't moved is drawn again")
        _ = draw(0.499); check(line.drawings == drawn + 1, "timer, more than the line's end is drawn again")
    }

    /// Layers drawn without a window.
    struct Screenful {
        let image: CGImage
        private let px: [UInt8], w: Int, h: Int
        init(_ root: CALayer, _ size: CGSize, on back: CGColor? = nil) {
            w = Int(size.width) * 2; h = Int(size.height) * 2
            let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            if let back { c.setFillColor(back); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
            c.scaleBy(x: 2, y: 2); root.render(in: c)
            px = Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4)); image = c.makeImage()!
        }
        /// From the top left, in points.
        func cover(_ x: Double, _ y: Double) -> Int { Int(px[(Int(y * 2) * w + Int(x * 2)) * 4 + 3]) }
        var sum: Int { stride(from: 3, to: px.count, by: 4).reduce(0) { $0 + Int(px[$1]) } }
        func most(from off: Double) -> Int {
            let o = Int(off * 2); var m = 0
            for y in o..<(h - o) { for x in o..<(w - o) { m = max(m, Int(px[(y * w + x) * 4 + 3])) } }
            return m
        }
    }
}

extension Tools {
    /// The line with 25 minutes to go, half way, and near the end, over a dark and a light desktop and a white page.
    static func lines(to dir: String) {
        let size = CGSize(width: 1512, height: 982), path = EdgePath(width: 1512, height: 982, gap: 92.5)
        for (ground, grey) in [("dark", 0.11), ("light", 0.80), ("white", 1.0)] {
            for (name, left) in [("25m", 1500.0), ("12m", 720), ("2m", 120), ("30s", 30)] {
                let line = TimerLine(), root = CALayer()
                line.draw(in: root, path, part: left / 1500, tone: Timekeeper.tone(left, 1500), gain: 1, scale: 2)
                let image = Tests.Screenful(root, size, on: CGColor(gray: grey, alpha: 1)).image
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/line-\(ground)-\(name).png"))
            }
        }
    }

    static func lineCost(_ seconds: Double, _ length: String) -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for devices")      // as the app does
        unseen = true
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        func wakeups() -> UInt64 {
            var r = rusage_info_v4()
            _ = withUnsafeMutablePointer(to: &r) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) } }
            return r.ri_pkg_idle_wkups + r.ri_interrupt_wkups
        }
        let keeper = Timekeeper.shared
        func say(_ name: String) {
            let u = usage(), w = wakeups(), n = keeper.line.drawings
            wait(seconds)
            let now = usage()
            print(name.padding(toLength: 16, withPad: " ", startingAt: 0), String(format: "%.1f ms CPU in %.0f s = %.3f%%, %d wake-ups, %d pictures, %.1f MB", (now.cpu - u.cpu) * 1000, seconds, (now.cpu - u.cpu) / seconds * 100, wakeups() - w, keeper.line.drawings - n, now.memory), keeper.line.isShown ? "(line up)" : "(no line)")
        }
        LivingLight.shared.prepare(); wait(3)
        say("nothing")
        keeper.obey(try! Countdown.Order(length)); wait(3)
        print("other effects aren't held up:", LivingLight.shared.isIdle && LivingLight.shared.coveredAt == nil)
        say("timer of \(length)")
        if let last = LivingLight.last { print("it ended with:", last.id, "| still running:", keeper.left != nil) }       // with a -length shorter than the wait
        keeper.obey(.stop)
        ProcessInfo.processInfo.endActivity(awake); exit(0)
    }
}
#endif
