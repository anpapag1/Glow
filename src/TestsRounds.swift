#if TOOLS
// Focus rounds, lived through in minutes of a made-up clock.
import AppKit

extension Tests {
    /// A few hours at the Mac, in minutes.
    private struct Desk {
        var plan = Rounds.Plan(), here: [ClosedRange<Double>] = [0...1000]
        var shut: [ClosedRange<Double>] = [], film: [ClosedRange<Double>] = [], asleep: [ClosedRange<Double>] = []       // locked, in full screen, and nothing runs at all
        var changed: (at: Double, plan: Rounds.Plan)?

        /// Goes from one look to the next as Timekeeper does. Parts, the lights between them in brackets, and when, in whole minutes.
        func live(until end: Double) -> [String] {
            func minute(_ s: Double) -> String { "\(Int((s / 60 + 0.001).rounded(.down)))" }
            func during(_ r: [ClosedRange<Double>], _ m: Double) -> ClosedRange<Double>? { r.first { $0.contains(m) && m < $0.upperBound } }
            var r = Rounds(), now = 0.0, over = plan.length(.work), said = ["work 1 at 0"]
            for _ in 0..<20_000 {
                let m = now / 60
                guard m <= end else { return said }
                let sight: Countdown.Sight = during(shut, m) != nil ? .away : during(film, m) != nil ? .fullScreen : .clear
                let back = during(shut, m).map { $0.upperBound * 60 } ?? .infinity
                let plan = changed.map { $0.at <= m ? $0.plan : self.plan } ?? self.plan
                var next = Double.infinity
                if over > now {
                    if r.tells(left: over - now) {
                        if sight == .clear { r.told = true; said.append("(\(r.part))") } else { next = sight == .away ? back : now + 5 }
                    }
                    next = min(next, over)
                } else {
                    let idle = now - (here.filter { $0.lowerBound <= m }.map { min($0.upperBound, m) }.max() ?? -60) * 60
                    switch r.over(by: now - over, at: now, sight, idle: idle, plan) {
                    case .wait(let s): next = s.map { now + $0 } ?? back
                    case .call: said.append("(call) at \(minute(now))"); next = now + Rounds.glance
                    case .begin(let late):
                        over = now - late + plan.length(r.part); next = now
                        said.append("\(r.part) \(r.round) at \(minute(now - late))")
                    case .finish(let loudly): said.append("\(loudly ? "(end)" : "nothing") at \(minute(now))"); return said
                    }
                }
                now = next
                if let nap = during(asleep, now / 60) { now = nap.upperBound * 60 }
            }
            return said + ["for ever"]
        }
    }

    static func rounds() {
        func expect(_ what: String, _ desk: Desk, until end: Double, _ wanted: [String]) {
            let got = desk.live(until: end)
            check(got == wanted, "rounds, \(what): \(got), not \(wanted)")
        }
        let two = Rounds.Plan(count: 2)

        expect("as people expect", Desk(), until: 1000, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 30", "(work)", "rest 2 at 55", "(rest)", "work 3 at 60", "(work)", "rest 3 at 85", "(rest)",
                                                         "work 4 at 90", "(work)", "long 4 at 115", "(long)", "(end) at 130"])
        expect("going on", Desk(plan: .init(work: 50, rest: 10, long: 30, count: 1, goesOn: true)), until: 100, ["work 1 at 0", "long 1 at 50", "(long)", "work 1 at 80", "(work)"])

