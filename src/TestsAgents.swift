#if TOOLS
// Signals that wait for an answer, and a colour for each project.
import AppKit

extension Tests {
    static func agents() {
        waits(); projects(); hooks(); sounds()

        let old = try? JSONDecoder().decode(Rule.self, from: Data(#"{"id":"r1","name":"Claude","on":false,"when":{"kind":"signal","value":"claude-done","ends":false}}"#.utf8))
        check(old == Rule(id: "r1", name: "Claude", on: false, when: When(.signal, "claude-done")) && old?.untilAnswered == false && old?.byProject == false, "a rule from 0.1.0")
        var new = Rule(id: "r2", name: "", when: When(.signal, "claude-waiting")); new.untilAnswered = true; new.byProject = true
        check((try? JSONDecoder().decode(Rule.self, from: JSONEncoder().encode(new))) == new, "what a signal rule can do isn't saved")
    }

    private static func waits() {
        let t0 = Date(timeIntervalSince1970: 1000)
        func rule(_ id: String) -> Rule { var r = Rule(id: id, name: "", when: When(.signal, id)); r.untilAnswered = true; return r }
        let ask = rule("ask"), other = rule("other")
        /// Every moment something plays, looking each time it says to, until `end`.
        func run(_ w: inout Waits, until end: Double) -> [String] {
            var got: [String] = [], looks = 0
            while let n = w.next, n < t0 + end, looks < 500 {
                looks += 1
                if let one = w.due(at: n) { got.append("\(one.rule.id)\(one.hue.map { "/\($0)" } ?? "")@\(Int(n.timeIntervalSince(t0)))") }
            }
            return got
        }
        var w = Waits()
        check(w.next == nil && w.due(at: t0) == nil, "something waits before anyone asks")
        w.came(ask, nil, at: t0)
        check(run(&w, until: 100) == ["ask@0", "ask@30", "ask@60", "ask@90"], "every thirty seconds")
        let rest = run(&w, until: 5000)
        check(rest.first == "ask@120" && rest.last == "ask@570" && rest.count == 16 && w.next == nil, "it ends after ten minutes: \(rest)")

        w.came(ask, nil, at: t0); _ = w.due(at: t0)
        check(w.due(at: t0 + 29) == nil && w.due(at: t0 + 31) != nil, "too soon, and a little late")
        w.clear("other", nil); check(w.next != nil, "someone else's clear ends it")
        w.clear("ask", nil); check(w.next == nil && w.due(at: t0 + 70) == nil, "a clear doesn't end it")

        // Asked again while it waits: the ten minutes start over, but it doesn't play twice in a row.
        w = Waits(); w.came(ask, nil, at: t0); _ = w.due(at: t0)
        w.came(ask, nil, at: t0 + 2); check(w.next == t0 + 30 && w.all.count == 1, "the same question twice")
        w.came(ask, nil, at: t0 + 20); check(w.next == t0 + 20, "a new question waits for the old one's turn")
        check(run(&w, until: 5000).last == "ask@590", "ten minutes from the last question")

        // Two projects: each has its own turn, never close together, and its own answer.
        w = Waits(); w.came(ask, 10, at: t0); _ = w.due(at: t0); w.came(ask, 200, at: t0 + 1)
        check(run(&w, until: 65) == ["ask/200@10", "ask/10@30", "ask/200@40", "ask/10@60"], "two projects at once")
        w.clear("ask", 10); check(w.all.map(\.hue) == [200], "one project's answer ends the other's wait")
        w.came(ask, 10, at: t0 + 70); w.clear("ask", nil); check(w.all.isEmpty, "a clear without a project is for all of them")

        // Switched off, changed or deleted.
        func kept(_ change: (inout Rule) -> Void) -> Bool { var w = Waits(), r = ask; w.came(ask, nil, at: t0); change(&r); w.keep([other, r]); return !w.all.isEmpty }
        check(kept { _ in } && kept { $0.name = "New" }, "a rule that is still there stops waiting")
        check(!kept { $0.on = false } && !kept { $0.untilAnswered = false } && !kept { $0.when.value = "x" } && !kept { $0.id = "x" }, "a rule that is off, changed or gone still waits")
        w = Waits(); w.came(ask, nil, at: t0); w.came(other, 5, at: t0); w.stop()
        check(w.next == nil, "stopping leaves something waiting")

        // Sleep, and a clock that was set back.
        w = Waits(); w.came(ask, nil, at: t0); _ = w.due(at: t0)
        check(w.due(at: t0 + 3600) == nil && w.next == nil, "an old question after sleep")
        w.came(ask, nil, at: t0); _ = w.due(at: t0)
        check(w.due(at: t0 - 3600) == nil && w.next == nil, "a question from the future")
        w.came(ask, nil, at: t0 - 3600); check(w.next == t0 - 3600 && w.due(at: t0 - 3600) != nil, "a new question after the clock was set back")
    }

    /// What an app does: its sound, and keeping the Mac awake.
    private static func sounds() {
        func rule(_ id: String, _ w: When, again: Bool = true) -> Rule { var r = Rule(id: id, name: "", when: w); r.untilAnswered = again; return r }
        check(When(.plays).problem != nil && When(.awake).problem != nil && When(.plays, "a.b").problem == nil && When(.awake, "a.b", ends: true).problem == nil, "an app is needed")
        check(When(.plays, "a.b").hasEnd && When(.awake, "a.b").hasEnd, "sound and staying awake have an end")
        var long = When(.plays, "a.b"); long.lasts = 3
        check(When(.plays, "a.b").repeats && !When(.plays, "a.b", ends: true).repeats && !long.repeats && !When(.awake, "a.b").repeats && When(.signal, "x").repeats, "what can play until it's over")

        // A signal may be called like an app; clearing one leaves the other.
        let t0 = Date(timeIntervalSince1970: 1000)
        var w = Waits(); w.came(rule("s", When(.signal, "a.b")), nil, at: t0); w.came(rule("p", When(.plays, "a.b")), nil, at: t0)
        w.clear("a.b", nil); check(w.all.map(\.rule.id) == ["p"], "a command stops an app's sound")
        w.clear("a.b", nil, kind: .plays); check(w.all.isEmpty, "silence doesn't end it")

        func holds(_ type: String, _ level: Int = 255) -> Bool { Wakers.holds(["AssertType": type, "AssertLevel": level]) }
        check(holds("PreventUserIdleSystemSleep") && holds("PreventUserIdleDisplaySleep") && holds("NoIdleSleepAssertion") && !holds("PreventUserIdleSystemSleep", 0) && !holds("UserIsActive") && !holds("BackgroundTask"), "what keeps a Mac awake")
        if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first { check(Owner.app(finder.processIdentifier) == "com.apple.finder", "whose program it is") }
        check(Owner.app(1) == nil, "launchd belongs to an app")

        // On at once, off only after holding still. Asked again and again, it still gets there.
        var said: [String] = []
        let state = Settled(0, off: 0.4) { said.append($0 ? "on" : "off") }
        func tell(_ on: Bool, for s: Double) { let end = Date().addingTimeInterval(s); while Date() < end { state.now(on); RunLoop.main.run(until: Date().addingTimeInterval(0.05)) } }
        tell(false, for: 0.1); tell(true, for: 0.1); tell(false, for: 0.15); tell(true, for: 0.1)
        check(said == ["on"], "a short gap is an end: \(said)")
        tell(false, for: 0.7); check(said == ["on", "off"], "the end is missed: \(said)")
    }

    private static func projects() {
        check(Project.hue("/Users/me/Projects/Glow") == 328, "a project's colour is another one now: \(Project.hue("/Users/me/Projects/Glow") ?? -1)")
        check(Project.hue("/Users/me/Projects/Glow/") == Project.hue("/Users/me/Projects/Glow") && Project.hue("/Users/me/x/../Projects/Glow") == Project.hue("/Users/me/Projects/Glow"), "two ways to write one folder")
        check(Project.hue(".") == Project.hue(FileManager.default.currentDirectoryPath) && Project.hue("glow") == Project.hue(" glow\n"), "this folder, and a name")
        check(Project.hue("") == nil && Project.hue("  ") == nil, "no project has a colour")
        let many = Set((0..<200).compactMap { Project.hue("/Users/me/p\($0)") })
        check(many.count > 130 && many.allSatisfy { (0..<360).contains($0) }, "projects share too few colours: \(many.count)")

        // Every process can read what is sent, so nothing but the hue may be in it.
        let sent = Project.sent("/Users/me/secret")
        check(sent?.count == 1 && sent?["hue"] == Project.hue("/Users/me/secret") && Project.sent("") == nil && Project.sent(nil) == nil, "what goes out with a signal")
        check(Project.received(["hue": 200]) == 200 && Project.received(["hue": 360]) == nil && Project.received(["hue": -1]) == nil && Project.received(["hue": "red"]) == nil && Project.received(nil) == nil, "what comes in with a signal")
        func near(_ a: Tone, _ r: Double, _ g: Double, _ b: Double) -> Bool { abs(a.r - r) + abs(a.g - g) + abs(a.b - b) < 0.01 }
        check(near(Project.tones(0)[0], 1, 0.15, 0.15) && near(Project.tones(120)[0], 0.15, 1, 0.15) && near(Project.tones(240)[0], 0.15, 0.15, 1) && near(Project.tones(60)[0], 1, 1, 0.15), "red, green, blue and yellow")
    }

    private static func hooks() {
        /// What each event runs, if the hook is JSON as Claude Code takes it.
        func read(_ s: String) -> [String: [(matcher: String?, command: String, entry: [String: Any])]] {
            let all = (try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any])?["hooks"] as? [String: [[String: Any]]] ?? [:]
            return all.mapValues { $0.flatMap { g in (g["hooks"] as? [[String: Any]] ?? []).map { (g["matcher"] as? String, $0["command"] as? String ?? "", $0) } } }
        }
        let both = read(MCP.hook("claude-done")), commands = both.values.flatMap { $0 }
        check(both["Stop"]?.first?.command.contains("--signal claude-done --clear claude-waiting") == true, "what Stop sends")
        check(both["Notification"]?.first?.command.contains("--signal claude-waiting") == true && both["Notification"]?.first?.matcher?.contains("permission_prompt") == true && both["Notification"]?.first?.matcher?.contains("idle") == false, "what Notification sends")
        for e in ["UserPromptSubmit", "PostToolBatch", "Interrupt", "SessionEnd"] { check(both[e]?.first?.command.contains("--clear claude-waiting") == true, "\(e) doesn't clear it") }
        check(commands.count == 6 && commands.allSatisfy { $0.command.hasSuffix(#"--project "$CLAUDE_PROJECT_DIR" || true"#) && ($0.entry["async"] as? Bool == true || $0.entry["timeout"] as? Int == 5) }, "a hook that could fail or hold up the agent")
        check(MCP.hook("claude-waiting", waits: true) == MCP.hook("claude-done"), "the two rules copy different hooks")
        check(read(MCP.hook("ask", waits: true))["Notification"]?.first?.command.contains("--signal ask ") == true && read(MCP.hook("built"))["Stop"]?.first?.command.contains("--signal built ") == true, "signals with other names")
    }
}
#endif
