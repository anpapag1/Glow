// The tabs: which triggers are in use, and where each of them is shown. A trigger is in one tab at most, because it plays one light.
import Foundation

struct Tab: Codable, Equatable, Identifiable {
    var id: String, name = "", symbol: String, cards: [String]

    static let custom = "custom"
    /// The ones Glow comes with are called what the Mac's language calls them, until they are given a name.
    var title: String {
        if !name.isEmpty { return name }
        return switch id {
        case "wake": t("Ξύπνημα", "Waking up")
        case "connections": t("Συνδέσεις", "Connections")
        case "battery": t("Μπαταρία", "Battery")
        case Self.custom: t("Δικά μου", "Custom")
        default: t("Χωρίς όνομα", "Untitled")
        }
    }
    static let symbols = ["sunrise.fill", "cable.connector", "battery.75percent", "sparkles", "star.fill", "heart.fill", "house.fill", "briefcase.fill", "hammer.fill", "gamecontroller.fill", "music.note", "terminal.fill", "moon.fill", "bolt.fill", "person.fill", "calendar"]
}

@MainActor final class Board: ObservableObject {
    static let shared = Board()
    static let most = 20
    @Published private(set) var tabs: [Tab]

    private init() {
        let saved = Self.saved()
        tabs = saved ?? [Tab(id: "wake", symbol: "sunrise.fill", cards: [Trigger.wake]), Tab(id: "connections", symbol: "cable.connector", cards: Trigger.connections.map(\.id)),
                         Tab(id: "battery", symbol: "battery.75percent", cards: Trigger.battery.map(\.id)), Tab(id: Tab.custom, symbol: "sparkles", cards: [])]
        tidy()
    }

    private static func saved() -> [Tab]? { P.defaults.string(forKey: "tabs").flatMap { try? JSONDecoder().decode([Tab].self, from: Data($0.utf8)) } }

    func reload() { P.defaults.synchronize(); if let now = Self.saved(), now != tabs { tabs = now }; tidy(); objectWillChange.send() }

    private func keep(_ now: [Tab]) {
        tabs = now
        if let d = try? JSONEncoder().encode(now) { P.defaults.set(String(decoding: d, as: UTF8.self), forKey: "tabs") }
    }

    /// Whatever can play is in a tab, and nothing is in one that isn't there any more.
    func tidy() {
        var now = tabs
        if !now.contains(where: { $0.id == Tab.custom }) { now.append(Tab(id: Tab.custom, symbol: "sparkles", cards: [])) }
        let known = Set([Trigger.wake] + (Trigger.connections + Trigger.battery).map(\.id) + Rules.shared.all.map(\.key))
        var seen = Set<String>()
        for i in now.indices { now[i].cards = now[i].cards.filter { known.contains($0) && seen.insert($0).inserted } }
        for id in known.subtracting(seen).sorted() where Trigger.find(id)?.isOn == true {
            let home = Trigger.connections.contains { $0.id == id } ? "connections" : Trigger.battery.contains { $0.id == id } ? "battery" : id == Trigger.wake ? "wake" : Tab.custom
            now[now.firstIndex { $0.id == home } ?? now.firstIndex { $0.id == Tab.custom }!].cards.append(id)
        }
        if now != tabs { keep(now) }
    }

    // MARK: cards

    func tab(_ id: String) -> Tab? { tabs.first { $0.id == id } }
    func tab(of card: String) -> Tab? { tabs.first { $0.cards.contains(card) } }

    /// Puts it in a tab, out of the one it was in, and turns it on if it wasn't in use.
    func place(_ card: String, in id: String) {
        let fresh = tab(of: card) == nil
        var now = tabs
        guard let i = now.firstIndex(where: { $0.id == id }), !now[i].cards.contains(card) else { return }
        for j in now.indices { now[j].cards.removeAll { $0 == card } }
        now[i].cards.append(card)
        keep(now)
        if fresh { Trigger.find(card)?.turn(true) }
    }
    /// Out of its tab, and quiet from then on. It stays under Rules, with the light it had.
    func takeOut(_ card: String) {
        Trigger.find(card)?.turn(false)
        keep(tabs.map { var t = $0; t.cards.removeAll { $0 == card }; return t })
    }
    func move(_ card: String, by step: Int) {
        guard let i = tabs.firstIndex(where: { $0.cards.contains(card) }), let at = tabs[i].cards.firstIndex(of: card), tabs[i].cards.indices.contains(at + step) else { return }
        var now = tabs; now[i].cards.swapAt(at, at + step); keep(now)
    }

    // MARK: tabs

    @discardableResult func add(_ name: String, symbol: String = "star.fill") -> Tab? {
        guard tabs.count < Self.most else { return nil }
        let new = Tab(id: "t" + UUID().uuidString.prefix(8).lowercased(), name: Self.clean(name), symbol: symbol, cards: [])
        var now = tabs; now.insert(new, at: now.firstIndex { $0.id == Tab.custom } ?? now.count); keep(now)
        return new
    }
    func edit(_ id: String, name: String? = nil, symbol: String? = nil) {
        guard let i = tabs.firstIndex(where: { $0.id == id }) else { return }
        var now = tabs
        if let name { now[i].name = Self.clean(name) }
        if let symbol { now[i].symbol = symbol }
        if now != tabs { keep(now) }
    }
    func moveTab(_ id: String, by step: Int) {
        guard let i = tabs.firstIndex(where: { $0.id == id }), tabs.indices.contains(i + step) else { return }
        var now = tabs; now.swapAt(i, i + step); keep(now)
    }
    /// Its cards go to Custom, which is the one that always stays.
    func remove(_ id: String) {
        guard id != Tab.custom, let gone = tab(id) else { return }
        var now = tabs.filter { $0.id != id }
        if let i = now.firstIndex(where: { $0.id == Tab.custom }) { now[i].cards += gone.cards }
        keep(now)
    }
    private static func clean(_ s: String) -> String { String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
}
