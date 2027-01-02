// A rule that is written as text: named states, each with what sets it off, and when it may play at all.
// The text is data. Nothing in it is ever run; what Glow can't see for itself comes in as a signal that someone's own script sends.
import AppKit

struct Steps: Codable, Equatable {
    struct App: Codable, Equatable { var id: String, name: String }

    /// What has to be true at that moment.
    struct Only: Codable, Equatable {
        var from: String?, to: String?       // "09:00"
        var days: [Int]?                     // 1 is Sunday, as in Calendar
        var charger: Bool?
        var front: [App]?, notFront: [App]?

        struct Moment { var date = Date(), calendar = Calendar.current, charger: Bool?, front: String? }

        /// Why it may not play now; nothing when it may.
        func against(_ m: Moment) -> String? {
            if let from, let to, Quiet.Hours(from: from, to: to).end(at: m.date, calendar: m.calendar) == nil { return t("μόνο \(from) με \(to)", "only from \(from) to \(to)") }
            if let days, !days.contains(m.calendar.component(.weekday, from: m.date)) { return t("όχι σήμερα", "not today") }
            if let charger, let now = m.charger, charger != now { return charger ? t("μόνο με φορτιστή", "only on the charger") : t("μόνο με μπαταρία", "only on battery") }
            if let front, !front.contains(where: { $0.id == m.front }) { return t("δεν είναι μπροστά: \(front.map(\.name).joined(separator: ", "))", "not in front: \(front.map(\.name).joined(separator: ", "))") }
            if let app = notFront?.first(where: { $0.id == m.front }) { return t("είναι μπροστά: \(app.name)", "\(app.name) is in front") }
            return nil
        }
    }

    struct Step: Codable, Equatable {
        var id: String                       // its name, as it was written
        var when: [When], out: [When] = []   // what brings it in, and what brings it out
        var leaves = false                   // goes out when what brought it in ends
        var again = false                    // plays until the signal is cleared
        var only: Only?
        var hasOut: Bool { leaves || !out.isEmpty }
    }

    var text: String, states: [Step], only: Only?

    /// The signals it waits for, each once.
    var signals: [String] { states.flatMap { $0.when + $0.out }.filter { $0.kind == .signal }.map(\.value).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    /// The ones that play until they are cleared.
    var cleared: [String] { states.filter(\.again).flatMap(\.when).filter { $0.kind == .signal }.map(\.value) }
    var apps: [App] { ([only] + states.map(\.only)).flatMap { ($0?.front ?? []) + ($0?.notFront ?? []) } + whens.filter(\.kind.isApp).map { App(id: $0.value, name: $0.label ?? $0.value) } }
    var whens: [When] { states.flatMap { $0.when + $0.out } }
}

extension Rule {
    /// The plain rules it comes down to. One of the simple kind is its own only part.
    var parts: [Rule] {
        guard let steps else { return [self] }
        return steps.states.enumerated().flatMap { n, s in
            (s.when.map { ($0, false) } + s.out.map { ($0, true) }).map { w, out in
                var r = Rule(id: id + "#" + s.id, name: name + " · " + s.id, on: on, when: w)
                r.untilAnswered = s.again && !out && w.repeats
                r.both = s.leaves && !out && w.hasEnd && !w.ends
                r.leaves = out; r.number = n; r.only = [steps.only, s.only].compactMap { $0 }
                return r
            }
        }
    }
    /// Why it may not play at this moment.
    @MainActor var against: String? {
        guard !only.isEmpty else { return nil }
        let now = Steps.Only.Moment(charger: onACPower(), front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        return only.lazy.compactMap { $0.against(now) }.first
    }
}

// MARK: - The text

/// Something wrong in the text, and where.
struct Mistake: Error, Equatable {
    let line: Int, text: String
    init(_ line: Int, _ el: String, _ en: String) { self.line = line; text = t(el, en) }
    var says: String { t("Γραμμή \(line): \(text)", "Line \(line): \(text)") }
}

/// JSON that remembers the order of its keys and the line everything is on, which the system's own reader doesn't tell.
struct Node {
    enum Value { case object([(key: String, line: Int, node: Node)]), list([Node]), text(String), number(Double), flag(Bool), null }
    let line: Int, value: Value

