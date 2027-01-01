#if TOOLS
// Jobs that say how far they are, stepped through without waiting for them.
import AppKit

extension Tests {
    /// Jobs with a clock of their own. Commands look like "build 40", "build done", "wait 5" or "sleep 5".
    private struct Desk {
        var jobs = Jobs(), now = Jobs.Moment(awake: 1000, real: 5000), told: [String] = [], sees = true
        /// What a name of "-" stands for is a job that gave none.
        mutating func run(_ commands: String...) {
            for c in commands {
                let p = c.split(separator: " ").map(String.init)
                switch p[0] {
                case "wait": pass(Double(p[1])!)
                case "sleep": now.real += Double(p[1])!; jobs.tidy(at: now)
                case "hide": jobs.hide(p[1])
                default: jobs.heard(try! Jobs.News(p[1]), p[0] == "-" ? "" : p[0], at: now); look()
                }
            }
        }
        mutating func look() {
            jobs.tidy(at: now)
            if sees, let well = jobs.news(at: now) { told.append("\(well ? "done" : "fail")@\(Int(now.awake - 1000))"); jobs.tell(at: now, played: true) }
        }
        /// Goes from one thing to the next as the app does.
        mutating func pass(_ s: Double) {
            let to = now.awake + s
            for _ in 0..<1000 {
                guard let n = jobs.next(at: now), now.awake + n < to else { break }
                let step = max(n, 0.01); now.awake += step; now.real += step; look()
            }
            now.real += to - now.awake; now.awake = to; look()
        }
        var line: String {
            switch jobs.line(at: now) { case nil: "none"; case .part(let p)?: "\(Int(p * 100 + 0.001))"; case .busy?: "busy"; case .broken?: "broken" }
        }
    }

