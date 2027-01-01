// What Glow can do in Apple's Shortcuts, and so from Siri, Spotlight and a shortcut's automation.
// macOS starts Glow if it isn't open, and runs these inside it. It finds them in Metadata.appintents, which tools/actions.sh
// makes from this file. That reads the text rather than running it, so: one declaration to a line, plain text and no t() in
// titles, and its Greek in assets/el.strings. Shortcuts people have made refer to the names of these types, so they have to stay.
import AppIntents

struct PlayEffect: AppIntent {
    static let title: LocalizedStringResource = "Play an effect"
    static let description = IntentDescription("Plays one of Glow's effects, as you have set it. Nothing is shown while Glow is staying quiet, as in full screen.")
    @Parameter(title: "Effect")
    var effect: EffectChoice
    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$effect)") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        await Actions.ready()
        return .result(value: Actions.outcome(try await Actions.play(effect.id)))
    }
}

struct SendSignal: AppIntent {
    static let title: LocalizedStringResource = "Send a signal"
    static let description = IntentDescription("Sets off the rule in Glow that waits for this signal.")
    @Parameter(title: "Signal")
    var signal: SignalChoice
    static var parameterSummary: some ParameterSummary { Summary("Send the signal \(\.$signal)") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        await Actions.ready()
        try Actions.check(signal.id, Rules.shared.all, on: P.livingLight)
        // A call may keep it for later, and then it hasn't played.
        return .result(value: Actions.outcome(Answers.shared.heard(signal.id) && LivingLight.shared.hears(.lasting)))
    }
}

struct PauseGlow: AppIntent {
    static let title: LocalizedStringResource = "Pause Glow"
    static let description = IntentDescription("Switches every effect off for a while.")
    @Parameter(title: "How long", default: .hour)
    var length: PauseLength
    static var parameterSummary: some ParameterSummary { Summary("Pause Glow \(\.$length)") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        await Actions.ready()
        Pause.shared.start(until: length.end(after: Date()))
        return .result(value: Pause.until.map { t("Παύση μέχρι \(clock($0))", "Paused until \(clock($0))") } ?? t("Σε παύση", "Paused"))
    }
}

struct ResumeGlow: AppIntent {
    static let title: LocalizedStringResource = "Resume Glow"
    static let description = IntentDescription("Switches the effects back on after a pause.")
    static var parameterSummary: some ParameterSummary { Summary("Resume Glow") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        await Actions.ready()
        Pause.shared.end()
        return .result(value: t("Τα εφέ άναψαν ξανά", "The effects are back on"))
    }
}

// MARK: - What there is to choose from

enum PauseLength: String, AppEnum {
    case hour
    case morning
    case resumed
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Length of a pause"
    static let caseDisplayRepresentations: [PauseLength: DisplayRepresentation] = [
        .hour: "for an hour",
        .morning: "until morning",
        .resumed: "until I resume it",
    ]

    func end(after now: Date) -> Date? {
        switch self {
        case .hour: now.addingTimeInterval(3600)
        case .morning: Pause.morning(after: now)
        case .resumed: nil
        }
    }
}

/// A card, a way to wake up or a rule, by the id the rest of Glow knows it by.
struct EffectChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Effect"
    static let defaultQuery = EffectChoices()
    let id: String
    let name: String
    let note: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: note.isEmpty ? nil : "\(note)") }
}

struct EffectChoices: EntityStringQuery {
    @MainActor func entities(for ids: [String]) async throws -> [EffectChoice] {
        await Actions.ready()
        return ids.compactMap { Effect.any($0).map(Actions.choice) }
    }
    @MainActor func entities(matching text: String) async throws -> IntentItemCollection<EffectChoice> {
        await Actions.ready()
        return Actions.list(Actions.effects(matching: text))
    }
    @MainActor func suggestedEntities() async throws -> IntentItemCollection<EffectChoice> {
        await Actions.ready()
        return Actions.list(Actions.effects())
    }
}

struct SignalChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Signal"
    static let defaultQuery = SignalChoices()
    let id: String
    let note: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)", subtitle: "\(note)") }
}

struct SignalChoices: EntityStringQuery {
    @MainActor func entities(for ids: [String]) async throws -> [SignalChoice] {
        await Actions.ready()
        return ids.compactMap { Actions.signal($0, Rules.shared.all) }
    }
    @MainActor func entities(matching text: String) async throws -> [SignalChoice] {
        await Actions.ready()
        return Actions.signals(Rules.shared.all, matching: text)
    }
    @MainActor func suggestedEntities() async throws -> [SignalChoice] {
        await Actions.ready()
        return Actions.signals(Rules.shared.all)
    }
}

