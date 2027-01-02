// "When this happens, play that." A rule picks from the things below. The only thing that runs for one is a script the
// person allowed; see Scripts.
// What it plays, and in which colours, is kept in Looks like any other card's, under "rule:<id>".
import AppKit

struct When: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case signal, script, device, app, window, front, plays, awake, shortcut, camera, microphone, sound, internet, wifi, vpn, lowpower, heat, capslock, time, every
        case steps                       // written as text, and in Rule.steps. An older Glow can't read it, and so leaves it as it is
        static let allCases: [Kind] = [.signal, .script, .device, .app, .window, .front, .plays, .awake, .shortcut, .camera, .microphone, .sound, .internet, .wifi, .vpn, .lowpower, .heat, .capslock, .time, .every]
        /// The rest only happen or don't; there is nothing to pick.
        var takesValue: Bool { isApp || [.signal, .script, .device, .shortcut, .sound, .time, .every].contains(self) }
        /// The value is an app's bundle id.
        var isApp: Bool { [.app, .window, .front, .plays, .awake].contains(self) }
    }
    var kind: Kind
    var value = ""                       // a signal's name, a script's id, a device's or an app's id, where the sound goes, "option+space", "18:00", or minutes
    var label: String?                   // what people call that device, app or script
    var ends = false                     // when it stops, closes or is unplugged, not when it starts
    var afterAway = false                // every so often: starts again once you've been away; see Breaks
    var lasts: Int?                      // only after it has gone on for so many minutes

    init(_ kind: Kind, _ value: String = "", label: String? = nil, ends: Bool = false) { self.kind = kind; self.value = value; self.label = label; self.ends = ends; afterAway = kind == .every }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(Kind.self, forKey: .kind), try c.decodeIfPresent(String.self, forKey: .value) ?? "", label: try c.decodeIfPresent(String.self, forKey: .label), ends: try c.decodeIfPresent(Bool.self, forKey: .ends) ?? false)
        afterAway = try c.decodeIfPresent(Bool.self, forKey: .afterAway) ?? false      // rules from 0.1.0 stay as they were
        lasts = try c.decodeIfPresent(Int.self, forKey: .lasts)
    }

    static let minutes = 5...480
    /// It can play again until something says it's over: a command for a signal, silence for an app's sound, “off” for a script.
    var repeats: Bool { kind == .signal || ((kind == .plays || kind == .script) && !ends && lasts == nil) }
    var hasEnd: Bool { ![.signal, .shortcut, .sound, .time, .every, .steps].contains(kind) }
    /// Minutes after midnight.
    var clock: Int? {
        let p = value.split(separator: ":", omittingEmptySubsequences: false)
        guard kind == .time, p.count == 2, p.allSatisfy({ (1...2).contains($0.count) && $0.allSatisfy(\.isNumber) }), let h = Int(p[0]), let m = Int(p[1]), h < 24, m < 60 else { return nil }
        return h * 60 + m
    }

    /// What is wrong with it, if anything.
    var problem: Problem? {
        switch kind {
        case .signal: value.range(of: "^[a-z0-9][a-z0-9._-]{0,39}$", options: .regularExpression) != nil && !value.hasSuffix("\n") ? nil
            : Problem("Το όνομα του σήματος θέλει μικρά λατινικά, αριθμούς, τελείες και παύλες.", "A signal's name takes lowercase letters, digits, dots and dashes.")
        case .script: value.isEmpty || value.count > 40 ? Problem("Διάλεξε script.", "Pick a script.") : nil
        case .device: value.isEmpty || value.count > 200 ? Problem("Διάλεξε συσκευή.", "Pick a device.") : nil
        case .shortcut: Shortcut(value).map { $0.value == value ? $0.problem : Problem("Η συντόμευση γράφεται σαν \($0.value).", "The shortcut is written like \($0.value).") }
            ?? Problem("Η συντόμευση γράφεται σαν option+space.", "A shortcut is written like option+space.")
        case .app, .window, .front, .plays, .awake: value.isEmpty || value.count > 200 ? Problem("Διάλεξε εφαρμογή.", "Pick an app.") : nil
        case .time: clock == nil ? Problem("Η ώρα γράφεται σαν 18:00.", "A time is written like 18:00.") : nil
        case .every: Int(value).map(Self.minutes.contains) == true ? nil : Problem("Από \(Self.minutes.lowerBound) έως \(Self.minutes.upperBound) λεπτά.", "From \(Self.minutes.lowerBound) to \(Self.minutes.upperBound) minutes.")
        case .sound: value.count > 200 ? Problem("Διάλεξε έξοδο ήχου.", "Pick a sound output.") : nil
        case .camera, .microphone, .internet, .wifi, .vpn, .lowpower, .heat, .capslock, .steps: nil
        }
    }

    /// Answers something the person did just now: late, or for the second time in a row, it would only confuse.
    var isPrompt: Bool { [.shortcut, .window, .front, .capslock].contains(kind) }

    var text: String { plain + (lasts.map { t(" και μείνει \($0) λεπτά", " and stays so for \($0) minutes") } ?? "") }
    private var plain: String {
        let what = label ?? value
        return switch kind {
        case .signal: t("Όταν έρθει το σήμα «\(value)»", "When the signal “\(value)” comes")
        case .script: ends ? t("Όταν το script «\(what)» πει ότι τέλειωσε", "When the script “\(what)” says it's over") : t("Όταν το πει το script «\(what)»", "When the script “\(what)” says so")
        case .device: ends ? t("Όταν βγει: \(what)", "When \(what) is disconnected") : t("Όταν μπει: \(what)", "When \(what) is connected")
        case .app: ends ? t("Όταν κλείσει: \(what)", "When \(what) closes") : t("Όταν ανοίξει: \(what)", "When \(what) opens")
        case .window: ends ? t("Όταν κρύβεται το παράθυρο: \(what)", "When \(what) hides its window") : t("Όταν εμφανίζεται το παράθυρο: \(what)", "When \(what) shows its window")
        case .front: ends ? t("Όταν φεύγει από μπροστά: \(what)", "When \(what) leaves the front") : t("Όταν έρχεται μπροστά: \(what)", "When \(what) comes to the front")
        case .plays: ends ? t("Όταν σταματήσει ο ήχος: \(what)", "When \(what) stops playing sound") : t("Όταν παίζει ήχο: \(what)", "When \(what) plays sound")
        case .awake: ends ? t("Όταν αφήνει το Mac να κοιμηθεί: \(what)", "When \(what) lets the Mac sleep again") : t("Όταν κρατάει ξύπνιο το Mac: \(what)", "When \(what) keeps the Mac awake")
        case .shortcut: t("Όταν πατάς \(Shortcut(value)?.text ?? value)", "When you press \(Shortcut(value)?.text ?? value)")
        case .camera: ends ? t("Όταν σβήσει η κάμερα", "When the camera goes off") : t("Όταν ανάψει η κάμερα", "When the camera comes on")
        case .microphone: ends ? t("Όταν κλείσει το μικρόφωνο", "When the microphone goes off") : t("Όταν ανοίξει το μικρόφωνο", "When the microphone comes on")
        case .sound: value.isEmpty ? t("Όταν ο ήχος πάει αλλού", "When sound moves to another device") : t("Όταν ο ήχος πάει: \(what)", "When sound moves to \(what)")
        case .internet: ends ? t("Όταν χαθεί το ίντερνετ", "When the internet drops") : t("Όταν επανέλθει το ίντερνετ", "When the internet is back")
        case .lowpower: ends ? t("Όταν κλείσει η λειτουργία χαμηλής ενέργειας", "When Low Power Mode goes off") : t("Όταν ανοίξει η λειτουργία χαμηλής ενέργειας", "When Low Power Mode comes on")
        case .heat: ends ? t("Όταν κρυώσει το Mac", "When the Mac has cooled down") : t("Όταν ζεσταθεί πολύ το Mac", "When the Mac gets very warm")
        case .capslock: ends ? t("Όταν σβήσει το Caps Lock", "When Caps Lock goes off") : t("Όταν ανάψει το Caps Lock", "When Caps Lock comes on")
        case .wifi: ends ? t("Όταν πέσει το Wi‑Fi", "When Wi‑Fi drops") : t("Όταν συνδεθεί το Wi‑Fi", "When Wi‑Fi connects")
        case .vpn: ends ? t("Όταν πέσει το VPN", "When the VPN drops") : t("Όταν συνδεθεί το VPN", "When the VPN connects")
        case .time: t("Κάθε μέρα, ώρα \(value)", "Every day at \(value)")
        case .every: t("Κάθε \(value) λεπτά", "Every \(value) minutes")
        case .steps: ""
        }
    }
}

