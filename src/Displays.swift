// Tells when another screen is connected or taken away, and where it stands next to this one.
import AppKit

/// Where two screens touch, seen from one of them: a stretch of its edge, in points from its top left.
struct Seam: Equatable {
    var x: CGFloat, y: CGFloat, half: CGFloat

    /// Frames as macOS gives them, with y growing upwards.
    static func on(_ a: CGRect, towards b: CGRect) -> Seam {
        func shared(_ a0: CGFloat, _ a1: CGFloat, _ b0: CGFloat, _ b1: CGFloat) -> (mid: CGFloat, half: CGFloat) {
            let lo = min(max(b0, a0), a1), hi = min(max(b1, a0), a1)
            return ((lo + hi) / 2, max((hi - lo) / 2, 40))
        }
        if b.minX >= a.maxX - 1 || b.maxX <= a.minX + 1 {
            let s = shared(a.minY, a.maxY, b.minY, b.maxY)
            return Seam(x: b.midX > a.midX ? a.width : 0, y: a.maxY - s.mid, half: s.half)
        }
        let s = shared(a.minX, a.maxX, b.minX, b.maxX)
        return Seam(x: s.mid - a.minX, y: b.midY > a.midY ? 0 : a.height, half: s.half)
    }

    static func right(of size: CGSize) -> Seam { Seam(x: size.width, y: size.height / 2, half: size.height * 0.35) }

    static func test() {
        let mac = CGRect(x: 0, y: 0, width: 1512, height: 982)
        for (name, other) in [("right", CGRect(x: 1512, y: -200, width: 2560, height: 1440)), ("left", CGRect(x: -1920, y: 100, width: 1920, height: 1080)),
                              ("above", CGRect(x: -500, y: 982, width: 2560, height: 1440)), ("below", CGRect(x: 200, y: -1080, width: 1920, height: 1080)),
                              ("corner", CGRect(x: 1512, y: 982, width: 1920, height: 1080))] {
            print(name, "mac:", on(mac, towards: other), "other:", on(other, towards: mac))
        }
    }
}

@MainActor final class Displays {
    static let shared = Displays()
    static let key = "light.screen"
    private var known: [CGDirectDisplayID: Seam] = [:]          // the edge of this screen each one touches
    private var settling: DispatchWorkItem?
    private var wokeAt = Date.distantPast

    func watch() {
        known = Self.outside().mapValues(Self.seam)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Displays.shared.changed() }
        }
    }

    /// Screens drop out and come back around sleep; that isn't someone connecting them.
    func woke() { wokeAt = Date() }

    /// Every screen but the Mac's own. One that mirrors it has no frame of its own.
    private static func outside() -> [CGDirectDisplayID: NSScreen?] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &n) == .success else { return [:] }
        var found: [CGDirectDisplayID: NSScreen?] = [:]
        for id in ids.prefix(Int(n)) where CGDisplayIsBuiltin(id) == 0 {
            found.updateValue(NSScreen.screens.first { IslandController.displayID($0) == id }, forKey: id)
        }
        return found
    }

    private static func seam(_ other: NSScreen?) -> Seam {
        guard let mine = IslandController.shared?.lightScreen else { return Seam(x: 0, y: 0, half: 40) }
        guard let other, other != mine else { return Seam(x: mine.frame.width / 2, y: mine.frame.height, half: mine.frame.width * 0.2) }
        return .on(mine.frame, towards: other.frame)
    }

    /// macOS reports one connection as several changes; wait for the last.
    private func changed() {
        settling?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { Displays.shared.settled() } }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func settled() {
        let now = Self.outside(), before = known
        known = now.mapValues(Self.seam)
        guard Date().timeIntervalSince(wokeAt) > 8 else { return }
        if let new = now.first(where: { before[$0.key] == nil }) {
            show(tries: 10) { self.join(new.value) }
        } else if P.outLight, let gone = before.first(where: { !now.keys.contains($0.key) }) {
            show(tries: 10) { LivingLight.shared.play(.screen(.back), seam: gone.value) }
        }
    }

    /// The same plug often brings power and USB too; their effect goes first.
    private func show(tries: Int, _ play: @escaping @MainActor () -> Void) {
        guard P.livingLight, P.bool(Self.key, true), !LivingLight.gentle, let c = IslandController.shared, !c.quietForLight, LivingLight.shared.coveredAt == nil else { return }
        if LivingLight.shared.isIdle { play(); return }
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { MainActor.assumeIsolated { self.show(tries: tries - 1, play) } }
    }

    private func join(_ other: NSScreen?) {
        guard let mine = IslandController.shared?.lightScreen else { return }
        if let other, other == mine {                          // lid closed: this is the only screen
            LivingLight.shared.play(.screen(.arrive), seam: Self.seam(nil)); return
        }
        LivingLight.shared.play(.screen(.leave), seam: Self.seam(other))
        if let other { LivingLight.far.playBeside(.screen(.arrive), on: other, seam: .on(other.frame, towards: mine.frame)) }
    }

    /// For the settings: the real screens if there are two, else a pretend one on the right.
    func demo() {
        if let other = Self.outside().values.compactMap({ $0 }).first { join(other) } else { LivingLight.shared.play(.screen(.leave)) }
    }

    func list() {
        for s in NSScreen.screens { print(IslandController.displayID(s), s.localizedName, s.frame, CGDisplayIsBuiltin(IslandController.displayID(s)) != 0 ? "own" : "\(Self.seam(s))") }
    }
}