        // The break is over, and there is nobody to work.
        expect("away during the break", Desk(plan: two, here: [0...26, 42...1000]), until: 50, ["work 1 at 0", "rest 1 at 25", "(rest)", "(call) at 30", "work 2 at 42", "(work)"])
        expect("sitting there, waiting for the light", Desk(plan: two, here: [0...26, 30.3...1000]), until: 50, ["work 1 at 0", "rest 1 at 25", "(rest)", "(call) at 30", "work 2 at 30"])
        expect("locked during the break", Desk(plan: two, here: [0...26, 42...1000], shut: [27...42]), until: 50, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 42", "(work)"])
        expect("asleep during the break", Desk(plan: two, here: [0...26, 42...1000], asleep: [27...42]), until: 50, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 42", "(work)"])
        expect("lit by something else than a person", Desk(plan: two, here: [0...26, 50...1000], shut: [27...42]), until: 52, ["work 1 at 0", "rest 1 at 25", "(rest)", "(call) at 42", "work 2 at 50", "(work)"])
        expect("a film in the break", Desk(plan: two, film: [26...42]), until: 50, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 42", "(work)"])
        expect("home for the day", Desk(plan: two, here: [0...26, 600...1000], shut: [27...600]), until: 1000, ["work 1 at 0", "rest 1 at 25", "(rest)", "nothing at 600"])
        expect("an empty chair at a lit screen", Desk(plan: two, here: [0...26]), until: 1000, ["work 1 at 0", "rest 1 at 25", "(rest)", "(call) at 30", "nothing at 90"])

        // The work is over, and nobody can see it.
        expect("away when the break starts", Desk(plan: two, here: [0...20, 27...1000], shut: [21...27]), until: 35, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 30", "(work)"])
        expect("asleep when the break starts", Desk(plan: two, here: [0...20, 27...1000], asleep: [21...27]), until: 35, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 30", "(work)"])
        expect("back at the last moment of it", Desk(plan: two, here: [0...20, 29.7...1000], shut: [21...29.7]), until: 35, ["work 1 at 0", "rest 1 at 25", "work 2 at 30", "(work)"])
        expect("away for all of it", Desk(plan: two, here: [0...20, 50...1000], asleep: [21...50]), until: 52, ["work 1 at 0", "rest 1 at 25", "work 2 at 50", "(work)"])
        expect("full screen", Desk(plan: two, film: [10...37]), until: 50, ["work 1 at 0", "rest 1 at 37", "(rest)", "work 2 at 42", "(work)"])
        expect("full screen, then locked", Desk(plan: two, here: [0...33, 50...1000], shut: [33...50], film: [10...60]), until: 70, ["work 1 at 0", "rest 1 at 33", "work 2 at 60", "(work)"])
        expect("asleep in full screen", Desk(plan: two, here: [0...20, 28...1000], film: [10...100], asleep: [21...28]), until: 50, ["work 1 at 0", "rest 1 at 25"])
        expect("full screen for hours", Desk(plan: two, film: [10...500]), until: 1000, ["work 1 at 0", "nothing at 85"])

        // The end of the last break, which waits for nobody but is no news after ten minutes.
        let one = Rounds.Plan(count: 1)
        expect("an empty chair at the end", Desk(plan: one, here: [0...26]), until: 1000, ["work 1 at 0", "long 1 at 25", "(long)", "(end) at 40"])
        expect("locked at the end", Desk(plan: one, here: [0...26, 45...1000], shut: [27...45]), until: 1000, ["work 1 at 0", "long 1 at 25", "(long)", "(end) at 45"])
        expect("locked long after the end", Desk(plan: one, here: [0...26, 55...1000], shut: [27...55]), until: 1000, ["work 1 at 0", "long 1 at 25", "(long)", "nothing at 55"])

        // Other lengths count from the next part, and fewer rounds end with this one.
        expect("other lengths half way", Desk(changed: (10, .init(work: 40, rest: 10))), until: 80, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 35", "(work)", "rest 2 at 75", "(rest)"])
        expect("fewer rounds half way", Desk(changed: (70, .init(count: 2))), until: 1000, ["work 1 at 0", "rest 1 at 25", "(rest)", "work 2 at 30", "(work)", "rest 2 at 55", "(rest)", "work 3 at 60", "(work)", "long 3 at 85", "(long)", "(end) at 100"])

        // Saved with the timer, and a timer from before has none.
        let c = Countdown(end: Date(timeIntervalSince1970: 1_000_000), length: 300, rounds: Rounds(part: .rest, round: 3, told: false))
        check((try? JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(c))) == c, "rounds, they don't survive being saved")
        check((try? JSONDecoder().decode(Countdown.self, from: Data(#"{"end":5,"length":300}"#.utf8)))?.length == 300, "rounds, an older timer can't be read")
        check((try? Countdown.Order("Rounds ")) == .rounds && (try? Countdown.Order("skip")) == .skip, "rounds, orders")

        // Two lights that can't be mistaken for each other, also with Reduce Motion, and two colours for the line.
        check(Effect.rest.into != Effect.work.into && Effect.rest.into.still != Effect.work.into.still, "rounds, a break and work look the same")
        for left in [1500.0, 1] {
            let a = Timekeeper.tone(left, 1500, .rest), b = Timekeeper.tone(left, 1500, .work)
            check(abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) > (left > 60 ? 0.5 : 0.17), "rounds, the line is the same in a break: \(a), \(b)")
        }
        for e in Effect.rounds { check(Effect.card(e.id) != nil && MCP.cards.contains { $0.id == e.id }, "rounds, no card for \(e.title)") }

        // A reminder to take a break says nothing in one, and counts from its end. So does one that doesn't care about time away.
        for rests in [true, false] {
            var count = BreakCount(at: 0)
            count.follow([.init(id: "b", step: 1800, rests: rests)], at: 0)
            count.played("b", at: 1400)
            var close = count                            // due at the same moment as the break, and a little before it
            check(close.check(at: 1800, breakNear: true) { .init(idle: 0) } == [] && count.check(at: 1400) { .init(idle: 0) } == [], "rounds, a reminder together with the break")
            close.resting(true, at: 1800.1); close.resting(false, at: 2100)
            check(close.nextDue == 3900, "rounds, a reminder that gave way to the break comes too soon after it")
            count.resting(true, at: 1500)
            check(count.nextDue == nil && count.nextLook == nil && count.offered(at: 1501) == nil && count.check(at: 1801) { .init(idle: 0) } == [], "rounds, a reminder in the break")
            count.resting(false, at: 1900)
            check(count.nextDue == 3700 && count.check(at: 1901) { .init(idle: 0) } == [], "rounds, a reminder right after the break")
        }
    }

    /// The timer with rounds in it, while the effects are paused. Run after `adding`, because it saves things.
    static func keepingRounds() {
        let args = P.defaults.volatileDomain(forName: UserDefaults.argumentDomain), k = Timekeeper.shared
        func set(_ more: [String: Any]) { P.defaults.setVolatileDomain(args.merging(["livingLight": false]) { $1 }.merging(more) { $1 }, forName: UserDefaults.argumentDomain) }
        set([:])
        defer { k.obey(.stop); P.defaults.setVolatileDomain(args, forName: UserDefaults.argumentDomain); P.timer = nil }
        func about(_ b: Double) -> Bool { k.left.map { abs($0 - b) < 2 } ?? false }
        func at(_ p: Rounds.Part, _ n: Int) -> Bool { k.rounds?.part == p && k.rounds?.round == n && P.timer?.rounds?.part == p && P.timer?.rounds?.round == n }
        func menu() -> [String] { let m = NSMenu(); App().timerMenu(in: m); return [m.items[0].title] + (m.items[0].submenu?.items.map(\.title) ?? []) }

        k.obey(.skip); check(k.rounds == nil && P.timer == nil, "rounds, skipping nothing")
        check(menu().count == 8 && menu().last?.contains("25/5") == true, "rounds, not in the menu: \(menu())")
        k.obey(.start(600)); k.obey(.rounds); check(at(.work, 1) && about(1500), "rounds, they don't take the place of a timer")
        check(menu().count == 5 && menu()[0].contains("1") && menu()[0].contains("4"), "rounds, the menu at work: \(menu())")
        k.obey(.add(300)); check(at(.work, 1) && about(1800), "rounds, five more minutes of work")
        check(!k.breakIsNear && Jobkeeper.lift == ProgressLine.lift, "rounds, a break is near, or the progress line is under the timer's")
        k.obey(.skip); check(at(.rest, 1) && about(300) && k.rounds?.told == false, "rounds, skipping to the break")
        check(menu().count == 5 && menu()[1].contains("2"), "rounds, the menu in a break: \(menu())")
        k.obey(.skip); check(at(.work, 2) && about(1500), "rounds, skipping the break")
        set(["roundCount": 2, "roundLong": 20, "roundWork": 9999])
        check(P.rounds.work == 180 && about(1500), "rounds, other lengths: \(P.rounds)")
        k.obey(.skip); check(at(.long, 2) && about(1200), "rounds, the long break")
        check(menu().count == 4, "rounds, the last break offers to skip to something: \(menu())")
        k.obey(.skip); check(k.rounds == nil && k.left == nil && P.timer == nil, "rounds, skipping the last break")
        set(["roundsGoOn": true])
        P.timer = Countdown(end: Date() + 100, length: 900, rounds: Rounds(part: .long, round: 4)); k.resume()
        check(at(.long, 4) && about(100), "rounds, they don't go on after Glow was closed")
        k.obey(.skip); check(at(.work, 1), "rounds, they don't start again")
        k.obey(.start(600)); check(k.rounds == nil && P.timer?.rounds == nil && about(600), "rounds, a timer doesn't take their place")

        // Glow was closed when a part ended. The effects are paused, so nobody can be told.
        set([:])
        P.timer = Countdown(end: Date() - 100, length: 1500, rounds: Rounds(part: .work, round: 3)); k.resume()
        check(at(.rest, 3) && about(200), "rounds, a break that began while Glow was closed")
        P.timer = Countdown(end: Date() - 400, length: 1500, rounds: Rounds(part: .work, round: 3)); k.resume()
        check(at(.rest, 3) && k.left == nil && !k.line.isShown, "rounds, work begins while nothing can be seen")
        check(menu().count == 4, "rounds, the menu after a break: \(menu())")
        k.obey(.skip); check(at(.work, 4) && about(1500), "rounds, starting the next round by hand")
        P.timer = Countdown(end: Date() - 4000, length: 300, rounds: Rounds(part: .rest, round: 3)); k.resume()
        check(k.rounds == nil && P.timer == nil, "rounds, yesterday's go on")

        // On a made-up Mac whose screen can be seen, without the line: each light once, and only when it should.
        set(["timerLine": false, "roundCount": 2])
        defer { k.pretend = nil }
        func see(_ sight: Countdown.Sight, idle: Double = 0) -> [String] {
            k.pretend = (sight, idle, [])
            NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            return k.pretend?.played ?? []
        }
        func over(_ p: Rounds.Part, _ n: Int) { k.pretend = (.away, 0, []); P.timer = Countdown(end: Date() - 1, length: 300, rounds: Rounds(part: p, round: n)); k.resume() }
        let rest = Effect.rest.id, work = Effect.work.id
        k.pretend = (.clear, 0, []); k.obey(.rounds)
        check(see(.clear) == [] && at(.work, 1), "rounds, the first one plays a light")
        over(.work, 1); check(at(.rest, 1) && see(.busy) == [] && see(.fullScreen) == [], "rounds, a light nobody can see")
        check(see(.clear) == [rest] && see(.clear) == [] && P.timer?.rounds?.told == true, "rounds, the light of a break, once")
        k.resume(); check(see(.clear) == [], "rounds, it plays again when Glow is opened again")
        over(.rest, 1); check(see(.clear, idle: 200) == [work] && see(.clear, idle: 200) == [] && at(.rest, 1), "rounds, calling someone who isn't there")
        check(see(.clear, idle: 1) == [] && at(.work, 2) && about(1500), "rounds, someone who came at once")
        over(.rest, 1); check(see(.clear) == [work] && at(.work, 2), "rounds, back to work")
        over(.long, 2); check(see(.fullScreen) == [] && see(.clear, idle: 200) == [Effect.timer.id] && k.rounds == nil && P.timer == nil, "rounds, the end of the last break")
        set(["timerLine": false, rest: false])
        over(.work, 1); check(see(.clear) == [] && at(.rest, 1) && k.rounds?.told == true, "rounds, a light that is turned off")
    }
}

extension Tools {
    /// The line in its two colours.
    static func rounds(to dir: String) {
        let size = CGSize(width: 1512, height: 982), path = EdgePath(width: 1512, height: 982, gap: 92.5)
        for e in Effect.rounds {
            for (ground, grey) in [("dark", 0.11), ("light", 0.80)] {
                let line = TimerLine(), root = CALayer()
                line.draw(in: root, path, part: 0.8, tone: Timekeeper.tone(1200, 1500, e), gain: 1, scale: 2)
                let image = Tests.Screenful(root, size, on: CGColor(gray: grey, alpha: 1)).image
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/line-\(ground)-\(e.id).png"))
            }
        }
    }
}
#endif
