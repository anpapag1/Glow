// Draws the window people see when they open the disk image. Usage: swift dmg.swift <aurora.png> <out.tiff>
// The northern lights are a frame of the real effect: Glow --aurora <aurora.png>, from ./build.sh tools.
// The icons sit at (190, 270) and (530, 270) from the top left of a 720 x 460 window; dmg.py says the same.
import AppKit
import CoreImage

let W: CGFloat = 720, H: CGFloat = 460, from = CGPoint(x: 190, y: H - 270), to = CGPoint(x: 530, y: H - 270)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, a])! }
func gradient(_ c: [CGColor], _ at: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: c as CFArray, locations: at)! }
let hue: [(CGFloat, CGFloat, CGFloat)] = [(0.05, 0.88, 0.78), (0.10, 0.52, 1.0), (0.50, 0.28, 1.0), (1.0, 0.24, 0.62), (1.0, 0.56, 0.14)]
/// The app's colours, from its left edge to its right.
func shade(_ x: CGFloat, white: CGFloat = 0, _ a: CGFloat = 1) -> CGColor {
    let p = min(max(x, 0), 0.9999) * 4, i = Int(p), f = p - CGFloat(i), m = hue[i], n = hue[i + 1]
    func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { let v = a + (b - a) * f; return v + (1 - v) * white }
    return color(mix(m.0, n.0), mix(m.1, n.1), mix(m.2, n.2), a)
}
let ci = CIContext()
let aurora = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))!.cgImage!

struct Dice: RandomNumberGenerator {                     // the same picture every time
    var s: UInt64
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}

