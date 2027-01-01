// Saving the settings to a file and opening one, on the General page.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class SettingsMover: ObservableObject {
    static let shared = SettingsMover()

    /// A file that has been read and waits for an answer.
    struct Question {
        let name: String
        var contents: SettingsFile.Contents
        var levels: [String: Float] = [:]                    // the effects looked over so far
        var new: [SettingsFile.Added] = [], other: [SettingsFile.Added] = []
        var again = false                                    // some effects were turned away since the last answer
    }
    @Published private(set) var question: Question?
    @Published private(set) var checking: (at: Int, of: Int)?
    @Published var message: Importer.Message?
    @Published private(set) var last = Swap.last
    private var turn = 0
    /// One at a time, also after a cancelled one: two at once make each other look heavy.
    private let checks = DispatchQueue(label: "settings file", qos: .userInitiated)

    private init() {
        #if TOOLS
        if let path = P.defaults.string(forKey: "opening") { ask(URL(fileURLWithPath: path)) }      // for a picture
        #endif
    }

    private static func say(_ e: Error) -> Importer.Message { .init(text: (e as? Problem)?.text ?? e.localizedDescription, bad: true) }
    private static var types: [UTType] { [UTType(filenameExtension: SettingsFile.ending) ?? .json] }

    // MARK: saving

    func save() {
        let p = NSSavePanel()
        p.allowedContentTypes = Self.types
        p.nameFieldStringValue = t("Το Glow μου", "My Glow")
        if !Rules.shared.all.isEmpty { p.message = t("Το αρχείο έχει και τους κανόνες σου, με τα ονόματα των συσκευών και των εφαρμογών σου. Να το θυμάσαι αν το δώσεις σε άλλον.", "Your rules are in the file too, with the names of your devices and apps. Keep that in mind if you share it.") }
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            let (contents, unread) = SettingsFile.now()
            try SettingsFile.write(contents).write(to: url, options: .atomic)
            let name = url.deletingPathExtension().lastPathComponent
            message = .init(text: ([t("Αποθηκεύτηκε: «\(name)».", "Saved “\(name)”.")] + unread.map { t("Έμεινε έξω: ", "Left out: ") + $0 }).joined(separator: "\n"), bad: !unread.isEmpty)
        } catch { message = Self.say(error) }
    }

    // MARK: opening

    func choose() {
        let p = NSOpenPanel()
        p.allowedContentTypes = Self.types
        if p.runModal() == .OK, let u = p.url { ask(u) }
    }

    /// Opened from the Finder.
    func open(_ url: URL) {
        SettingsWindow.shared.show(page: "general")
        ask(url)
    }

    func ask(_ url: URL) {
        guard checking == nil else { return }
        question = nil; message = nil
        do { question = sorted(Question(name: url.deletingPathExtension().lastPathComponent, contents: try SettingsFile.read(url))) }
        catch { message = Self.say(error) }
    }

    private func sorted(_ q: Question) -> Question {
        var q = q
        let places = q.contents.effects.map { ($0, SettingsFile.place($0).now) }
        q.new = places.filter { $1 == .new }.map(\.0); q.other = places.filter { $1 == .other }.map(\.0)
        return q
    }

    func cancel() { turn += 1; checking = nil; question = nil }

    /// Looks the effects over, one after the other, and then changes everything at once.
    func replace() {
        guard let q = question, checking == nil else { return }
        let waiting = (q.new + q.other).filter { q.levels[$0.id] == nil }
        turn += 1
        question?.again = false
        look(waiting, 0, turn)
    }

    private func look(_ waiting: [SettingsFile.Added], _ i: Int, _ mine: Int) {
        guard i < waiting.count else { checking = nil; finish(); return }
        checking = (i + 1, waiting.count)
        let e = waiting[i]
        checks.async {
            let result = SettingsFile.inspect(e)
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard mine == self.turn, self.question != nil else { return }        // cancelled
                switch result {
                case .success(let level): self.question!.levels[e.id] = level
                case .failure(let p):
                    // One that hangs the graphics card is enough: the ones after it aren't tried.
                    let out = p == Inspector.hung ? Array(waiting[i...]) : [e]
                    self.question!.contents.effects.removeAll { x in out.contains { $0.id == x.id } }
                    self.question!.contents.refused += out.map { $0.id == e.id ? "\(e.name): \(p.text)" : "\($0.name): " + t("δεν ελέγχθηκε.", "it wasn't checked.") }
                    self.question!.again = true
                    if out.count > 1 { self.look(waiting, waiting.count, mine); return }
                }
                self.look(waiting, i + 1, mine)
            } }
        }
    }

    private func finish() {
        guard let q = question else { return }
        if q.again { question = sorted(q); return }          // not what was agreed to, so ask again
        question = nil
        do {
            try Swap.put(q.contents, levels: q.levels, name: q.name)
            message = nil
        } catch { message = Self.say(error) }
        last = Swap.last
    }

    func undo() {
        do { try Swap.undo(); message = .init(text: t("Όλα είναι όπως πριν.", "Everything is back as it was."), bad: false) } catch { message = Self.say(error) }
        last = Swap.last
    }

    func forget() {
        do { try Swap.forget() } catch { message = Self.say(error) }
        last = Swap.last
    }
}

/// How it went, and the way back.
struct SettingsFileNews: View {
    @ObservedObject private var mover = SettingsMover.shared