    static func progress() {
        // What a script can say.
        for (text, wanted) in [("40", .at(0.4)), ("40%", .at(0.4)), (" 7.5 ", .at(0.075)), ("0", .at(0)), ("100", .at(1)), ("busy", .busy), ("Done\n", .done), ("fail", .fail), ("stop", .stop)] as [(String, Jobs.News)] {
            check((try? Jobs.News(text)) == wanted, "progress, “\(text)”")
        }
        for text in ["", " ", "-1", "+5", "101", "100.1", "1e2", "0x10", "nan", "inf", "4 0", "40%%", "%", ".", ".5", "1.2.3", "٤٠", "４０", "40;ls", "finished", String(repeating: "9", count: 400), String(repeating: "0", count: 100_000)] {
            check((try? Jobs.News(text)) == nil, "progress, “\(text.prefix(20))” is accepted")
        }
        for (text, wanted) in [("build", "build"), (" Site build ", "Site build"), ("v1.2_final-3", "v1.2_final-3"), ("Ταινία", "Ταινία"), ("Ταινι\u{301}α", "Ταινία")] { check((try? Jobs.name(text)) == wanted, "progress, the name “\(text)”") }
        for text in ["", "  ", "a\nb", "a\tb", "a/b", "<b>", "a\u{0}", "a\u{202E}b", "a\u{200B}b", "x\u{336}\u{336}\u{336}", "🔥", String(repeating: "a", count: 41), String(repeating: "a", count: 1_000_000)] {
            check((try? Jobs.name(text)) == nil, "progress, the name “\(text.prefix(20).debugDescription)” is accepted")
        }
        // What can come in from any program.
        func got(_ w: Any?, _ i: [AnyHashable: Any]?) -> String { Jobs.received(w, i).map { "\($0.news) \($0.name)" } ?? "nothing" }
        check(got("40", nil) == "at(0.4) " && got("done", ["name": "a", "other": 5]) == "done a", "progress, what is sent isn't read")
        for (w, i) in [(nil, nil), (40, nil), (["40"], nil), ("4O", nil), ("40", ["name": 5]), ("40", ["name": ["a"]]), ("40", ["name": "a\nb"]), ("40", ["name": ""])] as [(Any?, [AnyHashable: Any]?)] { check(got(w, i) == "nothing", "progress, \(String(describing: w)) \(String(describing: i)) is taken for news") }

        func expect(_ what: String, _ wanted: String, told: [String] = [], left: [String]? = nil, _ f: (inout Desk) -> Void) {
            var d = Desk(); f(&d)
            check(d.line == wanted && d.told == told && (left == nil || d.jobs.listed(at: d.now).map(\.name) == left!), "progress, \(what): \(d.line), told \(d.told), jobs \(d.jobs.listed(at: d.now).map(\.name))")
        }
        // One job.
        expect("half way", "40") { $0.run("build 10", "wait 60", "build 40") }
        expect("nobody knows how far", "busy") { $0.run("build busy") }
        expect("first unknown, then known", "5") { $0.run("build busy", "build 5") }
        expect("it goes back", "10") { $0.run("build 90", "build 10") }
        expect("all of it isn't the same as done", "100", left: ["build"]) { $0.run("build 100", "wait 60") }
        expect("the line is whole before the effect", "100") { $0.run("build 90", "build done", "wait 0.3") }
        expect("done", "none", told: ["done@0"], left: []) { $0.run("build 90", "build done", "wait 1") }
        expect("done, but nobody can see the effect", "none", left: []) { $0.sees = false; $0.run("build 90", "build done", "wait 2") }
        expect("only its end", "none", told: ["done@0"], left: []) { $0.run("build done") }
        expect("its end twice", "none", told: ["done@0"], left: []) { $0.run("build 90", "build done", "wait 1", "build done", "wait 20") }
        expect("failed", "broken", told: ["fail@0"], left: ["build"]) { $0.run("build 40", "build fail", "wait 500") }
        expect("failed twice", "broken", told: ["fail@0"]) { $0.run("build 40", "build fail", "wait 30", "build fail", "wait 30") }
        expect("failed long ago", "none", told: ["fail@0"], left: []) { $0.run("build 40", "build fail", "wait 601") }
        expect("failed, and tried again", "3", told: ["fail@0"], left: ["build"]) { $0.run("build 40", "build fail", "wait 30", "build 3") }
        expect("stopped", "none", left: []) { $0.run("build 40", "build stop") }
        expect("a failure taken away", "none", told: ["fail@0"], left: []) { $0.run("build fail", "build stop") }
        expect("stopping nothing", "none", left: []) { $0.run("build stop") }

        // Silence.
        expect("nine minutes without news", "40") { $0.run("build 40", "wait 590") }
        expect("it died", "none", left: []) { $0.run("build 40", "wait 601") }
        expect("slow, not dead", "41", left: ["build"]) { $0.run("build 40", "wait 700", "build 41") }
        expect("each word counts", "40") { $0.run("build 40", "wait 500", "build 40", "wait 500") }
        expect("a job sleeps with the Mac", "40") { $0.run("build 40", "sleep 30000", "wait 60") }

        // Several: the one that started first keeps the line.
        expect("two jobs", "20", left: ["a", "b"]) { $0.run("a 10", "wait 5", "b 80", "a 20", "b 90") }
        expect("the first one ends", "90", told: ["done@7"], left: ["b"]) { $0.run("a 10", "wait 5", "b 80", "wait 2", "a done", "b 90", "wait 2") }
        expect("the second one ends", "10", told: ["done@5"], left: ["a"]) { $0.run("a 10", "b 80", "wait 5", "b done") }
        expect("a number goes before none", "30", left: ["b", "a"]) { $0.run("a busy", "wait 5", "b 30") }
        expect("the first one dies", "50", left: ["b"]) { $0.run("a 10", "wait 300", "b 50", "wait 301") }
        expect("another one fails", "broken", told: ["fail@0"], left: ["b", "a"]) { $0.run("a 10", "b 50", "b fail", "wait 50") }
        expect("a minute after it failed", "10", told: ["fail@0"], left: ["a", "b"]) { $0.run("a 10", "b 50", "b fail", "wait 61") }
        expect("nothing else runs any more", "broken", told: ["fail@0", "done@61"], left: ["b"]) { $0.run("a 10", "b 50", "b fail", "wait 61", "a done", "wait 2") }
        expect("with no name", "60", left: ["", "a"]) { $0.run("- 50", "a 10", "- 60") }

        // Ends that come together, and those that nobody can see.
        expect("two at once", "none", told: ["done@0", "done@5"]) { $0.run("a done", "b done", "c done", "wait 20") }
        expect("one of them failed", "broken", told: ["fail@10"]) { $0.sees = false; $0.run("a done", "b fail", "c done", "wait 10"); $0.sees = true; $0.look() }
        expect("back after five minutes", "none", told: ["done@300"]) { $0.sees = false; $0.run("a done", "wait 300"); $0.sees = true; $0.look() }
        expect("back after eleven", "none", left: []) { $0.sees = false; $0.run("a done", "wait 660"); $0.sees = true; $0.look() }
        expect("back after a night of sleep", "none", left: []) { $0.sees = false; $0.run("a done", "b fail", "sleep 30000"); $0.sees = true; $0.look() }

        expect("tried again before anyone saw that it failed", "5", left: ["a"]) { $0.sees = false; $0.run("a 50", "a fail", "wait 90", "a 5"); $0.sees = true; $0.look() }
        expect("stopped right after it failed", "none", told: ["fail@0"], left: []) { $0.sees = false; $0.run("a 50", "a fail", "a stop"); $0.sees = true; $0.look() }

        // The person has had enough of it.
        expect("hidden", "none", left: []) { $0.run("a 10", "hide a", "a 20", "a busy", "wait 60", "a 30") }
        expect("hidden, to its end", "none", left: []) { $0.run("a 10", "hide a", "a done", "a done", "wait 9") }
        expect("hidden, until it fails", "none", left: []) { $0.run("a 10", "hide a", "a fail", "a fail", "wait 9") }
        expect("its next run", "5", left: ["a"]) { $0.run("a 10", "hide a", "a done", "wait 9", "a 5") }
        expect("the next one takes the line", "70", left: ["b"]) { $0.run("a 10", "b 70", "hide a") }
        expect("a failure hidden before its effect", "none", left: []) { $0.sees = false; $0.run("a fail", "hide a"); $0.sees = true; $0.run("wait 9") }
        expect("a failure that was hidden", "70", told: ["fail@0"], left: ["b"]) { $0.run("a fail", "b 70", "hide a") }

        // Too much of everything.
        var d = Desk()
        for i in 0..<5000 { d.run("j\(i) 5") }
        check(d.jobs.all.count == Jobs.most && d.jobs.all.contains { $0.name == "j4999" }, "progress, \(d.jobs.all.count) jobs at once")
        d = Desk()
        for i in 0..<600 { d.run("j\(i) \(i % 2 == 0 ? "done" : "fail")", "wait 0.1") }
        check(d.told.count <= 13 && d.jobs.all.count <= Jobs.most, "progress, \(d.told.count) effects in a minute")
        d.run("wait 1300"); check(d.jobs.isEmpty && d.jobs.next(at: d.now) == nil, "progress, something stays behind when all is over")

        check(Effect.card(Effect.progress.id) != nil && MCP.cards.contains { $0.id == Effect.progress.id }, "progress, no card")
        progressLine()
    }