func picture(_ k: CGFloat) -> CGImage {
    var dice = Dice(s: 11)
    let all = CGRect(x: 0, y: 0, width: W, height: H)
    func layer(_ draw: (CGContext) -> Void) -> CGImage {
        let c = CGContext(data: nil, width: Int(W * k), height: Int(H * k), bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: k, y: k); c.interpolationQuality = .high; draw(c); return c.makeImage()!
    }
    func blurred(_ i: CGImage, _ r: CGFloat) -> CGImage {
        let x = CIImage(cgImage: i), out = x.clampedToExtent().applyingGaussianBlur(sigma: Double(r * k))
        return ci.createCGImage(out, from: x.extent, format: .RGBA8, colorSpace: rgb)!
    }
    /// Along the bottom edge and up both sides.
    func rim(_ width: CGFloat, white: CGFloat = 0) -> CGImage {
        layer { c in
            let p = CGMutablePath(), r: CGFloat = 26
            p.move(to: CGPoint(x: 0, y: H * 0.75))
            p.addArc(tangent1End: .zero, tangent2End: CGPoint(x: W, y: 0), radius: r)
            p.addArc(tangent1End: CGPoint(x: W, y: 0), tangent2End: CGPoint(x: W, y: H), radius: r)
            p.addLine(to: CGPoint(x: W, y: H * 0.75))
            c.saveGState(); c.addPath(p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.clip()
            c.drawLinearGradient(gradient((0...4).map { shade(CGFloat($0) / 4, white: white) }, [0, 0.25, 0.5, 0.75, 1]), start: .zero, end: CGPoint(x: W, y: 0), options: [])
            c.restoreGState(); c.setBlendMode(.destinationIn)
            c.drawLinearGradient(gradient([color(0, 0, 0), color(0, 0, 0, 0)], [0.05, 1]), start: .zero, end: CGPoint(x: 0, y: H * 0.72), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }
    /// The jump from the app to the folder.
    func path(_ t: CGFloat) -> CGPoint {
        let a = CGPoint(x: from.x + 72, y: from.y + 26), b = CGPoint(x: to.x - 72, y: to.y + 20), m = CGPoint(x: (a.x + b.x) / 2, y: a.y + 78), n = 1 - t
        return CGPoint(x: n * n * a.x + 2 * n * t * m.x + t * t * b.x, y: n * n * a.y + 2 * n * t * m.y + t * t * b.y)
    }
    func comet(_ width: CGFloat, white: CGFloat = 0) -> CGImage {
        layer { c in
            c.setLineCap(.round)
            for i in 0..<160 {
                let t = CGFloat(i) / 160
                c.setStrokeColor(shade(0.05 + 0.72 * t, white: white * t, 0.10 + 0.90 * pow(t, 1.3))); c.setLineWidth(width * (0.25 + 0.75 * t))
                c.move(to: path(t)); c.addLine(to: path(t + 1 / 160)); c.strokePath()
            }
            let tip = path(1), back = path(0.955), d = atan2(tip.y - back.y, tip.x - back.x)
            c.setStrokeColor(shade(0.77, white: white)); c.setLineWidth(width); c.setLineJoin(.round)
            func wing(_ a: CGFloat) -> CGPoint { CGPoint(x: tip.x - 17 * cos(d + a), y: tip.y - 17 * sin(d + a)) }
            c.move(to: wing(0.62)); c.addLine(to: tip); c.addLine(to: wing(-0.62)); c.strokePath()
        }
    }
    let sparks = layer { c in
        for _ in 0..<90 {
            let t = CGFloat.random(in: 0.05...0.98, using: &dice), p = path(t), far = pow(CGFloat.random(in: 0...1, using: &dice), 2.2) * 34
            let a = CGFloat.random(in: 0...(2 * .pi), using: &dice), r = CGFloat.random(in: 0.5...1.7, using: &dice)
            c.setFillColor(shade(0.05 + 0.72 * t, white: 0.55, (1 - far / 40) * (0.25 + 0.75 * t)))
            c.fillEllipse(in: CGRect(x: p.x + cos(a) * far - r, y: p.y + sin(a) * far * 0.8 - r, width: 2 * r, height: 2 * r))
        }
    }
    let rings = layer { c in
        for (r, a) in [(76, 0.60), (92, 0.32), (110, 0.15)] as [(CGFloat, CGFloat)] {
            c.saveGState()
            c.addPath(CGPath(ellipseIn: CGRect(x: from.x - r, y: from.y - r, width: 2 * r, height: 2 * r), transform: nil).copy(strokingWithWidth: 1.6, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.clip()
            c.drawLinearGradient(gradient([shade(0, a), shade(0.5, a), shade(0.75, a)], [0, 0.5, 1]), start: CGPoint(x: from.x - r, y: 0), end: CGPoint(x: from.x + r, y: 0), options: [])
            c.restoreGState()
        }
    }

    return layer { c in
        c.drawLinearGradient(gradient([color(0.035, 0.045, 0.10), color(0.075, 0.065, 0.15), color(0.035, 0.032, 0.07)], [0, 0.55, 1]), start: CGPoint(x: 0, y: H), end: .zero, options: [])
        c.setBlendMode(.plusLighter)
        let sky = layer { s in
            s.draw(aurora, in: CGRect(x: 0, y: H - 430, width: W, height: 480))
            s.setBlendMode(.destinationIn)
            s.drawLinearGradient(gradient([color(0, 0, 0, 0.62), color(0, 0, 0, 0)], [0.25, 1]), start: CGPoint(x: 0, y: H), end: CGPoint(x: 0, y: H - 330), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        c.draw(sky, in: all)
        c.setAlpha(0.35); c.draw(blurred(sky, 24), in: all)
        let wide = rim(14)
        c.setAlpha(0.8); c.draw(blurred(wide, 38), in: all)
        c.setAlpha(0.9); c.draw(blurred(wide, 9), in: all)
        c.setAlpha(1); c.draw(blurred(rings, 5), in: all); c.draw(rings, in: all)
        for (at, x) in [(from, CGFloat(0.35)), (to, 0.72)] {        // light behind both icons
            c.drawRadialGradient(gradient([shade(x, 0.42), shade(x, 0)], [0, 1]), startCenter: at, startRadius: 0, endCenter: at, endRadius: 130, options: [])
        }
        let tail = comet(7)
        c.draw(blurred(tail, 13), in: all); c.draw(blurred(tail, 4), in: all); c.draw(blurred(sparks, 2.5), in: all); c.draw(sparks, in: all)
        c.setBlendMode(.normal)
        c.draw(rim(5), in: all); c.draw(comet(4.5, white: 0.55), in: all)

        // Finder writes the names in black or white, whichever the Mac is set to; this shade carries both.
        for x in [from.x, to.x] {
            c.addPath(CGPath(roundedRect: CGRect(x: x - 58, y: from.y - 86.5, width: 116, height: 24), cornerWidth: 12, cornerHeight: 12, transform: nil))
            c.setFillColor(color(0.44, 0.45, 0.62)); c.fillPath()
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        let shadow = NSShadow(); shadow.shadowColor = NSColor(white: 0, alpha: 0.7); shadow.shadowBlurRadius = 10
        func write(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, _ y: CGFloat) {
            let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(white: 1, alpha: alpha), .shadow: shadow])
            t.draw(at: CGPoint(x: (W - t.size().width) / 2, y: y))
        }
        write("Let there be Glow", 30, .bold, 1, H - 78)
        write("Drag it to Applications  ·  Σύρε το στις Εφαρμογές", 13, .medium, 0.82, H - 102)
        NSGraphicsContext.restoreGraphicsState()
    }
}

let reps = [CGFloat(1), 2].map { k in
    let r = NSBitmapImageRep(cgImage: picture(k)); r.size = NSSize(width: W, height: H); return r
}
try! NSBitmapImageRep.representationOfImageReps(in: reps, using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
