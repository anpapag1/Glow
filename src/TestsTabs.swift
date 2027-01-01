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
    }
}
#endif
