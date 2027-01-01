#if TOOLS
// The pictures in the README, drawn by the real effects. Run by tools/pictures.sh.
import AppKit

@MainActor enum Pictures {
    private static let rgb = CGColorSpace(name: CGColorSpace.displayP3)!
    private static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, a])! }
    private static func gradient(_ c: [CGColor]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: c as CFArray, locations: nil)! }

    private static func canvas(_ w: Int, _ h: Int) -> CGContext {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high; return c
    }
    private static func save(_ c: CGContext, _ path: String) {
        try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    private static func write(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, at p: CGPoint, centred: Bool = false, in c: CGContext) {
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(white: 1, alpha: alpha)])
        t.draw(at: CGPoint(x: centred ? p.x - t.size().width / 2 : p.x, y: p.y))
        NSGraphicsContext.restoreGraphicsState()
    }

    /// A small Mac screen with a moment of an effect on it; no moment is the bare desktop.
    private static func screen(_ moment: (LightScore.Reaction, Double)?, in r: CGRect, _ c: CGContext) {
        let k = r.width / PreviewStage.size.width, shape = CGPath(roundedRect: r, cornerWidth: 20 * k, cornerHeight: 20 * k, transform: nil)
        c.saveGState(); c.addPath(shape); c.clip()
        c.drawLinearGradient(gradient([color(0.11, 0.14, 0.27), color(0.19, 0.12, 0.28), color(0.08, 0.06, 0.14)]), start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [])
        if let moment, let image = PreviewStage.shared.image(moment.0, at: moment.1) { c.draw(image, in: r) }
        let p = PreviewStage.pill
        c.setFillColor(color(0, 0, 0))
        c.addPath(CGPath(roundedRect: CGRect(x: r.midX - p.width * k / 2, y: r.maxY - p.height * k, width: p.width * k, height: p.height * k * 2), cornerWidth: 7 * k, cornerHeight: 7 * k, transform: nil)); c.fillPath()
        c.restoreGState()
        c.addPath(shape); c.setStrokeColor(color(1, 1, 1, 0.17)); c.setLineWidth(max(1.5, 3 * k)); c.strokePath()
    }

    /// Every effect of a group side by side, as numbered frames at 30 a second.
    static func film(_ group: String, to dir: String) {
        PreviewStage.shared.adopt(LightRenderer(format: .bgra8Unorm))
        let effects = group == "wake" ? WakeStyle.allCases.map(Effect.wake) : group == "battery" ? Effect.battery : Effect.connections
        let columns = effects.count == 4 ? 2 : 3, rows = (effects.count + columns - 1) / columns
        let cell = CGSize(width: effects.count == 4 ? 460 : 384, height: effects.count == 4 ? 273 : 228), gap: CGFloat = 20, label: CGFloat = 40
        let w = Int(CGFloat(columns) * (cell.width + gap) + gap), h = Int(CGFloat(rows) * (cell.height + label + gap) + gap)
        let first = effects.map { LightScore.duration($0.into) }.max()!, second = effects.compactMap { $0.out.map(LightScore.duration) }.max() ?? 0
        let lead = group == "wake" ? 0.5 : 0.2, back = lead + first + 0.4, total = back + (second > 0 ? second + 0.3 : 0.5)
        for i in 0..<Int(total * 30) {
            let t = Double(i) / 30, c = canvas(w, h)
            c.setFillColor(color(0.063, 0.067, 0.090)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for (n, e) in effects.enumerated() {
                let r = CGRect(x: gap + CGFloat(n % columns) * (cell.width + gap), y: CGFloat(h) - gap - cell.height - CGFloat(n / columns) * (cell.height + label + gap), width: cell.width, height: cell.height)
                var m: (LightScore.Reaction, Double)?
                if t < lead { m = e.into.isWake ? (e.into, 0) : nil }
                else if t - lead < LightScore.duration(e.into) { m = (e.into, t - lead) }
                else if let out = e.out, t >= back, t - back < LightScore.duration(out) { m = (out, t - back) }
                screen(m, in: r, c)
                write(e.title, 19, .semibold, 0.92, at: CGPoint(x: r.midX, y: r.minY - 33), centred: true, in: c)
            }
            save(c, "\(dir)/\(String(format: "%04d", i)).png")
        }
    }

    static func banner(to path: String, icon: String) {
        PreviewStage.shared.adopt(LightRenderer(format: .bgra8Unorm))
        let W: CGFloat = 1600, H: CGFloat = 560, c = canvas(1600, 560)
        c.drawLinearGradient(gradient([color(0.05, 0.06, 0.13), color(0.10, 0.075, 0.19), color(0.045, 0.04, 0.09)]), start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
        let hues = [color(0.05, 0.88, 0.78), color(0.10, 0.52, 1.0), color(0.50, 0.28, 1.0), color(1.0, 0.24, 0.62), color(1.0, 0.56, 0.14)]
        let edge = canvas(1600, 560)
        edge.addPath(CGPath(rect: CGRect(x: 0, y: 0, width: W, height: H + 90), transform: nil).copy(strokingWithWidth: 14, lineCap: .butt, lineJoin: .round, miterLimit: 1)); edge.clip()
        edge.drawLinearGradient(gradient(hues), start: .zero, end: CGPoint(x: W, y: 0), options: [])
        edge.resetClip(); edge.setBlendMode(.destinationIn)
        edge.drawLinearGradient(gradient([color(0, 0, 0), color(0, 0, 0, 0)]), start: .zero, end: CGPoint(x: 0, y: H * 0.8), options: [.drawsAfterEndLocation])
        let ci = CIContext(), lit = CIImage(cgImage: edge.makeImage()!)
        c.setBlendMode(.plusLighter)
        for (blur, a) in [(44.0, 1.0), (12.0, 0.8), (0.5, 0.9)] {
            c.setAlpha(a); c.draw(ci.createCGImage(lit.clampedToExtent().applyingGaussianBlur(sigma: blur), from: lit.extent, format: .RGBA8, colorSpace: rgb)!, in: CGRect(x: 0, y: 0, width: W, height: H))
        }
        c.setAlpha(1); c.setBlendMode(.normal)

        for (r, t, x, y, w, turn) in [(LightScore.Reaction.wake(.neon), 0.62, 955, 375, 310, 0.10), (.wake(.sunrise), 0.42, 1390, 385, 310, -0.09),
                                      (.usb(kind: .storage, out: false), 0.52, 985, 165, 310, -0.07), (.wake(.ripple), 0.50, 1400, 165, 310, 0.08),
                                      (.wake(.aurora), 0.66, 1185, 270, 430, -0.03)] as [(LightScore.Reaction, Double, CGFloat, CGFloat, CGFloat, CGFloat)] {
            let size = CGSize(width: w, height: w * 380 / 640), at = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            c.saveGState(); c.translateBy(x: x, y: y); c.rotate(by: turn)
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10), blur: 34, color: color(0, 0, 0, 0.65))
            c.addPath(CGPath(roundedRect: at, cornerWidth: 12, cornerHeight: 12, transform: nil)); c.setFillColor(color(0.05, 0.05, 0.1)); c.fillPath(); c.restoreGState()
            screen((r, t), in: at, c)
            c.restoreGState()
        }

        if let image = NSImage(contentsOfFile: icon)?.cgImage(forProposedRect: nil, context: nil, hints: [.ctm: AffineTransform(scale: 8)]) { c.draw(image, in: CGRect(x: 50, y: 165, width: 250, height: 250)) }
        write("Glow", 84, .bold, 1, at: CGPoint(x: 312, y: 290), in: c)
        write("Light at the edge of your Mac.", 29, .medium, 0.92, at: CGPoint(x: 317, y: 242), in: c)
        write("6 ways to wake  ·  12 more effects  ·  menu bar app", 19, .regular, 0.62, at: CGPoint(x: 318, y: 200), in: c)
        save(c, path)
    }
}
#endif