    static func read(_ s: String) throws -> Node {
        var r = Reader(Array(s.unicodeScalars))
        let n = try r.node(0)
        r.skip()
        if r.more { throw Mistake(r.line, "Περισσεύει κάτι μετά το τέλος.", "There is something after the end.") }
        return n
    }

    private struct Reader {
        let all: [Unicode.Scalar]
        var at = 0, line = 1
        init(_ all: [Unicode.Scalar]) { self.all = all }
        var more: Bool { at < all.count }

        mutating func skip() {
            while more, [" ", "\t", "\n", "\r"].contains(all[at]) { if all[at] == "\n" { line += 1 }; at += 1 }
        }
        private func wrong() -> Mistake {
            guard more else { return Mistake(line, "Το κείμενο τελειώνει στη μέση. Λείπει κάποια αγκύλη ή εισαγωγικό;", "The text ends halfway. Is a bracket or a quote missing?") }
            if "“”„«»‘’'".unicodeScalars.contains(all[at]) { return Mistake(line, "Τα εισαγωγικά θέλουν να είναι ίσια: \"", "Quotes have to be straight ones: \"") }
            return Mistake(line, "Δεν περίμενα εδώ το «\(all[at])».", "“\(all[at])” wasn't expected here.")
        }

        mutating func node(_ depth: Int) throws -> Node {
            skip()
            guard more, depth < 12 else { throw wrong() }
            let here = line
            switch all[at] {
            case "{":
                at += 1
                var fields: [(key: String, line: Int, node: Node)] = []
                skip()
                if more, all[at] == "}" { at += 1; return Node(line: here, value: .object([])) }
                while true {
                    skip()
                    let on = line
                    guard more, all[at] == "\"" else { throw wrong() }
                    let key = try string()
                    if fields.contains(where: { $0.key == key }) { throw Mistake(on, "Το «\(key)» υπάρχει δύο φορές.", "“\(key)” is there twice.") }
                    skip()
                    guard more, all[at] == ":" else { throw more ? Mistake(on, "Λείπει η άνω κάτω τελεία μετά το «\(key)».", "The colon after “\(key)” is missing.") : wrong() }
                    at += 1
                    fields.append((key, on, try node(depth + 1)))
                    if try end("}") { return Node(line: here, value: .object(fields)) }
                }
            case "[":
                at += 1
                var nodes: [Node] = []
                skip()
                if more, all[at] == "]" { at += 1; return Node(line: here, value: .list([])) }
                while true {
                    nodes.append(try node(depth + 1))
                    if try end("]") { return Node(line: here, value: .list(nodes)) }
                }
            case "\"": return Node(line: here, value: .text(try string()))
            default:
                var word = ""
                while more, all[at].isASCII, all[at].properties.isAlphabetic || "+-.0123456789".unicodeScalars.contains(all[at]) { word.unicodeScalars.append(all[at]); at += 1 }
                switch word {
                case "true": return Node(line: here, value: .flag(true))
                case "false": return Node(line: here, value: .flag(false))
                case "null": return Node(line: here, value: .null)
                default:
                    if let first = word.first, first.isNumber || first == "-", let n = Double(word), n.isFinite { return Node(line: here, value: .number(n)) }
                    throw word.isEmpty ? wrong() : Mistake(here, "Το «\(word)» θέλει εισαγωγικά.", "“\(word)” needs quotes.")
                }
            }
        }

        /// After a value: true at the closing bracket, false after a comma.
        private mutating func end(_ close: Unicode.Scalar) throws -> Bool {
            let last = line
            skip()
            guard more else { throw wrong() }
            if all[at] == close { at += 1; return true }
            guard all[at] == "," else { throw all[at] == "\"" || all[at] == "{" ? Mistake(last, "Λείπει ένα κόμμα στο τέλος της γραμμής.", "A comma is missing at the end of this line.") : wrong() }
            let comma = line
            at += 1; skip()
            if more, all[at] == close { throw Mistake(comma, "Μετά το τελευταίο δεν μπαίνει κόμμα.", "There is no comma after the last one.") }
            return false
        }