    /// The pictures themselves.
    private static func progressLine() {
        let line = ProgressLine(), root = CALayer(), size = CGSize(width: 1512, height: 982)
        func draw(_ l: Jobs.Line, gain: Double = 1) -> Screenful { line.draw(in: root, size, l, tone: Tone(0.4, 0.9, 0.7), gain: gain, scale: 2); return Screenful(root, size) }
        func lit(_ p: Screenful, _ y: Double = 981.5) -> Double { Double(stride(from: 0.5, to: 1512, by: 1).filter { p.cover($0, y) > 60 }.count) / 1512 }
        var before = -1
        for part in stride(from: 0.0, through: 1, by: 0.05) {
            let p = draw(.part(part))
            check(abs(lit(p) - part) < 0.03, "progress, at \(part) the line reaches \(lit(p))")
            check(p.sum > before && p.sum > 0, "progress, the line doesn't grow at \(part)"); before = p.sum
        }
        let whole = draw(.part(1))
        check(stride(from: 20.0, to: 1490, by: 1).allSatisfy { whole.cover($0, 981.5) > 90 && whole.cover($0, 981.5) < 205 }, "progress, the whole line has a hole in it, or is too strong")
        check(whole.most(from: ProgressLine.depth) == 0 && whole.cover(0.5, 900) == 0, "progress, the line is too wide")
        check(draw(.part(1), gain: P.intensities.upperBound * Look.strengths.upperBound).most(from: 0) < 232, "progress, at full strength the line hides what is behind it")
        let broken = draw(.broken), gaps = stride(from: 20.5, to: 1490, by: 1).filter { broken.cover($0, 981.5) < 30 }.count
        check((300...700).contains(gaps) && lit(broken) > 0.5, "progress, a failure can't be told by its shape: \(gaps)")
        let busy = draw(.busy)
        check(busy.cover(756, 981.5) > 50 && busy.cover(40, 981.5) == 0 && busy.cover(1470, 981.5) == 0, "progress, a job of unknown length looks like a part of something")
        _ = draw(.part(0.5)); let drawn = line.drawings
        _ = draw(.part(0.5)); check(line.drawings == drawn, "progress, a line that hasn't moved is drawn again")
        _ = draw(.part(0.501)); check(line.drawings - drawn <= 2, "progress, more than the line's end is drawn again")
    }

