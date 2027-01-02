#if TOOLS
// The states of a trigger, and the tabs they are shown in.
import Foundation

extension Tests {
    static func tabs() {
        for k in ["tabs", "looks", "rules"] { P.defaults.removeObject(forKey: k) }
        Looks.shared.reload(); Rules.shared.reload()
        let looks = Looks.shared, board = Board.shared, usb = Effect.key(.storage), own = LightScore.Reaction.usb(kind: .storage, out: false), bye = LightScore.Reaction.usb(kind: .storage, out: true)
        for tr in Trigger.connections + Trigger.battery {
            check(Set(tr.halves.map(\.key)).count == tr.halves.count, "\(tr.id): two states share a look")
            for s in tr.halves {
                looks[s.key].speed = 1.3
                check(looks.look(s.event, out: s.out, side: s.side).speed == 1.3, "\(tr.id) \(s.id): the engine doesn't find the look of this state")
                for o in tr.halves where o.id != s.id && o.id != s.leaving?.id { check(looks.look(o.event, out: o.out, side: o.side).speed == 1, "\(tr.id): what \(s.id) was given reaches \(o.id)") }
                if let bye = s.leaving { check(looks.look(bye.event, out: true, side: bye.side).speed == 1.3, "\(tr.id): the way out of \(s.id) doesn't follow its way in") }
                looks[s.key] = Look()
                check(Trigger.owner(s.event) == tr.id, "\(s.event) belongs to \(Trigger.owner(s.event))")
            }
        }
        looks[usb].effect = "pairLight"
        check(Shown.of(usb, own, side: 0).reaction == .pair && Shown.of(usb, bye, out: true, side: 1).reaction == .pair, "a state that follows the others plays something else")
        let stick = Trigger.find(usb)!, left = stick.states[0], out = stick.states[0].leaving!
        stick.setOwn(left, true)
        check(Shown.of(usb, own, side: 0).reaction == .pair, "a state doesn't begin with what it played")
        looks[left.key].effect = Look.own
        check(Shown.of(usb, own, side: 0).reaction == own && Shown.of(usb, own, side: 1).reaction == .pair && Shown.of(usb, own, side: 2).reaction == .pair, "one side with an effect of its own")
        stick.setSilent(out, true)
        check(stick.isSilent(out) && !stick.isSilent(left), "a state with no light")
        stick.setSilent(out, false)
        stick.setSilent(left, true); stick.setSilent(left, false)
        check(looks[left.key].effect == Look.own && !looks.isChanged(left.key + "#kept"), "a state that is turned off and on again loses its look")
        P.defaults.set(false, forKey: "outLight")
        check(stick.isSilent(out), "a state shows as on while nothing plays on the way out")
        stick.setSilent(out, false)
        check(P.outLight && !stick.isSilent(out) && Trigger.connections.allSatisfy { tr in tr.halves.allSatisfy { !$0.out || $0.key == out.key || tr.isSilent($0) } }, "turning on one way out turns on the others")
        P.defaults.removeObject(forKey: "outLight")
        for tr in Trigger.connections + Trigger.battery { looks.clear(tr.id); for s in tr.halves { looks[s.key] = Look(); looks[s.key + "#kept"] = Look() } }
        check(!stick.isChanged, "putting all the states back")

        // The library shows every state an effect is drawn for.
        check(Form.all(of: Effect.card(Trigger.power)!).map(\.number) == [0, 0, 1, 1, 2, 2] && Form.all(of: Effect.card(Trigger.power)!)[4].side == 2 && Form.all(of: Effect.card(usb)!).count == 6 && Form.all(of: Effect.card("pairLight")!).count == 1, "the states of Glow's own effects in the library")
        check(Form.all(of: Effect.card(BatteryNews.full.key)!).map { "\($0.reaction) \($0.side)" } == [(true, 0), (false, 0), (false, 1), (false, 2)].map { "\(LightScore.Reaction.charged(magSafe: $0.0)) \(Float($0.1))" }, "the lap's forms in the library")

        // An effect needs a state for every side.
        check(stick.needs == 3 && Trigger.find(Trigger.power)!.needs == 2 && Trigger.find(Trigger.full)!.needs == 2 && Trigger.find("pairLight")!.needs == 1 && Trigger.find(Trigger.level)!.needs == 1, "how many states a trigger needs")
        check(Effect.cards.filter { Form.count($0) >= 3 }.map(\.id).sorted() == [BatteryNews.full.key, usb, Effect.key(.audio), Effect.key(.device), Effect.key(.network), Trigger.power].sorted(), "the effects that have enough states for a cable")

        // Tabs.
        let rule = Rule(id: "tabbed", name: "Mine", when: When(.app, "a.b"))
        try? Rules.shared.set(rule)
        check(board.tab(of: rule.key)?.id == Tab.custom, "a new rule isn't in Custom")
        let work = board.add("Work")!
        board.place(rule.key, in: work.id); board.place(usb, in: work.id)
        check(board.tabs.filter { $0.cards.contains(usb) }.map(\.id) == [work.id] && board.tab(work.id)?.cards == [rule.key, usb], "a card in two tabs")
        board.takeOut(rule.key)
        check(board.tab(of: rule.key) == nil && Rules.shared.rule("tabbed")?.on == false, "a card that was taken out still plays")
        board.reload()
        check(board.tab(of: rule.key) == nil, "a card that was taken out comes back")
        board.place(rule.key, in: Tab.custom)
        check(Rules.shared.rule("tabbed")?.on == true, "a card that is put in a tab stays off")
        board.remove(work.id)
        check(board.tab(of: usb)?.id == Tab.custom, "the cards of a tab that was removed are lost")
        board.place(usb, in: "connections"); board.remove(Tab.custom)
        check(board.tab(Tab.custom) != nil, "Custom can be removed")

        // A signal has no side, so the state of its effect is picked.
        let signal = Trigger(Rule(id: "sig", name: "S", when: When(.signal, "s"))), s = signal.halves[0]
        check(signal.takesForm && signal.forms(s).isEmpty && !stick.takesForm && !Trigger.find(Trigger.power)!.takesForm && !Trigger.find(Trigger.full)!.takesForm, "what the states of an effect can be picked for")
        looks[signal.id].effect = usb
        let forms = signal.forms(s)
        check(forms.map(\.id) == ["left", "left-out", "right", "right-out", "both", "both-out"] && forms[signal.form(s, in: forms)].id == "both" && signal.scene(s).from == 2, "the states of a picked effect")
        signal.setForm(s, forms[2])
        check(signal.scene(s).from == 1 && signal.scene(s).reaction == own && signal.form(s, in: forms) == 2, "a picked state doesn't play")
        signal.setForm(s, forms[1])
        check(signal.scene(s).from == 0 && signal.scene(s).reaction == bye, "a picked way out doesn't play")
        check((try? JSONDecoder().decode(Look.self, from: JSONEncoder().encode(looks[signal.id]))) == looks[signal.id], "a picked state isn't saved")
        looks[signal.id].effect = BatteryNews.full.key; looks[signal.id].form = "usb-right"
        check(signal.scene(s).reaction == .charged(magSafe: false) && signal.scene(s).from == 1, "a picked lap")
        looks[signal.id].form = "gone"
        check(signal.scene(s).from == 2, "a state that is gone")
        looks[signal.id].effect = "pairLight"
        check(signal.forms(s).isEmpty, "an effect with one state offers more")
        looks[signal.id] = Look()

        // A rule with two states.
        var both = rule; both.both = true
        try? Rules.shared.set(both)
        check(Rules.shared.matching(.app, "a.b").count == 1 && Rules.shared.matching(.app, "a.b", ends: true).count == 1 && Trigger(both).halves.map(\.id) == ["in", "in-out"], "a rule for the start and the end")
        let two = Trigger(both)
        looks[both.key].effect = usb
        two.setForm(two.halves[1], two.forms(two.halves[1])[1])
        check(two.forms(two.halves[0]).map(\.id) == ["left", "right", "both"] && looks[both.key].form == "right" && two.scene(two.halves[0]).reaction == own && two.scene(two.halves[1]).reaction == bye && two.scene(two.halves[1]).from == 1, "the way out of a picked state")
        looks[both.key + "#out"].effect = "pairLight"
        Rules.shared.remove("tabbed")
        check(board.tab(of: rule.key) == nil && !looks.isChanged(both.key + "#out"), "a rule that was removed leaves something behind")

        // The ready-made ones, which the pages for rules and for AI both offer.
        let idea = Idea.all[0], added = idea.add()
        check(added != nil && idea.rule?.key == added && board.tab(of: added ?? "")?.id == Tab.custom, "a ready-made rule isn't in Custom, or is offered again")
        if let r = idea.rule { Rules.shared.remove(r.id) }

        // Charging through a hub: no port says so, and what is plugged in has to tell.
        let l = ChargePort.usbC(side: 0), r = ChargePort.usbC(side: 1)
        check(ChargePort.only([r]) == r && ChargePort.only([l, l]) == l, "a hub's side isn't found")
        check(ChargePort.only([l, r]) == nil && ChargePort.only([]) == nil && ChargePort.only([.usbC(side: 2)]) == nil, "a side is guessed")
        check(ChargePort.only([r, .magSafe]) == .magSafe, "MagSafe beside a disk")

        // The charger's card keeps to the cable that is in, and the one for a full battery to what filled it.
        let power = Trigger.find(Trigger.power)!, full = Trigger.find(Trigger.full)!
        check(power.states.map(\.id) == ["left", "right"] && full.states.map(\.id) == ["magsafe", "usb"] && full.halves.count == 2, "the states of charging and of full")
        func now(_ tr: Trigger) -> String? { tr.now.map { tr.halves[$0].id } }
        for (c, a, b) in [(Charger.Now(full: false, port: .magSafe), "left", nil), (.init(full: false, port: r), "right", nil), (.init(full: false, port: nil), nil, nil), (.init(full: true, port: r), "right", "usb"), (.init(full: true, port: .magSafe), "left", "magsafe"), (.init(full: true, port: nil), nil, nil)] as [(Charger.Now, String?, String?)] {
            Charger.shared.set(c); check(now(power) == a && now(full) == b, "charging by \(c): the cards show \(now(power) ?? "nothing") and \(now(full) ?? "nothing")")
        }
        Charger.shared.set(.init(full: true, port: r))
        check(full.scene(full.states[1]).reaction == .charged(magSafe: false) && full.scene(full.states[1]).from == 1, "the lap by USB-C on the right")
        check(full.scene(full.states[0]).reaction == .charged(magSafe: true) && full.scene(full.states[0]).from == 0, "the lap by MagSafe")
        looks[power.id].effect = BatteryNews.full.key
        check(power.scene(power.states[1]).reaction == .charged(magSafe: false) && full.scene(full.states[0]).look == Look(), "the lap picked for the cable is shown as MagSafe, or reaches the full battery")
        looks[power.id] = Look(); looks[power.id + "#both"].speed = 1.5
        check(looks.look(power.id, side: 2).speed == 1, "a state that is no longer there still plays")
        looks.clear(power.id)
        looks[full.id].effect = usb
        check(Shown.of(full.id + "#magsafe", .charged(magSafe: true), side: 0).reaction == own && Effect.any(full.id + "#usb")?.id == full.id, "full by MagSafe doesn't follow what was picked for both")
        looks.clear(full.id)
        Charger.shared.set(nil); check(power.now == nil && full.now == nil && Trigger.find(usb)!.now == nil, "on battery the card still shows a cable")

        // Ways to wake up.
        for (kept, wanted) in [("rotate", Effect.wakes.map(\.id)), ("neon", ["neon"]), ("silk,neon", ["silk", "neon"]), ("plugin:gone.away", ["silk"])] {
            P.defaults.set(kept, forKey: "wakeStyle"); check(Wakes.chosen.map(\.id) == wanted, "waking up with \(kept): \(Wakes.chosen.map(\.id))")
        }
        P.defaults.set("neon", forKey: "wakeStyle"); Wakes.toggle("neon"); check(P.wakeStyle == "neon", "the last way to wake up can be turned off")
        for k in ["tabs", "looks", "rules", "wakeStyle"] { P.defaults.removeObject(forKey: k) }
        Looks.shared.reload(); Rules.shared.reload()
        steps()
    }

