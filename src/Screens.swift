// Which screens the light for connections, battery and rules plays on, and what each of them needs to know.
// Waking up, the lock screen and the light that crosses to another display don't ask: they are about the Mac's own screen.
import AppKit

enum Screens {
    enum Choice: String, CaseIterable { case own, pointer, all }

    /// A screen in numbers, so that any arrangement can be tried without having it.
    struct Place: Equatable { var id: UInt32, frame: CGRect, builtin = false }

    /// The first one leads; the others follow it.
    static func pick(_ choice: Choice, from all: [Place], own: Place?, pointer: CGPoint) -> [Place] {
        guard let own else { return [] }
        switch choice {
        case .own: return [own]
        case .pointer: return [all.min { away(pointer, $0.frame) < away(pointer, $1.frame) } ?? own]
        case .all: return all.reduce(into: [own]) { found, p in if !found.contains(where: { $0.frame == p.frame }) { found.append(p) } }      // a mirror would get it twice
        }
    }

    /// How far a point is from a screen. The pointer's y at the top of a screen is its maxY, which is also where the one above begins.
    private static func away(_ p: CGPoint, _ f: CGRect) -> CGFloat {
        let x = max(f.minX - p.x, p.x - (f.maxX - 1), 0), y = max(f.minY + 1 - p.y, p.y - f.maxY, 0)
        return x * x + y * y
    }

    /// The side a cable's light comes from. Only the Mac has ports, so on any other screen it comes from the edge nearest the Mac,
    /// and from both when that is the top or the bottom, or when nobody knows where the Mac stands.
    static func side(_ known: Float, on place: Place, own: Place) -> Float {
        guard place.id != own.id, known != ChargerSide.both.rawValue else { return known }
        guard own.builtin else { return ChargerSide.both.rawValue }
        let seam = Seam.on(place.frame, towards: own.frame)
        return (seam.x <= 0 ? ChargerSide.left : seam.x >= place.frame.width ? .right : .both).rawValue
    }

    /// The notch, or the top middle without one. `left` and `right` are how wide the menu bar is on either side of it.
    static func pill(in frame: CGRect, top: CGFloat, left: CGFloat?, right: CGFloat?) -> CGRect {
        var w: CGFloat = 185, mid = frame.midX
        if top > 0, let left, let right { w = frame.width - left - right; mid = frame.minX + left + w / 2 }
        let height = top > 0 ? top : 24
        return CGRect(x: mid - w / 2, y: frame.maxY - height, width: w, height: height)
    }
}

extension P {
    static let screensKey = "showOn"
    static var showOn: Screens.Choice { defaults.string(forKey: screensKey).flatMap(Screens.Choice.init) ?? .own }
}

extension LightScore.Reaction {
    /// The same news where there are no ports: the lamp on a MagSafe plug means nothing there, so green climbs both sides.
    var withoutPorts: Self { self == .charged(magSafe: true) ? .battery(.full) : self }
}

// MARK: - The real ones

@MainActor extension Screens {
    #if TOOLS
    /// Made-up screens for the tests, where the pointer is, and which of them a film fills.
    static var pretend: (all: [NSScreen], pointer: CGPoint, full: Set<UInt32>)?
    static var connected: [NSScreen] { pretend?.all ?? NSScreen.screens }
    private static var pointer: CGPoint { pretend?.pointer ?? NSEvent.mouseLocation }
    #else
    static var connected: [NSScreen] { NSScreen.screens }
    private static var pointer: CGPoint { NSEvent.mouseLocation }
    #endif

    private static func place(_ s: NSScreen) -> Place {
        let id = IslandController.displayID(s)
        return Place(id: id, frame: s.frame, builtin: s.safeAreaInsets.top > 0 || CGDisplayIsBuiltin(id) != 0)
    }

    static var hasBuiltin: Bool { connected.map(place).contains(where: \.builtin) }

    private static func chosen() -> [NSScreen] {
        let all = connected
        return pick(P.showOn, from: all.map(place), own: IslandController.shared?.lightScreen.map(place), pointer: pointer)
            .compactMap { p in all.first { IslandController.displayID($0) == p.id } }
    }

    /// Lit, and not showing a film. Each screen answers for itself.
    private static func free(_ s: NSScreen) -> Bool {
        let id = IslandController.displayID(s)
        #if TOOLS
        if let pretend { return !pretend.full.contains(id) }
        #endif
        return CGDisplayIsAsleep(id) == 0 && !(P.quietFullScreen && FullScreen.isActive(on: s))
    }

    /// Nobody would see it, or it would be in the way, on every screen it would play on.
    static var hidden: Bool { hidden() }
    private static func hidden(own: Bool = false) -> Bool { LockCards.isLocked || LockCards.isAway || !(own ? IslandController.shared?.lightScreen.map { [$0] } ?? [] : chosen()).contains(where: free) }
    /// Also when a call or the quiet hours hold this back; see Busy. `own` is for what only ever plays on the Mac's own screen.
    static func quiet(for who: Quiet.Asker = .passing, own: Bool = false) -> Bool { hidden(own: own) || Busy.shared.answer(who) != .play }

    /// Where it plays now. What someone asks for by hand plays even if all of them are taken.
    static func now() -> [NSScreen] {
        let all = chosen()
        guard all.count > 1 else { return all }
        let some = all.filter(free)
        return some.isEmpty ? all : some
    }

    static func isOwn(_ s: NSScreen) -> Bool { IslandController.shared?.lightScreen.map(IslandController.displayID) == IslandController.displayID(s) }

    static func side(_ known: Float, on s: NSScreen) -> Float {
        guard let own = IslandController.shared?.lightScreen else { return known }
        return side(known, on: place(s), own: place(own))
    }
}