    /// The real thing, with the effects paused, so that it never shows anything. Run after `adding`.
    static func jobs() {
        let args = P.defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        P.defaults.setVolatileDomain(args.merging(["livingLight": false]) { $1 }, forName: UserDefaults.argumentDomain)
        defer { P.defaults.setVolatileDomain(args, forName: UserDefaults.argumentDomain) }
        let k = Jobkeeper.shared
        check(!k.listens && k.listed.isEmpty, "progress, it listens before there is a job")
        k.heard(.at(0.4), "build")
        check(k.listens && k.listed.map(\.text) == ["build: 40%"] && !k.line.isShown && LivingLight.shared.isIdle, "progress, a job while paused")
        // A tight loop: every word counts, and nearly none of them costs anything.
        let looks = k.looks, start = ProcessInfo.processInfo.systemUptime
        for i in 0..<20_000 { k.heard(.at(Double(i % 100) / 100), "build") }
        let took = ProcessInfo.processInfo.systemUptime - start
        check(took < 1 && Double(k.looks - looks) <= took + 1, "progress, 20000 updates take \(took) s and \(k.looks - looks) looks")
        check(k.listed.map(\.text) == ["build: 99%"], "progress, the last word of many is lost")
        // The menu, in the language of this run.
        func menu() -> NSMenu { let m = NSMenu(); App().progressMenu(in: m); return m }
        check(menu().items.count == 1 && menu().items[0].title.hasSuffix("build: 99%") && menu().items[0].submenu?.items.count == 1, "progress, one job in the menu")
        k.heard(.fail, "site"); k.heard(.busy, "film")
        let inner = menu().items.first?.submenu?.items ?? []
        check(inner.count == 5 && inner.first?.representedObject as? String == "site" && inner.allSatisfy { $0.isSeparatorItem || ($0.action == #selector(App.hideJob) && $0.target is App || $0.target == nil) }, "progress, three jobs in the menu: \(inner.map(\.title))")
        App().hideJob(inner[0]); check(k.listed.map(\.name) == ["build", "film"], "progress, the menu hides another one")
        k.heard(.stop, "film"); k.hide("build"); check(menu().items.isEmpty, "progress, the menu keeps what was hidden")
        check(k.listed.isEmpty, "progress, it can't be hidden")
        k.heard(.stop, "build"); RunLoop.main.run(until: Date().addingTimeInterval(1.3))
        check(!k.listens, "progress, it goes on listening with nothing to show")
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
    /// The line at a few moments, over a dark and a light desktop and a white page.
    static func jobLines(to dir: String) {
        let size = CGSize(width: 1512, height: 982)
        for (ground, grey) in [("dark", 0.11), ("light", 0.80), ("white", 1.0)] {
            for (name, what) in [("5", .part(0.05)), ("40", .part(0.4)), ("whole", .part(1)), ("busy", .busy), ("broken", .broken)] as [(String, Jobs.Line)] {
                let root = CALayer()
                ProgressLine().draw(in: root, size, what, tone: Jobkeeper.tone(what), gain: 1, scale: 2)
                let image = Tests.Screenful(root, size, on: CGColor(gray: grey, alpha: 1)).image
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/job-\(ground)-\(name).png"))
            }
        }
    }

    static func jobCost(_ seconds: Double) -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for devices")      // as the app does
        unseen = true
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        let keeper = Jobkeeper.shared
        func say(_ name: String, every: Double? = nil) {
            let u = usage(), n = keeper.line.drawings, l = keeper.looks, end = Date().addingTimeInterval(seconds)
            var said = 0
            if let every { while Date() < end { keeper.heard(.at(Double(said % 1000) / 1000), "build"); said += 1; wait(every) } } else { wait(seconds) }
            let now = usage()
            print(name.padding(toLength: 30, withPad: " ", startingAt: 0), String(format: "%.1f ms CPU in %.0f s = %.3f%%, %d updates, %d looks, %d pictures, %.1f MB", (now.cpu - u.cpu) * 1000, seconds, (now.cpu - u.cpu) / seconds * 100, said, keeper.looks - l, keeper.line.drawings - n, now.memory), keeper.line.isShown ? "(line up)" : "(no line)")
        }
        LivingLight.shared.prepare(); wait(3)
        say("nothing")
        keeper.heard(.at(0.4), "build"); wait(2)
        say("a job that says nothing")
        say("an update every 2 seconds", every: 2)
        say("an update every 10 ms", every: 0.01)
        keeper.heard(.stop, "build"); wait(1.5)
        say("after it")
        // How each end goes, in the app's own order: a whole line, the effect, and for a failure the broken line after it.
        for news in [Jobs.News.done, .fail] {
            keeper.heard(.at(0.9), "build"); wait(1.2); keeper.heard(news, "build")
            var seen: [String] = []
            for _ in 0..<80 { wait(0.05); let now = (keeper.line.isShown ? "line" : "") + (LivingLight.shared.isIdle ? "" : " effect"); if seen.last != now { seen.append(now) } }
            print("\(news):", seen.map { $0.isEmpty ? "nothing" : $0.trimmingCharacters(in: .whitespaces) }.joined(separator: ", "), "| played:", LivingLight.last?.id ?? "nothing", "| left:", keeper.listed.map(\.text))
            wait(2)
        }
        ProcessInfo.processInfo.endActivity(awake); exit(0)
    }
}
#endif
