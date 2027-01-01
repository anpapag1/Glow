// The line of light that gets shorter while a timer runs. It is there for an hour and not for a second, so nothing in it moves by
// itself: a few plain pictures along the edge, and only the one that the line's end is in is drawn again, every few seconds.
// It has a window of its own, and the other effects know nothing of it.
import AppKit

@MainActor final class TimerLine {
    /// Everything a picture depends on.
    private struct Drawn: Equatable { var path: EdgePath, scale: Double, tone: Tone, gain: Double, until: Double }
    private var panel: NSPanel?
    private var strips: [(layers: [CALayer], drawn: Drawn?)] = []
    private(set) var drawings = 0                       // for --linecost

    var isShown: Bool { panel != nil }

    /// Where it would run on a screen.
    static func path(on screen: NSScreen) -> EdgePath {
        let notch = screen.safeAreaInsets.top > 0 ? IslandController.shared?.pill(on: screen).width ?? 0 : 0
        return EdgePath(width: screen.frame.width, height: screen.frame.height, gap: notch / 2)
    }

    func show(on screen: NSScreen, part: Double, tone: Tone, gain: Double) {
        let p = panel ?? Self.makePanel(screen)
        if p.frame != screen.frame { p.setFrame(screen.frame, display: false) }
        guard let root = p.contentView?.layer else { return }
        draw(in: root, Self.path(on: screen), part: part, tone: tone, gain: gain, scale: screen.backingScaleFactor)
        if panel == nil { panel = p; p.orderFrontRegardless() }
    }

    func hide() { panel?.orderOut(nil); panel = nil; strips = [] }

    static func makePanel(_ screen: NSScreen) -> NSPanel {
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

    // MARK: drawing

    /// The left half of the edge, from the top left, and how much of the line's way is in each part of it.
    private static func parts(_ p: EdgePath) -> [(rect: CGRect, along: ClosedRange<Double>)] {
        let d = EdgePath.depth, half = p.width / 2
        let corners = (p.place(0, d).along, p.place(0, p.height - d).along)
        return [(CGRect(x: 0, y: 0, width: half, height: d), 0...corners.0), (CGRect(x: 0, y: d, width: d, height: p.height - 2 * d), corners.0...corners.1),
                (CGRect(x: 0, y: p.height - d, width: half, height: d), corners.1...p.length)]
    }

    func draw(in root: CALayer, _ path: EdgePath, part: Double, tone: Tone, gain: Double, scale: Double) {
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        if strips.isEmpty {
            strips = (0..<3).map { _ in
                let pair = [CALayer(), CALayer()]
                pair[1].transform = CATransform3DMakeScale(-1, 1, 1)         // the right half is the left one in a mirror
                pair.forEach(root.addSublayer)
                return (pair, nil)
            }
        }
        for (i, piece) in Self.parts(path).enumerated() {
            // The line's end, as far as this piece can tell.
            let until = (part * path.travel).kept(in: piece.along.lowerBound...(piece.along.upperBound + EdgePath.fade))
            let wanted = Drawn(path: path, scale: scale, tone: tone, gain: gain, until: until), r = piece.rect
            guard strips[i].drawn != wanted else { continue }
            strips[i].drawn = wanted
            let picture = until <= piece.along.lowerBound ? nil : Self.picture(r, tone, gain, scale) { [part = until / path.travel] x, y in
                let at = path.place(x, y)
                return (at.off, path.lit(at.along, part: part))
            }
            for (n, l) in strips[i].layers.enumerated() {
                l.contents = picture; l.contentsScale = scale
                l.bounds = CGRect(origin: .zero, size: r.size)
                l.position = CGPoint(x: n == 0 ? r.midX : path.width - r.midX, y: path.height - r.midY)
            }
            drawings += 1
        }
    }

    /// How strong it is, by the distance from the edge: a thin line with a faint glow.
    nonisolated private static func strength(_ off: Double) -> Double {
        let d = max(off, 0)
        return (0.60 * exp(-(d * d) / 3) + 0.18 * exp(-d / 4)) * (1 - ((d - 9) / (EdgePath.depth - 9)).kept(in: 0...1))
    }

    /// `at` says how far a point is from the edge, and how lit the line is there. The progress line is drawn with this too.
    nonisolated static func picture(_ rect: CGRect, _ tone: Tone, _ gain: Double, _ scale: Double, _ at: (Double, Double) -> (off: Double, lit: Double)) -> CGImage? {
        let w = Int((rect.width * scale).rounded()), h = Int((rect.height * scale).rounded()), fine = 16.0
        let by = (0...Int((EdgePath.depth + 1) * fine)).map { min(strength(Double($0) / fine) * gain, 0.9) * 255 }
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
