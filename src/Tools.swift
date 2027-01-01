#if TOOLS
// For checking Glow by hand; not in the app itself. None of these draws on the screen.
//   --test             everything that can be checked by itself; or one part: rules, notch, plain, adding or file (both need an empty GLOW_EFFECTS)
//   --render <folder>  four moments of every effect, as pictures; with -notch NO as on a screen without one
//   --screens <folder> a few effects on made-up displays beside a Mac, as pictures
//   --aurora <png>     the northern lights behind the installer's window (see tools/dmg.swift)
//   --film <folder>    and --banner <png>: the README's pictures (see tools/pictures.sh)
//   --snapshot <png>   the settings window, as a picture; with -notch NO as on a Mac without one
//   --timings          when each effect is first seen, at its brightest, and gone
//   --reach            how far from the edges each effect goes, and what it costs the graphics card
//   --watch <id>       for ten seconds, when that app shows and hides its window, and what it costs to know
//   --weight           the memory Glow holds before, during and after its settings are open
//   --idle             how often the settings draw in two seconds, in and out of sight
//   --cost             what playing an effect takes, too faint to be seen
//   --line <folder>    the timer's line at a few moments, over light and dark
//   --linecost <s>     what the timer's line takes in that many seconds, too faint to be seen; -length 5m for another timer than 50 minutes
//   --job <folder>     the progress line at a few moments, alone and with a timer's, over light and dark
//   --jobcost <s>      what that line takes in that many seconds, quiet, with updates and flooded; too faint to be seen
//   --list             what is plugged in now, as Glow sees it
//   --away             how long ago you touched the Mac, what keeps its display awake, and what it costs to know
import AppKit
import Metal

@MainActor enum Tools {
    static func run(_ arguments: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
        if arguments.contains("--test") { Tests.run(value("--test")) }
        if let dir = value("--render") { renderFrames(to: dir); exit(0) }
        if let dir = value("--screens") { Tests.pictures(of: dir); exit(0) }
        if let dir = value("--film") { Pictures.film(value("--group") ?? "wake", to: dir); exit(0) }
        if let path = value("--banner") { Pictures.banner(to: path, icon: "assets/Glow.icns"); exit(0) }
        if let path = value("--aurora") { render(.wake(.aurora), at: 0.62, size: CGSize(width: 1440, height: 960), alone: true, to: path); exit(0) }
        if let path = value("--snapshot") {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            SettingsWindow.shared.snapshot(to: path); exit(0)
        }
        if arguments.contains("--timings") { Tests.timings(); exit(0) }
        if arguments.contains("--reach") { Tests.reach(); exit(0) }
        if let id = value("--watch") { watch(id) }
        if arguments.contains("--weight") { weight() }
        if arguments.contains("--cost") { cost() }
        if arguments.contains("--idle") { idle() }
        if let dir = value("--line") { lines(to: dir); rounds(to: dir); exit(0) }
        if let s = value("--linecost").flatMap(Double.init) { lineCost(s, value("-length") ?? "50m") }
        if let dir = value("--job") { jobLines(to: dir); exit(0) }
        if let s = value("--jobcost").flatMap(Double.init) { jobCost(s) }
        if arguments.contains("--away") { Breaks.list(); exit(0) }
        if arguments.contains("--list") { list(); exit(0) }
    }

    static var unseen = false, inCall = false