struct Rule: Codable, Equatable, Identifiable {
    var id: String, name: String, on = true, when: When
    var untilAnswered = false            // for signals, scripts and an app's sound: plays again until it is cleared or over; see Answers
    var both = false                     // when it starts and when it ends, each a state of its own
    var byProject = false                // for signals: in the project's colour, if it came with one, and not the rule's own
    var steps: Steps?                    // for one that is written as text
    // Only in the parts of such a rule; see parts.
    var leaves = false, number: Int?, only: [Steps.Only] = []

    private enum CodingKeys: String, CodingKey { case id, name, on, when, untilAnswered, both, byProject, steps }

    init(id: String, name: String, on: Bool = true, when: When) { self.id = id; self.name = name; self.on = on; self.when = when }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name), on: try c.decode(Bool.self, forKey: .on), when: try c.decode(When.self, forKey: .when))
        untilAnswered = try c.decodeIfPresent(Bool.self, forKey: .untilAnswered) ?? false
        byProject = try c.decodeIfPresent(Bool.self, forKey: .byProject) ?? false
        both = try c.decodeIfPresent(Bool.self, forKey: .both) ?? false
        steps = when.kind == .steps ? try c.decode(Steps.self, forKey: .steps) : nil
    }
    /// One that is written as text.
    init(id: String, name: String, on: Bool = true, steps: Steps) { self.init(id: id, name: name, on: on, when: When(.steps)); self.steps = steps }
    var key: String { "rule:" + id }
    /// What a rule plays until it is given a light of its own: the string, in turquoise, and its way out at the end of what it waited for.
    static let light = LightScore.Reaction.usb(kind: .audio, out: false), goodbye = LightScore.Reaction.usb(kind: .audio, out: true)
    static let colours = [Tone(0.05, 0.85, 0.80), Tone(0.30, 0.95, 0.90)]
    /// What it waits for, in words.
    var says: String { steps.map { s in s.states.count == 1 ? s.states[0].when.map(\.text).joined(separator: "  ·  ") : t("\(s.states.count) καταστάσεις, με κείμενο", "\(s.states.count) states, written as text") } ?? plain }
    private var plain: String { both && when.hasEnd ? "\(when.label ?? RuleForm.title(when.kind)): \(RuleForm.starts(when.kind)) + \(RuleForm.ends(when.kind))" : when.text }
    var effect: Effect {
        Effect(id: key, title: name.isEmpty ? when.text : name, note: steps == nil ? when.text : says, tint: Skin.accent, poster: 1.10, into: Self.light, out: nil)
    }
}

