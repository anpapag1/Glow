// What a newer Glow saved and this one can't read stays as it was when something else is changed here. The two can be there at once:
// an AI may go on using the copy it started before an update.
import Foundation

enum Newer {
    static func read(_ text: String?) -> Any? { text.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } }
    static func text(_ v: Any) -> String? { (try? JSONSerialization.data(withJSONObject: v)).map { String(decoding: $0, as: UTF8.self) } }
    static func plain(_ v: some Encodable) -> [String: Any] { (try? JSONEncoder().encode(v)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }
    private static func part<T: Decodable>(_ type: T.Type, _ v: Any) -> T? { (try? JSONSerialization.data(withJSONObject: v)).flatMap { try? JSONDecoder().decode(type, from: $0) } }

    /// `now`, with the fields of `old` that were lost in reading it.
    static func fields(_ old: [String: Any], read: [String: Any], now: [String: Any]) -> [String: Any] {
        var now = now
        for (k, v) in old where !(v is NSNull) {
            if read[k] == nil { now[k] = v; continue }
            if let a = v as? [String: Any], let b = read[k] as? [String: Any], let c = now[k] as? [String: Any] { now[k] = fields(a, read: b, now: c) }
        }
        return now
    }

    /// The rules to save: each with what it had, and those that couldn't be read where they were.
    static func rules(_ old: Any?, _ now: [Rule]) -> [[String: Any]] {
        let old = old as? [[String: Any]] ?? []
        var all = now.map { r -> [String: Any] in
            // For something else to wait for, what belonged to the old one means nothing.
            guard let was = old.first(where: { $0["id"] as? String == r.id }), let read = part(Rule.self, was), read.when.kind == r.when.kind else { return plain(r) }
            return fields(was, read: plain(read), now: plain(r))
        }
        for (i, was) in old.enumerated() where !now.contains(where: { $0.id == was["id"] as? String }) {
            if let r = part(Rule.self, was), r.when.problem == nil { continue }          // it was read, and then removed
            all.insert(was, at: min(i, all.count))
        }
        return all
    }

    static func looks(_ old: Any?, _ now: [String: Look]) -> [String: Any] {
        let old = old as? [String: Any] ?? [:]
        var all: [String: Any] = now.mapValues { plain($0) }
        for (id, v) in old {
            guard let was = v as? [String: Any], let read = part(Look.self, was) else { if all[id] == nil { all[id] = v }; continue }
            if let n = now[id] { all[id] = fields(was, read: plain(read), now: plain(n)) }
        }
        return all
    }
}
