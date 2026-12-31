#if TOOLS
// For checking Glow by hand; not in the app itself. None of these draws on the screen.
//   --test             everything that can be checked by itself
//   --render <folder>  a few moments of some effects, as pictures
//   --snapshot <png>   the settings window, as a picture
//   --timings          when each effect is first seen, at its brightest, and gone
//   --list             what is plugged in now, as Glow sees it
import AppKit
import Metal

@MainActor enum Tools {
    static func run(_ arguments: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
        if arguments.contains("--test") { Tests.run() }
        if let dir = value("--render") { renderFrames(to: dir); exit(0) }
        if let path = value("--snapshot") {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            SettingsWindow.shared.snapshot(to: path); exit(0)
        }
        if arguments.contains("--timings") { Tests.timings(); exit(0) }
        if arguments.contains("--list") { list(); exit(0) }
    }

    private static func list() {
        USB.shared.list(); Wired.shared.list(); Displays.shared.list()
        print("headphone socket in use:", Headphones.inJack())
        print("battery:", batteryReading().map { "\($0)" } ?? "none")
        print("power comes in by:", ChargePort.current().map { "\($0)" } ?? "nothing")
        if let c = IslandController.shared { print("full screen now:", c.fullscreenForLight) }
    }
}

/// Draws an effect at a few moments into PNGs, over a plain dark desktop.
@MainActor func renderFrames(to dir: String) {
    let w = 1512, h = 982
    guard let r = LightRenderer(format: .bgra8Unorm) else { return }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.usage = .renderTarget; d.storageMode = .shared
    guard let tex = r.device.makeTexture(descriptor: d) else { return }
    let shots: [(String, LightScore.Reaction, Double)] = [("neon-0", .screen(.leave), 0.25), ("neon-1", .screen(.leave), 0.5), ("neon-2", .screen(.leave), 0.75), ("neon-3", .screen(.leave), 0.95), ("neon-4", .screen(.leave), 1.25), ("pixel-0", .screen(.arrive), 0.9), ("pixel-1", .screen(.arrive), 1.15), ("pixel-2", .screen(.arrive), 1.4), ("pixel-3", .screen(.arrive), 1.7), ("pixel-4", .screen(.arrive), 2.0), ("aurora-0", .screen(.arrive), 1.0), ("aurora-1", .screen(.arrive), 1.35), ("aurora-2", .screen(.back), 0.1), ("aurora-3", .screen(.back), 0.35), ("aurora-4", .screen(.back), 0.7)]
    for (name, reaction, t) in shots {
        var u = LightUniforms()
        u.side = name.hasSuffix("R") ? 1 : 0
        u.W = Float(w); u.H = Float(h); u.pillX = Float(w) / 2; u.pillW = 185; u.pillH = 32; u.pillR = 10
        let s: Seam = name.hasPrefix("pixel") ? Seam(x: 0, y: 560, half: 380) : name.hasPrefix("aurora") ? Seam(x: 700, y: CGFloat(h), half: 420) : .right(of: CGSize(width: w, height: h))
        u.seamX = Float(s.x); u.seamY = Float(s.y); u.seamL = Float(s.half)
        LightScore.apply(reaction, at: t, to: &u)
        guard let b = r.queue.makeCommandBuffer() else { return }
        r.encode(u, into: tex, b); b.commit(); b.waitUntilCompleted()
        var px = [UInt8](repeating: 0, count: w * h * 4)
        tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        for i in stride(from: 0, to: px.count, by: 4) {       // premultiplied over dark grey
            let keep = 1 - Double(px[i + 3]) / 255
            for c in 0..<3 { px[i + c] = UInt8(min(255, Double(px[i + c]) + 30 * keep)) }
            px[i + 3] = 255
        }
        for y in 0..<32 { for x in (w / 2 - 92)..<(w / 2 + 92) { let i = (y * w + x) * 4; px[i] = 0; px[i + 1] = 0; px[i + 2] = 0 } }
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
#endif
