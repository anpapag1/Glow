#if TOOLS
// The actions in Shortcuts: what can be known without Shortcuts itself.
import AppIntents

extension Tests {
    static func actions() {
        choices(); errors(); metadata()
    }

    private static func choices() {
        let rules = [Rule(id: "a", name: "Built", when: When(.signal, "build-done")), Rule(id: "b", name: "", when: When(.signal, "claude-done")), Rule(id: "c", name: "", on: false, when: When(.signal, "off")),
                     Rule(id: "d", name: "Again", when: When(.signal, "build-done")), Rule(id: "e", name: "", when: When(.camera))]
        func names(_ text: String = "") -> [String] { Actions.signals(rules, matching: text).map(\.id) }
        check(names() == ["build-done", "claude-done"], "signals offered: \(names())")
        check(names("build") == ["build-done", "build"] && names(" Build-Done\n") == ["build-done"] && names("new") == ["new"], "a signal that is typed")
        for bad in ["a b", "x;rm", "é", String(repeating: "a", count: 41)] { check(names(bad).isEmpty && Actions.signal(bad, rules) == nil, "the signal “\(bad)” is offered") }
        check(Actions.signal("build-done", rules)?.note == "Built" && Actions.signal("new", rules) != nil, "a signal kept in a shortcut")

        let all = Actions.effects().flatMap(\.choices)
        check(Set(all.map(\.id)).count == all.count && all.allSatisfy { !$0.name.isEmpty && Effect.any($0.id) != nil }, "an effect is offered that can't be played")
        check(all.count == Effect.connections.count + Effect.battery.count + 2 + Effect.rounds.count + Effect.wakes.count + Rules.shared.all.count, "effects that aren't offered")
        check(Actions.effects(matching: "ETHER").flatMap(\.choices).map(\.id) == [Effect.key(.network)] && Actions.effects(matching: "no such thing").isEmpty, "looking for an effect")

        let now = Date(timeIntervalSince1970: 1_000_000)
        check(PauseLength.hour.end(after: now) == now + 3600 && PauseLength.morning.end(after: now) == Pause.morning(after: now) && PauseLength.resumed.end(after: now) == nil, "how long a pause is")
    }

    private static func errors() {
        /// Runs it as macOS would, and gives what it says when it fails.
        func failure(_ run: @escaping @MainActor () async throws -> Void) -> String? {
            var said: String?, done = false
            Task { @MainActor in
                do { try await run() } catch { said = (error as? Problem).map { String(localized: $0.localizedStringResource) } ?? "\(error)" }
                done = true
            }
            let end = Date() + 10
            while !done, Date() < end { RunLoop.main.run(until: Date() + 0.01) }
            return done ? said : "nothing in ten seconds"
        }
        var greeted = 0
        Actions.launched = true
        Actions.unlessCalled(after: 0) { greeted += 1 }
        RunLoop.main.run(until: Date() + 0.1)
        check(greeted == 1, "nobody is welcomed")

        // Only in this process, and nothing may play: every one of these has to fail.
        let before = P.defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defer { P.defaults.setVolatileDomain(before, forName: UserDefaults.argumentDomain) }
        P.defaults.setVolatileDomain(before.merging(["livingLight": false]) { $1 }, forName: UserDefaults.argumentDomain)
        let paused = Problem("Το Glow είναι σε παύση.", "Glow is paused.").text, name = "nobody-waits-for-this"
        let play = PlayEffect(); play.effect = Actions.choice(Effect.connections[0])
        check(failure { _ = try await play.perform() } == paused, "playing while paused")
        let send = SendSignal(); send.signal = Actions.signal(name, [])!
        check(failure { _ = try await send.perform() }?.contains(name) == true, "a signal nobody waits for")
        let rule = [Rule(id: "a", name: "", when: When(.signal, name))]
        check(failure { try Actions.check(name, rule, on: false) } == paused && failure { try Actions.check(name, rule, on: true) } == nil, "a signal while paused")
        check(failure { guard try await EffectChoices().entities(for: ["pairLight", "gone"]).map(\.id) == ["pairLight"] else { throw Problem("", "no") } } == nil, "an effect that is gone is still found")

        Actions.unlessCalled(after: 0) { greeted += 1 }
        RunLoop.main.run(until: Date() + 0.1)
        check(greeted == 1, "the welcome opens in the middle of an automation")
    }

    /// What Shortcuts will read.
    private static func metadata() {
        guard let u = Bundle.main.url(forResource: "extract", withExtension: "actionsdata", subdirectory: "Checked/Metadata.appintents") else { print("Built without Xcode, so there are no actions to check."); return }
        guard let d = try? Data(contentsOf: u), let all = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let actions = all["actions"] as? [String: [String: Any]] else { check(false, "the actions can't be read"); return }
        check(actions.keys.sorted() == ["PauseGlow", "PlayEffect", "ResumeGlow", "SendSignal"], "the actions are \(actions.keys.sorted())")
        for (name, a) in actions {
            check((a["mangledTypeName"] as? String).flatMap { _typeByName($0) } is any AppIntent.Type, "\(name) isn't in the app")
            check(a["openAppWhenRun"] as? Bool == false && a["isDiscoverable"] as? Bool == true, "\(name) comes to the front, or can't be found")
        }
        var said: Set<String> = []
        func read(_ v: Any) {
            if let o = v as? [String: Any] { for (k, x) in o { if let s = x as? String, k == "key" || k == "formatString" { said.insert(s) } else { read(x) } } }
            else if let l = v as? [Any] { l.forEach(read) }
        }
        read(all)
        let greek = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "el").flatMap { NSDictionary(contentsOfFile: $0) as? [String: String] } ?? [:]
        check(said == Set(greek.keys), "without their Greek, or no longer used: \(said.symmetricDifference(greek.keys).sorted())")
        func holes(_ s: String) -> [String] { s.matches(of: #/\$\{\w+\}/#).map { String($0.output) } }
        check(greek.allSatisfy { holes($0) == holes($1) && !$1.isEmpty }, "the Greek leaves something out")
    }
}
#endif
