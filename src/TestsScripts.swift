#if TOOLS
// Scripts: what may be saved, what it takes for one to run, and that all of it ends when it should. These run real processes.
import AppKit

extension Tests {
    static func scripts() {
        let keys = ["scripts", "scriptsAllowed", "scriptStatus", "rules", "livingLight"]
        let before = keys.map { P.defaults.object(forKey: $0) }
        keys.forEach { P.defaults.removeObject(forKey: $0) }
        P.defaults.set(true, forKey: "livingLight")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("glow-test-scripts-\(getpid())")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let s = Scripts.shared, said = s.said, delay = s.delay
        s.reload(); Rules.shared.reload()
        defer {
            s.stopAll(); s.said = said; s.delay = delay
            for (k, v) in zip(keys, before) { if let v { P.defaults.set(v, forKey: k) } else { P.defaults.removeObject(forKey: k) } }
            s.reload(); Rules.shared.reload()
            try? FileManager.default.removeItem(at: folder)
        }
        texts()

        var heard: [String] = []
        s.said = { heard.append("\($0) \($1 ? "on" : "off")") }
        s.delay = 0.1
        s.live = true

        func file(_ name: String) -> String { folder.appendingPathComponent(name).path }
        func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: file(name)) }
        func content(_ name: String) -> String { (try? String(contentsOfFile: file(name), encoding: .utf8)) ?? "" }
        func wait(_ seconds: Double = 5, _ done: () -> Bool = { false }) {
            let end = Date().addingTimeInterval(seconds)
            while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        }
        func alive(_ pid: String) -> Bool { Int32(pid.trimmingCharacters(in: .whitespacesAndNewlines)).map { Darwin.kill($0, 0) == 0 } ?? true }
        /// Saves it with a rule that waits for it.
        func add(_ id: String, _ code: String) -> Script {
            let made = (try? Script.make(id: id, name: id, about: "a test", code: code)) ?? Script(id: id, name: id, about: "", code: code)
            try? s.save(made, replace: true)
            try? Rules.shared.set(Rule(id: "r-" + id, name: "", when: When(.script, id)))
            s.sync()
            return made
        }
        func drop(_ id: String) { Rules.shared.remove("r-" + id); s.remove(id); s.sync() }

        // Nothing runs before it is allowed, and allowing is for the text that was shown.
        var one = add("one", "#!/bin/zsh\ntouch '\(file("ran"))'\necho on\nsleep 0.3\necho something else\necho off\nsleep 30\n")
        wait(0.5)
        check(!exists("ran") && !s.isAllowed("one") && s.waiting.map(\.id) == ["one"], "a script ran before it was allowed")
        s.allow("one", hash: "not the one"); wait(0.3)
        check(!exists("ran") && !s.isAllowed("one"), "allowed for another text")
        s.allow("one", hash: one.hash); wait { heard.count >= 2 }
        check(exists("ran") && heard == ["one on", "one off"], "what a script says doesn't arrive: \(heard)")
        wait(1) { s.status["one"]?.notes == ["something else"] }
        check(s.status["one"]?.notes == ["something else"] && s.status["one"]?.said == false && s.status["one"]?.state == .running, "the rest of what it writes: \(String(describing: s.status["one"]))")
        check(Scripts.reported["one"]?.state == .running, "its state isn't written down for an AI")

        // A changed text stops it, and it asks again.
        one.code += "# more\n"
        try? s.save(one, replace: true)
        check(!s.isAllowed("one") && s.changed("one") && s.on("one") == nil && s.status["one"] == nil, "a changed script stays allowed")
        heard = []; wait(0.4)
        check(heard.isEmpty, "a changed script still runs")
        drop("one")
        check(s.all.isEmpty && s.allowed.isEmpty, "what is left of a deleted script")

        // Everything it started ends with it, when it is no longer allowed and when the effects are paused.
        let two = add("two", "#!/bin/zsh\nsleep 30 &\necho $! > '\(file("child"))'\necho $$ > '\(file("self"))'\nwait\n")
        s.allow("two", hash: two.hash); wait { !content("self").isEmpty }
        check(alive(content("child")) && alive(content("self")), "it isn't running")
        s.forbid("two"); wait(2) { !alive(content("child")) && !alive(content("self")) }
        check(!alive(content("child")) && !alive(content("self")), "something is left running after it was forbidden")
        try? FileManager.default.removeItem(atPath: file("self"))
        s.allow("two", hash: two.hash); wait { !content("self").isEmpty }
        P.defaults.set(false, forKey: "livingLight"); s.sync(); wait(2) { !alive(content("self")) }
        check(!alive(content("self")) && s.on("two") == nil, "it runs while the effects are paused")
        try? FileManager.default.removeItem(atPath: file("self"))
        P.defaults.set(true, forKey: "livingLight"); s.sync(); wait { !content("self").isEmpty }
        check(alive(content("self")), "it doesn't come back after a pause")
        // A rule that is off needs nothing.
        var off = Rules.shared.rule("r-two")!; off.on = false
        try? Rules.shared.set(off); s.sync(); wait(2) { !alive(content("self")) }
        check(!alive(content("self")), "it runs for a rule that is off")
        drop("two")

        // Should Glow vanish, the watcher ends the whole group: it is enough that the pipe closes.
        try? FileManager.default.removeItem(atPath: file("self"))
        var lost: ScriptProcess? = ScriptProcess(["/bin/zsh", "-c", "echo $$ > '\(file("self"))'; sleep 30"], environment: ["PATH": "/usr/bin:/bin"], folder: folder.path, line: { _, _ in }, exit: { _ in })
        wait { !content("self").isEmpty }
        check(lost != nil && alive(content("self")), "the process doesn't start")
        autoreleasepool { lost = nil }
        wait(3) { !alive(content("self")) }
        check(!alive(content("self")), "it outlives Glow")

        // Asked to end and not doing so, it still ends with Glow.
        try? FileManager.default.removeItem(atPath: file("self"))
        var deaf: ScriptProcess? = ScriptProcess(["/bin/zsh", "-c", "trap '' TERM; echo $$ > '\(file("self"))'; sleep 30"], environment: ["PATH": "/usr/bin:/bin"], folder: folder.path, line: { _, _ in }, exit: { _ in })
        wait { !content("self").isEmpty }
        if let p = deaf?.pid { Darwin.kill(-p, SIGTERM) }
        wait(0.3)
        check(alive(content("self")), "it should still be there")
        autoreleasepool { deaf = nil }
        wait(3) { !alive(content("self")) }
        check(!alive(content("self")), "asked to end just before Glow went, it stays")

        // What left its group ends too.
        try? FileManager.default.removeItem(atPath: file("self")); try? FileManager.default.removeItem(atPath: file("child"))
        let apart = add("apart", "#!/bin/bash\ntrap '' TERM\nset -m\nsleep 30 &\necho $! > '\(file("child"))'\necho $$ > '\(file("self"))'\nwait\n")
        s.allow("apart", hash: apart.hash); wait { !content("self").isEmpty }
        check(alive(content("child")), "it isn't running")
        s.forbid("apart"); wait(3) { !alive(content("child")) && !alive(content("self")) }
        check(!alive(content("child")) && !alive(content("self")), "something that left the group is left running")
        drop("apart")

        // One that keeps ending is left alone after the third time.
        let three = add("three", "#!/bin/zsh\necho start >> '\(file("starts"))'\necho broken >&2\nexit 3\n")
        s.allow("three", hash: three.hash); wait { s.status["three"]?.state == .failed }
        wait(0.5)
        check(s.status["three"]?.state == .failed && content("starts") == "start\nstart\nstart\n" && s.status["three"]?.error?.contains("3") == true && s.status["three"]?.notes.last == "broken",
              "one that keeps falling: \(content("starts")) \(String(describing: s.status["three"]))")
        s.sync(); wait(0.4)
        check(content("starts").count == 18, "it starts again by itself after giving up")
        s.again("three"); wait { content("starts").count > 18 }
        check(content("starts").count > 18, "trying again does nothing")
        drop("three")

        // One that writes without end is stopped.
        let four = add("four", "#!/bin/zsh\nwhile true; do echo noise; done\n")
        s.allow("four", hash: four.hash); wait { s.status["four"]?.state == .failed }
        check(s.status["four"]?.state == .failed, "a flood goes on")
        drop("four")

        let wall = add("wall", "#!/bin/zsh\ncat /dev/zero\n")
        s.allow("wall", hash: wall.hash); wait { s.status["wall"]?.state == .failed }
        check(s.status["wall"]?.state == .failed, "a flood without ends of line goes on")
        drop("wall")

        // A new name asks again, like new text.
        var named = add("named", "echo on\n")
        s.allow("named", hash: named.hash)
        named.about = "something else"; try? s.save(named, replace: true)
        check(!s.isAllowed("named") && s.changed("named"), "a new description stays allowed")
        drop("named")

        // What one costs: its own time and its commands'.
        let busy = add("busy", "#!/bin/zsh\nwhile true; do :; done\n"), idle = add("idle", "#!/bin/zsh\nsleep 30\n")
        s.allow("busy", hash: busy.hash); s.allow("idle", hash: idle.hash)
        wait(1.5); s.sample()
        check((s.status["busy"]?.cpu ?? 0) > 30 && (s.status["idle"]?.cpu ?? 100) < 5, "processor time: \(String(describing: s.status["busy"]?.cpu)), \(String(describing: s.status["idle"]?.cpu))")
        s.stopAll()
        check(!s.live && !FileManager.default.fileExists(atPath: Scripts.folder.path), "quitting leaves its copies")
    }

    private static func texts() {
        func make(_ id: String = "a", _ name: String = "A", _ about: String = "a", _ code: String = "echo on\n") -> Script? { try? Script.make(id: id, name: name, about: about, code: code) }
        check(make() != nil && make("drive-2", "Δίσκος", "Όταν μπει ο δίσκος", "#!/usr/bin/env zsh\n# ελληνικά\n\techo on\r\n") != nil, "a plain script is refused")
        check(["", "A", "a b", "a\n", "../x", String(repeating: "a", count: 41)].allSatisfy { make($0) == nil }, "a bad id is taken")
        check(make("a", "") == nil && make("a", "two\nlines") == nil && make("a", "A", "") == nil, "a bad name is taken")
        check(["", "echo \u{202E}no", "echo a\rrm b", "echo \u{0}", "echo\u{200B}", "#!zsh\n", String(repeating: "x", count: Script.longest + 1), String(repeating: "\n", count: Script.lines)].allSatisfy { make("a", "A", "a", $0) == nil }, "text that doesn't read as it runs is taken")
        // Blank to the eye and no space to a shell, turned round, or piled up.
        check(["echo on \u{FE0F}# ; x", "a\u{034F}#", "a\u{3164}#", "a\u{00A0}#", "a\u{3000}#", "a\u{2800}#", "a\u{E0100}", "cp \u{05D0} b", " \u{0301}#", "a\u{0301}\u{0301}\u{0301}"].allSatisfy { make("a", "A", "a", $0) == nil }, "text that reads otherwise than it runs is taken")
        check(make("a", "A", "a", "echo 'Καλημέρα «κόσμε» — e\u{0301}'\n") != nil, "Greek text is refused")
        check(make("a", "a" + String(repeating: "\u{1100}", count: 3000)) == nil, "a name without end is taken")
        check(Script.interpreter("#!/usr/bin/env zsh\nx") == ["/usr/bin/env", "zsh"] && Script.interpreter("#!/bin/bash -e\n") == ["/bin/bash", "-e"] && Script.interpreter("echo") == ["/bin/zsh"], "the first line")

        // A rule for one.
        let w = When(.script, "drive", label: "Drive")
        var r = Rule(id: "r", name: "", when: w); r.untilAnswered = true
        check(w.problem == nil && w.repeats && w.hasEnd && When(.script).problem != nil && (try? JSONDecoder().decode(Rule.self, from: JSONEncoder().encode(r))) == r, "a rule that waits for a script")
        let names = Names(app: { _ in nil }, device: { _ in nil }, script: { $0 == "drive" ? ("drive", "Drive") : nil })
        let written = Steps.read("{ \"name\": \"A\", \"states\": { \"a\": { \"when\": { \"script\": \"drive\" }, \"out\": true, \"repeat\": true } } }", names: names)
        let parts = written.steps.map { Rule(id: "r", name: "", steps: $0).parts } ?? []
        check(parts.count == 1 && parts[0].when.kind == .script && parts[0].when.value == "drive" && parts[0].untilAnswered && parts[0].both, "a script in a rule written as text: \(written.mistakes)")
        check(Steps.read("{ \"name\": \"A\", \"states\": { \"a\": { \"when\": { \"script\": \"nobody\" } } } }", names: names).steps == nil, "a script that isn't there is taken")
    }
}
#endif
