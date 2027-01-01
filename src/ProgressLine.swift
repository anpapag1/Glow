// The line of light that fills the bottom edge as a job gets on. Like the timer's, nothing in it moves by itself: a row of plain
// pictures, and only the ones that the line's end is in are drawn again, when there is news.
import AppKit

@MainActor final class ProgressLine {
    /// Everything a picture depends on.
    private struct Drawn: Equatable { var size: CGSize, scale: Double, tone: Tone, gain: Double, lift: Double, what: Jobs.Line }
    private var panel: NSPanel?
    private var tiles: [(layer: CALayer, drawn: Drawn?)] = []
    private(set) var drawings = 0                       // for --jobcost

    nonisolated static let count = 8, fade = 40.0       // fade: how long the line's soft end is
    /// How far over the edge it goes while the timer's line is there too.
    nonisolated static let lift = 7.0
    nonisolated static let depth = EdgePath.depth + lift

    var isShown: Bool { panel != nil }

    func show(on screen: NSScreen, _ what: Jobs.Line, tone: Tone, gain: Double, lift: Double) {
        let p = panel ?? TimerLine.makePanel(screen)
        if p.frame != screen.frame { p.setFrame(screen.frame, display: false) }
        guard let root = p.contentView?.layer else { return }
        draw(in: root, screen.frame.size, what, tone: tone, gain: gain, lift: lift, scale: screen.backingScaleFactor)
        if panel == nil { panel = p; p.orderFrontRegardless() }
    }

    func hide() { panel?.orderOut(nil); panel = nil; tiles = [] }

    func draw(in root: CALayer, _ size: CGSize, _ what: Jobs.Line, tone: Tone, gain: Double, lift: Double, scale: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        if tiles.isEmpty { tiles = (0..<Self.count).map { _ in let l = CALayer(); root.addSublayer(l); return (l, nil) } }
        let wide = (size.width / Double(Self.count)).rounded(.up)
        for i in tiles.indices {
            let r = CGRect(x: wide * Double(i), y: size.height - Self.depth, width: min(wide, size.width - wide * Double(i)), height: Self.depth)
            // The line's end, as far as this tile can tell.
            let seen: Jobs.Line = if case .part(let p) = what { .part((p * size.width).kept(in: (r.minX - Self.fade)...r.maxX) / size.width) } else { what }
            let wanted = Drawn(size: size, scale: scale, tone: tone, gain: gain, lift: lift, what: seen)
            guard tiles[i].drawn != wanted else { continue }
            tiles[i].drawn = wanted
            let l = tiles[i].layer
            l.contents = TimerLine.picture(r, tone, gain, scale) { x, y in
                let at = Self.place(x, y, size)
                return (abs(max(at.off, 0) - lift), at.on * Self.lit(seen, x, size.width))
            }
            l.contentsScale = scale; l.bounds = CGRect(origin: .zero, size: r.size)
            l.position = CGPoint(x: r.midX, y: size.height - r.midY)
            drawings += 1
        }
    }

    /// How far a point is from the bottom edge, round the corners too, where the line goes out as they turn upwards.
    nonisolated private static func place(_ x: Double, _ y: Double, _ size: CGSize) -> (off: Double, on: Double) {
        let r = EdgePath.corner, a = r - min(x, size.width - x), b = y - size.height + r
        guard a > 0 else { return (size.height - y, 1) }
        guard b > 0 else { return (r, 0) }
        let far = (a * a + b * b).squareRoot()
        return (r - far, b * b / (far * far))
    }

    /// How lit it is there, 0 to 1.
    nonisolated static func lit(_ what: Jobs.Line, _ x: Double, _ width: Double) -> Double {
        func soft(_ k: Double) -> Double { let k = k.kept(in: 0...1); return k * k * (3 - 2 * k) }
        switch what {
        case .part(let p): return soft((p * width + fade - x) / fade)              // at nothing there is still a little of it, to say that it began
        case .busy: return 0.75 * soft((0.36 - abs(x / width - 0.5)) / 0.28)       // from the middle, so that it isn't taken for a part of something
        case .broken:                                                              // in pieces, for eyes that don't tell red from green
            let piece = 26.0, at = abs((x - width / 2).remainder(dividingBy: piece))
            return soft((9 - at) / 2 + 0.5)
        }
    }
}
