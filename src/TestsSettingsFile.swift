#if TOOLS
// The settings in a file: what goes in, what comes out, and what is turned away.
import Foundation

extension Tests {
    /// Every key the app saves something under is either in the file or left out on purpose. Reads the source, so it has to run from the project's folder.
    static func settingsKeys() {
        let folder = URL(fileURLWithPath: "src"), files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "swift" && !$0.lastPathComponent.hasPrefix("Tests") }
        check(files.count > 20, "the source isn't here, so the keys of the settings can't be checked")
        func found(_ pattern: String, _ s: String) -> [[String]] {
            let r = try! NSRegularExpression(pattern: pattern), all = s as NSString
            return r.matches(in: s, range: NSRange(location: 0, length: all.length)).map { m in (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : all.substring(with: m.range(at: $0)) } }
        }
        let text = files.map { ($0.lastPathComponent, (try? String(contentsOf: $0, encoding: .utf8)) ?? "") }
        var constants: [String: Set<String>] = [:]
        for (_, s) in text { for m in found(#"(?:let|var) (\w+)(?:: String)? = "([\w.]+)""#, s) { constants[m[1], default: []].insert(m[2]) } }
        /// A card's own switch, and the loops that set keys which are written out somewhere else.
        let cards: Set = ["effect.id", "card.id", "n.key", "Effect.key(kind)", "k", "key"]
        var keys: Set<String> = []
        for (file, s) in text {
            for line in s.split(separator: "\n").map(String.init) where !line.contains("func bool(") {
                let what = #"("[^"]*"|[A-Za-z_][\w.]*(?:\(\w*\))?)"#
                let uses = found(#"AppStorage\((?:wrappedValue: [^,]*, )?"# + what, line) + found(#"\bbool\((?!forKey)"# + what, line)
                    + (line.contains("efaults.") ? found("forKey: " + what, line) : [])
                for use in uses.map({ $0[1] }) {
                    if use.hasPrefix("\"") { keys.insert(String(use.dropFirst().dropLast())); continue }
                    if cards.contains(use) || !found(#"^Effect\.\w+\.id$"#, use).isEmpty { continue }
                    let named = constants[String(use.split(separator: ".").last ?? "")] ?? []
                    check(!named.isEmpty, "\(file): “\(use)” is a key that the test for the settings file can't follow. Write it out, or as a constant")
                    keys.formUnion(named)
                }
            }
        }
        check(keys.isSuperset(of: ["intensity", "rules", "looks", "wakeStyle", "pausedUntil", "light.screen", "page"]), "the keys of the settings aren't found any more: \(keys.sorted())")
        for k in keys.sorted() {
            check(SettingsFile.kind(k) != nil || SettingsFile.parts.contains(k) || SettingsFile.left.contains(k),
                  "“\(k)” is saved by Glow, but the settings file doesn't know it. Add it to SettingsFile.carried, or to SettingsFile.left if it's only about one Mac")
        }
        for k in SettingsFile.left { check(SettingsFile.kind(k) == nil && !SettingsFile.parts.contains(k), "“\(k)” both goes in the settings file and stays out") }
    }

    static func settingsFile() {
        let fm = FileManager.default, home = Plugins.folder, root = home.deletingLastPathComponent(), bin = root.appendingPathComponent("bin")
        guard let domain = Bundle.main.bundleIdentifier, domain != "local.glow", ProcessInfo.processInfo.environment["GLOW_EFFECTS"] != nil, home.lastPathComponent == "Effects", !fm.fileExists(atPath: root.path) else {
            return check(false, "the settings file needs a new GLOW_EFFECTS and a domain of its own")
        }
        try! fm.createDirectory(at: bin, withIntermediateDirectories: true); try! fm.createDirectory(at: home, withIntermediateDirectories: true)
        let noRoom = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "no room"])
        var full = false, moves = 0
        let toBin: (URL) throws -> Void = {
            if full { throw noRoom }
            moves += 1; try fm.moveItem(at: $0, to: bin.appendingPathComponent("\(moves) \($0.lastPathComponent)"))
        }
        Plugins.discard = toBin
        var told = 0
        Swap.tell = { told += 1 }
        func clear() { for k in (P.defaults.persistentDomain(forName: domain) ?? [:]).keys { P.defaults.removeObject(forKey: k) }; Looks.shared.reload(); Rules.shared.reload() }
        clear(); defer { clear() }
        func same(_ a: [String: Any], _ b: [String: Any]) -> Bool { NSDictionary(dictionary: a).isEqual(to: b) }
        func installed() -> [String] { ((try? fm.contentsOfDirectory(atPath: home.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted() }
        func wait(_ what: String, _ done: () -> Bool) {
            let end = Date().addingTimeInterval(30)
            while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check(done(), "settings file: \(what)")
        }

        // As 0.1.0 leaves it, by the letter.
        let looks = #"{"pairLight":{"effect":"plugin:glow.tide","colours":[{"r":1,"g":0.5,"b":0}],"strength":1.2,"speed":1,"controls":{"glow.tide":{"hue":[1,0,0]}}},"rule:r1a2b3c4d":{"colours":[],"strength":0.8,"speed":1.5,"controls":{}},"aurora":{"colours":[{"r":0.1,"g":0.2,"b":0.3},{"r":1,"g":1,"b":1}],"strength":1,"speed":1,"controls":{}},"rule:gone":{"colours":[],"strength":0.5,"speed":1,"controls":{}}}"#
        let rules = #"[{"id":"r1a2b3c4d","name":"My drive","on":true,"when":{"kind":"device","value":"05ac:12a8","label":"Κόκκινος δίσκος / 2","ends":false}},{"id":"r5","name":"","on":false,"when":{"kind":"internet","value":"","ends":true}}]"#
        let old: [String: Any] = ["intensity": 1.3, "speed": 1.4, "outLight": false, "pairLight": false, "light.battery.low": false, "wakeStyle": "plugin:glow.curtain", "looks": looks, "rules": rules]
        let here: [String: Any] = ["livingLight": false, "pausedUntil": 99.0, "welcomed": true, "wakeTurn": 4, "page": "general", "timer": "{}", "effectsChecked": ["abc": "slow"]]
        for (k, v) in old.merging(here, uniquingKeysWith: { a, _ in a }) { P.defaults.set(v, forKey: k) }
        func others() -> [String: Any] { (P.defaults.persistentDomain(forName: domain) ?? [:]).filter { here[$0.key] != nil && $0.key != "effectsChecked" } }
        let bundled = { (n: String) in Bundle.main.url(forResource: n, withExtension: Plugins.ending, subdirectory: "Effects")! }
        let tide = home.appendingPathComponent("My tide.gloweffect")                 // called something else than its id
        try! fm.copyItem(at: bundled("Tide"), to: tide)
        try! "mine".write(to: tide.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try! fm.createDirectory(at: home.appendingPathComponent("half.gloweffect"), withIntermediateDirectories: true)

        let (was, unread) = SettingsFile.now()
        check(unread.count == 1 && unread[0].hasPrefix("half"), "an effect that can't be read isn't mentioned: \(unread)")
        guard let data = try? SettingsFile.write(was), let back = try? SettingsFile.read(data) else { return check(false, "what 0.1.0 saved can't go in a file and come out again") }
        check(back.settings == was.settings && back.looks == was.looks && back.rules == was.rules && back.effects == was.effects, "the file doesn't give back what went in")
        check(back.skippedRules == 0 && back.skippedOther == 0 && back.refused.isEmpty, "Glow doesn't know its own file: \(back)")
        check(back.rules.count == 2 && back.looks.count == 3 && back.looks["rule:gone"] == nil && back.effects.map(\.id) == ["glow.tide"], "what goes in the file")
        check(back.settings["wakeStyle"] == .text("plugin:glow.curtain") && back.settings["intensity"] == .number(1.3) && back.settings["outLight"] == .flag(false) && back.settings["light.battery.low"] == .flag(false), "the settings in the file")
        let text = String(decoding: data, as: UTF8.self)
        for k in here.keys { check(!text.contains("\"\(k)\""), "“\(k)” is in the file, and it's about one Mac") }
        check(text.contains("Κόκκινος δίσκος / 2") && text.contains("\"format\" : 1"), "the file can't be read by people")

        // On a Mac with nothing.
        try! fm.removeItem(at: home.appendingPathComponent("half.gloweffect"))
        for k in old.keys { P.defaults.removeObject(forKey: k) }
        try! fm.moveItem(at: tide, to: root.appendingPathComponent("tide"))
        Looks.shared.reload(); Rules.shared.reload()
        let empty = SettingsFile.kept(), before = others()
        check(empty.isEmpty, "something is left: \(empty)")
        try! Swap.put(back, levels: ["glow.tide": 1.25], name: "Work")
        check(told == 1 && Rules.shared.all == was.rules && Looks.shared["pairLight"] == was.looks["pairLight"] && P.intensity == 1.3 && P.wakeStyle == "plugin:glow.curtain" && !P.bool("pairLight", true), "opening the file doesn't bring everything")
        check(SettingsFile.now().contents.looks == was.looks && installed() == ["glow.tide.gloweffect"], "the looks or the effect aren't there: \(installed())")
        check((P.defaults.dictionary(forKey: "effectsChecked") as? [String: String])?.values.contains("1.25") == true, "the effect will be looked over again")
        check(same(others(), before), "opening a file changes something that is about this Mac")
        check(Swap.last?.name == "Work", "there is no way back")
        try! Swap.undo()
        check(SettingsFile.kept().isEmpty && installed().isEmpty && Swap.last == nil && Rules.shared.all.isEmpty && Looks.shared.changedIDs.isEmpty, "undo leaves something behind: \(SettingsFile.kept().keys) \(installed())")
        check(same(others(), before), "undo changes something that is about this Mac")

        // On one that has settings of its own, and another version of the same effect.
        try! fm.moveItem(at: root.appendingPathComponent("tide"), to: tide)
        for (k, v) in ["intensity": 0.7, "light.audio": false, "livingLightWake": false, "rules": #"[{"id":"new","name":"","on":true,"when":{"kind":"telepathy"}},{"id":"ok","name":"","on":true,"when":{"kind":"wifi"}}]"#, "looks": #"{"silk":{"strength":1.5}}"#] as [String: Any] { P.defaults.set(v, forKey: k) }
        Looks.shared.reload(); Rules.shared.reload()
        let mine = SettingsFile.kept()
        try! Swap.put(back, levels: [:], name: "Same")
        check(fm.fileExists(atPath: tide.appendingPathComponent("notes.txt").path) && installed() == ["My tide.gloweffect"], "an effect that is the same is replaced")
        check(P.livingLightWake == P.livingLight && P.defaults.object(forKey: "light.audio") == nil && Rules.shared.rule("ok") == nil && !Looks.shared.isChanged("silk"), "what was there is mixed with what came")
        try! Swap.undo()
        check(same(SettingsFile.kept(), mine), "undo doesn't bring back every setting to the letter")

        var changed = back
        changed.effects = [.init(id: "glow.tide", name: "Tide", json: back.effects[0].json, metal: back.effects[0].metal + "\n// changed\n"),
                           .init(id: "test.second", name: "Second", json: back.effects[0].json.replacingOccurrences(of: "glow.tide", with: "test.second"), metal: back.effects[0].metal)]
        check(SettingsFile.place(changed.effects[0]).now == .other && SettingsFile.place(back.effects[0]).now == .same && SettingsFile.place(changed.effects[1]).now == .new, "telling effects apart")
        try! Swap.put(changed, levels: [:], name: "Other")
        check(installed() == ["My tide.gloweffect", "test.second.gloweffect"] && (try? Plugin.read(tide).metal.hasSuffix("// changed\n")) == true, "a different effect doesn't take the place of the old one")
        check(((try? fm.contentsOfDirectory(atPath: bin.path)) ?? []).contains { fm.fileExists(atPath: bin.appendingPathComponent($0).appendingPathComponent("notes.txt").path) }, "the effect that was replaced is lost")
        try! Swap.undo()
        check(installed() == ["My tide.gloweffect"] && fm.fileExists(atPath: tide.appendingPathComponent("notes.txt").path) && (try? Plugin.read(tide).metal) == back.effects[0].metal && same(SettingsFile.kept(), mine), "undo doesn't bring back the effect and all that was with it")

        // Something goes wrong half way: the first effect is in, the second can't be.
        try! fm.createDirectory(at: home.appendingPathComponent("test.second.gloweffect"), withIntermediateDirectories: true)
        var calls = 0
        Plugins.discard = { u in calls += 1; if calls == 2 { throw noRoom }; try toBin(u) }
        do { try Swap.put(changed, levels: [:], name: "Bad"); check(false, "a failure isn't noticed") } catch { check((error as? Problem)?.text.contains("no room") == true, "the reason isn't said: \(error)") }
        check(same(SettingsFile.kept(), mine) && (try? Plugin.read(tide).metal) == back.effects[0].metal && Swap.last == nil && installed() == ["My tide.gloweffect", "test.second.gloweffect"], "a failure half way leaves something changed")
        // No copy, no change.
        try! Swap.put(back, levels: [:], name: "First"); full = true; Plugins.discard = toBin
        let first = SettingsFile.kept()
        do { try Swap.put(changed, levels: [:], name: "Second"); check(false, "it goes on without a copy") } catch {}
        check(same(SettingsFile.kept(), first) && Swap.last?.name == "First" && (try? Plugin.read(tide).metal) == back.effects[0].metal, "without a copy something changes")
        full = false; try! Swap.undo()
        check(same(SettingsFile.kept(), mine), "undo after that")
        try! fm.removeItem(at: home.appendingPathComponent("test.second.gloweffect"))

        hostile(back)

        // The way it goes in the settings: asked first, looked over, and asked again when an effect is turned away.
        let mover = SettingsMover.shared, file = root.appendingPathComponent("Friend.glowsettings")
        var friend = back
        let strobe = "float4 effect(float2 p, Glow glow, Controls my) { return float4(float3(step(0.5, fract(glow.time * 8.0))) * kit::line(glow.size.y - p.y, 30), 0); }"
        friend.effects = [changed.effects[1], .init(id: "test.strobe", name: "Strobe", json: #"{"format":1,"id":"test.strobe","name":"Strobe","kind":"edge","duration":1.5}"#, metal: strobe)]
        try! SettingsFile.write(friend).write(to: file)
        mover.ask(file)
        check(mover.question?.name == "Friend" && mover.question?.new.count == 2 && same(SettingsFile.kept(), mine), "a file that is opened changes something before the answer, or isn't shown")
        mover.replace(); mover.cancel()
        wait("cancelling") { mover.question == nil && mover.checking == nil }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        check(same(SettingsFile.kept(), mine) && installed() == ["My tide.gloweffect"] && mover.question == nil, "cancelling changes something")
        for _ in 0..<5 where mover.question?.contents.effects.count != 1 {          // on a busy Mac a light effect can look heavy
            mover.cancel(); mover.ask(file); mover.replace()
            wait("the look over never ends") { mover.checking == nil }
        }
        check(mover.question?.contents.refused.contains { $0.hasPrefix("Strobe") } == true && mover.question?.contents.effects.map(\.id) == ["test.second"] && same(SettingsFile.kept(), mine) && installed() == ["My tide.gloweffect"], "an effect that flashes isn't turned away before anything changes: \(mover.question?.contents.refused ?? [])")
        mover.replace()
        wait("it doesn't go on") { mover.question == nil }
        check(mover.message == nil && mover.last?.name == "Friend" && installed() == ["My tide.gloweffect", "test.second.gloweffect"] && Rules.shared.all == was.rules, "saying yes the second time")
        mover.undo()
        check(mover.last == nil && same(SettingsFile.kept(), mine) && installed() == ["My tide.gloweffect"], "undo from the settings")
        try! Data("[]".utf8).write(to: file); mover.ask(file)
        check(mover.question == nil && mover.message?.bad == true, "a bad file isn't mentioned")
        check(fm.fileExists(atPath: bin.appendingPathComponent("1 glow.tide.gloweffect").path), "something was deleted for good")
    }

    /// Files nobody should trust. None may crash, and none may say yes to something Glow itself wouldn't.
    private static func hostile(_ good: SettingsFile.Contents) {
        let plain = try! JSONSerialization.jsonObject(with: SettingsFile.write(good)) as! [String: Any]
        func read(_ change: (inout [String: Any]) -> Void) -> SettingsFile.Contents? {
            var all = plain; change(&all)
            return try? SettingsFile.read(JSONSerialization.data(withJSONObject: all))
        }
        func refuse(_ name: String, _ change: (inout [String: Any]) -> Void) { check(read(change) == nil, "settings file, \(name): accepted") }
        let when: [String: Any] = ["kind": "wifi"]
        func rule(_ id: String, _ w: [String: Any]) -> [String: Any] { ["id": id, "name": "", "on": true, "when": w] }

        for (name, text) in [("nothing", ""), ("half", "{\"format\":1,\"rules\":["), ("a list", "[]"), ("no format", "{}"), ("format as text", "{\"format\":\"1\"}"), ("format as a switch", "{\"format\":true}"), ("NaN", "{\"format\":1,\"settings\":{\"intensity\":NaN}}"),
                             ("infinity", "{\"format\":1,\"settings\":{\"intensity\":1e999}}"), ("infinity in a look", "{\"format\":1,\"looks\":{\"silk\":{\"strength\":-1e999}}}"), ("infinity in something unknown", "{\"format\":1,\"new\":1e999}"),
                             ("very deep", "{\"format\":1,\"new\":" + String(repeating: "[", count: 200_000) + String(repeating: "]", count: 200_000) + "}")] {
            check((try? SettingsFile.read(Data(text.utf8))) == nil, "settings file, \(name): accepted")
        }
        check((try? SettingsFile.read(Data(#"{"format":1}"#.utf8))) != nil, "an empty file of a plain Glow is refused")
        check((try? SettingsFile.read(Data(count: SettingsFile.mostBytes + 1))) == nil, "a huge file is read")
        let huge = Plugins.folder.deletingLastPathComponent().appendingPathComponent("huge.glowsettings")
        FileManager.default.createFile(atPath: huge.path, contents: nil); try! FileHandle(forWritingTo: huge).truncate(atOffset: 1 << 36)
        check((try? SettingsFile.read(huge)) == nil && (try? SettingsFile.read(URL(fileURLWithPath: "/dev/zero"))) == nil && (try? SettingsFile.read(Plugins.folder)) == nil, "a huge file, a device or a folder is read")
        try! FileManager.default.removeItem(at: huge)
        refuse("a newer format") { $0["format"] = 2 }
        refuse("format 0") { $0["format"] = 0 }

        for (name, key, v) in [("a switch that is text", "outLight", "yes" as Any), ("a switch that is a number", "outLight", 1), ("a number that is a switch", "intensity", true), ("a number that is text", "speed", "1"), ("text that is a list", "wakeStyle", ["silk"]), ("a card's switch", "pairLight", NSNull())] {
            refuse(name) { $0["settings"] = [key: v] }
        }
        for part in ["settings", "looks", "rules", "effects"] { refuse("\(part) that are text") { $0[part] = "x" } }
        let far = read { $0["settings"] = ["intensity": 1e300, "speed": -5] }
        check(far?.settings == ["intensity": .number(P.intensities.upperBound), "speed": .number(0.5)], "numbers out of range")
        let odd = read { $0["settings"] = ["welcomed": true, "effectsChecked": ["x": "1"], "livingLight": false, "pausedUntil": 9e9, "AppleLanguages": ["el"], "wakeStyle": "plugin:../../x"] }
        check(odd?.settings.isEmpty == true && odd?.skippedOther == 6, "a file sets what isn't its business: \(odd?.settings ?? [:])")

        let whole: [String: Any] = ["palette": "ocean", "showOn": "all", "timerLine": false, "quietCalls": true, "quietHours": true, "quietFrom": "21:30", "quietTo": "06:00", "batteryLow": 30, "batteryCritical": 15, "batteryFull": 80]
        let kept = read { $0["settings"] = whole }
        check(kept?.skippedOther == 0 && kept?.settings.count == whole.count && kept.map { NSDictionary(dictionary: $0.settings.mapValues(\.raw)).isEqual(to: whole) } == true, "where, when and how low: \(kept?.settings ?? [:])")
        let off = read { $0["settings"] = ["palette": "mud", "showOn": "moon", "quietFrom": "25:00", "quietTo": "", "batteryLow": 17, "batteryCritical": 5.5, "batteryFull": 1e300, "timer": "{}"] }
        check(off?.settings.isEmpty == true && off?.skippedOther == 8, "a palette, a screen, an hour or a level that doesn't exist: \(off?.settings ?? [:])")
        for own in [true, false] {
            let look = read { $0["looks"] = [Effect.key(.device): ["own": own]] }
            check(look?.skippedOther == 0 && look?.looks[Effect.key(.device)]?.own == own, "a card that does without the palette: \(own)")
        }
        refuse("more settings than there could be") { $0["settings"] = Dictionary(uniqueKeysWithValues: (0...SettingsFile.mostSettings).map { ("k\($0)", true) }) }
        let many = read { $0["looks"] = [Effect.key(.device): ["strength": 1.2, "controls": Dictionary(uniqueKeysWithValues: (0...SettingsFile.mostControls).map { ("a.b\($0)", ["x": [1.0]]) })] as [String: Any]] }
        check(many?.looks[Effect.key(.device)]?.controls.isEmpty == true && many?.skippedOther == SettingsFile.mostControls + 1, "sliders for more effects than there could be")
        check(read { $0["rules"] = [rule("a", ["kind": "app", "value": "a.b\nDo this"])] }?.rules.first?.when.value == "a.b Do this", "more than one line in what a rule waits for")
        refuse("a level that is text") { $0["settings"] = ["batteryLow": "20"] }
        let told = ["untilAnswered": true, "byProject": true]
        let asked = read { $0["rules"] = [rule("a", ["kind": "signal", "value": "done", "afterAway": true]).merging(told) { a, _ in a }, rule("b", ["kind": "every", "value": "50", "afterAway": true]).merging(told) { a, _ in a }] }?.rules
        check(asked?.map(\.untilAnswered) == [true, false] && asked?.map(\.byProject) == [true, false] && asked?.map(\.when.afterAway) == [false, true], "what only signals or breaks have: \(asked ?? [])")

        let newer = read { $0["rules"] = [rule("a", ["kind": "language", "value": "com.apple.keylayout.Greek", "label": "Greek", "ends": true]), rule("b", ["kind": "language"]), rule("c", ["kind": "diskspace", "value": "20"]), rule("d", ["kind": "diskspace", "value": "2"])]; $0["settings"] = [FreeSpace.key: ["c": 20]] }
        check(newer?.rules.map(\.when) == [When(.language, "com.apple.keylayout.Greek", label: "Greek"), When(.language), When(.diskspace, "20")] && newer?.skippedRules == 1 && newer?.settings.isEmpty == true, "languages and free space: \(newer?.rules ?? [])")

        refuse("too many rules") { $0["rules"] = (0...Rules.most).map { rule("r\($0)", when) } }
        check(read { $0["rules"] = (0..<Rules.most).map { rule("r\($0)", when) } }?.rules.count == Rules.most, "as many rules as can be are refused")
        refuse("two rules with one id") { $0["rules"] = [rule("a", when), rule("a", when)] }
        for id in ["", "a/b", "a\n", String(repeating: "a", count: 61)] { refuse("a rule with the id “\(id.prefix(5))”") { $0["rules"] = [rule(id, when)] } }
        refuse("a rule without a kind") { $0["rules"] = [rule("a", [:])] }
        refuse("a rule whose value is a number") { $0["rules"] = [rule("a", ["kind": "app", "value": 5])] }
        refuse("a rule that is text") { $0["rules"] = ["a"] }
        let bent = read { $0["rules"] = [rule("a", ["kind": "telepathy"]), rule("b", ["kind": "shortcut", "value": "command+c"]), rule("c", ["kind": "signal", "value": "x; rm"]), rule("d", ["kind": "wifi", "value": "zzz", "moon": "full"]), rule("e", ["kind": "signal", "value": "ok", "ends": true]),
                                       ["id": "f", "name": String(repeating: "x\n", count: 500), "on": true, "when": when]]
                          $0["looks"] = ["rule:a": ["strength": 1.2], "rule:d": ["strength": 1.2], "rule:nobody": ["strength": 1.2]] }
        check(bent?.rules.map(\.id) == ["d", "e", "f"] && bent?.skippedRules == 3 && bent?.skippedOther == 2, "rules this Glow can't use: \(bent?.rules.map(\.id) ?? []) \(bent?.skippedRules ?? -1) \(bent?.skippedOther ?? -1)")
        check(bent?.rules.first?.when.value == "" && bent?.rules[1].when.ends == false && bent?.rules.last.map { $0.name.count == 60 && !$0.name.contains("\n") } == true && Array(bent?.looks.keys ?? [:].keys) == ["rule:d"], "rules aren't put right")

        refuse("a look that is text") { $0["looks"] = ["silk": "x"] }
        refuse("a look with a colour that is text") { $0["looks"] = ["silk": ["colours": ["red"]]] }
        refuse("too many looks") { $0["looks"] = Dictionary(uniqueKeysWithValues: (0...SettingsFile.mostLooks).map { ("x\($0)", [String: Any]()) }) }
        let wild = read { $0["looks"] = ["pairLight": ["strength": 1e9, "speed": 0, "colours": [["r": 1e30, "g": -4, "b": 0.5]], "effect": "../x", "glitter": 1, "controls": ["a.b": ["x": [Double]()], "../c": ["x": [1]], "d.e": ["x": [1e300]]]], "toaster": ["strength": 1.1], "plugin:../x": ["strength": 1.1]] as [String: Any] }
        let l = wild?.looks["pairLight"]
        check(wild?.looks.count == 1 && l?.strength == Look.strengths.upperBound && l?.speed == Look.speeds.lowerBound && l?.colours == [Tone(1, 0, 0.5)] && l?.effect == nil && l?.controls == ["d.e": ["x": [1e300]]], "a wild look isn't put right: \(String(describing: l))")
        check(wild?.skippedOther == 6, "what was left out of the looks isn't counted: \(wild?.skippedOther ?? -1)")

        func effect(_ id: String) -> [String: Any] { ["effect.json": #"{"format":1,"id":"\#(id)","name":"X","kind":"edge","duration":1.5}"#, "effect.metal": "x"] }
        let paths = ["../x", "..", "a/b", "/etc/x", "a..b", "x\\n", "%2e%2e", "~", ".hidden", "A", "a\\u0000b"]
        let led = read { $0["effects"] = paths.map(effect) + [effect("fine.one")] }
        check(led?.effects.map(\.id) == ["fine.one"] && led?.refused.count == paths.count, "an id that leads out of the folder: \(led?.effects.map(\.id) ?? [])")
        refuse("an effect without its code") { $0["effects"] = [["effect.json": "{}"]] }
        refuse("an effect that is a number") { $0["effects"] = [5] }
        refuse("too many effects") { $0["effects"] = (0...SettingsFile.mostEffects).map { effect("x\($0)") } }
        let twins = read { $0["effects"] = [effect("a.b"), effect("a.b"), ["effect.json": "{}", "effect.metal": ""], ["effect.json": effect("big.one")["effect.json"]!, "effect.metal": String(repeating: "x", count: 256_001)]] }
        check(twins?.effects.count == 1 && twins?.refused.count == 3, "twins, a broken and a huge effect")
        check(read { $0["new"] = [1, 2]; $0["effects"] = [effect("a.b").merging(["sound": "x"]) { a, _ in a }] }?.skippedOther == 2, "something new isn't mentioned")
    }
}
#endif