    /// Rules that are written as text.
    private static func steps() {
        let names = Names(app: { ["Xcode": ("com.apple.dt.Xcode", "Xcode"), "Zoom": ("us.zoom.xos", "Zoom")][$0] }, device: { $0 == "Disk" ? ("1234:5678", "Disk") : nil })
        func read(_ s: String) -> (name: String, steps: Steps?, mistakes: [Mistake]) { Steps.read(s, names: names) }
        func one(_ state: String, _ more: String = "") -> String { "{\n\"name\": \"A\",\(more)\n\"states\": {\n\"a\": \(state)\n}\n}" }

        let build = Steps.read(Steps.example, names: Names(app: { ("x.\($0)", $0) }, device: { _ in nil }))
        check(build.name == "Build" && build.steps?.states.map(\.id) == ["running", "done", "failed"] && build.steps?.states.map(\.again) == [false, false, true] && build.steps?.signals == ["build-start", "build-ok", "build-failed"] && build.steps?.cleared == ["build-failed"], "the example: \(build.mistakes.map(\.says))")
        check(Steps.read(Steps.example, names: .here(nil)).mistakes.isEmpty, "the example can't be used on this Mac: \(Steps.read(Steps.example, names: .here(nil)).mistakes.map(\.says))")

        let many = read(one("{ \"when\": [ { \"camera\": true, \"for_minutes\": 30 }, { \"app\": \"Zoom\", \"ends\": true }, { \"every\": 50 }, { \"device\": \"Disk\" }, { \"shortcut\": \"Alt+K\" } ], \"out\": true }", "\"only_if\": { \"time\": \"22:00-7:00\", \"days\": [\"fri-mon\", \"wed\"], \"power\": \"battery\", \"not_in_front\": [\"Xcode\"] },"))
        let w = many.steps?.states[0].when ?? []
        check(w.map(\.kind) == [.camera, .app, .every, .device, .shortcut] && w.map(\.value) == ["", "us.zoom.xos", "50", "1234:5678", "option+k"] && w.first?.lasts == 30 && w[1].ends && w[1].label == "Zoom", "several triggers: \(many.mistakes.map(\.says))")
        check(many.steps?.only == Steps.Only(from: "22:00", to: "7:00", days: [1, 2, 4, 6, 7], charger: false, notFront: [.init(id: "com.apple.dt.Xcode", name: "Xcode")]), "the conditions")

        // Everything that is wrong, each on its own line.
        for (s, line, word) in [
            ("{\n\"name\": \"A\"\n\"states\": {}\n}", 2, "comma"), ("{\n\"name\": \"A\",\n}", 2, "after the last"), ("{\n\"name\": “A”\n}", 2, "straight"), ("{\n\"name\": \"A", 2, "close"),
            ("{\n\"name\": \"A\"", 2, "halfway"), ("{ \"name\": A }", 1, "needs quotes"), ("", 1, "halfway"), ("{} x", 1, "after the end"), ("{\n\"name\": \"A\",\n\"name\": \"B\" }", 3, "twice"), (String(repeating: "[", count: 5000), 1, ""),
            ("[]", 1, "takes {"), ("{\n\"states\": {} }", 1, "name"), ("{\n\"name\": \"A\",\n\"states\": {} }", 3, "1 to 8"), ("{\n\"name\": \"A\" }", 1, "states"),
            (one("{ \"when\": { \"sinal\": \"x\" } }"), 4, "sinal"), (one("{ }"), 4, "when"), (one("{ \"when\": {\n\"signal\": \"a; rm -rf\" } }"), 5, "lowercase"), (one("{ \"when\": { \"signal\": \"x\", \"time\": \"18:00\" } }"), 4, "One thing"),
            (one("{ \"when\": { \"app\": \"Nothing\" } }"), 4, "Nothing"), (one("{ \"when\": { \"camera\": false } }"), 4, "true"), (one("{ \"when\": { \"time\": \"late\" } }"), 4, "18:00"), (one("{ \"when\": { \"every\": 1 } }"), 4, "5"),
            (one("{ \"when\": { \"signal\": \"x\", \"ends\": true } }"), 4, "no end"), (one("{ \"when\": { \"signal\": \"x\", \"for_minutes\": 5 } }"), 4, "lasts"), (one("{ \"when\": { \"camera\": true },\n\"repeat\": true }"), 5, "signal"),
            (one("{ \"when\": { \"signal\": \"x\" },\n\"out\": true }"), 5, "no end"), (one("{ \"when\": { \"signal\": \"x\" },\n\"run\": \"rm\" }"), 5, "run"), (one("{ \"when\": { \"signal\": \"x\" } }", "\n\"only_if\": { \"time\": \"9\" },"), 3, "09:00"),
            (one("{ \"when\": { \"signal\": \"x\" } }", "\n\"only_if\": { \"days\": \"someday\" },"), 3, "mon-fri"), (one("{ \"when\": { \"signal\": \"x\" } }", "\n\"only_if\": { \"power\": \"sun\" },"), 3, "battery"),
        ] { let m = read(s); check(m.steps == nil && m.mistakes.first?.line == line && (word.isEmpty || t("el", "en") == "el" || m.mistakes[0].text.contains(word)), "\(s.prefix(90)) gives \(m.mistakes.map(\.says))") }
        check(read(one("{ \"when\": { \"sinal\": \"x\" },\n\"run\": 1 }")).mistakes.map(\.line) == [4, 5], "only one of two mistakes is shown")
        check(read(one("{ \"when\": { \"plays\": \"Nothing\" } }")).steps == nil && read(one("{ \"when\": { \"awake\": \"com.apple.finder\", \"ends\": true },\n\"repeat\": true }")).mistakes.first?.line == 5, "what an app does, as text, with a mistake")
        if let s = read(one("{ \"when\": { \"plays\": \"com.apple.finder\" }, \"out\": true, \"repeat\": true }")).steps {
            let parts = Rule(id: "r", name: "", steps: s).parts
            check(parts.count == 1 && parts[0].untilAnswered && parts[0].both && parts[0].when.value == "com.apple.finder" && s.cleared.isEmpty && s.apps.count == 1, "an app's sound as text")
        } else { check(false, "an app's sound isn't read as text") }
        for bad in ["a#b", "x-out", "kept", "", "a\\nb"] { check(read("{ \"name\": \"A\", \"states\": { \"\(bad)\": { \"when\": { \"signal\": \"x\" } } } }").steps == nil, "a state called \(bad)") }

        // When it may play.
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Athens")!
        func at(_ day: Int, _ hour: Int, charger: Bool? = nil, front: String? = nil) -> Steps.Only.Moment { .init(date: cal.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour))!, calendar: cal, charger: charger, front: front) }
        let work = Steps.Only(from: "09:00", to: "18:00", days: [2, 3, 4, 5, 6]), night = Steps.Only(from: "22:00", to: "07:00")      // 1 June 2026 is a Monday
        check(work.against(at(1, 9)) == nil && work.against(at(1, 18)) != nil && work.against(at(6, 12)) != nil && night.against(at(1, 23)) == nil && night.against(at(1, 3)) == nil && night.against(at(1, 12)) != nil, "hours and days")
        check(Steps.Only(charger: false).against(at(1, 9, charger: true)) != nil && Steps.Only(charger: false).against(at(1, 9, charger: false)) == nil && Steps.Only(charger: false).against(at(1, 9)) == nil, "battery or charger")
        let x = Steps.App(id: "x", name: "X")
        check(Steps.Only(front: [x]).against(at(1, 9, front: "y")) != nil && Steps.Only(front: [x]).against(at(1, 9, front: "x")) == nil && Steps.Only(notFront: [x]).against(at(1, 9, front: "x")) != nil && Steps.Only(notFront: [x]).against(at(1, 9)) == nil, "the app in front")

        // In the engine.
        let rules = Rules.shared, looks = Looks.shared, usb = Effect.key(.storage)
        let text = "{ \"name\": \"B\", \"states\": { \"run\": { \"when\": { \"signal\": \"go\" }, \"out\": { \"signal\": \"ok\" } }, \"done\": { \"when\": [ { \"signal\": \"ok\" }, { \"camera\": true, \"for_minutes\": 1 } ], \"out\": true }, \"never\": { \"when\": { \"signal\": \"no\" }, \"only_if\": { \"in_front\": \"com.example.nobody\" } } } }"
        guard var r = try? rules.set(text: text) else { check(false, "a rule as text isn't saved: \(Steps.read(text, names: .here(nil)).mistakes.map(\.says))"); return }
        let saved = rules.rule(r.id)
        rules.reload()
        check(saved == r && rules.rule(r.id) == r && (try? JSONDecoder().decode(Rule.self, from: JSONEncoder().encode(r))) == r, "a rule as text doesn't survive being saved")
        check(rules.matching(.signal, "go").map(\.key) == [r.key + "#run"] && rules.matching(.signal, "ok").map(\.key) == [r.key + "#done", r.key + "#run"] && rules.matching(.signal, "ok").map(\.leaves) == [false, true], "which state a signal brings")
        check(rules.matching(.signal, "no").isEmpty && rules.matching(.camera).isEmpty, "a state plays when it may not, or before its time")
        let tr = Trigger.find(r.key)!
        check(tr.states.map(\.id) == ["run", "done", "never"] && tr.halves.count == 5 && tr.needs == 3 && Board.shared.tab(of: r.key)?.id == Tab.custom, "the card of a rule as text")

        // Each state plays the effect's state with its number, unless it has one of its own.
        looks[r.key].effect = usb
        check(tr.states.map { tr.scene($0).from } == [0, 1, 2] && tr.scene(tr.states[1].leaving!).reaction == .usb(kind: .storage, out: true) && tr.scene(tr.states[1].leaving!).from == 1, "the numbers of the rule and of the effect")
        tr.setOwn(tr.states[1], true); looks[tr.states[1].key].effect = "pairLight"
        check(tr.scene(tr.states[1]).reaction == .pair && tr.scene(tr.states[0]).reaction == .usb(kind: .storage, out: false), "a state of a rule with an effect of its own")
        check(Effect.any(tr.states[1].key)?.title == "B · done", "what the menu calls a state")

        // A state that is renamed keeps its light, and one that goes takes it along.
        r = try! rules.set(text: text.replacingOccurrences(of: "\"done\"", with: "\"ready\""), id: r.id)
        check(looks[r.key + "#ready"].effect == "pairLight" && !looks.isChanged(r.key + "#done") && looks[r.key].effect == usb, "a state with a new name loses its light")
        var off = r; off.on = false; try? rules.set(off)
        check(rules.matching(.signal, "go").isEmpty && (try? rules.set(text: text, id: r.id))?.on == false, "a rule that is off plays, or comes on when its text changes")
        off = rules.rule(r.id)!; off.on = true; try? rules.set(off)

        // Something that has to last.
        Rules.minute = 0.05
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        rules.happened(.camera); rules.happened(.camera, ends: true); wait(0.2)
        check(rules.lasted.isEmpty, "a camera that went off too soon")
        rules.happened(.camera); wait(0.2)
        check(rules.lasted.count == 1, "a camera that stayed on")
        rules.happened(.camera, ends: true)
        check(rules.lasted.isEmpty, "a camera that went off in the end")
        Rules.minute = 60
        rules.remove(r.id)
        check(looks.changedIDs.allSatisfy { !$0.hasPrefix(r.key) }, "a rule as text leaves something behind")
        for k in ["tabs", "looks", "rules"] { P.defaults.removeObject(forKey: k) }
        Looks.shared.reload(); rules.reload()
    }
}
#endif
