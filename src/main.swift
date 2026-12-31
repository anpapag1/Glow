// Glow: the wake and charger effects from Veylit, and nothing else.
import AppKit
import IOKit.ps
import Metal
import ServiceManagement
import SwiftUI

// MARK: - What LivingLight expects from its host

enum P {
    static let defaults = UserDefaults.standard
    static func bool(_ k: String, _ d: Bool) -> Bool { defaults.object(forKey: k) == nil ? d : defaults.bool(forKey: k) }
}

enum Motion {
    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

enum LockCards {
    static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}

@MainActor final class IslandModel {
    static let shared = IslandModel()
    let cornerRadius: CGFloat = 10
}

@MainActor final class SystemModel {
    static let shared = SystemModel()
    var plugged = false
}

/// Stands in for Veylit's island: the light runs into the notch, or the top middle without one.
@MainActor final class IslandController {
    static let shared: IslandController? = IslandController()
    var lightScreen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }
    var lightPill: CGRect {
        let s = lightScreen, h = s.safeAreaInsets.top
        var w: CGFloat = 185, mid = s.frame.midX
        if h > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            w = r.minX - l.maxX; mid = (l.maxX + r.minX) / 2
        }
        let height = h > 0 ? h : 24
        return CGRect(x: mid - w / 2, y: s.frame.maxY - height, width: w, height: height)
    }
    var quietForLight: Bool { LockCards.isLocked || CGDisplayIsAsleep(Self.displayID(lightScreen)) != 0 || (P.quietFullScreen && fullscreenForLight) }
    var fullscreenForLight: Bool { FullScreen.isActive(on: lightScreen) }
    static func displayID(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

// MARK: - App

func onACPower() -> Bool? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return nil }
    return (type as String) == kIOPSACPowerValue
}

@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var item: NSStatusItem!
    var observers: [NSObjectProtocol] = []
    var alert: NSObjectProtocol?

    func applicationDidFinishLaunching(_ note: Notification) {
        if CommandLine.arguments.contains("--selftest") { return selftest() }
        // Without this macOS naps an idle menu bar app, and it hears about a cable late.
        alert = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for devices")
        SystemModel.shared.plugged = onACPower() ?? false
        LivingLight.shared.prepare()
        Headphones.shared.watch({ LivingLight.shared.connected() }, jack: { LivingLight.shared.cable(.audio, out: $0, side: USB.jackSide) })
        USB.shared.watch { LivingLight.shared.cable($0, out: $1, side: $2) }
        LivingLight.shared.cableSide = USB.networkSide()       // a cable may already be in at launch
        Displays.shared.watch()
        Battery.shared.changed { _ in false }                  // notes where the battery stands
        Wired.shared.watch { LivingLight.shared.cable(.network, out: $0) }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = menuBarIcon()
        item.button?.appearsDisabled = !P.livingLight
        observers.append(NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.item.button?.appearsDisabled = !P.livingLight }
        })
        let menu = NSMenu(); menu.delegate = self; item.menu = menu

        let ws = NSWorkspace.shared.notificationCenter, dnc = DistributedNotificationCenter.default()
        func add(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor () -> Void) {
            observers.append(c.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { f() } })
        }
        add(ws, NSWorkspace.screensDidSleepNotification) { LivingLight.shared.cover() }
        add(ws, NSWorkspace.screensDidWakeNotification) {
            LivingLight.lock.screenLit()
            Displays.shared.woke()
            if !LockCards.isLocked { LivingLight.shared.uncover() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { MainActor.assumeIsolated { LivingLight.shared.failsafe() } }
        }
        add(dnc, Notification.Name("com.apple.screenIsLocked")) { LivingLight.shared.cover() }
        add(dnc, Notification.Name("com.apple.screenIsUnlocked")) { LivingLight.lock.finish(); LivingLight.shared.uncover() }
        NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { _ in MainActor.assumeIsolated { LivingLight.shared.failsafe() } }

        let source = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated {
                if let now = onACPower(), now != SystemModel.shared.plugged {
                    SystemModel.shared.plugged = now
                    LivingLight.shared.powerChanged(plugged: now) {}
                }
                Battery.shared.changed(LivingLight.shared.battery)
            }
        }, nil).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            return i
        }
        _ = add("Ρυθμίσεις…", #selector(settings), ",")
        add("Παύση εφέ", #selector(pause)).state = P.livingLight ? .off : .on
        menu.addItem(.separator())
        _ = add("Έξοδος", #selector(quit), "q")
    }

    /// Opening Glow again while it runs brings up its settings.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { settings(); return false }

    @objc func settings() { SettingsWindow.shared.show() }
    @objc func pause() { P.defaults.set(!P.livingLight, forKey: "livingLight") }
    @objc func quit() { NSApp.terminate(nil) }

    /// Plays each effect once and prints how many frames were drawn.
    func selftest() {
        let light = LivingLight.shared
        light.prepare()
        let all: [LightScore.Reaction] = [.wake(.silk), .wake(.ripple), .wake(.sunrise), .plugIn, .unplug, .pair]
        for (n, r) in all.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5 + Double(n) * 4.0) {
                MainActor.assumeIsolated {
                    let ok = light.play(r)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { MainActor.assumeIsolated { print("\(r): started=\(ok) frames=\(light.frames)") } }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { MainActor.assumeIsolated {
                        print("\(r): cleared=\(light.isIdle)")
                        if n == all.count - 1 { NSApp.terminate(nil) }
                    } }
                }
            }
        }
    }
}

/// Draws the pairing effect at a few moments into PNGs, over a plain dark desktop.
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

if let i = CommandLine.arguments.firstIndex(of: "--snapshot") {
    MainActor.assumeIsolated {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        SettingsWindow.shared.snapshot(to: CommandLine.arguments[i + 1])
    }
    exit(0)
}

if CommandLine.arguments.contains("--usb-list") {
    MainActor.assumeIsolated {
        USB.shared.list()
        if let c = IslandController.shared { print("full screen now: \(c.fullscreenForLight)") }
        print("headphone socket in use: \(Headphones.inJack()) \(Headphones.builtInOutputs())")
        func ms(_ what: String, _ f: () -> Void) { let a = Date(); f(); print(what, Int(Date().timeIntervalSince(a) * 1000), "ms") }
        ms("network side") { _ = USB.networkSide() }
        ms("charger side") { _ = ChargerSide.current(on: CGMainDisplayID()) }
        ms("wired links") { Wired.shared.list() }
    }
    exit(0)
}

if CommandLine.arguments.contains("--battery-test") {
    print(batteryReading().map { "now: \($0)" } ?? "no battery")
    MainActor.assumeIsolated { print("power comes in by:", ChargePort.current().map { "\($0)" } ?? "nothing") }
    BatteryRules.test()
    exit(0)
}

if CommandLine.arguments.contains("--screen-test") {
    MainActor.assumeIsolated { Displays.shared.list() }
    Seam.test()
    exit(0)
}

if CommandLine.arguments.contains("--net-list") {
    MainActor.assumeIsolated { Wired.shared.list() }
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--render") {
    MainActor.assumeIsolated { renderFrames(to: CommandLine.arguments[i + 1]) }
    exit(0)
}

setvbuf(stdout, nil, _IOLBF, 0)
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
