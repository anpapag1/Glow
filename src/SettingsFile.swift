// Everything someone has set up, in one file, for another Mac or after a clean install. It is JSON that can be read.
//
// The file may come from anyone. So nothing in it is believed: what it says goes through the same limits as what is set
// by hand, its effects through the same look over as any other, and nothing at all changes before all of it has been read.
import Foundation

@MainActor enum SettingsFile {
    nonisolated static let ending = "glowsettings"
    /// Goes up only when an older Glow would get a file wrong. New settings and new kinds of rules don't need it: they are skipped.
    static let format = 1
    static let mostBytes = 16_000_000, mostEffects = 100, mostLooks = 500, mostSettings = 200, mostControls = 100

    // MARK: what goes in

    enum Kind { case flag, number(ClosedRange<Double>), choice([Int]), text((String) -> Bool) }

    /// Every setting that comes along, besides the looks and the rules. A new one goes here or in `left`; a test sees to it.
    static let carried: [String: Kind] = [
        "intensity": .number(P.intensities), "speed": .number(0.5...2),
        "outLight": .flag, "quietFullScreen": .flag, "livingLightWake": .flag, "livingLightLocked": .flag, "livingLightDark": .flag,
        P.screensKey: .text { Screens.Choice(rawValue: $0) != nil }, "timerLine": .flag, "progressLine": .flag,
        "roundWork": .choice(Array(Rounds.Plan.works)), "roundBreak": .choice(Array(Rounds.Plan.rests)), "roundLong": .choice(Array(Rounds.Plan.longs)), "roundCount": .choice(Array(Rounds.Plan.counts)), "roundsGoOn": .flag,
        Palette.key: .text { $0 == Palette.original || Palette.ids.contains($0) },
        "quietCalls": .flag, "quietHours": .flag, "quietFrom": .text(isTime), "quietTo": .text(isTime),
        P.batteryLow: .choice(BatteryRules.Levels.lows), P.batteryCritical: .choice(BatteryRules.Levels.criticals), P.batteryFull: .choice(BatteryRules.Levels.fulls),
        "wakeStyle": .text { $0 == "rotate" || WakeStyle(rawValue: $0) != nil || isPlugin($0) },
    ]
    /// Kept as text of their own, and written in the file as what they are.
    static let parts: Set = ["looks", "rules"]
    /// What stays behind, because it's about one Mac or one moment.
    static let left: Set = [
        "livingLight", "pausedUntil", "timer",               // paused or not, and a timer that runs
        FreeSpace.key,                                       // which rules have said that this Mac's disk is filling up
        "welcomed", "page", "wakeTurn",                      // where someone is
        "effectsChecked",                                    // how this Mac's graphics card did; a file must never have a say in it
        "customize", "welcome", "draft", "seen", "opening", "notch",  // for pictures and checks by hand
    ]
    /// A card's switch is kept under the card's own id.
    static func kind(_ key: String) -> Kind? { carried[key] ?? (Effect.card(key) == nil ? nil : .flag) }