@MainActor final class Rules: ObservableObject {
    static let shared = Rules()
    static let most = 50, pause = 5.0                        // seconds before the same rule may play again
    @Published private(set) var all: [Rule]
    /// What all of them come down to: see Rule.parts. This is what the Mac is listened to for.
    var parts: [Rule] { all.flatMap(\.parts) }
    private var lasting: [String: DispatchWorkItem] = [:]
    private(set) var lasted: Set<String> = []
    static var minute = 60.0
    private var played: [String: Date] = [:], waiting: Set<String> = [], deviceAt = Date.distantPast

    private init() { all = Self.saved() }

    private static func saved() -> [Rule] {
        // One that can't be read, from a newer Glow say, doesn't take the rest with it.
        struct Maybe: Decodable { let rule: Rule?; init(from d: Decoder) throws { rule = try? Rule(from: d) } }
        let read = P.defaults.string(forKey: "rules").flatMap { try? JSONDecoder().decode([Maybe].self, from: Data($0.utf8)) } ?? []
        return read.compactMap(\.rule).filter { $0.when.problem == nil }
    }

    func reload() { P.defaults.synchronize(); let now = Self.saved(); if now != all { all = now } }

    private func keep(_ now: [Rule]) {
        all = now
        if let s = Newer.text(Newer.rules(Newer.read(P.defaults.string(forKey: "rules")), now)) { P.defaults.set(s, forKey: "rules") }
        if Senses.shared.listening { Senses.shared.listen() }
        Board.shared.tidy()
    }

