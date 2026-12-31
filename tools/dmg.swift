// Draws the window people see when they open the disk image. Usage: swift dmg.swift <out.tiff>
// The icons sit at (170, 190) and (470, 190) from the top left of a 640 x 400 window; dmg.py says the same.
import AppKit
import CoreImage

let W: CGFloat = 640, H: CGFloat = 400, rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, a])! }
func gradient(_ c: [CGColor], _ at: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: c as CFArray, locations: at)! }
let hues = [color(0.05, 0.88, 0.78), color(0.10, 0.52, 1.0), color(0.50, 0.28, 1.0), color(1.0, 0.24, 0.62), color(1.0, 0.56, 0.14)]
let ci = CIContext()

func picture(_ k: CGFloat) -> CGImage {
    func canvas() -> CGContext {
        let c = CGContext(data: nil, width: Int(W * k), height: Int(H * k), bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: k, y: k); return c
    }
    func blurred(_ i: CGImage, _ r: CGFloat) -> CGImage {
        let x = CIImage(cgImage: i), out = x.clampedToExtent().applyingGaussianBlur(sigma: Double(r * k))
        return ci.createCGImage(out, from: x.extent, format: .RGBA8, colorSpace: rgb)!
    }
    let all = CGRect(x: 0, y: 0, width: W, height: H)
    /// The app's light: along the bottom edge and a little way up both sides.
    func light(_ width: CGFloat) -> CGImage {
        let c = canvas(), p = CGMutablePath(), r: CGFloat = 26
        p.move(to: CGPoint(x: 0, y: H * 0.72))
        p.addArc(tangent1End: .zero, tangent2End: CGPoint(x: W, y: 0), radius: r)
        p.addArc(tangent1End: CGPoint(x: W, y: 0), tangent2End: CGPoint(x: W, y: H), radius: r)
        p.addLine(to: CGPoint(x: W, y: H * 0.72))
        c.saveGState()
        c.addPath(p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.clip()
        c.drawLinearGradient(gradient(hues, [0, 0.27, 0.5, 0.74, 1]), start: .zero, end: CGPoint(x: W, y: 0), options: [])
        c.restoreGState()
        c.setBlendMode(.destinationIn)
        c.drawLinearGradient(gradient([color(0, 0, 0), color(0, 0, 0, 0)], [0.05, 1]), start: .zero, end: CGPoint(x: 0, y: H * 0.7), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        return c.makeImage()!
    }
    /// The way from the app to the folder.
    func arrow(_ width: CGFloat) -> CGImage {
        let c = canvas(), y = H - 190, p = CGMutablePath()
        p.move(to: CGPoint(x: 268, y: y)); p.addLine(to: CGPoint(x: 372, y: y))
        p.move(to: CGPoint(x: 358, y: y + 14)); p.addLine(to: CGPoint(x: 372, y: y)); p.addLine(to: CGPoint(x: 358, y: y - 14))
        c.addPath(p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.clip()
        c.drawLinearGradient(gradient([color(0.10, 0.80, 0.90), color(0.42, 0.40, 1.0), color(1.0, 0.30, 0.66)], [0, 0.5, 1]),
                             start: CGPoint(x: 268, y: 0), end: CGPoint(x: 372, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        return c.makeImage()!
    }

    let c = canvas()
    c.drawLinearGradient(gradient([color(0.125, 0.13, 0.215), color(0.045, 0.045, 0.085)], [0, 1]), start: CGPoint(x: 0, y: H), end: .zero, options: [])
    c.setBlendMode(.plusLighter)
    let wide = light(14)
    c.setAlpha(0.8); c.draw(blurred(wide, 34), in: all)
    c.setAlpha(0.9); c.draw(blurred(wide, 9), in: all)
    c.setAlpha(1); c.setBlendMode(.normal); c.draw(light(5), in: all)
    c.setBlendMode(.plusLighter); c.draw(blurred(arrow(6), 9), in: all); c.setBlendMode(.normal)
    c.draw(arrow(4), in: all)

    // Finder writes the names in black or white, whichever the Mac is set to; this shade carries both.
    for x in [CGFloat(170), 470] {
        c.addPath(CGPath(roundedRect: CGRect(x: x - 58, y: H - 190 - 86.5, width: 116, height: 24), cornerWidth: 12, cornerHeight: 12, transform: nil))
        c.setFillColor(color(0.44, 0.45, 0.62)); c.fillPath()
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    func write(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, _ y: CGFloat) {
        let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(white: 1, alpha: alpha)])
        t.draw(at: CGPoint(x: (W - t.size().width) / 2, y: y))
    }
    write("Drag Glow to Applications", 17, .semibold, 0.95, H - 62)
    write("Σύρε το Glow στις Εφαρμογές", 13, .regular, 0.62, H - 84)
    NSGraphicsContext.restoreGraphicsState()
    return c.makeImage()!
}

let reps = [CGFloat(1), 2].map { k in
    let r = NSBitmapImageRep(cgImage: picture(k)); r.size = NSSize(width: W, height: H); return r
}
try! NSBitmapImageRep.representationOfImageReps(in: reps, using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