    enum Value: Encodable, Equatable {
        case flag(Bool), number(Double), text(String)
        var raw: Any { switch self { case .flag(let v): v; case .number(let v): v; case .text(let v): v } }
        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self { case .flag(let v): try c.encode(v); case .number(let v): try c.encode(v); case .text(let v): try c.encode(v) }
        }
    }

    /// An effect with its two files as they are, to the letter, so that the same one is known again.
    struct Added: Encodable, Equatable {
        let id: String, name: String, json: String, metal: String
        enum CodingKeys: String, CodingKey, CaseIterable { case json = "effect.json", metal = "effect.metal" }
    }

    struct Contents {
        var settings: [String: Value] = [:], looks: [String: Look] = [:], rules: [Rule] = [], effects: [Added] = []
        /// What this Glow can't use, most likely because a newer one wrote it.
        var skippedRules = 0, skippedOther = 0
        /// Effects that were turned away, and why.
        var refused: [String] = []
    }

    nonisolated static func isID(_ s: String) -> Bool { s.count <= 60 && fits(s, "[a-z0-9][a-z0-9-]*(\\.[a-z0-9-]+)*") }
    nonisolated private static func isPlugin(_ s: String) -> Bool { s.hasPrefix("plugin:") && isID(String(s.dropFirst(7))) }
    nonisolated private static func isTime(_ s: String) -> Bool { When(.time, s).clock != nil }
    nonisolated private static func fits(_ s: String, _ pattern: String) -> Bool { s.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil }

    // MARK: saving

    /// What is set now, and the effects that can't go along, with the reason.
    static func now() -> (contents: Contents, unread: [String]) {
        Looks.shared.reload(); Rules.shared.reload()
        var c = Contents(), unread: [String] = []
        for key in kept().keys {
            switch kind(key) {
            case .flag: c.settings[key] = .flag(P.defaults.bool(forKey: key))
            case .number(let range): let v = P.defaults.double(forKey: key); if v != 0 { c.settings[key] = .number(v.kept(in: range)) }      // 0 counts as not set
            case .choice(let all): if let v = P.defaults.object(forKey: key) as? Int, all.contains(v) { c.settings[key] = .number(Double(v)) }
            case .text(let fits): if let v = P.defaults.string(forKey: key), fits(v) { c.settings[key] = .text(v) }
            case nil: break
            }
        }
        c.rules = Rules.shared.all
        let folders = ((try? FileManager.default.contentsOfDirectory(at: Plugins.folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []).filter { $0.pathExtension == Plugins.ending }
        for f in folders.sorted(by: { $0.path < $1.path }) {
            do {
                let (json, metal, _) = try Plugin.read(f), m = try Manifest.read(json)
                guard let text = String(data: json, encoding: .utf8), isID(m.id) else { throw Problem("Το effect.json δεν είναι κείμενο UTF-8.", "effect.json isn't UTF-8 text.") }
                // Of two with one id only the first ever plays.
                if c.effects.contains(where: { $0.id == m.id }) { throw Problem("Υπάρχει ήδη εφέ με id «\(m.id)».", "There is already an effect with the id “\(m.id)”.") }
                c.effects.append(Added(id: m.id, name: m.name, json: text, metal: metal))
            } catch { unread.append("\(f.deletingPathExtension().lastPathComponent): \((error as? Problem)?.text ?? error.localizedDescription)") }
        }
        // Looks of things that are gone would only be in the way.
        for id in Looks.shared.changedIDs where belongs(id, c) { c.looks[id] = Looks.shared[id] }
        return (c, unread)
    }

    /// What this copy of Glow has saved of the above, just as it is.
    static func kept() -> [String: Any] {
        (Bundle.main.bundleIdentifier.flatMap(P.defaults.persistentDomain(forName:)) ?? [:]).filter { parts.contains($0.key) || kind($0.key) != nil }
    }

    private static func belongs(_ look: String, _ c: Contents) -> Bool {
        if look.hasPrefix("rule:") { return c.rules.contains { $0.key == look } }
        if look.hasPrefix("plugin:") { return c.effects.contains { "plugin:" + $0.id == look } }
        return Effect.card(look) != nil || WakeStyle(rawValue: look) != nil
    }

    static func write(_ c: Contents) throws -> Data {
        struct File: Encodable { let format: Int, glow: String, settings: [String: Value], looks: [String: Look], rules: [Rule], effects: [Added] }
        guard c.effects.count <= mostEffects else { throw Problem("Έως \(mostEffects) πρόσθετα εφέ χωράνε σε ένα αρχείο.", "A file holds no more than \(mostEffects) added effects.") }
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try e.encode(File(format: format, glow: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", settings: c.settings, looks: c.looks, rules: c.rules, effects: c.effects))
        _ = try read(data)                                   // better to hear now that it can't be opened than on the other Mac
        return data
    }

    // MARK: opening

    static func read(_ url: URL) throws -> Contents {
        let url = url.resolvingSymlinksInPath()
        guard let v = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true else { throw Problem("Το αρχείο δεν ανοίγει.", "The file can't be opened.") }
        guard (v.fileSize ?? 0) <= mostBytes else { throw tooMuch }
        guard let d = try? Data(contentsOf: url) else { throw Problem("Το αρχείο δεν ανοίγει.", "The file can't be opened.") }
        return try read(d)
    }

    private static var tooMuch: Problem { Problem("Το αρχείο είναι πολύ μεγάλο για ρυθμίσεις του Glow.", "The file is too big to be Glow's settings.") }
    private static func damaged(_ place: String) -> Problem {
        Problem("Το αρχείο είναι χαλασμένο: το «\(place.prefix(60))» δεν έχει σωστή τιμή. Δεν άλλαξε τίποτα.", "The file is damaged: “\(place.prefix(60))” has the wrong kind of value. Nothing has changed.")
    }

    /// All of it, or a reason why not. What a newer Glow may have added is skipped and counted.
    static func read(_ data: Data) throws -> Contents {
        guard data.count <= mostBytes else { throw tooMuch }
        // A number too large to hold reads as infinity; the second look finds those.
        guard let all = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], JSONSerialization.isValidJSONObject(all), let made = number(all["format"]), made >= 1 else {
            throw Problem("Αυτό δεν είναι αρχείο ρυθμίσεων του Glow, ή είναι χαλασμένο.", "This isn't a file of Glow's settings, or it's damaged.")
        }
        guard made == Double(format) else { throw Problem("Αυτό το αρχείο θέλει νεότερο Glow.", "This file needs a newer Glow.") }
        func part<T>(_ name: String, _ none: T, most: Int = .max, _ count: (T) -> Int) throws -> T {
            guard let v = all[name] else { return none }
            guard let v = v as? T else { throw damaged(name) }
            guard count(v) <= most else { throw Problem("Το αρχείο έχει πάρα πολλά «\(name)»: \(count(v)), με όριο \(most). Δεν άλλαξε τίποτα.", "The file has too many “\(name)”: \(count(v)), and the limit is \(most). Nothing has changed.") }
            return v
        }
        var c = Contents()
        c.skippedOther += all.keys.filter { !["format", "glow", "settings", "looks", "rules", "effects"].contains($0) }.count

        for (key, v) in try part("settings", [String: Any](), most: mostSettings, \.count) {
            switch kind(key) {
            case .flag: guard let n = v as? NSNumber, isFlag(n) else { throw damaged(key) }; c.settings[key] = .flag(n.boolValue)
            case .number(let range): guard let n = number(v) else { throw damaged(key) }; c.settings[key] = .number(n.kept(in: range))
            case .choice(let all): guard let n = number(v) else { throw damaged(key) }; if all.contains(where: { Double($0) == n }) { c.settings[key] = .number(n) } else { c.skippedOther += 1 }
            case .text(let fits): guard let s = v as? String else { throw damaged(key) }; if fits(s) { c.settings[key] = .text(s) } else { c.skippedOther += 1 }
            case nil: c.skippedOther += 1
            }
        }

        var ids: Set<String> = [], without: Set<String> = []
        for given in try part("rules", [[String: Any]](), most: Rules.most, \.count) {
            guard let id = given["id"] as? String, id.count <= 60, fits(id, "[A-Za-z0-9._-]+"), ids.insert(id).inserted, let when = given["when"] as? [String: Any], let kind = when["kind"] as? String else { throw damaged("rules") }
            guard When.Kind(rawValue: kind) != nil else { c.skippedRules += 1; without.insert("rule:" + id); continue }
            guard var r = decode(Rule.self, given) else { throw damaged("rules") }
            guard r.when.problem == nil else { c.skippedRules += 1; without.insert("rule:" + id); continue }
            c.skippedOther += unknown(given, r) + unknown(when, r.when)
            r.name = line(r.name, 60); r.when.value = line(r.when.value, 200); r.when.label = r.when.label.map { line($0, 200) }
            if !r.when.kind.takesValue { r.when.value = "" }
            if !r.when.hasEnd { r.when.ends = false }
            if r.when.kind != .every { r.when.afterAway = false }
            if r.when.kind != .signal { r.untilAnswered = false; r.byProject = false }
            c.rules.append(r)
        }

        for (i, given) in try part("effects", [[String: Any]](), most: mostEffects, \.count).enumerated() {
            guard let json = given["effect.json"] as? String, let metal = given["effect.metal"] as? String else { throw damaged("effects") }
            c.skippedOther += given.keys.filter { Added.CodingKeys(rawValue: $0) == nil }.count
            do {
                guard json.utf8.count <= 64_000, metal.utf8.count <= 256_000 else { throw Problem("Τα αρχεία του είναι πολύ μεγάλα.", "Its files are too big.") }
                let m = try Manifest.read(Data(json.utf8))
                guard isID(m.id) else { throw Problem("effect.json: το «id» δεν είναι σωστό.", "effect.json: the “id” isn't right.") }
                guard !c.effects.contains(where: { $0.id == m.id }) else { throw Problem("Υπάρχει ήδη εφέ με id «\(m.id)».", "There is already an effect with the id “\(m.id)”.") }
                c.effects.append(Added(id: m.id, name: line(m.name, 40), json: json, metal: metal))
            } catch { c.refused.append(t("Εφέ \(i + 1)", "Effect \(i + 1)") + ": " + line((error as? Problem)?.text ?? error.localizedDescription, 200)) }
        }

        for (key, v) in try part("looks", [String: Any](), most: mostLooks, \.count) {
            guard let given = v as? [String: Any], var look = decode(Look.self, given) else { throw damaged("looks") }
            if without.contains(key) { continue }
            guard isPlugin(key) || belongs(key, c) else { c.skippedOther += 1; continue }
            c.skippedOther += unknown(given, look)
            look.colours = look.colours.map { Tone($0.r.kept(in: 0...1), $0.g.kept(in: 0...1), $0.b.kept(in: 0...1)) }
            if let pick = look.effect, Effect.card(pick) == nil, !isPlugin(pick) { look.effect = nil; c.skippedOther += 1 }
            // A slider has one number and a colour three; what they may be is up to the effect, each time it plays.
            let sound = look.controls.count > mostControls ? [:] : look.controls.filter { isID($0.key) && $0.value.count <= 8 && $0.value.allSatisfy { fits($0.key, "[a-zA-Z][a-zA-Z0-9]{0,30}") && [1, 3].contains($0.value.count) } }
            c.skippedOther += look.controls.count - sound.count
            look.controls = sound
            if look != Look() { c.looks[key] = look }
        }
        return c
    }

    private static func isFlag(_ n: NSNumber) -> Bool { CFGetTypeID(n) == CFBooleanGetTypeID() }
    private static func number(_ v: Any?) -> Double? { (v as? NSNumber).flatMap { isFlag($0) || !$0.doubleValue.isFinite ? nil : $0.doubleValue } }
    private static func decode<T: Decodable>(_ type: T.Type, _ v: [String: Any]) -> T? { (try? JSONSerialization.data(withJSONObject: v)).flatMap { try? JSONDecoder().decode(type, from: $0) } }
    /// On one line and not too long, as it is shown to people.
    private static func line(_ s: String, _ most: Int) -> String { String(s.prefix(most)).components(separatedBy: .controlCharacters).joined(separator: " ") }
    /// How many fields were given that this Glow has no place for.
    private static func unknown(_ given: [String: Any], _ read: some Encodable) -> Int {
        let known = (try? JSONEncoder().encode(read)).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]
        return given.filter { known[$0.key] == nil && !($0.value is NSNull) }.count
    }

    // MARK: its effects

    enum Place { case new, same, other }

    /// The folder an effect will go in, and what is there now.
    nonisolated static func place(_ e: Added) -> (folder: URL, now: Place) {
        let f = Plugins.home(of: e.id) ?? Plugins.folder.appendingPathComponent("\(e.id).\(Plugins.ending)", isDirectory: true)
        guard FileManager.default.fileExists(atPath: f.path) else { return (f, .new) }
        guard let old = try? Plugin.read(f), old.json == Data(e.json.utf8), old.metal == e.metal else { return (f, .other) }
        return (f, .same)
    }

    /// The same look over as for one that is dropped on the settings. Takes a second or so, so not on the main thread.
    nonisolated static func inspect(_ e: Added) -> Result<Float, Problem> {
        do { return .success(try Inspector.check(Plugin.make(Manifest.read(Data(e.json.utf8)), e.metal, mark: "", folder: Plugins.folder))) }
        catch { return .failure(error as? Problem ?? Problem(error.localizedDescription, error.localizedDescription)) }
    }
}
