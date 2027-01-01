#if TOOLS
// Which screens the light plays on, tried on made-up arrangements: nothing here needs a second display, or draws on the first.
import AppKit
import Metal

/// A display that isn't there. Its frames come at the pace of the real one.
private final class MadeUp: NSScreen {
    private var id: UInt32 = 0, rect = CGRect.zero, scale: CGFloat = 1, notch: CGFloat = 0, hdr: CGFloat = 1
    convenience init(_ id: UInt32, _ rect: CGRect, scale: CGFloat = 1, notch: CGFloat = 0, hdr: CGFloat = 1) {
        self.init()
        self.id = id; self.rect = rect; self.scale = scale; self.notch = notch; self.hdr = hdr
    }
    override var frame: CGRect { rect }
    override var backingScaleFactor: CGFloat { scale }
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets(top: notch, left: 0, bottom: 0, right: 0) }
    // Swift's own names for these two can't be overridden. Without a notch they are empty.
    override var __auxiliaryTopLeftArea: NSRect { notch > 0 ? CGRect(x: rect.minX, y: rect.maxY - notch, width: (rect.width - 185) / 2, height: notch) : .zero }
    override var __auxiliaryTopRightArea: NSRect { __auxiliaryTopLeftArea.offsetBy(dx: notch > 0 ? rect.width - __auxiliaryTopLeftArea.width : 0, dy: 0) }
    override var maximumPotentialExtendedDynamicRangeColorComponentValue: CGFloat { hdr }
    override var deviceDescription: [NSDeviceDescriptionKey: Any] { [NSDeviceDescriptionKey("NSScreenNumber"): NSNumber(value: id)] }
    override func displayLink(target: Any, selector: Selector) -> CADisplayLink { NSScreen.main!.displayLink(target: target, selector: selector) }
}

private struct Weak { weak var light: LivingLight? }

extension Tests {
    static func screens() { picking(); sides(); pills(); shapes() }