    private static func cost() -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        unseen = true
        let light = LivingLight.shared
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        Plugins.shared.loadNow(); light.prepare(); wait(1.5)
        for (name, r) in [("bluetooth", LightScore.Reaction.pair), ("usb", .usb(kind: .device, out: false)), ("charger", .plugIn), ("wake, silk", .wake(.silk))] + Plugins.shared.all.map({ ($0.manifest.name, .custom($0, out: false)) }) {
            let before = usage(), end = Date().addingTimeInterval(LightScore.duration(r) / P.speed + 0.3)
            var most = 0.0, frames = 0
            light.play(r)
            while Date() < end { wait(0.03); most = max(most, usage().memory); frames = max(frames, light.frames) }
            print(name.padding(toLength: 12, withPad: " ", startingAt: 0), String(format: "%4.0f ms CPU, %3d frames in %.1f s, memory %.0f -> %.0f MB", (usage().cpu - before.cpu) * 1000, frames, LightScore.duration(r) / P.speed, before.memory, most))
            light.finish(); wait(1)
        }
        exit(0)
    }

    private static func idle() -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        // As the app itself does it, so that news about the window comes in.
        func wait(_ s: Double) { let end = Date().addingTimeInterval(s); while Date() < end { if let e = app.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { app.sendEvent(e) } } }
        let w = SettingsWindow.shared.make(), stage = PreviewStage.shared
        w.alphaValue = P.bool("seen", false) ? 1 : 0.01; w.ignoresMouseEvents = true          // -seen YES to look at it or record it
        w.orderFrontRegardless(); wait(2)
        func say(_ s: String) { let d = stage.drawn, c = usage().cpu; wait(2); print(s.padding(toLength: 24, withPad: " ", startingAt: 0), w.occlusionState.contains(.visible) ? "seen" : "covered", stage.drawn - d, String(format: "pictures, %.1f%% CPU", (usage().cpu - c) * 50)) }
        say("in sight")
        w.orderOut(nil); wait(0.5); say("out of sight")
        w.orderFrontRegardless(); wait(0.5); say("back again")
        exit(0)
    }

    static func usage() -> (cpu: Double, memory: Double) {
        var r = rusage(), v = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        getrusage(RUSAGE_SELF, &r)
        _ = withUnsafeMutablePointer(to: &v) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return (Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6, Double(v.phys_footprint) / 1e6)
    }

    private static func watch(_ id: String) -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let start = Date(), w = Windows { print(String(format: "%.2f", Date().timeIntervalSince(start)), $1 ? "hidden" : "shown", $0) }
        w.listen([id])
        let before = usage().cpu
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            MainActor.assumeIsolated { print(String(format: "looked %d times, %.2f%% CPU", w.looks, (usage().cpu - before) * 10)); exit(0) }
        }
        app.run(); exit(0)
    }

    private static func weight() -> Never {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); app.finishLaunching()
        func say(_ s: String) { print(s.padding(toLength: 22, withPad: " ", startingAt: 0), String(format: "%.1f MB", usage().memory)) }
        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        LivingLight.shared.prepare(); wait(2); say("ready to play")
        weak var gone: NSWindow?
        for turn in 1...3 {
            autoreleasepool {
                let w = SettingsWindow.shared.make(); gone = w
                w.alphaValue = 0; w.ignoresMouseEvents = true         // really open, but not to be seen
                w.orderFrontRegardless(); wait(2)
                say("settings open, \(turn)")
                w.close()
            }
            wait(3); say("closed, \(turn)")
        }
        print("window gone:", gone == nil); exit(0)
    }

    private static func list() {
        Senses.list()
        USB.shared.list(); Wired.shared.list(); Displays.shared.list()
        print("headphone socket in use:", Headphones.inJack())
        print("battery:", batteryReading().map { "\($0)" } ?? "none")
        Gadgets.list()
        print("power comes in by:", ChargePort.current().map { "\($0)" } ?? "nothing")
        if let c = IslandController.shared { print("full screen now:", c.fullscreenForLight) }
        print("the light plays on:", Screens.quiet() ? "nothing now" : Screens.now().map(\.localizedName).joined(separator: ", "), "(\(P.showOn))")
    }
}

/// Draws effects into PNGs: every one at four moments over a plain dark desktop, or one, by itself, for the installer's window.
@MainActor func renderFrames(to dir: String) {
    for r in Tests.everything {
        let name = "\(r)".replacingOccurrences(of: "Glow.", with: "").replacingOccurrences(of: "LightScore.Reaction.", with: "").filter { $0.isLetter || $0.isNumber || $0 == "." }
        for i in 0..<4 { render(r, at: LightScore.duration(r) * (0.15 + 0.2 * Double(i)), to: "\(dir)/\(name)-\(i).png") }
    }
}

@MainActor func render(_ r: LightScore.Reaction, at t: Double, size: CGSize = CGSize(width: 1512, height: 982), scale: Int = 1, side: Float = 0, pill: CGRect? = nil, alone: Bool = false, to path: String) {
    let w = Int(size.width) * scale, h = Int(size.height) * scale
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.usage = .renderTarget; d.storageMode = .shared
    guard let renderer = LightRenderer(format: .bgra8Unorm), let tex = renderer.device.makeTexture(descriptor: d), let b = renderer.queue.makeCommandBuffer() else { return }
    var u = LightUniforms()
    u.gain = 1; u.scale = Float(scale); u.side = side; u.from = side
    u.W = Float(size.width); u.H = Float(size.height)
    u.pillX = u.W / 2; u.pillW = 185; u.pillH = Float(pill?.height ?? 32); u.pillR = 10
    u.notch = P.bool("notch", true) ? 1 : 0
    let s = Seam.right(of: size); u.seamX = Float(s.x); u.seamY = Float(s.y); u.seamL = Float(s.half)
    LightScore.apply(r, at: t, to: &u)
    renderer.encode(u, into: tex, b); b.commit(); b.waitUntilCompleted()
    var px = [UInt8](repeating: 0, count: w * h * 4)
    tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    for i in stride(from: 0, to: px.count, by: 4) {           // the light is already multiplied by its cover
        let keep = alone ? 0 : 1 - Double(px[i + 3]) / 255
        for c in 0..<3 { px[i + c] = UInt8(min(255, Double(px[i + c]) + 30 * keep)) }
        px[i + 3] = 255
    }
    let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    guard let image = ctx?.makeImage() else { return }
    try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
#endif
