// Tells when the startup disk is nearly full, at an amount the person picks. macOS does have news about a full disk
// (notify_keys.h), but only at limits of its own, which come too late. So while such a rule is on, Glow asks every five minutes.
import Foundation

/// Decides which rules are due. Like BatteryRules, it holds no clock and asks nothing of the Mac.
struct SpaceRules: Equatable {
    struct Limit: Equatable { let id: String, gigabytes: Int }
    /// The rules that have played since the space last fell, with the amount they had. Saved, so that starting Glow again
    /// repeats nothing, and a fall that came while it was closed, as in an update of macOS, still gets its light.
    private(set) var told: [String: Int]
    init(_ told: [String: Int] = [:]) { self.told = told }

    /// What macOS counts as available goes up and down by itself, so it has to come back by a good part before it counts as a new fall.
    static func enough(_ gigabytes: Int) -> Int { gigabytes + max(2, gigabytes / 10) }

    /// The rules to play for, the lowest amount first. Stays the same until `played`.
    mutating func due(_ all: [Limit], free: Double) -> [Limit] {
        told = told.filter { t in all.contains { $0.id == t.key && $0.gigabytes == t.value } && free < Double(Self.enough(t.value)) }
        return all.filter { free < Double($0.gigabytes) && told[$0.id] == nil }.sorted { $0.gigabytes < $1.gigabytes }
    }
    mutating func played(_ due: [Limit]) { for l in due { told[l.id] = l.gigabytes } }
}

@MainActor final class FreeSpace {
    nonisolated static let key = "spaceTold"
    private var timer: Timer?

    init() {
        // The first look comes sooner: after a start, or to a rule that was just made.
        let t = Timer(fire: Date() + 30, interval: 5 * 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    deinit { timer?.invalidate() }

    /// No such rule is on any more. One that is turned on again starts afresh.
    static func forget() { if P.defaults.object(forKey: key) != nil { P.defaults.removeObject(forKey: key) } }

    /// A light that can't be seen now isn't lost: the disk is still full at the next look.
    private var canPlay: Bool { LivingLight.shared.hears(When.Kind.diskspace.asker) && LivingLight.shared.isIdle }

    private func look() {
        guard canPlay else { return }
        // It takes some milliseconds, and another part of macOS has to answer.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let free = Self.available() else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.found(free) } }
        }
    }

    private func found(_ free: Double) {
        guard canPlay else { return }
        let was = SpaceRules(P.defaults.dictionary(forKey: Self.key) as? [String: Int] ?? [:])
        var now = was
        let due = now.due(Rules.shared.all.filter { $0.on && $0.when.kind == .diskspace }.compactMap { r in Int(r.when.value).map { .init(id: r.id, gigabytes: $0) } }, free: free)
        // When it has fallen under several at once, the lowest speaks for all.
        if let l = due.first, Rules.shared.happened(.diskspace, "\(l.gigabytes)", only: l.id) { now.played(due) }
        if now != was { P.defaults.set(now.told, forKey: Self.key) }
    }

    /// In GB of a thousand million bytes, as macOS counts them. With what it would clear by itself when somebody needs the room, which
    /// is how the Finder and System Settings count what is available.
    nonisolated static func available() -> Double? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return nil }
        // Should macOS not know the first, it says 0.
        let bytes = v.volumeAvailableCapacityForImportantUsage.flatMap { $0 > 0 ? Double($0) : nil } ?? v.volumeAvailableCapacity.map(Double.init)
        return bytes.map { $0 / 1e9 }
    }
}