    private typealias Place = Screens.Place
    private static let mac = Place(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), builtin: true)
    /// The display's frame beside that Mac, and the side the light of a cable should come from there.
    private static let beside: [(name: String, frame: CGRect, side: Float)] = [
        ("right", CGRect(x: 1512, y: -200, width: 2560, height: 1440), 0),
        ("left", CGRect(x: -1920, y: 100, width: 1920, height: 1080), 1),
        ("above", CGRect(x: -500, y: 982, width: 2560, height: 1440), 2),
        ("above, a corner", CGRect(x: 1400, y: 982, width: 1920, height: 1080), 2),
        ("below", CGRect(x: 200, y: -1080, width: 1920, height: 1080), 2),
        ("touching at a corner", CGRect(x: 1512, y: 982, width: 1920, height: 1080), 0),
        ("upright", CGRect(x: -1080, y: -400, width: 1080, height: 1920), 1),
    ]

    private static func picking() {
        func ids(_ c: Screens.Choice, _ all: [Place], own: Place?, _ x: CGFloat, _ y: CGFloat) -> [UInt32] { Screens.pick(c, from: all, own: own, pointer: CGPoint(x: x, y: y)).map(\.id) }
        for (name, frame, _) in beside {
            let other = Place(id: 2, frame: frame)
            for all in [[mac, other], [other, mac]] {
                check(ids(.own, all, own: mac, frame.midX, frame.midY) == [1], "screens, \(name): the Mac's own")
                check(ids(.pointer, all, own: mac, frame.midX, frame.midY) == [2] && ids(.pointer, all, own: mac, 700, 400) == [1], "screens, \(name): the one in use")
                check(ids(.all, all, own: mac, 0, 1) == [1, 2], "screens, \(name): every one, the Mac's own first")
            }
        }
        // Where two meet, a point belongs to one of them: the top line of a screen is at its maxY, the left one at its minX.
        let up = Place(id: 2, frame: CGRect(x: 0, y: 982, width: 1920, height: 1080)), right = Place(id: 3, frame: CGRect(x: 1512, y: 0, width: 1920, height: 982))
        check(ids(.pointer, [up, mac], own: mac, 700, 982) == [1] && ids(.pointer, [up, mac], own: mac, 700, 983) == [2], "the pointer between one above the other")
        check(ids(.pointer, [right, mac], own: mac, 1511, 500) == [1] && ids(.pointer, [mac, right], own: mac, 1512, 500) == [3], "the pointer between two side by side")
        check(ids(.pointer, [mac, right], own: mac, 9000, 500) == [3], "a pointer that is nowhere goes to the nearest")
        // Lid closed: what is left is the Mac's own screen. Mirrored: one picture, one light. Nothing at all: nothing.
        let one = Place(id: 5, frame: CGRect(x: 0, y: 0, width: 2560, height: 1440)), two = Place(id: 6, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080))
        for c in Screens.Choice.allCases {
            check(ids(c, [one], own: one, 100, 100) == [5], "lid closed, one display: \(c)")
            check(ids(c, [], own: nil, 0, 0) == [], "no screen at all: \(c)")
            check(ids(c, [mac, Place(id: 7, frame: mac.frame)], own: mac, 100, 100) == [1], "mirrored: \(c)")
        }
        check(ids(.all, [one, two], own: one, 0, 0) == [5, 6] && ids(.pointer, [one, two], own: one, -5, 100) == [6], "lid closed, two displays")
        check(Screens.Choice(rawValue: "x") == nil && Screens.Choice.allCases.map(\.rawValue) == ["own", "pointer", "all"], "the names kept in the settings")
    }

    private static func sides() {
        for (name, frame, wanted) in beside {
            let other = Place(id: 2, frame: frame)
            for port in [Float(0), 1] { check(Screens.side(port, on: other, own: mac) == wanted, "the side on a display \(name): \(Screens.side(port, on: other, own: mac))") }
            check(Screens.side(2, on: other, own: mac) == 2, "a side nobody knows, on a display \(name)")
        }
        for port in [Float(0), 1, 2] { check(Screens.side(port, on: mac, own: mac) == port, "the side on the Mac itself") }
        check(Screens.side(0, on: Place(id: 6, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080)), own: Place(id: 5, frame: mac.frame)) == 2, "lid closed: nobody knows where the Mac stands")
    }

    private static func pills() {
        func pill(_ f: CGRect, _ top: CGFloat = 0, _ side: CGFloat? = nil) -> CGRect { Screens.pill(in: f, top: top, left: side, right: side) }
        check(pill(mac.frame, 32, 663.5) == CGRect(x: 663.5, y: 950, width: 185, height: 32), "the notch")
        check(pill(CGRect(x: -1512, y: -300, width: 1512, height: 982), 32, 663.5) == CGRect(x: -848.5, y: 650, width: 185, height: 32), "the notch of a Mac that isn't the main screen")
        for (name, f, _) in beside { check(pill(f) == CGRect(x: f.midX - 92.5, y: f.maxY - 24, width: 185, height: 24), "no notch, \(name)") }
    }

    /// The lights themselves, in windows that are never put on a screen. They make this an app that macOS counts as running,
    /// and the MCP test needs to see that Glow isn't, so test.sh has them in the part that is over before that one starts.
    static func lights() {
        guard NSScreen.main != nil else { return print("no display here, so the lights on several screens weren't tried") }
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let own = MadeUp(1, mac.frame, scale: 2, notch: 32, hdr: 2), left = MadeUp(2, CGRect(x: -1920, y: 100, width: 1920, height: 1080)), up = MadeUp(3, CGRect(x: -500, y: 982, width: 3008, height: 1692), scale: 2)
        let light = LivingLight.shared, kept = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        defer { light.finish(); Screens.pretend = nil; UserDefaults.standard.setVolatileDomain(kept, forName: UserDefaults.argumentDomain) }
        func set(_ c: Screens.Choice, _ all: [NSScreen], pointer: CGPoint = .zero, full: Set<UInt32> = []) {
            light.finish()
            UserDefaults.standard.setVolatileDomain(kept.merging([P.screensKey: c.rawValue, "speed": 1.0]) { $1 }, forName: UserDefaults.argumentDomain)
            Screens.pretend = (all, pointer, full)
        }
        func wait(_ s: Double, until done: () -> Bool = { false }) { let end = Date().addingTimeInterval(s); while Date() < end, !done() { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) } }
        func usb(_ side: Float = 0) -> Bool { light.show("test", .usb(kind: .device, out: false), side: side) }
        var on: [CGRect] { ([light] + LivingLight.beside).compactMap { $0.drawing?.frame } }

        light.prepare()
        set(.own, [own, left, up], pointer: CGPoint(x: -900, y: 500))
        var ready = false
        wait(10) { ready = usb(); return ready }
        check(ready, "the light can't be made ready")
        check(on == [own.frame], "the Mac's own screen: it plays on \(on)")
        set(.pointer, [own, left, up], pointer: CGPoint(x: -900, y: 500))
        check(usb() && on == [left.frame] && light.drawing?.told.from == 1, "the screen in use: it plays on \(on)")

        set(.all, [left, own, up])
        check(usb() && on == [own.frame, left.frame, up.frame], "every screen: it plays on \(on)")
        let all = [light] + LivingLight.beside, told = all.compactMap(\.drawing)
        if told.count == 3 {
            check(told.map(\.told.from) == [0, 1, 2], "every screen: the sides are \(told.map(\.told.from))")
            check(told.map(\.sharp) == [2, 1, 2] && told.map { $0.told.peak > 1 } == [true, false, false], "every screen: sharpness and brightness")
            wait(0.3)                                       // it follows the notch from frame to frame
            let later = all.compactMap(\.drawing?.told)
            check(later.map(\.pillX) == [756, 960, 1504] && later.map(\.notch) == [1, 0, 0] && later.map(\.pillH) == [32, 0, 0] && later.map(\.pillW) == [185, 0, 0], "every screen: the notch is at \(later.map(\.pillX)), \(later.map(\.pillW)) by \(later.map(\.pillH))")
            check(all.allSatisfy { $0.frames > 3 }, "every screen: frames drawn \(all.map(\.frames))")
            let at = all.compactMap { $0.drawing?.told.t }
            check(at.count == 3 && at.max()! - at.min()! < 0.06, "every screen: not in step \(at)")
        } else { check(false, "every screen: \(told.count) lights") }

        // Another effect takes the place of all of them; one display goes away half way; the rest end by themselves.
        check(light.show("test", .pair) && on == [own.frame, left.frame, up.frame] && ([light] + LivingLight.beside).allSatisfy { $0.drawing?.reaction == .pair }, "one effect in place of another")
        func changed(_ now: [NSScreen]) { Screens.pretend?.all = now; for l in [light] + LivingLight.beside { l.screensChanged() } }
        changed([own, up])
        check(on == [own.frame, up.frame] && !light.isIdle, "a display unplugged half way: \(on)")
        changed([up])
        check(on == [up.frame] && !light.isIdle, "the Mac's own screen gone half way: \(on)")
        let last = Weak(light: LivingLight.beside.first)
        wait(4) { light.isIdle }
        check(light.isIdle && LivingLight.beside.isEmpty, "it doesn't end when the first screen has gone")
        wait(2) { last.light == nil }
        check(last.light == nil, "a light for another screen stays in memory")
        set(.all, [own, left])
        check(usb(), "playing again")
        changed([own, MadeUp(2, CGRect(x: -2560, y: 0, width: 2560, height: 1440))])
        check(on == [own.frame], "a display that changes size half way: \(on)")
        check(usb() && on.count == 2, "both again")
        light.finish()
        check(light.isIdle && on.isEmpty && LivingLight.beside.isEmpty, "finish leaves something behind")
        check(usb(), "playing once more")
        wait(4) { light.isIdle }
        check(light.isIdle && on.isEmpty, "it doesn't end by itself")

        set(.all, [own, left]); languageLights()

        // A film on one screen keeps that one quiet and no other.
        set(.all, [own, left, up], full: [1])
        check(!Screens.quiet() && usb() && on == [left.frame, up.frame] && light.drawing?.told.from == 1, "a film on the Mac: it plays on \(on)")
        set(.all, [own, left], full: [2])
        check(!Screens.quiet() && usb() && on == [own.frame], "a film on the display: it plays on \(on)")
        set(.pointer, [own, left], pointer: CGPoint(x: -900, y: 500), full: [2])
        check(Screens.quiet(), "a film on the screen in use")
        // Waking up and a second display's light play on the Mac's own screen, whatever the choice.
        check(!Screens.quiet(own: true), "a film on the screen in use holds back what plays on the Mac's own")
        set(.all, [own, left], full: [1])
        check(Screens.quiet(own: true) && !Screens.quiet(), "a film on the Mac's own screen doesn't hold back what only plays there")
        set(.own, [own, left], full: [1])
        check(Screens.quiet(), "a film on the Mac's own screen, when only that one is used")
        set(.own, [own, left], full: [2])
        check(!Screens.quiet(), "a film on a screen that isn't used")
        set(.all, [own, left], full: [1, 2])
        check(Screens.quiet() && usb() && on.count == 2, "a film on both; by hand it plays anyway")
        set(.all, [])
        check(Screens.quiet() && !usb() && light.isIdle, "no screen at all")

        // A MagSafe plug is only on the Mac, and a display that comes or goes is the Mac's own affair.
        set(.all, [own, left])
        check(light.show(BatteryNews.full.key, .charged(magSafe: true)) && light.drawing?.reaction == .charged(magSafe: true) && LivingLight.beside.first?.drawing?.reaction == .battery(.full), "MagSafe on a display")
        check(light.show(Displays.key, .screen(.back), out: true, seam: Seam(x: 0, y: 400, half: 300)) && on == [own.frame] && light.drawing?.told.seamY == 400, "a display that went away: it plays on \(on)")
    }

    private static let shaped: [CGSize] = [CGSize(width: 2560, height: 1440), CGSize(width: 3440, height: 1440), CGSize(width: 1080, height: 1920), CGSize(width: 1280, height: 720)]

    /// On displays of other shapes every effect is seen, keeps to its strips and is gone at its end.
    private static func shapes() {
        guard let renderer = LightRenderer(format: .bgra8Unorm) else { return check(false, "the shader does not compile") }
        for size in shaped {
            for r in everything where !r.isWake {
                for side in [Float(0), 1, 2] {
                    let end = LightScore.duration(r), name = "\(r) side \(Int(side)) \(Int(size.width))x\(Int(size.height))", strips = LightScore.strips(for: r, size: size, side: side)
                    let middle = [0.2, 0.4, 0.6].map { Picture(renderer, r, end * $0, size, side: side, notch: false) }, last = Picture(renderer, r, end - 0.004, size, side: side, notch: false)
                    check(middle.contains { $0.brightest > 60 }, "\(name): nothing to see")
                    check((middle.map { $0.outside(strips) }.max() ?? 0) <= 8, "\(name): cut off at the edge of its strips")
                    check(last.brightest <= 10, "\(name): still there when it is taken away (\(last.brightest))")
                }
            }
        }
    }

    /// For looking at: cables and the battery as they would be drawn on each display of `beside`.
    static func pictures(of dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let shown: [(String, LightScore.Reaction)] = [("charging", .plugIn), ("usb", .usb(kind: .device, out: false)), ("network", .usb(kind: .network, out: false)), ("bluetooth", .pair), ("full", .charged(magSafe: true)), ("glow", .glow(warm: false))]
        for (place, frame, _) in beside {
            let side = Screens.side(0, on: Place(id: 2, frame: frame), own: mac), pill = Screens.pill(in: frame, top: 0, left: nil, right: nil)
            for (name, r) in shown {
                for part in [0.25, 0.45] { render(r.withoutPorts, at: LightScore.duration(r.withoutPorts) * part, size: frame.size, side: side, pill: pill, to: "\(dir)/\(place.replacingOccurrences(of: ", ", with: "-").replacingOccurrences(of: " ", with: "-"))-\(name)-\(Int(part * 100)).png") }
            }
        }
    }
}
#endif