    func rule(_ id: String) -> Rule? { all.first { $0.id == id } }

    /// Adds it, at the end unless told where, or puts it in place of the one with its id.
    func set(_ r: Rule, at place: Int? = nil) throws {
        if let p = r.when.problem { throw p }
        var r = r
        if !r.when.repeats { r.untilAnswered = false }
        if r.when.kind != .signal { r.byProject = false }
        if !r.when.hasEnd { r.both = false }
        reload()                         // an AI may have changed them a moment ago
        if let i = all.firstIndex(where: { $0.id == r.id }) { var n = all; n[i] = r; keep(n); return }
        guard all.count < Self.most else { throw Problem("Έως \(Self.most) κανόνες.", "No more than \(Self.most) rules.") }
        var n = all; n.insert(r, at: min(place ?? n.count, n.count)); keep(n)
    }

    /// The same for one that is written as text: a new one, or in place of the one with this id.
    @discardableResult func set(text: String, id: String? = nil) throws -> Rule {
        reload()
        let old = id.flatMap(rule), read = Steps.read(text, names: .here(old?.steps))
        guard let steps = read.steps else { throw read.mistakes.first ?? Mistake(1, "Δεν διαβάζεται.", "It can't be read.") }
        let new = Rule(id: id ?? newID(), name: read.name, on: old?.on ?? true, steps: steps)
        try set(new)
        guard let old else { return new }
        // What a state was given stays with it under a new name, and goes with one that is gone.
        let looks = Looks.shared, now = Trigger(new).halves.map(\.key)
        if let was = old.steps?.states, was.count == steps.states.count {
            for (a, b) in zip(Trigger(old).halves, Trigger(new).halves) where a.key != b.key && a.out == b.out && !now.contains(a.key) && !Trigger(old).halves.contains(where: { $0.key == b.key }) {
                looks[b.key] = looks[a.key]; looks[b.key + "#kept"] = looks[a.key + "#kept"]
            }
        }
        for s in Trigger(old).halves where !now.contains(s.key) { looks[s.key] = Look(); looks[s.key + "#kept"] = Look() }
        return new
    }

    func remove(_ id: String) {
        reload()
        keep(all.filter { $0.id != id })
        Looks.shared.clear("rule:" + id)
    }

    func newID() -> String { "r" + UUID().uuidString.prefix(8).lowercased() }

    // MARK: when something happens

    /// The rules this wakes.
    func matching(_ kind: When.Kind, _ value: String = "", ends: Bool = false) -> [Rule] {
        let fit = parts.filter { r in r.on && r.when.lasts == nil && (r.when.ends == ends || r.both) && Self.fits(r, kind, value) && r.against == nil }
        // Where one signal ends a state and begins another, the new one is what there is to see.
        return fit.filter { !$0.leaves } + fit.filter(\.leaves)
    }
    private static func fits(_ r: Rule, _ kind: When.Kind, _ value: String) -> Bool {
        r.when.kind == kind && (r.when.value == value || !kind.takesValue || (kind == .sound && r.when.value.isEmpty))
    }
    /// The same part as it is now, if it is still there and on.
    private func now(_ r: Rule) -> Rule? { parts.first { $0.id == r.id && $0.when == r.when && $0.leaves == r.leaves && $0.on } }
    /// Which of its rule's states a card is, when there are several.
    func number(_ card: String) -> Int? { card.hasPrefix("rule:") && card.contains("#") ? parts.first { $0.key == card }.flatMap { p in (rule(Looks.base(p.id))?.steps?.states.count ?? 0) > 1 ? p.number : nil } : nil }
    /// The part that plays every so often.
    func every(_ id: String) -> Rule? { parts.first { $0.id == id && $0.when.kind == .every } }