        private mutating func string() throws -> String {
            let here = line
            var s = String.UnicodeScalarView()
            at += 1
            while more, all[at] != "\"" {
                if all[at] == "\n" { break }
                if all[at] == "\\" {
                    at += 1
                    guard more else { break }
                    switch all[at] {
                    case "\"", "\\", "/": s.append(all[at])
                    case "n": s.append("\n")
                    case "t": s.append("\t")
                    case "u":
                        // As some programs write Greek. A pair of halves, for an emoji, is left out.
                        guard at + 4 < all.count, let v = UInt32(String(String.UnicodeScalarView(all[(at + 1)...(at + 4)])), radix: 16), let c = Unicode.Scalar(v) else { throw Mistake(here, "Άγνωστος χαρακτήρας \\u.", "Unknown \\u character.") }
                        s.append(c); at += 4
                    default: throw Mistake(here, "Μετά από \\ μπαίνει \" ή \\.", "After a \\ comes \" or \\.")
                    }
                } else { s.append(all[at]) }
                at += 1
            }
            guard more, all[at] == "\"" else { throw Mistake(here, "Τα εισαγωγικά δεν κλείνουν.", "These quotes don't close.") }
            at += 1
            return String(s)
        }
    }
}

// MARK: - From text to rule

/// What an app or a device is called, and the id the Mac knows it by.
@MainActor struct Names {
    var app: (String) -> (id: String, name: String)?
    var device: (String) -> (id: String, name: String)?
    var script: (String) -> (id: String, name: String)? = { _ in nil }

    /// Of this Mac. What the rule knew before still counts: a device may not be connected now.
    static func here(_ old: Steps?) -> Names {
        func same(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }
        return Names(app: { said in
            func title(_ u: URL) -> String { FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "") }
            if said.contains("."), !said.contains(" "), let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: said) { return (said, title(u)) }
            if let a = RuleForm.running.first(where: { same($0.name, said) }) { return a }
            for folder in ["/Applications", "/System/Applications", "/Applications/Utilities", "/System/Applications/Utilities", "/System/Library/CoreServices", NSHomeDirectory() + "/Applications"] where !said.contains("/") {
                let u = URL(fileURLWithPath: folder).appendingPathComponent(said + ".app")
                if let id = Bundle(url: u)?.bundleIdentifier { return (id, title(u)) }
            }
            if let a = old?.apps.first(where: { same($0.name, said) || $0.id == said }) { return (a.id, a.name) }
            return said.range(of: "^[A-Za-z0-9-]+(\\.[A-Za-z0-9_-]+)+$", options: .regularExpression) != nil ? (said, said) : nil
        }, device: { said in
            let now = USB.devices() + Headphones.current().map { ("bt:" + $0, $0) }
            if let d = now.first(where: { $0.id == said || same($0.name, said) }) { return d }
            if let w = old?.whens.first(where: { $0.kind == .device && ($0.value == said || same($0.label ?? "", said)) }) { return (w.value, w.label ?? w.value) }
            return said.hasPrefix("bt:") || said.range(of: "^[0-9a-f]{4}:[0-9a-f]{4}", options: .regularExpression) != nil ? (said, said.hasPrefix("bt:") ? String(said.dropFirst(3)) : said) : nil
        }, script: { said in
            Scripts.shared.reload()
            if let s = Scripts.shared.script(said) ?? Scripts.shared.all.first(where: { same($0.name, said) }) { return (s.id, s.name) }
            // One that was deleted keeps its place in the text, and does nothing.
            return old?.whens.first { $0.kind == .script && ($0.value == said || same($0.label ?? "", said)) }.map { ($0.value, $0.label ?? $0.value) }
        })
    }
}

extension Steps {
    static let most = 8, longest = 20_000
    static let days = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    /// To begin with in the editor.
    static let example = """
    {
      "name": "Build",
      "only_if": { "time": "09:00-18:00", "not_in_front": "FaceTime" },
      "states": {
        "running": { "when": { "signal": "build-start" } },
        "done":    { "when": { "signal": "build-ok" } },
        "failed":  { "when": { "signal": "build-failed" }, "repeat": true }
      }
    }
    """