// MARK: - How they do it

/// Shortcuts shows an error's own text only if it is told where to find it.
extension Problem: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}

@MainActor enum Actions {
    /// The app says when it has set itself up.
    static var launched = false
    private static var called = false

    /// An action may be what started Glow. It waits until the menu bar item is there and the added effects have been read.
    static func ready() async {
        called = true
        for _ in 0..<50 where !launched { try? await Task.sleep(for: .milliseconds(100)) }
        await withCheckedContinuation { c in Plugins.shared.whenRead { c.resume() } }
    }

    /// For what should greet a person, and not turn up in the middle of an automation. macOS starts Glow the same way for
    /// both, so this gives an action a moment to say that it was the reason.
    static func unlessCalled(after wait: Double = 1.5, _ then: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { MainActor.assumeIsolated { if !called { then() } } }
    }

    private static func needsOn(_ on: Bool) throws {
        guard on else { throw Problem("Το Glow είναι σε παύση.", "Glow is paused.") }
    }

    /// False if it has to stay quiet just now. It waits for what is on screen to end, as long as a rule does.
    static func play(_ id: String) async throws -> Bool {
        try needsOn(P.livingLight)
        guard let e = Effect.any(id) else { throw Problem("Αυτό το εφέ δεν υπάρχει πια στο Glow.", "This effect is no longer in Glow.") }
        for _ in 0..<Rules.tries {
            guard LivingLight.shared.hears(.passing, own: e.onOwnScreen) else { return false }
            if LivingLight.shared.isIdle {
                e.play()
                if !LivingLight.shared.isIdle { return true }          // else the shaders aren't ready yet
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        return false
    }

    /// Why a signal would do nothing, if it would.
    static func check(_ signal: String, _ rules: [Rule], on: Bool) throws {
        guard waiting(rules).contains(where: { $0.when.value == signal }) else {
            throw Problem("Κανένας κανόνας δεν περιμένει το σήμα «\(signal)».", "No rule is waiting for the signal “\(signal)”.")
        }
        try needsOn(on)
    }

    static func outcome(_ played: Bool) -> String {
        played ? t("Έπαιξε", "Played") : t("Το Glow μένει ήσυχο αυτή τη στιγμή", "Glow is staying quiet just now")
    }

    // MARK: choices

    static func choice(_ e: Effect) -> EffectChoice { EffectChoice(id: e.id, name: e.title, note: e.note == e.title ? "" : e.note) }

    /// As in the settings. The rules go first: they are the person's own.
    static func effects(matching text: String = "") -> [(title: String, choices: [EffectChoice])] {
        [(t("Κανόνες", "Rules"), Rules.shared.all.map(\.effect)), (t("Συνδέσεις", "Connections"), Effect.connections),
         (t("Μπαταρία", "Battery"), Effect.battery), (Effect.timer.title, [Effect.timer] + Effect.rounds), (Effect.progress.title, [Effect.progress]), (t("Ξύπνημα", "Waking up"), Effect.wakes)]
            .map { ($0.0, $0.1.filter { text.isEmpty || $0.title.localizedStandardContains(text) }.map(choice)) }
            .filter { !$0.1.isEmpty }
    }

    static func list(_ groups: [(title: String, choices: [EffectChoice])]) -> IntentItemCollection<EffectChoice> {
        IntentItemCollection(sections: groups.map { g in IntentItemSection("\(g.title)", items: g.choices.map { IntentItem($0) }) })
    }

    private static func waiting(_ rules: [Rule]) -> [Rule] { rules.filter { $0.on && $0.when.kind == .signal } }

    /// Any name that a signal can have, so that a shortcut can be made before its rule.
    static func signal(_ name: String, _ rules: [Rule]) -> SignalChoice? {
        guard When(.signal, name).problem == nil else { return nil }
        return SignalChoice(id: name, note: waiting(rules).first { $0.when.value == name }?.effect.title ?? t("Κανένας κανόνας δεν το περιμένει ακόμα", "No rule is waiting for it yet"))
    }

    /// The signals that rules wait for, and whatever has been typed if it can be one.
    static func signals(_ rules: [Rule], matching text: String = "") -> [SignalChoice] {
        var names: [String] = []
        for r in waiting(rules) where !names.contains(r.when.value) { names.append(r.when.value) }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // A whole name leaves nothing to ask, which matters when the text comes from another action.
        if !typed.isEmpty { names = names.contains(typed) ? [typed] : names.filter { $0.contains(typed) } + [typed] }
        return names.compactMap { signal($0, rules) }
    }
}
