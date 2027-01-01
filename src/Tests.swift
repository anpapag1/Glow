#if TOOLS
// What can be checked without a screen, a cable or an empty battery. Run by test.sh.
import AppKit
import Metal

@MainActor enum Tests {
    private static var failed = 0, passed = 0

    static func check(_ ok: Bool, _ what: @autoclosure () -> String) {
        if ok { passed += 1 } else { failed += 1; print("FAILED:", what()) }
    }

    static let everything: [LightScore.Reaction] = WakeStyle.allCases.map { .wake($0) }
        + [.plugIn, .unplug, .pair, .glow(warm: false), .glow(warm: true)]
        + [CableKind.device, .storage, .network, .audio].flatMap { [.usb(kind: $0, out: false), .usb(kind: $0, out: true)] }
        + BatteryNews.allCases.map { .battery($0) } + [.charged(magSafe: true), .charged(magSafe: false)]
        + [.screen(.leave), .screen(.arrive), .screen(.back)]

    /// All of it, or one part, so that test.sh can run the parts side by side.
    static func run(_ part: String?) -> Never {
        if part == "adding" { adding(); lights(); quietly(); print("\(passed) passed, \(failed) failed"); exit(failed == 0 ? 0 : 1) }
        let rules = part == nil || part == "rules"
        if rules { battery(); seams(); screens(); settings(); looks(); manifests(); rules_(); actions(); busy(); breaks(); emptyPreview(); notchless(); agents(); tabs(); updates() }
        if part == nil { lights() }
        plugins(refusals: rules)                              // also brings in Glow's own plugins, for drawing
        if part != "rules" { drawing(notched: part != "plain", plain: part != "notch") }
        if part == nil || part == "plain" { noIsland() }
        print("\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }

    // MARK: battery

    private static func battery() {
        // Through a hub no port says that it takes power: the side is known when whatever is connected is all on one.
        let l = ChargePort.usbC(side: 0), r = ChargePort.usbC(side: 1)
        check(ChargePort.only([r]) == r && ChargePort.only([l, l]) == l, "a hub's side isn't found")
        check(ChargePort.only([l, r]) == nil && ChargePort.only([]) == nil && ChargePort.only([.usbC(side: 2)]) == nil, "a side is guessed")
        check(ChargePort.only([r, .magSafe]) == .magSafe, "MagSafe beside a disk")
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
        let cards = Effect.cards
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

    // MARK: looks

    private static func looks() {
        var l = Look(); l.effect = "plugin:a.b"; l.colours = [Tone(1, 0, 0), Tone(0, 0, 1)]; l.strength = 1.3; l.controls = ["a.b": ["hue": [1, 0, 0]]]
        let data = try! JSONEncoder().encode(l)
        check((try? JSONDecoder().decode(Look.self, from: data)) == l, "a look doesn't survive being saved")
        let odd = try? JSONDecoder().decode(Look.self, from: Data(#"{"strength":99,"speed":0,"colours":[{"r":1,"g":1,"b":1},{"r":1,"g":1,"b":1},{"r":1,"g":1,"b":1}]}"#.utf8))
        check(odd?.strength == Look.strengths.upperBound && odd?.speed == Look.speeds.lowerBound && odd?.colours.count == 2, "a strange look isn't put right")
        check(Tone(hex: "#FF8000") == Tone(1, 128.0 / 255, 0) && Tone(hex: "#FF80") == nil && Tone(hex: "#GG8000") == nil, "reading colours")
        // Painting changes the colour and leaves the amount of light and the cover about as they were.
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return }
        var red = Look(); red.colours = [Tone(1, 0, 0), Tone(1, 0, 0)]
        for r in everything {
            let size = CGSize(width: 1512, height: 982), t = LightScore.duration(r) * 0.4
            let own = Picture(renderer, r, t, size, side: 0, notch: true), dyed = Picture(renderer, r, t, size, side: 0, notch: true, look: red)
            check(abs(own.light.total - dyed.light.total) < 1, "\(r): painting it changes how strong it is")
            check(abs(own.darkest - dyed.darkest) <= 3 || !r.isWake, "\(r): painting it changes the cover")
            let sum = dyed.sums
            check(sum.r >= sum.g && sum.r >= sum.b, "\(r): painted red it isn't red (\(sum))")
        }
    }

    // MARK: rules

    private static func rules_() {
        let good: [When] = [When(.signal, "build-done"), When(.device, "05ac:12a8"), When(.app, "com.apple.Music", ends: true), When(.camera), When(.time, "18:00"), When(.time, "7:05"), When(.every, "50"), When(.sound), When(.sound, "AirPods"), When(.internet, ends: true), When(.lowpower), When(.heat), When(.capslock)]
        for w in good { check(w.problem == nil, "rule \(w) is refused") }
        for w in [When(.signal, ""), When(.signal, "a b"), When(.signal, "x;rm"), When(.signal, "x\n"), When(.device), When(.app), When(.time, "25:00"), When(.time, "18"), When(.time, "-1:00"), When(.every, "1"), When(.every, "x")] { check(w.problem != nil, "rule \(w) is accepted") }
        for (typed, value) in [("alt+Space", "option+space"), ("⌘ + ⌥ + K", "option+command+k"), ("shift+ctrl+f5", "control+shift+f5"), ("f13", "f13")] {
            check(Shortcut(typed)?.value == value && When(.shortcut, value).problem == nil, "shortcut \(typed)")
        }
        for bad in ["command+c", "command+shift+z", "k", "shift+k", "option+", "space+option", "hyper+k", "alt+space", ""] { check(When(.shortcut, bad).problem != nil, "shortcut \(bad) is accepted") }
        check(Shortcut("option+space")!.carbon == (49, 2048) && Shortcut("option+space")!.text == "⌥Space", "what macOS calls ⌥Space")
        check(Set(Shortcut.keys.map(\.name)).count == Shortcut.keys.count && Set(Shortcut.keys.map(\.code)).count == Shortcut.keys.count, "two keys with one name")

        func window(_ pid: Int32, layer: Int, _ w: Double, _ h: Double, alpha: Double = 1) -> [String: Any] { ["kCGWindowOwnerPID": pid, "kCGWindowLayer": layer, "kCGWindowAlpha": alpha, "kCGWindowBounds": ["X": 0.0, "Y": 0.0, "Width": w, "Height": h]] }
        check(Sight.windows([window(1, layer: 9, 758, 64), window(2, layer: 0, 900, 600), window(3, layer: 25, 400, 60), window(4, layer: 101, 300, 400), window(5, layer: 9, 180, 40), window(6, layer: 9, 758, 64, alpha: 0)]) == [1: true, 2: false], "what counts as a window")
        let t0 = Date(timeIntervalSince1970: 1000), never = Date.distantPast
        var sight = Sight([2: false])
        func look(_ now: [pid_t: Bool], _ s: Double, _ desktop: Date = never) -> [String] { sight.look(now, at: t0 + s, desktop: desktop).map { "\($0.pid)\($0.gone ? "-" : "+")" } }
        check(look([2: false], 0) == [] && look([1: true, 2: false], 0.1) == ["1+"] && look([1: true, 2: false], 0.2) == [] && look([2: false], 0.3) == ["1-"], "a launcher that comes and goes")
        check(look([2: false, 3: false], 1) == [] && look([2: false, 3: false], 1.5) == ["3+"], "an ordinary window")
        check(look([4: false], 2) == [] && look([4: false], 2.5, t0 + 2.2) == [] && look([4: false], 4, t0 + 2.2) == [], "going to another desktop")
        check(look([:], 5) == [] && look([4: false], 5.2) == [] && look([4: false], 6) == [], "a window that blinks")
        var trust = Trust(true)
        trust.foundAlone(); trust.foundAlone(); trust.heard(first: false); trust.foundAlone(); trust.foundAlone()
        check(trust.told, "the window news is given up too soon")
        trust.heard(first: true); trust.foundAlone()
        check(!trust.told, "other people's windows hide that the news has stopped")
        let r = Rule(id: "a", name: "A", when: good[2])
        check((try? JSONDecoder().decode(Rule.self, from: JSONEncoder().encode(r))) == r, "a rule doesn't survive being saved")

        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Athens")!
        func at(_ d: Int, _ h: Int, _ m: Int, _ s: Int = 0, month: Int = 6) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m, second: s))! }
        let six = Rule(id: "six", name: "", when: When(.time, "18:00")), often = Rule(id: "often", name: "", when: When(.every, "50"))
        let noon = at(1, 12, 0)
        check((noon - 1).isWithin(2, of: noon) && !(noon - 3).isWithin(2, of: noon) && !(noon + 1).isWithin(2, of: noon), "a clock set back keeps something recent")
        check(Pause.morning(after: at(1, 23, 0), calendar: cal) == at(2, 7, 0) && Pause.morning(after: at(2, 3, 0), calendar: cal) == at(2, 7, 0), "until morning")
        check((try? JSONSerialization.jsonObject(with: Data(MCP.hook("a-b").utf8)) as? [String: Any])?["hooks"] is [String: Any], "the hook for Claude Code isn't JSON")
        func next(_ rules: [Rule], _ now: Date, since: Date) -> (Date, [String])? { Senses.next(rules, after: now, since: since, calendar: cal).map { ($0.at, $0.rules.map(\.id)) } }
        check(next([six], at(1, 12, 0), since: at(1, 9, 0)).map { $0 == (at(1, 18, 0), ["six"]) } == true, "six o'clock today")
        check(next([six], at(1, 18, 0), since: at(1, 9, 0))?.0 == at(2, 18, 0), "six o'clock doesn't come twice")
        check(next([often], at(1, 9, 0), since: at(1, 9, 0))?.0 == at(1, 9, 50) && next([often], at(1, 9, 50), since: at(1, 9, 0))?.0 == at(1, 10, 40), "every 50 minutes")
        check(next([six, often], at(1, 17, 20), since: at(1, 16, 20)).map { $0 == (at(1, 18, 0), ["six", "often"]) } == true, "two at once")
        var off = six; off.on = false
        check(next([off], at(1, 12, 0), since: at(1, 9, 0)) == nil, "a rule that is off still has a time")
        // The clocks go forward from 3 to 4 on this night, so 3:30 doesn't exist.
        check(next([Rule(id: "n", name: "", when: When(.time, "3:30"))], at(29, 1, 0, month: 3), since: at(29, 0, 0, month: 3))?.0 == at(29, 4, 0, month: 3), "a time that is skipped by the clocks")

        for (path, system) in [("/System/Library/CoreServices/MediaRemoteUIService.app/Contents/MacOS/MediaRemoteUIService", true), ("/usr/libexec/corespeechd", true), ("/usr/libexec/avconferenced", false),
                               ("/Applications/zoom.us.app/Contents/MacOS/zoom.us", false), ("/System/Applications/VoiceMemos.app/Contents/MacOS/VoiceMemos", false),
                               ("/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU", false)] {
            check(Microphone.isSystem(path: path) == system, "who is listening: \(path)")
        }
    }

    // MARK: plugins

    private static func manifests() {
        func reading(_ change: (inout [String: Any]) -> Void) -> String? {
            var m: [String: Any] = ["format": 1, "id": "a.b", "name": "A", "kind": "edge", "duration": 1.0]
            change(&m)
            do { _ = try Manifest.read(JSONSerialization.data(withJSONObject: m)); return nil } catch { return (error as? Problem)?.text ?? "?" }
        }
        check(reading { _ in } == nil, "a plain effect.json is refused: \(reading { _ in } ?? "")")
        let slider: [String: Any] = ["id": "x", "name": "X", "min": 0, "max": 1]
        check(reading { $0["controls"] = [slider, ["id": "c", "name": "C", "color": "#112233"]] } == nil, "good controls are refused")
        let bad: [(String, String, Any?)] = [
            ("newer format", "format", 2), ("no id", "id", nil), ("path in id", "id", "../x"), ("capital id", "id", "Abc"), ("no name", "name", ""), ("long", "duration", 9.0),
            ("strange kind", "kind", "boom"), ("deep", "depth", 900), ("no edges", "edges", [String]()), ("late poster", "poster", 3.0), ("colour", "color", "red"), ("long goodbye", "leaving", 8.0),
            ("twins", "controls", [slider, slider]), ("backwards", "controls", [["id": "x", "name": "X", "min": 1, "max": 0]]), ("code in a control", "controls", [["id": "x; }", "name": "X", "min": 0, "max": 1]]),
            ("metal word", "controls", [["id": "float", "name": "X", "min": 0, "max": 1]]), ("empty control", "controls", [["id": "x", "name": "X"]]),
        ]
        for (name, key, value) in bad { check(reading { $0[key] = value } != nil, "effect.json, \(name): accepted") }
        check((try? Manifest.read(Data("{".utf8))) == nil, "broken JSON is accepted")
    }

    private static func plugins(refusals: Bool) {
        func attempt(_ code: String, kind: String = "edge", solid: Bool = false, check looked: Bool = true) -> (Plugin?, String) {
            do {
                let m = try Manifest.read(Data(#"{"format":1,"id":"t.t","name":"T","kind":"\#(kind)","solid":\#(solid),"duration":1.5,\#(kind == "edge" ? "\"leaving\":1.0," : "")"controls":[{"id":"k","name":"K","min":0,"max":1,"value":0.5}]}"#.utf8))
                var p = try Plugin.make(m, code, mark: "", folder: URL(fileURLWithPath: "/"))
                if looked { p.level = try Inspector.check(p) }
                return (p, "")
            } catch { return (nil, (error as? Problem)?.text ?? "\(error)") }
        }
        func refuse(_ name: String, _ code: String, _ why: String, kind: String = "edge", solid: Bool = false) {
            let (p, text) = attempt(code, kind: kind, solid: solid)
            check(p == nil && text.contains(why), "plugin, \(name): \(p == nil ? "refused with “\(text)”, not “\(why)”" : "accepted")")
        }
        func body(_ s: String) -> String { "float4 effect(float2 p, Glow glow, Controls my) {\n\(s)\n}" }
        if refusals {
        let good = body("return float4(float3(0.3,0.5,1) * kit::line(glow.size.y - p.y, 14) * kit::fade(glow, 0.2, 0.5), 0);")
        let (p, why) = attempt("// a colour is #FF8800, or # anything [[else]]\n#define TWO 2.0\n" + good)
        check(p != nil, "a good plugin is refused: \(why)")
        refuse("mistake", body("float x = 1.0;\nreturn flaot4(0);"), "3")            // the line in the author's own file
        refuse("no effect()", "float4 other(float2 p) { return float4(0); }", "float4 effect(")
        for (n, c) in [("include", "#include </etc/passwd>"), ("split include", "#inc\\\nlude \"x\""), ("spaced split", "#inc\\ \nlude \"x\""), ("comment", "#/* a\n */include \"x\""), ("digraph", "%:include \"x\""),
                       ("trigraph", "??=include \"x\""), ("pragma", "#pragma once"), ("line", "#line 1 \"x\""), ("attribute", "constant int q [[function_constant(0)]];"), ("odd attribute", "constant int q <:<:function_constant(0):>:>;"), ("hidden attribute", "constant int q [/**/[function_constant(0)]];"), ("pasted", "#define J(a,b) a##b"), ("device", "float f(device float* q) { return *q; }"), ("has include", "#if __has_include(\"x\")\n#endif")] {
            refuse(n, c + "\n" + good, "#")
        }
        // The ways to make this check see a comment where the compiler sees code.
        for (n, c) in [("return", "// x\r#include \"/x\""), ("digits", "#define Z 1'0' /*'\n#include \"/x\"\n// */"), ("raw string", "#define Z R\"x(\" /* )x\"\n#include \"/x\"\n// */"),
                       ("open quote", "#if 0\n' /*\n#endif\n#include \"/x\"\n// */"), ("odd escape", "#define Z \"\\\u{2028}/* \"\n#include \"/x\"\n// */"), ("odd letter", "#define Z \u{e9}1'0/*'\n#include \"/x\"\n// */"), ("form feed", "#\\\u{c}\ninclude \"/x\"")] {
            refuse("include behind a \(n)", c + "\n" + good, "effect.metal: ")
        }
        // To Swift a return with an accent on it is one letter; to the compiler it's the end of the line.
        for mark in ["\u{301}", "\u{fe0f}", "\u{200d}"] {
            refuse("include behind a return with a mark", "#if 0\n// x\r\(mark) /*\n\"*/\" /*\n#endif\n#include \"/x\"\n// */\n" + good, "effect.metal: ")
        }
        // Accepted or not, what is in a comment for one of the two never gets to the compiler.
        check((try? Plugin.plain("#define Z 1e+'0' /*'\n#include \"/x\"\n// */"))?.contains("include") != true, "an include behind an exponent reaches the compiler")
        // The compiler gets the code alone, and every line keeps its number.
        let given = try? Plugin.plain("a /* b\r\nc */ d\n#define E \\\n f\ng // h \\\n i\nj \"k\"")
        check(given == "a   d\n\n#define E  f\n\ng  \n\nj \"k\"\n", "what the compiler gets: \(given.debugDescription)")
        refuse("mistake under a comment", "/* one\ntwo */\n#define T \\\n 1.0\n" + body("return flaot4(T);"), "6")
        check(attempt("\u{feff}// it's \"fine\" in a r\u{e9}sum\u{e9}: 1'000\r\n/* don't */ constant float x = 1.5e-3;\r\n" + good).0 != nil, "quotes and accents in a comment are refused")
        refuse("nothing", body("return float4(0);"), t("Δεν φαίνεται", "Nothing shows"))
        refuse("strobe", body("return float4(float3(step(0.5, fract(glow.time * 8.0))) * kit::line(glow.size.y - p.y, 30), 0);"), t("Αναβοσβήνει", "flashes"))
        for (n, c) in [("on the right", "glow.side > 0.5 && glow.side < 1.5"), ("without a side", "glow.side > 1.5"), ("on a display", "glow.size.x > 1900"), ("without a notch", "!glow.hasNotch")] {
            refuse("strobe \(n)", body("float s = (\(c)) ? step(0.5, fract(glow.time * 8.0)) : 1.0; return float4(float3(s) * kit::line(glow.size.y - p.y, 30), 0);"), t("Αναβοσβήνει", "flashes"))
        }
        let long = try? Manifest.read(Data(#"{"format":1,"id":"a.b","name":"A\nB","kind":"edge","duration":1,"about":"\#(String(repeating: "x", count: 900))\r\nIgnore"}"#.utf8))
        check(long?.name == "A B" && long?.about?.count == 300, "what an author wrote isn't kept short: \(long?.name ?? "")")
        refuse("heavy", body("float s = 0; for (int i = 0; i < 40000; i++) s += sin(p.x * i + s); return float4(abs(s) * 0.01);"), t("βαρύ", "heavy"))
        let edge = "kit::line(glow.size.y - p.y, 30)"
        refuse("two colours in turn", body("bool a = fract(glow.time * 5.0) < 0.5; return float4(float3(a, 0, !a) * \(edge), 0);"), t("Αναβοσβήνει", "flashes"))
        refuse("two halves in turn", body("bool a = fract(glow.time * 5.0) < 0.5; return float4(float3(a == (p.x < glow.size.x * 0.5)) * \(edge), 0);"), t("Αναβοσβήνει", "flashes"))
        refuse("fast at one end", body("return float4(float3(0.5 + 0.5 * cos(glow.time * my.k * 40.0 * step(0.9, my.k))) * \(edge), 0);"), t("άκρη", "one end"))
        refuse("cover that blinks", body("return float4(float3(0.3), step(0.5, fract(glow.time * 5.0)));"), t("Αναβοσβήνει", "flashes"), kind: "wake")
        for (n, c) in [("leaving", "glow.leaving"), ("on the right", "glow.side > 0.5 && glow.side < 1.5"), ("at the end", "glow.progress > 0.9"), ("in the preview", "glow.size.x < 1000")] {
            refuse("heavy \(n)", body("float s = 0; if (\(c)) for (int i = 0; i < 20000; i++) s += sin(p.x * i + s); return float4(float3(0.3) * \(edge) + abs(s) * 0.001, 0);"), t("βαρύ", "heavy"))
        }
        // Whatever it asks for, it's gone at the end, stays in its strip, and never hides the desktop unless it's for waking up.
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return check(false, "the shader does not compile") }
        let size = CGSize(width: 1512, height: 982)
        // Broken numbers count as nothing, for the cover too.
        if let p = attempt(body("return float4(sqrt(-1.0 - p.x));"), kind: "wake", check: false).0 {
            check(Picture(renderer, .custom(p, out: false), 0.7, size, side: 0, notch: true).darkest <= 10, "broken numbers hide the desktop")
        } else { check(false, "broken numbers don't compile") }
        for kind in ["edge", "wake"] {
            guard let p = attempt(body("return float4(9, 9, 9, 1);"), kind: kind, check: false).0 else { check(false, "greedy \(kind) doesn't compile"); continue }
            let r = LightScore.Reaction.custom(p, out: false), last = Picture(renderer, r, 1.496, size, side: 0, notch: true)
            check(last.brightest <= 10 && last.darkest <= 10, "greedy \(kind): still there at the end (\(last.brightest), \(last.darkest))")
            if kind == "edge" { check(Picture(renderer, r, 0.7, size, side: 0, notch: true).outside(p.strips(size)) <= 8, "greedy edge: leaves its strip") }
            else { check(Picture(renderer, r, 0, size, side: 0, notch: true).clearest >= 245, "greedy wake: the desktop shows before it starts") }
        }
        // One that says it is solid hides what is behind it, in its own colour; the same one without the word is only light.
        let brown = body("float on = step(glow.size.y - p.y, 50.0); return float4(float3(0.3, 0.15, 0.05) * on, on);")
        for solid in [true, false] {
            guard var p = attempt(brown, solid: solid, check: false).0 else { check(false, "a solid effect doesn't compile"); continue }
            var seen: [Picture] = []
            for level in [Float(0.5), 2] { p.level = level; seen.append(Picture(renderer, .custom(p, out: false), 0.7, size, side: 0, notch: true)) }
            check(solid ? seen.allSatisfy { $0.darkest >= 250 } : seen.allSatisfy { $0.darkest < 180 }, "solid \(solid): hides \(seen.map(\.darkest))")
            check((seen[0].brightest == seen[1].brightest) == solid, "solid \(solid): how strong the light is \(solid ? "changes" : "doesn't change") its colour")
            let last = Picture(renderer, .custom(p, out: false), 1.496, size, side: 0, notch: true)
            check(last.darkest <= 10, "solid \(solid): still there at the end")
        }
        if let p = attempt(body("return float4(0, 0, 0, 1);"), solid: true, check: false).0 {
            check(Picture(renderer, .custom(p, out: false), 0.7, size, side: 0, notch: true).outside(p.strips(size)) <= 8, "solid: leaves its strip")
        } else { check(false, "solid black doesn't compile") }
        check(attempt(brown, solid: true).0 != nil, "a solid effect is refused: \(attempt(brown, solid: true).1)")
        refuse("solid that blinks", body("float on = step(glow.size.y - p.y, 100.0); return float4(float3(0.3) * on, on * step(0.5, fract(glow.time * 5.0)));"), t("Αναβοσβήνει", "flashes"), solid: true)
        refuse("solid for waking up", body("return float4(0.3);"), "solid", kind: "wake", solid: true)
        check(Inspector.flashes([0, 1, 1, 1, 0], top: 1, rate: 60) <= 1 && Inspector.flashes((0..<60).map { $0 % 10 < 5 ? 1 : 0 }, top: 1, rate: 60) > 3, "counting flashes")

        }
        // Adding one with an id that is taken finds the one that has it, whatever its folder is called.
        if ProcessInfo.processInfo.environment["GLOW_EFFECTS"] != nil {
            check(Plugins.home(of: "glow.tide")?.lastPathComponent == "Tide.gloweffect" && Plugins.home(of: "nobody") == nil, "finding an effect by its id")
        }
        // The ones that come with Glow.
        let folders = (Bundle.main.urls(forResourcesWithExtension: Plugins.ending, subdirectory: "Effects") ?? []).sorted { $0.path < $1.path }
        check(folders.count >= 4, "the effects that come with Glow are missing")
        for f in folders {
            do {
                var p = try Plugin.load(f); p.level = try Inspector.check(p)
                own.append(.custom(p, out: false))
                if p.manifest.leaving != nil { own.append(.custom(p, out: true)) }
            } catch { check(false, "\(f.lastPathComponent): \((error as? Problem)?.text ?? "\(error)")") }
        }
    }
    /// Bringing effects in, replacing them and turning them away, in a folder of its own.
    private static func adding() {
        let fm = FileManager.default, plugins = Plugins.shared, home = Plugins.folder, bin = home.deletingLastPathComponent().appendingPathComponent("bin")
        guard ProcessInfo.processInfo.environment["GLOW_EFFECTS"] != nil, home.lastPathComponent == "Effects", (try? fm.contentsOfDirectory(atPath: home.path))?.isEmpty ?? true else { return check(false, "adding needs a new GLOW_EFFECTS") }
        try! fm.createDirectory(at: bin, withIntermediateDirectories: true)
        Plugins.discard = { try fm.moveItem(at: $0, to: bin.appendingPathComponent(UUID().uuidString)) }
        P.defaults.removeObject(forKey: "effectsChecked"); P.defaults.removeObject(forKey: "looks")
        func wait(_ what: String, _ done: () -> Bool) {
            let end = Date().addingTimeInterval(20)
            while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check(done(), "adding: \(what)")
        }
        func add(_ u: URL) -> Problem? {
            var result: Result<Plugin, Problem>?
            plugins.add(u) { result = $0 }
            wait("no answer for \(u.lastPathComponent)") { result != nil }
            if case .failure(let p)? = result { return p }
            return nil
        }
        let tide = Bundle.main.url(forResource: "Tide", withExtension: Plugins.ending, subdirectory: "Effects")!
        check(add(tide) == nil, "adding: Tide is refused")
        wait("Tide isn't there") { plugins.plugin("plugin:glow.tide") != nil }

        // Read again, as after every change an AI makes, it is the same one and not compiled anew.
        let compiled = plugins.plugin("plugin:glow.tide")?.pipelines[.bgra8Unorm]
        var reads = 0
        let reading = plugins.$all.dropFirst().sink { _ in reads += 1 }
        plugins.load(); wait("the folder isn't read again") { reads > 0 }
        reading.cancel()
        check(compiled != nil && plugins.plugin("plugin:glow.tide")?.pipelines[.bgra8Unorm] === compiled, "an effect that hasn't changed is compiled again")

        // Saved by an AI and asked for at once: what plays waits for it, also when the folder is read twice in a row.
        let fresh = try! Plugin.read(tide), second = String(decoding: fresh.json, as: UTF8.self).replacingOccurrences(of: "glow.tide", with: "glow.second")
        let folder = try! Plugins.install(Data(second.utf8), fresh.metal, id: "glow.second")
        var found: [Bool] = []
        plugins.load(); plugins.load()
        plugins.whenRead { found.append(plugins.plugin("plugin:glow.second") != nil) }
        check(found.isEmpty && plugins.plugin("plugin:glow.second") == nil, "it doesn't wait for an effect that was just saved")
        wait("what waited for an effect never goes on") { !found.isEmpty }
        check(found == [true], "it went on before the effect was there, or twice")
        plugins.whenRead { found.append(true) }
        check(found.count == 2, "it waits for nothing")
        try! fm.removeItem(at: folder); plugins.load(); wait("the second effect doesn't go") { plugins.all.count == 1 }

        // What a card plays: a plugin, its goodbye, another card's effect, and its own again when the plugin goes.
        let card = Effect.key(.device), into = LightScore.Reaction.usb(kind: .device, out: false), out = LightScore.Reaction.usb(kind: .device, out: true)
        Looks.shared[card].effect = "plugin:glow.tide"
        if case .custom(let p, let leaving) = Shown.of(card, out, out: true).reaction { check(p.id == "glow.tide" && leaving, "the wrong goodbye") } else { check(false, "a card doesn't play the plugin it was given") }
        Looks.shared[card].effect = "pairLight"
        check(Shown.of(card, into).reaction == .pair && Shown.of(card, out, out: true).reaction == .pair, "a card doesn't play another card's effect")
        Looks.shared[card].effect = "plugin:gone.away"
        check(Shown.of(card, into).reaction == into, "a plugin that is gone leaves its card with nothing")
        Looks.shared[card] = Look()
        check(!Looks.shared.isChanged(card), "a look that was put back is still kept")

        // Rules: which one an event wakes, and that taking one away takes its look too.
        P.defaults.removeObject(forKey: "rules"); Rules.shared.reload()
        let rules = Rules.shared
        try! rules.set(Rule(id: "mine", name: "My drive", when: When(.device, "1234:5678")))
        try! rules.set(Rule(id: "zoom", name: "", when: When(.app, "us.zoom.xos", ends: true)))
        try! rules.set(Rule(id: "cam", name: "", on: false, when: When(.camera)))
        check(rules.matching(.device, "1234:5678").map(\.id) == ["mine"] && rules.matching(.device, "1234:5679").isEmpty && rules.matching(.device, "1234:5678", ends: true).isEmpty, "rules for a device")
        check(!When(.sound).hasEnd && When(.internet).hasEnd && When(.heat).hasEnd && !When(.time, "18:00").hasEnd, "what has an end")
        try! rules.set(Rule(id: "pods", name: "", when: When(.sound, "AirPods"))); try! rules.set(Rule(id: "any", name: "", when: When(.sound))); try! rules.set(Rule(id: "net", name: "", when: When(.internet, ends: true)))
        check(rules.matching(.sound, "AirPods").map(\.id) == ["pods", "any"] && rules.matching(.sound, "Speakers").map(\.id) == ["any"], "rules for where sound goes")
        check(rules.matching(.internet, ends: true).map(\.id) == ["net"] && rules.matching(.internet).isEmpty, "rules for the internet")
        for id in ["pods", "any", "net"] { rules.remove(id) }
        check(rules.matching(.app, "us.zoom.xos").isEmpty && rules.matching(.app, "us.zoom.xos", ends: true).map(\.id) == ["zoom"], "rules for an app")
        let drive = rules.rule("mine")!, zoom = rules.rule("zoom")!, now = Date()
        rules.remove("zoom"); try! rules.set(zoom, at: 1)
        check(rules.all.map(\.id) == ["mine", "zoom", "cam"], "a deleted rule doesn't come back where it was")
        check(!rules.rests(zoom, at: now), "a rule rests before it has played")
        rules.note("zoom", at: now); rules.note("mine", at: now)
        check(rules.rests(zoom, at: now + 4.9) && !rules.rests(zoom, at: now + 5) && !rules.rests(zoom, at: now - 60) && !rules.rests(drive, at: now + 1), "the pause between two plays")
        check(rules.matching(.camera).isEmpty, "a rule that is off is woken")
        Looks.shared["rule:mine"].effect = "plugin:glow.tide"
        check(Effect.any("rule:mine")?.shown.into != LightScore.Reaction.glow(warm: false), "a rule doesn't play what it was given")
        rules.remove("mine")
        check(rules.rule("mine") == nil && !Looks.shared.isChanged("rule:mine"), "removing a rule")
        P.defaults.set(#"[{"id":"new","name":"","on":true,"when":{"kind":"telepathy"}},{"id":"ok","name":"","on":true,"when":{"kind":"wifi"}}]"#, forKey: "rules"); rules.reload()
        check(rules.all.map(\.id) == ["ok"], "a rule from a newer Glow takes the others with it")
        // What it can't read is still there after a change, where it was; what was changed or removed here isn't brought back.
        P.defaults.set(#"[{"id":"new","name":"","on":true,"when":{"kind":"telepathy"}},{"id":"ok","name":"a","on":true,"later":{"x":1},"when":{"kind":"wifi","label":"b","far":[2]}},{"id":"gone","name":"","on":true,"when":{"kind":"vpn"}}]"#, forKey: "rules"); rules.reload()
        var ok = rules.rule("ok")!; ok.name = "c"; ok.when.label = nil
        try! rules.set(ok); rules.remove("gone"); try! rules.set(Rule(id: "more", name: "", when: When(.camera)))
        let left = Newer.read(P.defaults.string(forKey: "rules")) as? [[String: Any]] ?? [], when = left.dropFirst().first?["when"] as? [String: Any] ?? [:]
        check(left.map { $0["id"] as? String } == ["new", "ok", "more"] && (left[0]["when"] as? [String: String]) == ["kind": "telepathy"], "a change loses a newer Glow's rule: \(left)")
        check(left.count == 3 && left[1]["name"] as? String == "c" && left[1]["later"] as? [String: Int] == ["x": 1] && when["far"] as? [Int] == [2] && when["label"] == nil, "a change loses what a newer Glow wrote in a rule: \(left)")
        ok.when = When(.vpn); try! rules.set(ok)
        check((Newer.read(P.defaults.string(forKey: "rules")) as? [[String: Any]])?[1]["later"] == nil, "what belonged to the old reason stays with a new one")
        P.defaults.set(#"{"a":{"strength":1.2,"later":true},"b":{"colours":"x"},"c":{"speed":1.5}}"#, forKey: "looks"); Looks.shared.reload()
        check(Looks.shared["c"].speed == 1.5, "a look that can't be read takes the others with it")
        Looks.shared["a"].strength = 0.8; Looks.shared["c"] = Look()
        let kept = Newer.read(P.defaults.string(forKey: "looks")) as? [String: [String: Any]] ?? [:]
        check(Set(kept.keys) == ["a", "b"] && kept["a"]?["later"] as? Bool == true && kept["a"]?["strength"] as? Double == 0.8 && kept["b"]?["colours"] as? String == "x", "a change loses a newer Glow's looks: \(kept)")
        P.defaults.removeObject(forKey: "looks"); Looks.shared.reload()
        P.defaults.removeObject(forKey: "rules"); rules.reload()

        // The same id again: the old folder, with whatever else was in it, is in the Bin and not lost.
        let mine = home.appendingPathComponent("glow.tide.gloweffect"), other = bin.deletingLastPathComponent().appendingPathComponent("other.gloweffect")
        try! "mine".write(to: mine.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try! fm.copyItem(at: tide, to: other)
        try! (String(contentsOf: other.appendingPathComponent("effect.metal"), encoding: .utf8) + "\n// changed\n").write(to: other.appendingPathComponent("effect.metal"), atomically: true, encoding: .utf8)
        let before = plugins.plugin("plugin:glow.tide")?.mark
        check(add(other) == nil, "adding: a new version is refused")
        wait("the new version isn't there") { plugins.plugin("plugin:glow.tide")?.mark != before && plugins.all.count == 1 }
        check((try? fm.contentsOfDirectory(at: bin, includingPropertiesForKeys: nil))?.contains { fm.fileExists(atPath: $0.appendingPathComponent("notes.txt").path) } == true, "the folder that was replaced is lost")

        // Taken off after the third time, and back when asked.
        guard let p = plugins.plugin("plugin:glow.tide") else { return }
        plugins.heldUp(p); plugins.heldUp(p)
        check(plugins.plugin(p.key) != nil, "taken off too soon")
        plugins.heldUp(p)
        check(plugins.plugin(p.key) == nil, "not taken off")
        wait("it isn't listed as stopped") { plugins.broken.count == 1 }
        plugins.retry(p.folder)
        wait("it doesn't come back when asked") { plugins.plugin(p.key) != nil && plugins.broken.isEmpty }

        // A file saved with a mistake shows it; put right, it's back. This is what someone making one sees.
        plugins.watch(true)
        let code = p.folder.appendingPathComponent("effect.metal"), right = try! String(contentsOf: code, encoding: .utf8)
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        try! ("oops\n" + right).write(to: code, atomically: true, encoding: .utf8)
        wait("a mistake isn't noticed") { plugins.broken.first?.reason.contains("effect.metal") == true }
        try! right.write(to: code, atomically: true, encoding: .utf8)
        wait("putting it right isn't noticed") { plugins.broken.isEmpty && plugins.all.count == 1 }
        plugins.watch(false)

        // Two that share an id: one plays, the other says why it doesn't.
        try! fm.copyItem(at: p.folder, to: home.appendingPathComponent("twin.gloweffect")); plugins.load()
        wait("twins") { plugins.all.count == 1 && plugins.broken.count == 1 }
        P.defaults.removeObject(forKey: "effectsChecked"); P.defaults.removeObject(forKey: "looks")
    }
    private static var own: [LightScore.Reaction] = []
    private static func name(_ r: LightScore.Reaction) -> String { if case .custom(let p, let out) = r { "\(p.manifest.name)\(out ? " leaving" : "")" } else { "\(r)" } }

    // MARK: drawing

    /// Between two rounds a preview draws nothing, and the desktop behind it has to show through.
    private static func emptyPreview() {
        let stage = PreviewStage.shared
        guard let r = LightRenderer(format: .bgra8Unorm) else { return check(false, "no graphics card") }
        stage.adopt(r)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 8, height: 8, mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared
        guard let tex = r.device.makeTexture(descriptor: d), let b = stage.draw(nil, look: Look(), from: 0, into: tex) else { return check(false, "an empty preview can't be drawn") }
        b.commit(); b.waitUntilCompleted()
        var px = [UInt8](repeating: 9, count: 256)
        tex.getBytes(&px, bytesPerRow: 32, from: MTLRegionMake2D(0, 0, 8, 8), mipmapLevel: 0)
        check(px.allSatisfy { $0 == 0 }, "an empty preview hides the desktop behind it (\(px[0]) \(px[1]) \(px[2]) \(px[3]))")
        // Which sides a preview lights up, a little under the middle of the screen.
        func lit(_ from: Float) -> [Bool] {
            guard let data = stage.image(.plugIn, at: 0.4, from: from)?.dataProvider?.data as Data? else { return [] }
            let w = PreviewStage.pixels.w, h = PreviewStage.pixels.h
            return [0..<w / 8, (w - w / 8)..<w].map { xs in xs.contains { x in (h / 3..<h * 2 / 3).contains { y in data[(y * w + x) * 4 + 1] > 40 } } }
        }
        for (from, sides) in [(Float(0), [true, false]), (1, [false, true]), (2, [true, true])] { check(lit(from) == sides, "a preview from side \(from) lights \(lit(from))") }
        stage.unload()
    }

    private static func drawing(notched: Bool, plain: Bool) {
        let names = Mirror(reflecting: LightUniforms()).children.compactMap(\.label).joined(separator: ",")
        check(LightRenderer.source.contains("struct U { float \(names); };"), "LightUniforms and the shader's U differ")
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return check(false, "the shader does not compile") }

        // At one setting everything gives about as much light; what leaves, a little less than what arrives.
        for r in everything + own {
            var fullest = 0.0
            for t in stride(from: 0, to: LightScore.duration(r), by: 0.05) {
                fullest = max(fullest, Picture(renderer, r, t, CGSize(width: 1512, height: 982), side: 0, notch: true).light.total)
            }
            let wanted: ClosedRange<Double> = switch r {
            case .wake: 14...34
            case .custom(let p, let out): p.manifest.kind == .wake ? 8...34.5 : out ? 1.5...6 : 3.4...5.5
            case .glow: 1...2
            case .unplug, .usb(_, out: true), .screen(.back): 2...3.8
            default: 3.4...5.5
            }
            check(wanted.contains(fullest), "\(name(r)): its light is \(fullest), not in \(wanted)")
        }
        var strong = Look(); strong.strength = P.intensities.upperBound * Look.strengths.upperBound / P.intensity
        for r in everything + own where notched {
            let size = CGSize(width: 1512, height: 982)
            for side in [Float(0), 1, 2] {
                let p = Picture(renderer, r, LightScore.duration(r) - 0.004, size, side: side, notch: true, look: strong, strong: true)
                check(p.brightest <= 16, "\(name(r)) side \(Int(side)): at full strength it's still there at the end (\(p.brightest))")
            }
        }
        // The app keeps one set of values from frame to frame, so nothing in it may pile up.
        for r in everything + own {
            let end = LightScore.duration(r) * 0.6
            var kept = LightUniforms()
            for t in [0.1, 0.2, end] { LightScore.apply(r, at: t, to: &kept) }
            var fresh = LightUniforms(); LightScore.apply(r, at: end, to: &fresh)
            check(kept.level == fresh.level && kept.gain == fresh.gain, "\(name(r)): grows from frame to frame")
        }

        for (w, h, notch) in [(1512, 982, true), (1920, 1080, false)] where notch ? notched : plain {
            let size = CGSize(width: w, height: h)
            for r in everything + own {
                for side in [Float(0), 1, 2] {
                    func frame(_ t: Double) -> Picture { Picture(renderer, r, t, size, side: side, notch: notch) }
                    let end = LightScore.duration(r), name = "\(Self.name(r)) side \(Int(side)) \(w)x\(h)"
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

    /// How far from each edge an effect really reaches, at its strongest, and what its strips cost the graphics card.
    static func reach() {
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return }
        var look = Look(); look.strength = Look.strengths.upperBound
        let size = CGSize(width: 1512, height: 982)
        for r in everything where !r.isWake {
            var far = (top: 0, bottom: 0, sides: 0), ms = 0.0, pixels = 0.0
            for side in [Float(0), 1, 2] {
                for t in stride(from: 0, to: LightScore.duration(r), by: 1.0 / 30) {
                    let f = Picture(renderer, r, t, size, side: side, notch: true, look: look, strong: true).reach
                    far = (max(far.top, f.top), max(far.bottom, f.bottom), max(far.sides, f.sides))
                }
            }
            let strips = LightScore.strips(for: r, size: size, side: 0)
            pixels = strips.map { $0.width * $0.height * 4 }.reduce(0, +)
            for s in strips {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(s.width) * 2, height: Int(s.height) * 2, mipmapped: false)
                d.usage = .renderTarget; d.storageMode = .private
                guard let tex = renderer.device.makeTexture(descriptor: d) else { return }
                var best = Double.infinity
                for _ in 0..<8 {
                    guard let b = renderer.queue.makeCommandBuffer() else { return }
                    var u = LightUniforms(); u.gain = 1; u.W = Float(size.width); u.H = Float(size.height); u.scale = 2; u.ox = Float(s.minX); u.oy = Float(s.minY)
                    u.pillX = u.W / 2; u.pillW = 185; u.pillH = 32; u.pillR = 10
                    LightScore.apply(r, at: LightScore.duration(r) * 0.45, to: &u)
                    renderer.encode(u, r, into: tex, b); b.commit(); b.waitUntilCompleted()
                    best = min(best, (b.gpuEndTime - b.gpuStartTime) * 1000)
                }
                ms += best
            }
            print(name(r).replacingOccurrences(of: "LightScore.Reaction.", with: "").padding(toLength: 40, withPad: " ", startingAt: 0), "top \(far.top) bottom \(far.bottom) sides \(far.sides) |", String(format: "%.2f Mpx, %.2f ms", pixels / 1e6, ms))
        }
    }

    /// One frame, read back.
    struct Picture {
        let px: [UInt8], w: Int, h: Int
        init(_ renderer: LightRenderer, _ r: LightScore.Reaction, _ t: Double, _ size: CGSize, side: Float, notch: Bool, look: Look = Look(), strong: Bool = false) {
            // A quarter of the pixels is plenty for this.
            w = Int(size.width) / 2; h = Int(size.height) / 2
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            d.usage = .renderTarget; d.storageMode = .shared
            var data = [UInt8](repeating: 0, count: w * h * 4)
            if let tex = renderer.device.makeTexture(descriptor: d), let b = renderer.queue.makeCommandBuffer() {
                var u = LightUniforms()
                look.apply(to: &u); if !strong { u.gain = 1 }; u.side = side; u.from = side; u.scale = 0.5
                u.W = Float(size.width); u.H = Float(size.height)
                u.pillX = u.W / 2; u.pillW = 185; u.pillH = notch ? 32 : 24; u.pillR = 10; u.notch = notch ? 1 : 0
                let s = Seam.right(of: size); u.seamX = Float(s.x); u.seamY = Float(s.y); u.seamL = Float(s.half)
                LightScore.apply(r, at: t, to: &u)
                var values: [Float] = [0]
                if case .custom(let p, _) = r { values = p.values(look) }
                renderer.encode(u, r, values, into: tex, b); b.commit(); b.waitUntilCompleted()
                tex.getBytes(&data, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            }
            px = data
        }
        private func most(_ keep: (Int) -> Bool) -> Int {
            var m = 0
            for i in stride(from: 0, to: px.count, by: 4) where keep(i / 4) { m = max(m, Int(px[i]), Int(px[i + 1]), Int(px[i + 2])) }
            return m
        }
        var sums: (r: Int, g: Int, b: Int) {
            var s = (r: 0, g: 0, b: 0)
            for i in stride(from: 0, to: px.count, by: 4) { s.b += Int(px[i]); s.g += Int(px[i + 1]); s.r += Int(px[i + 2]) }
            return s
        }
        var brightest: Int { most { _ in true } }
        /// In points, leaving out the corners, where two edges meet.
        var reach: (top: Int, bottom: Int, sides: Int) {
            var f = (top: 0, bottom: 0, sides: 0)
            for y in 0..<h {
                for x in 0..<w where max(px[(y * w + x) * 4], px[(y * w + x) * 4 + 1], px[(y * w + x) * 4 + 2]) > 2 {
                    if x > 130, x < w - 130 { if y < h / 2 { f.top = max(f.top, y * 2 + 2) } else { f.bottom = max(f.bottom, (h - y) * 2) } }
                    else if y > 130, y < h - 130 { f.sides = max(f.sides, min(x, w - 1 - x) * 2 + 2) }
                }
            }
            return f
        }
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