    /// The rule that the text describes, or everything that is wrong with it.
    @MainActor static func read(_ text: String, names: Names) -> (name: String, steps: Steps?, mistakes: [Mistake]) {
        guard text.utf8.count <= longest else { return ("", nil, [Mistake(1, "Το κείμενο είναι πολύ μεγάλο.", "The text is too long.")]) }
        var r = Translator(names: names)
        do {
            let top = try Node.read(text)
            let (name, states, only) = r.rule(top)
            guard r.mistakes.isEmpty else { return (name, nil, r.mistakes.sorted { $0.line < $1.line }) }
            return (name, Steps(text: text, states: states, only: only), [])
        } catch { return ("", nil, [error as? Mistake ?? Mistake(1, "Δεν διαβάζεται.", "It can't be read.")]) }
    }
}

/// Goes on after a mistake, so that all of them are shown at once.
@MainActor private struct Translator {
    let names: Names
    var mistakes: [Mistake] = []
    typealias Field = (key: String, line: Int, node: Node)
    init(names: Names) { self.names = names }

    private mutating func wrong(_ line: Int, _ el: String, _ en: String) { mistakes.append(Mistake(line, el, en)) }

    /// The fields of an object, after saying which of them don't belong.
    private mutating func fields(_ n: Node, _ what: String, _ known: [String]) -> [String: Field] {
        guard case .object(let all) = n.value else { wrong(n.line, "Το «\(what)» θέλει { }.", "“\(what)” takes { }."); return [:] }
        for f in all where !known.contains(f.key) { wrong(f.line, "Δεν υπάρχει «\(f.key)». Εδώ μπαίνουν: \(known.joined(separator: ", ")).", "There is no “\(f.key)”. What goes here: \(known.joined(separator: ", ")).") }
        return Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })
    }
    private mutating func text(_ f: Field) -> String? {
        if case .text(let s) = f.node.value { return s.trimmingCharacters(in: .whitespaces) }
        wrong(f.line, "Το «\(f.key)» θέλει κείμενο μέσα σε εισαγωγικά.", "“\(f.key)” takes text in quotes."); return nil
    }
    private mutating func flag(_ f: Field) -> Bool? {
        if case .flag(let b) = f.node.value { return b }
        wrong(f.line, "Το «\(f.key)» θέλει true ή false.", "“\(f.key)” takes true or false."); return nil
    }
    /// One thing, or several in [ ].
    private func several(_ n: Node) -> [Node] { if case .list(let all) = n.value { all } else { [n] } }

    mutating func rule(_ top: Node) -> (String, [Steps.Step], Steps.Only?) {
        let f = fields(top, t("κανόνας", "rule"), ["name", "only_if", "states"])
        var name = ""
        if let n = f["name"] { name = text(n) ?? ""; if name.isEmpty || name.count > 60 { wrong(n.line, "Το όνομα θέλει 1 έως 60 χαρακτήρες.", "The name takes 1 to 60 characters.") } }
        else if case .object = top.value { wrong(top.line, "Λείπει το «name».", "“name” is missing.") }
        let only = f["only_if"].flatMap { self.only($0) }
        guard let all = f["states"] else {
            if case .object = top.value { wrong(top.line, "Λείπουν οι καταστάσεις: «states».", "The states are missing: “states”.") }
            return (name, [], only)
        }
        guard case .object(let some) = all.node.value else { wrong(all.line, "Το «states» θέλει { } με ένα όνομα για κάθε κατάσταση.", "“states” takes { } with a name for each state."); return (name, [], only) }
        if some.isEmpty || some.count > Steps.most { wrong(all.line, "Από 1 έως \(Steps.most) καταστάσεις.", "From 1 to \(Steps.most) states.") }
        return (name, some.compactMap { state($0) }, only)
    }

    private mutating func state(_ s: Field) -> Steps.Step? {
        // The name is part of where its look is kept.
        if s.key.range(of: "^[\\p{L}0-9](?:[\\p{L}0-9 _-]{0,28}[\\p{L}0-9])?$", options: .regularExpression) == nil || s.key == "kept" || s.key.hasSuffix("-out") {
            wrong(s.line, "Το όνομα μιας κατάστασης θέλει έως 30 γράμματα, αριθμούς, κενά και παύλες, και δεν τελειώνει σε -out.", "A state's name takes up to 30 letters, digits, spaces and dashes, and doesn't end in -out.")
        }
        let f = fields(s.node, s.key, ["when", "out", "repeat", "only_if"])
        var step = Steps.Step(id: s.key, when: [])
        if let w = f["when"] { step.when = several(w.node).compactMap { when($0) }; if case .list(let l) = w.node.value, l.isEmpty { wrong(w.line, "Το «when» είναι άδειο.", "“when” is empty.") } }
        else if case .object = s.node.value { wrong(s.line, "Από το «\(s.key)» λείπει το «when».", "“\(s.key)” has no “when”.") }
        if let o = f["out"] {
            if case .flag(let on) = o.node.value {
                step.leaves = on
                if on, !step.when.contains(where: { $0.hasEnd && !$0.ends }), !step.when.isEmpty { wrong(o.line, "Αυτό δεν έχει τέλος για να βγει. Γράψε τι το βγάζει: { \"signal\": \"…\" }.", "This has no end to go out at. Say what takes it out: { \"signal\": \"…\" }.") }
            } else { step.out = several(o.node).compactMap { when($0) } }
        }
        if let a = f["repeat"], flag(a) == true {
            step.again = true
            if !step.when.isEmpty, !step.when.contains(where: \.repeats) { wrong(a.line, "Το «repeat» πάει μόνο με «signal», «script» ή «plays», που έχουν τρόπο να σταματήσουν.", "“repeat” only goes with “signal”, “script” or “plays”, which have a way to stop.") }
        }
        if step.when.filter({ $0.kind == .every }).count + step.out.filter({ $0.kind == .every }).count > 1 { wrong(s.line, "Ένα «every» σε κάθε κατάσταση.", "One “every” in each state.") }
        step.only = f["only_if"].flatMap { self.only($0) }
        return step
    }

    private mutating func when(_ n: Node) -> When? {
        let kinds = When.Kind.allCases.map(\.rawValue), before = mistakes.count
        guard case .object(let all) = n.value else { wrong(n.line, "Το «when» γράφεται σαν { \"signal\": \"build-ok\" }.", "“when” is written like { \"signal\": \"build-ok\" }."); return nil }
        for f in all where !kinds.contains(f.key) && !["ends", "for_minutes"].contains(f.key) { wrong(f.line, "Δεν υπάρχει «\(f.key)». Υπάρχουν: \(kinds.joined(separator: ", ")).", "There is no “\(f.key)”. There are: \(kinds.joined(separator: ", ")).") }
        let said = all.filter { kinds.contains($0.key) }
        guard said.count == 1, let f = said.first, let kind = When.Kind(rawValue: f.key) else {
            if mistakes.count == before { wrong(n.line, said.isEmpty ? "Λείπει τι περιμένει, π.χ. \"signal\"." : "Ένα πράγμα σε κάθε { }. Για περισσότερα: [ { }, { } ].", said.isEmpty ? "What it waits for is missing, such as \"signal\"." : "One thing in each { }. For more: [ { }, { } ].") }
            return nil
        }
        var w = When(kind)
        if !kind.takesValue { if flag(f) == false { wrong(f.line, "Γράψε true, και για το τέλος του \"ends\": true.", "Write true, and \"ends\": true for when it ends.") } }
        else if kind == .every { if case .number(let m) = f.node.value, m == m.rounded(), abs(m) < 1e6 { w.value = String(Int(m)) } else { wrong(f.line, "Το «every» θέλει λεπτά, π.χ. 50.", "“every” takes minutes, such as 50.") } }
        else if kind == .sound, case .flag(true) = f.node.value { }                              // any output
        else if let v = text(f) {
            switch kind {
            case _ where kind.isApp:
                if let a = names.app(v) { w.value = a.id; w.label = a.name } else { wrong(f.line, "Δεν βρίσκω εφαρμογή «\(v)» σε αυτό το Mac.", "There is no app “\(v)” on this Mac.") }
            case .device:
                if let d = names.device(v) { w.value = d.id; w.label = d.name } else { wrong(f.line, "Δεν βρίσκω συσκευή «\(v)». Σύνδεσέ την πρώτα.", "There is no device “\(v)”. Connect it first.") }
            case .script:
                if let s = names.script(v) { w.value = s.id; w.label = s.name } else { wrong(f.line, "Δεν υπάρχει script «\(v)».", "There is no script “\(v)”.") }
            case .shortcut: w.value = Shortcut(v)?.value ?? v
            default: w.value = v
            }
        }
        if mistakes.count == before, let p = w.problem { wrong(f.line, p.text, p.text) }
        if let e = all.first(where: { $0.key == "ends" }), flag(e) == true {
            w.ends = true
            if !w.hasEnd { wrong(e.line, "Το «\(kind.rawValue)» δεν έχει τέλος.", "“\(kind.rawValue)” has no end.") }
        }
        if let l = all.first(where: { $0.key == "for_minutes" }) {
            if case .number(let m) = l.node.value, m == m.rounded(), (1...1440).contains(m) { w.lasts = Int(m) } else { wrong(l.line, "Το «for_minutes» θέλει 1 έως 1440.", "“for_minutes” takes 1 to 1440.") }
            if !w.hasEnd || kind == .device { wrong(l.line, "Το «\(kind.rawValue)» δεν κρατάει ώρα.", "“\(kind.rawValue)” isn't something that lasts.") }
        }
        return mistakes.count == before ? w : nil
    }

    private mutating func only(_ o: Field) -> Steps.Only? {
        let f = fields(o.node, o.key, ["time", "days", "power", "in_front", "not_in_front"])
        var only = Steps.Only()
        if let x = f["time"], let s = text(x) {
            let p = s.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if p.count == 2, let a = When(.time, p[0]).clock, let b = When(.time, p[1]).clock, a != b { only.from = p[0]; only.to = p[1] }
            else { wrong(x.line, "Η ώρα γράφεται σαν 09:00-18:00.", "The time is written like 09:00-18:00.") }
        }
        if let x = f["days"] {
            var found: [Int] = []
            for n in several(x.node) {
                guard case .text(let s) = n.value, case let p = s.lowercased().split(separator: "-", omittingEmptySubsequences: false).map({ Steps.days.firstIndex(of: $0.trimmingCharacters(in: .whitespaces)) }), (1...2).contains(p.count), let a = p[0], let b = p[p.count - 1] else {
                    wrong(n.line, "Οι μέρες γράφονται σαν \"mon-fri\" ή [\"mon\", \"sat\"].", "Days are written like \"mon-fri\" or [\"mon\", \"sat\"]."); continue
                }
                var d = a
                while true { found.append(d + 1); if d == b { break }; d = (d + 1) % 7 }
            }
            if found.isEmpty, case .list(let l) = x.node.value, l.isEmpty { wrong(x.line, "Καμία μέρα.", "No day at all.") }
            only.days = Array(Set(found)).sorted()
        }
        if let x = f["power"], let s = text(x) {
            if s == "battery" || s == "charger" { only.charger = s == "charger" } else { wrong(x.line, "Το «power» είναι battery ή charger.", "“power” is battery or charger.") }
        }
        func apps(_ key: String) -> [Steps.App]? {
            guard let x = f[key] else { return nil }
            let all = several(x.node)
            if all.isEmpty { wrong(x.line, "Λείπει η εφαρμογή.", "The app is missing.") }
            return all.compactMap { n in
                guard case .text(let s) = n.value else { wrong(n.line, "Το «\(key)» θέλει το όνομα μιας εφαρμογής.", "“\(key)” takes the name of an app."); return nil }
                guard let a = names.app(s) else { wrong(n.line, "Δεν βρίσκω εφαρμογή «\(s)» σε αυτό το Mac.", "There is no app “\(s)” on this Mac."); return nil }
                return .init(id: a.id, name: a.name)
            }
        }
        only.front = apps("in_front"); only.notFront = apps("not_in_front")
        return only
    }
}
