#if TOOLS
import AppKit

extension Tests {
    nonisolated private static let abc = "com.apple.keylayout.ABC", greek = "com.apple.keylayout.Greek", french = "com.apple.keylayout.French"

    static func languages() {
        func r(_ id: String, secure: Bool = false, hand: Bool = false, awake: Double = .infinity) -> LanguageRules.Reading { .init(id: id, latin: id != greek, secure: secure, byHand: hand, awake: awake) }
        func live(from first: String = greek, _ all: [LanguageRules.Reading]) -> [String] {
            var rules = LanguageRules(r(first))
            return all.compactMap { rules.isNews($0) ? String($0.id.split(separator: ".").last!) : nil }
        }
        check(live([r(greek), r(greek, hand: true)]).isEmpty, "what is on when Glow starts is news")
        check(live([r(abc, hand: true), r(abc, hand: true), r(abc), r(greek, hand: true), r(greek)]) == ["ABC", "Greek"], "macOS says it more than once: \(live([r(abc), r(abc)]))")
        check(live([r(abc), r(greek), r(french)]) == ["ABC", "Greek", "French"], "a change by itself, from app to app")

        // A password field takes Greek away and gives it back. Nobody did that.
        check(live([r(abc, secure: true), r(greek)]).isEmpty && live([r(abc, secure: true), r(greek, secure: true)]).isEmpty, "a password field")
        check(live([r(abc, secure: true), r(greek), r(abc), r(greek)]) == ["ABC", "Greek"], "after a password field")
        check(live([r(abc, secure: true), r(greek), r(abc, secure: true), r(greek)]).isEmpty, "two password fields")
        check(live([r(abc, secure: true, hand: true), r(greek)]) == ["ABC", "Greek"], "switching by hand for a password in the Terminal")
        check(live([r(abc, secure: true), r(french, secure: true, hand: true), r(greek)]) == ["French", "Greek"], "switching by hand inside a password field")
        check(live([r(abc, secure: true), r(greek, hand: true)]) == ["Greek"], "switching back by hand after a password field")
        check(live([r(abc, secure: true), r(french), r(greek)]) == ["French", "Greek"], "from a password field to an app with another language")
        check(live(from: abc, [r(greek, secure: true), r(abc)]) == ["Greek", "ABC"], "only Latin letters can be a password field's doing")
        check(live(from: abc, [r(french, secure: true), r(abc, secure: true)]) == ["French", "ABC"], "a password field has no reason to change Latin for Latin")

        // The lock screen, and what comes right after it.
        check(live([r(abc, secure: true, hand: true, awake: 0), r(greek, awake: 0.3)]).isEmpty && live([r(abc, awake: 0), r(greek, hand: true, awake: 0.5), r(abc, awake: 3.9)]).isEmpty, "locking and unlocking")
        check(live([r(abc, awake: 0), r(greek, hand: true, awake: 2)]) == ["Greek"] && live([r(abc, awake: 4)]) == ["ABC"], "after unlocking")
        check(live([r(abc, secure: true), r(french, awake: 0), r(greek)]) == ["Greek"], "a password field from before the lock")

        // However fast it goes back and forth, each light waits for the last word and keeps apart from the one before.
        check(LanguageRules.pause(sinceLast: .infinity) == 0.12 && LanguageRules.pause(sinceLast: 1) == 0.12 && abs(LanguageRules.pause(sinceLast: 0.1) - 0.3) < 0.001 && LanguageRules.pause(sinceLast: 0) == 0.4, "how long it waits")

        check(When(.language).problem == nil && When(.language, greek).problem == nil && When(.language, String(repeating: "x", count: 201)).problem != nil && !When(.language).hasEnd, "what a rule for a language takes")
        check(When(.language, greek, label: "Greek").text.contains("Greek") && When(.language, greek).text.contains(greek) && !When(.language).text.hasSuffix(" "), "what a rule for a language is called")
        let all = KeyboardLanguage.all()
        check(!all.isEmpty && all.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty && !$0.id.contains("CharacterPalette") } && Set(all.map(\.id)).count == all.count, "the languages turned on: \(all)")
    }

    /// Which rule a language wakes. Needs the rules to itself, so it is called from where the others are tried.
    static func languageRules() {
        let rules = Rules.shared
        for (id, value, on) in [("any", "", true), ("el", greek, true), ("fr", french, false)] { try! rules.set(Rule(id: id, name: "", on: on, when: When(.language, value))) }
        func ids(_ v: String) -> [String] { rules.matching(.language, v).map(\.id) }
        check(ids(greek) == ["el", "any"] && ids(abc) == ["any"] && ids(french) == ["any"], "rules for a language: \(ids(greek)), \(ids(abc)), \(ids(french))")
        let el = rules.rule("el")!, now = Date()
        rules.note("el", at: now)
        check(!rules.rests(el, at: now + 0.5), "a language rests after its light, and the one before it stays on the screen")
        check(KeyboardLanguage.isStill(el), "a rule is held back when nobody listens")
        for id in ["any", "el", "fr"] { rules.remove(id) }
    }

    /// On a made-up screen, called by `lights`.
    static func languageLights() {
        let light = LivingLight.shared, one = Rule(id: "one", name: "", when: When(.language, abc)), two = Rule(id: "two", name: "", when: When(.language, greek)), app = Rule(id: "app", name: "", when: When(.app, "a.b"))
        light.finish()
        check(light.play(one, side: 2) && light.play(two, side: 2) && LivingLight.last?.id == "rule:two" && light.play(one, side: 2), "a language doesn't take the place of the one before")
        check(!light.play(app, side: 2) && LivingLight.last?.id == "rule:one", "another rule takes the place of a language")
        light.endLanguage()
        check(light.isIdle, "a language that is over stays on the screen")
        check(light.play(app, side: 2) && !light.play(one, side: 2), "a language takes the place of something else")
        light.endLanguage()
        check(!light.isIdle, "a language without a light ends something else")
        light.finish()
        check(light.play(one, side: 2), "a language after something else"); light.finish()
        check(light.show("test", .pair) && !light.play(two, side: 2), "what was left of a language counts for the next effect"); light.finish()
    }
}
#endif
