// Draws the app icon: a dark screen with light running along its lower edge. Usage: swift icon.swift <out.iconset>
import AppKit
import CoreImage

let S: CGFloat = 1024, rgb = CGColorSpace(name: CGColorSpace.displayP3)!
func canvas() -> CGContext { CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! }
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [r, g, b, a])! }
func gradient(_ c: [CGColor], _ at: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: c as CFArray, locations: at)! }
let ci = CIContext()
func blurred(_ i: CGImage, _ r: Double) -> CGImage {
    let x = CIImage(cgImage: i), out = x.clampedToExtent().applyingGaussianBlur(sigma: r)
    return ci.createCGImage(out, from: x.extent, format: .RGBA8, colorSpace: rgb)!
}
let full = CGRect(x: 0, y: 0, width: S, height: S), body = full.insetBy(dx: 100, dy: 100)
let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)
let screen = CGRect(x: 232, y: 292, width: 560, height: 440), R: CGFloat = 84

func light(_ width: CGFloat, white: Bool) -> CGImage {       // the lit U, coloured across and fading up the sides
    let c = canvas(), p = CGMutablePath()
    p.move(to: CGPoint(x: screen.minX, y: screen.maxY - 90))
    p.addArc(tangent1End: CGPoint(x: screen.minX, y: screen.minY), tangent2End: CGPoint(x: screen.midX, y: screen.minY), radius: R)
    p.addArc(tangent1End: CGPoint(x: screen.maxX, y: screen.minY), tangent2End: CGPoint(x: screen.maxX, y: screen.maxY), radius: R)
    p.addLine(to: CGPoint(x: screen.maxX, y: screen.maxY - 90))
    c.saveGState()
    c.addPath(p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)); c.clip()
    let k: CGFloat = white ? 0.72 : 0
    func m(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { color(r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k) }
    c.drawLinearGradient(gradient([m(0.05, 0.88, 0.78), m(0.10, 0.52, 1.0), m(0.50, 0.28, 1.0), m(1.0, 0.24, 0.62), m(1.0, 0.56, 0.14)], [0, 0.27, 0.5, 0.74, 1]),
                         start: CGPoint(x: screen.minX, y: 0), end: CGPoint(x: screen.maxX, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()
    c.setBlendMode(.destinationIn)
    c.drawLinearGradient(gradient([color(0, 0, 0, 1), color(0, 0, 0, 1), color(0, 0, 0, 0)], [0, 0.22, 1]),
                         start: CGPoint(x: 0, y: screen.minY), end: CGPoint(x: 0, y: screen.maxY - 90), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    return c.makeImage()!
}

let c = canvas()
c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0, 0, 0, 0.45)); c.addPath(shape); c.setFillColor(color(0.05, 0.05, 0.09)); c.fillPath(); c.restoreGState()
c.saveGState(); c.addPath(shape); c.clip()
c.drawLinearGradient(gradient([color(0.17, 0.18, 0.29), color(0.055, 0.055, 0.10)], [0, 1]), start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
let glass = CGPath(roundedRect: screen, cornerWidth: R, cornerHeight: R, transform: nil)
c.addPath(glass); c.setFillColor(color(0.02, 0.02, 0.045, 0.75)); c.fillPath()
c.addPath(glass); c.setStrokeColor(color(1, 1, 1, 0.16)); c.setLineWidth(9); c.strokePath()
c.saveGState()                                                // the notch hangs from the top edge
c.clip(to: CGRect(x: 0, y: 0, width: S, height: screen.maxY - 4.5))
c.setFillColor(color(1, 1, 1, 0.16)); c.addPath(CGPath(roundedRect: CGRect(x: 512 - 76, y: screen.maxY - 44, width: 152, height: 80), cornerWidth: 22, cornerHeight: 22, transform: nil)); c.fillPath()
c.restoreGState()
c.setBlendMode(.plusLighter)
let wide = light(44, white: false)
c.setAlpha(0.75); c.draw(blurred(wide, 70), in: full)
c.setAlpha(0.95); c.draw(blurred(wide, 24), in: full)
c.setAlpha(1); c.setBlendMode(.normal); c.draw(light(34, white: false), in: full)
c.draw(blurred(light(13, white: true), 2.5), in: full)
c.restoreGState()
c.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil)); c.setStrokeColor(color(1, 1, 1, 0.12)); c.setLineWidth(3); c.strokePath()

let icon = c.makeImage()!, dir = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for p in [16, 32, 128, 256, 512] { for k in [1, 2] {
    let n = p * k, x = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    x.interpolationQuality = .high; x.draw(icon, in: CGRect(x: 0, y: 0, width: n, height: n))
    try! NSBitmapImageRep(cgImage: x.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/icon_\(p)x\(p)\(k == 2 ? "@2x" : "").png"))
} }