    /// For the ones that wait until it has gone on for a while. Time asleep doesn't count.
    func count(_ kind: When.Kind, _ value: String, ends: Bool) {
        for r in parts where r.on && Self.fits(r, kind, value) {
            guard let minutes = r.when.lasts, case let id = r.id + " \(kind) \(r.when.value) \(r.when.ends) \(minutes) \(r.leaves)" else { continue }
            lasting.removeValue(forKey: id)?.cancel()
            if ends == r.when.ends {
                let work = DispatchWorkItem { MainActor.assumeIsolated {
                    self.lasting[id] = nil
                    // It may have ended while nothing was heard, just after waking up.
                    // A script that no longer runs says nothing, and nothing is not enough.
                    guard let r = self.now(r), r.when.kind == .script ? Senses.shared.says(r.when) == true : Senses.shared.says(r.when) != false, r.against == nil else { return }
                    self.lasted.insert(id); self.start(r, out: r.leaves)
                } }
                lasting[id] = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(minutes) * Self.minute, execute: work)
            } else if lasted.remove(id) != nil, r.both, r.against == nil { start(r, out: true) }
        }
    }

    /// Whether it played a moment ago. A device that goes in again is news every time.
    func rests(_ r: Rule, out: Bool = false, at now: Date = Date()) -> Bool {
        r.when.kind != .device && played[out ? r.id + "#out" : r.id].map { (0..<(r.when.isPrompt ? 1 : Self.pause)).contains(now.timeIntervalSince($0)) } == true
    }
    func note(_ id: String, at now: Date = Date()) { played[id] = now }

    /// Plays the first rule that fits; two at once would only cover each other.
    /// True if a rule has it in hand, even if it is waiting for its turn or has only just played.
    @discardableResult
    func happened(_ kind: When.Kind, _ value: String = "", ends: Bool = false, side: Float = 2, hue: Int? = nil, only id: String? = nil) -> Bool {
        if id == nil { count(kind, value, ends: ends) }
        guard let r = matching(kind, value, ends: ends).first(where: { id == nil || $0.id == id }) else { return false }
        return start(r, side: side, hue: hue, out: r.leaves || (r.both && ends))
    }

    @discardableResult
    private func start(_ r: Rule, side: Float = 2, hue: Int? = nil, out: Bool) -> Bool {
        let kind = r.when.kind
        if Busy.shared.keeps(r, hue: hue) { return true }
        // A device with a rule of its own never gets the light for every device instead, even when the rule can't play now.
        guard LivingLight.shared.hears(kind.asker) else { return kind == .device }
        if kind == .device { deviceAt = Date() }
        guard !waiting.contains(r.id), !rests(r, out: out) else { return true }
        waiting.insert(r.id)
        let go: @MainActor () -> Void = { self.attempt(r, side: side, hue: hue, out: out, tries: r.when.isPrompt ? 1 : Self.tries) }
        if let pick = Looks.shared[r.key].effect, pick.hasPrefix("plugin:"), Plugins.shared.plugin(pick) == nil { Plugins.shared.whenRead(go) } else { go() }
        return true
    }

    /// Waits for whatever is on screen to end: up to four and a half seconds, which the longest of Glow's own lights take at the slow speed.
    static let tries = 16
    private func attempt(_ r: Rule, side: Float, hue: Int?, out: Bool = false, tries: Int) {
        if Busy.shared.keeps(r, hue: hue) { waiting.remove(r.id); return }          // a call began meanwhile
        // It may have been turned off, changed or deleted while it waited.
        guard tries > 0, let now = now(r), LivingLight.shared.hears(r.when.kind.asker) else { waiting.remove(r.id); return }
        if LivingLight.shared.play(now, side: side, tones: now.byProject ? hue.map(Project.tones) : nil, out: out) { waiting.remove(r.id); note(out ? r.id + "#out" : r.id); Breaks.shared.played(now); return }
        guard tries > 1 else { waiting.remove(r.id); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { MainActor.assumeIsolated { self.attempt(r, side: side, hue: hue, out: out, tries: tries - 1) } }
    }

    /// One that waited for a call to end.
    func playLate(_ r: Rule, hue: Int?) {
        if waiting.insert(r.id).inserted { attempt(r, side: 2, hue: hue, out: r.leaves, tries: Self.tries) }
    }

    /// A network adapter brings a network too, a little later. A rule for the adapter speaks for both.
    var deviceJustPlayed: Bool { (0..<6).contains(Date().timeIntervalSince(deviceAt)) }
}
