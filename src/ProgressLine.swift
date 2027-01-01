// The line of light that fills the bottom edge as a job gets on. It may be there for an hour, so nothing in it moves by itself:
// a row of plain pictures, and only the ones that the line's end is in are drawn again, when there is news. It has a window of its own,
// and the other effects know nothing of it.
import AppKit

@MainActor final class ProgressLine {
    /// Everything a picture depends on.
    private struct Drawn: Equatable { var size: CGSize, scale: Double, tone: Tone, gain: Double, what: Jobs.Line }
    private var panel: NSPanel?
    private var tiles: [(layer: CALayer, drawn: Drawn?)] = []
    private(set) var drawings = 0                       // for --jobcost

    nonisolated static let count = 8, fade = 40.0       // fade: how long the line's soft end is
    nonisolated static let corner = 12.0, depth = 14.0  // of the screen's corners, and of the line with its glow

    var isShown: Bool { panel != nil }

    func show(on screen: NSScreen, _ what: Jobs.Line, tone: Tone, gain: Double) {
        let p = panel ?? Self.makePanel(screen)
        if p.frame != screen.frame { p.setFrame(screen.frame, display: false) }
        guard let root = p.contentView?.layer else { return }
        draw(in: root, screen.frame.size, what, tone: tone, gain: gain, scale: screen.backingScaleFactor)
        if panel == nil { panel = p; p.orderFrontRegardless() }
    }

    func hide() { panel?.orderOut(nil); panel = nil; tiles = [] }

    private static func makePanel(_ screen: NSScreen) -> NSPanel {
        let p = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar                            // where the effects are, which come to the front of it
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.ignoresMouseEvents = true; p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false; p.animationBehavior = .none
        p.setAccessibilityElement(false)
        #if TOOLS
        if Tools.unseen { p.alphaValue = 0.01 }
        #endif
        p.contentView?.wantsLayer = true
        return p
    }

    func draw(in root: CALayer, _ size: CGSize, _ what: Jobs.Line, tone: Tone, gain: Double, scale: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        if tiles.isEmpty { tiles = (0..<Self.count).map { _ in let l = CALayer(); root.addSublayer(l); return (l, nil) } }
        let wide = (size.width / Double(Self.count)).rounded(.up)
        for i in tiles.indices {
            let r = CGRect(x: wide * Double(i), y: size.height - Self.depth, width: min(wide, size.width - wide * Double(i)), height: Self.depth)
            // The line's end, as far as this tile can tell.
            let seen: Jobs.Line = if case .part(let p) = what { .part((p * size.width).kept(in: (r.minX - Self.fade)...r.maxX) / size.width) } else { what }
            let wanted = Drawn(size: size, scale: scale, tone: tone, gain: gain, what: seen)
            guard tiles[i].drawn != wanted else { continue }
            tiles[i].drawn = wanted
            let l = tiles[i].layer
            l.contents = Self.picture(r, tone, gain, scale) { x, y in
                let at = Self.place(x, y, size)
                return (at.off, at.on * Self.lit(seen, x, size.width))
            }
            l.contentsScale = scale; l.bounds = CGRect(origin: .zero, size: r.size)
            l.position = CGPoint(x: r.midX, y: size.height - r.midY)
            drawings += 1
        }
    }

    /// How far a point is from the bottom edge, round the corners too, where the line goes out as they turn upwards.
    nonisolated private static func place(_ x: Double, _ y: Double, _ size: CGSize) -> (off: Double, on: Double) {
        let r = corner, a = r - min(x, size.width - x), b = y - size.height + r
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

    /// How strong it is, by the distance from the edge: a thin line with a faint glow.
    nonisolated private static func strength(_ off: Double) -> Double {
        let d = max(off, 0)
        return (0.60 * exp(-(d * d) / 3) + 0.18 * exp(-d / 4)) * (1 - ((d - 9) / (depth - 9)).kept(in: 0...1))
    }

    /// `at` says how far a point is from the edge, and how lit the line is there.
    nonisolated private static func picture(_ rect: CGRect, _ tone: Tone, _ gain: Double, _ scale: Double, _ at: (Double, Double) -> (off: Double, lit: Double)) -> CGImage? {
        let w = Int((rect.width * scale).rounded()), h = Int((rect.height * scale).rounded()), fine = 16.0
        let by = (0...Int((depth + 1) * fine)).map { min(strength(Double($0) / fine) * gain, 0.9) * 255 }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let at = at(rect.minX + (Double(x) + 0.5) / scale, rect.minY + (Double(y) + 0.5) / scale)
                let a = by[min(max(Int(at.off * fine), 0), by.count - 1)] * at.lit
                guard a > 0.5 else { continue }
                let i = (y * w + x) * 4
                px[i] = UInt8(a * tone.r); px[i + 1] = UInt8(a * tone.g); px[i + 2] = UInt8(a * tone.b); px[i + 3] = UInt8(a)
            }
        }
        guard let data = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.displayP3)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