    var body: some View {
        if let m = mover.message {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: m.bad ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(m.bad ? .orange : .green)
                Text(m.text).font(.system(size: 12)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Spacer()
                close { mover.message = nil }
            }
            .newsBox()
        }
        if let last = mover.last {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("Άνοιξε το «\(last.name)», \(Self.when(last.at))", "Opened “\(last.name)”, \(Self.when(last.at))")).font(.system(size: 12)).lineLimit(1)
                    Text(t("Η αναίρεση φέρνει πίσω ό,τι είχες πριν. Όσα άλλαξες μετά χάνονται.", "Undo brings back what you had before it. What you changed since is lost.")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(t("Αναίρεση", "Undo")) { mover.undo() }.controlSize(.small)
                close { mover.forget() }
            }
            .newsBox()
        }
    }

    private static func when(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }

    private func close(_ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(t("Κλείσιμο", "Dismiss"))
    }
}

struct SettingsFilePanel: View {
    var body: some View {
        Panel {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("Οι ρυθμίσεις σου σε αρχείο", "Your settings in a file")).font(.system(size: 13))
                    Text(t("Για άλλο Mac, με κανόνες και εφέ", "For another Mac, rules and added effects too")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button(t("Αποθήκευση σε αρχείο…", "Save to a file…")) { SettingsMover.shared.save() }
                Button(t("Άνοιγμα από αρχείο…", "Open from a file…")) { SettingsMover.shared.choose() }
            }
            .controlSize(.small).frame(minHeight: 54)
        }
    }
}

/// What is in a file, before anything changes.
struct SettingsFileQuestion: View {
    let question: SettingsMover.Question
    @ObservedObject private var mover = SettingsMover.shared

    var body: some View {
        let c = question.contents
        VStack(alignment: .leading, spacing: 14) {
            Text(t("Να ανοίξει το «\(question.name)»;", "Open “\(question.name)”?")).font(.system(size: 15, weight: .semibold)).lineLimit(2)
            Panel {
                row(t("Κανόνες", "Rules"), c.rules.count, c.rules.map { $0.effect.title })
                PanelLine()
                row(t("Προσαρμοσμένα εφέ", "Customised effects"), c.looks.count, c.looks.keys.sorted().compactMap(title))
                PanelLine()
                row(t("Πρόσθετα εφέ", "Added effects"), c.effects.count, c.effects.map(\.name))
            }
            Text(t("Παίρνουν τη θέση των δικών σου ρυθμίσεων, αλλαγών και κανόνων. Όσα εφέ έχεις προσθέσει μένουν. Μετά μπορείς να το αναιρέσεις.",
                   "They take the place of your own settings, changes and rules. Effects you have added stay. You can undo it afterwards.")).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !question.other.isEmpty {
                let names = Self.some(question.other.map(\.name), 6)
                note(t("Διαφέρουν από αυτά που έχεις, και τα δικά σου θα πάνε στον Κάδο: \(names)", "Not the same as the ones you have, which will go to the Bin: \(names)"))
            }
            // A rule's name says nothing about the keys it waits for, so they're all here.
            let keys = c.rules.filter { $0.on && $0.when.kind == .shortcut }.map { Shortcut($0.when.value)?.text ?? $0.when.value }
            if !keys.isEmpty { note(t("Πλήκτρα που θα ξεκινούν κανόνες, σε όποια εφαρμογή κι αν είσαι: \(keys.joined(separator: ", "))", "Keys that will set off rules, whatever app you're in: \(keys.joined(separator: ", "))")) }
            if c.skippedRules + c.skippedOther > 0 {
                note(t("Μένουν έξω, γιατί αυτό το Glow δεν τα ξέρει: κανόνες \(c.skippedRules), άλλα \(c.skippedOther). Ίσως θέλουν νεότερη έκδοση.",
                       "Left out, because this Glow doesn't know them: rules \(c.skippedRules), other things \(c.skippedOther). They may need a newer version."))
            }
            ForEach(Array(c.refused.prefix(4).enumerated()), id: \.offset) { note(t("Μένει έξω. ", "Left out. ") + $0.element) }
            if c.refused.count > 4 { note(t("Εφέ που μένουν έξω ακόμα: \(c.refused.count - 4)", "More effects left out: \(c.refused.count - 4)")) }
            HStack(spacing: 10) {
                if let n = mover.checking {
                    ProgressView().controlSize(.small)
                    Text(t("Έλεγχος εφέ \(n.at) από \(n.of)", "Checking effect \(n.at) of \(n.of)")).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(t("Άκυρο", "Cancel")) { mover.cancel() }.keyboardShortcut(.cancelAction)
                Button(t("Αντικατάσταση", "Replace")) { mover.replace() }.buttonStyle(.borderedProminent).tint(Skin.accent).keyboardShortcut(.defaultAction).disabled(mover.checking != nil)
            }
        }
    }

    private func row(_ title: String, _ count: Int, _ names: [String]) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if !names.isEmpty { Text(Self.some(names, 4)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            Text("\(count)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
        }
        .frame(minHeight: 50)
    }

    private func note(_ s: String) -> some View {
        Label { Text(s).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }.font(.system(size: 12))
    }

    private static func some(_ names: [String], _ most: Int) -> String { names.prefix(most).joined(separator: ", ") + (names.count > most ? "…" : "") }

    /// What a look belongs to, by the name people know.
    private func title(_ look: String) -> String? {
        if look.hasPrefix("rule:") { return question.contents.rules.first { $0.key == look }?.effect.title }
        if look.hasPrefix("plugin:") { return question.contents.effects.first { "plugin:" + $0.id == look }?.name }
        return Effect.card(look)?.title ?? WakeStyle(rawValue: look)?.name
    }
}
