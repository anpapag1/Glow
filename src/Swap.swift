// Puts what a settings file has in the place of what there is, and back again.
// First a copy is made of everything that is about to change, in a folder next to the effects. As long as that folder is
// there, Undo is too, even if Glow was closed in the meantime.
import Foundation

@MainActor enum Swap {
    /// Called so because someone may come across it in the Bin.
    static var folder: URL { Plugins.folder.deletingLastPathComponent().appendingPathComponent("Before opening a settings file", isDirectory: true) }
    private static var list: URL { folder.appendingPathComponent("settings.plist") }
    private static var effects: URL { folder.appendingPathComponent("Effects", isDirectory: true) }

    /// Tells this Glow, and any other copy that is running, to read everything again. Tests keep it to themselves.
    static var tell: () -> Void = { DistributedNotificationCenter.default().postNotificationName(MCP.changed, object: nil, userInfo: nil, deliverImmediately: true) }

    /// What was opened last, and when, if it can still be undone.
    static var last: (name: String, at: Date)? { saved().map { ($0["name"] as? String ?? "", $0["at"] as? Date ?? .distantPast) } }

    private static func saved() -> [String: Any]? {
        (try? Data(contentsOf: list)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
    }

    private static var checked: [String: String] {
        get { P.defaults.dictionary(forKey: "effectsChecked") as? [String: String] ?? [:] }
        set { P.defaults.set(newValue, forKey: "effectsChecked") }
    }

    /// All of it or nothing. `levels` is what the look over said about each effect, by id.
    static func put(_ c: SettingsFile.Contents, levels: [String: Float], name: String) throws {
        var new = c.settings.mapValues(\.raw)
        if !c.looks.isEmpty { new["looks"] = String(decoding: try JSONEncoder().encode(c.looks), as: UTF8.self) }
        if !c.rules.isEmpty { new["rules"] = String(decoding: try JSONEncoder().encode(c.rules), as: UTF8.self) }
        let coming = c.effects.map { ($0, SettingsFile.place($0)) }.filter { $1.now != .same }
        do { try keep(coming.map(\.1), name) }
        catch { throw Problem("Δεν άλλαξε τίποτα, γιατί δεν κρατήθηκε αντίγραφο: \(error.localizedDescription)", "Nothing has changed, because a copy couldn't be kept: \(error.localizedDescription)") }
        do {
            for (e, _) in coming {
                let home = try Plugins.install(Data(e.json.utf8), e.metal, id: e.id)
                // Once is enough, as when one is added by hand.
                if let level = levels[e.id], let mark = try? Plugin.read(home).mark { checked[mark] = "\(level)" }
            }
        } catch {
            let why = (error as? Problem)?.text ?? error.localizedDescription
            do { try undo() } catch { throw Problem("Σταμάτησε στη μέση. Πάτησε Αναίρεση για να γυρίσουν όλα όπως ήταν. \(why)", "It stopped half way. Press Undo to put everything back as it was. \(why)") }
            throw Problem("Δεν άλλαξε τίποτα. \(why)", "Nothing has changed. \(why)")
        }
        set(new)
    }

    static func undo() throws {
        guard let old = saved() else { return }
        let fm = FileManager.default
        for name in old["effects"] as? [String] ?? [] {
            let here = Plugins.folder.appendingPathComponent(name, isDirectory: true), copy = effects.appendingPathComponent(name, isDirectory: true)
            // Someone may have worked on it since, so to the Bin with it, like anything else that is replaced.
            if fm.fileExists(atPath: here.path) { try Plugins.discard(here) }
            if fm.fileExists(atPath: copy.path) { try fm.copyItem(at: copy, to: here) }
        }
        checked.merge(old["checked"] as? [String: String] ?? [:]) { $1 }
        set(old["settings"] as? [String: Any] ?? [:])
        try forget()
    }

    /// Undo isn't needed any more.
    static func forget() throws { if FileManager.default.fileExists(atPath: folder.path) { try Plugins.discard(folder) } }

    private static func keep(_ places: [(folder: URL, now: SettingsFile.Place)], _ name: String) throws {
        let fm = FileManager.default, settings = SettingsFile.kept()
        try forget()
        do {
            try fm.createDirectory(at: effects, withIntermediateDirectories: true)
            for p in places where p.now == .other { try fm.copyItem(at: p.folder, to: effects.appendingPathComponent(p.folder.lastPathComponent)) }
            // Last, because without it there is no Undo: one that could bring back only a part would be worse than none.
            let all: [String: Any] = ["name": name, "at": Date(), "settings": settings, "checked": checked, "effects": places.map(\.folder.lastPathComponent)]
            try PropertyListSerialization.data(fromPropertyList: all, format: .xml, options: 0).write(to: list, options: .atomic)
        } catch {
            try? fm.removeItem(at: folder)                   // only the copies made a moment ago
            throw error
        }
    }

    private static func set(_ new: [String: Any]) {
        for key in SettingsFile.kept().keys where new[key] == nil { P.defaults.removeObject(forKey: key) }
        for (key, v) in new { P.defaults.set(v, forKey: key) }
        Looks.shared.reload(); Rules.shared.reload(); Plugins.shared.load()
        if Senses.shared.listening { Senses.shared.listen() }
        tell()
    }
}
