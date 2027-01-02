// What the rules listen to. Each of these is only on while some rule needs it, and none asks for a permission:
// they say that a camera or a network is in use, never what is in it.
import AppKit
import CoreAudio
import CoreMediaIO
import Network
import SystemConfiguration

@MainActor final class Senses {
    static let shared = Senses()
    private(set) var listening = false
    private var apps: Apps?, windows: Windows?, front: Front?, shortcuts: Shortcuts?
    private var camera: Camera?, microphone: Microphone?, wifi: Reach?, internet: Reach?, vpn: VPN?
    private var sound: Sound?, lowPower: MacState?, heat: MacState?, capsLock: CapsLock?
    private var players: Players?, wakers: Wakers?
    private var timer: Timer?, since = Date()
    private(set) var forCalls = false
    /// Some app is using the camera or the microphone, as far as anyone here is listening.
    var inUse: Bool {
        #if TOOLS
        if Tools.inCall { return true }
        #endif
        return camera?.on == true || microphone?.on == true
    }

    /// Turns on what the rules need and turns off the rest. Call it again when they change.
    func listen() {
        listening = true; forCalls = P.quietCalls
        let kinds = Set(Rules.shared.parts.filter(\.on).map(\.when.kind))
        func hear(_ kind: When.Kind) -> @MainActor (Bool) -> Void {
            { on in
                // Networks and cameras drop out in sleep and come back by themselves.
                guard !LivingLight.lock.justWoke(8) else { return }
                Rules.shared.happened(kind, ends: !on)
            }
        }
        /// One listener does for the rules and for staying quiet in a call.
        func use(_ kind: When.Kind) -> @MainActor (Bool) -> Void { { on in hear(kind)(on); Busy.shared.callChanged() } }
        if forCalls || kinds.contains(.camera) { camera = camera ?? Camera(use(.camera)) } else { camera = nil }
        if forCalls || kinds.contains(.microphone) { microphone = microphone ?? Microphone(use(.microphone)) } else { microphone = nil }
        if kinds.contains(.wifi) { wifi = wifi ?? Reach(NWPathMonitor(requiredInterfaceType: .wifi), hear(.wifi)) } else { wifi = nil }
        if kinds.contains(.internet) { internet = internet ?? Reach(NWPathMonitor(), hear(.internet)) } else { internet = nil }
        if kinds.contains(.lowpower) { lowPower = lowPower ?? .lowPower(hear(.lowpower)) } else { lowPower = nil }
        if kinds.contains(.heat) { heat = heat ?? .heat(hear(.heat)) } else { heat = nil }
        if kinds.contains(.capslock) { capsLock = capsLock ?? CapsLock(hear(.capslock)) } else { capsLock = nil }
        if kinds.contains(.sound) {
            sound = sound ?? Sound { to in
                guard !LivingLight.lock.justWoke(8) else { return }
                Rules.shared.happened(.sound, to)
            }
        } else { sound = nil }
        if kinds.contains(.vpn) { vpn = vpn ?? VPN(hear(.vpn)) } else { vpn = nil }
        if kinds.contains(.app) { apps = apps ?? Apps { Rules.shared.happened(.app, $0, ends: $1) } } else { apps = nil }
        if kinds.contains(.window) {
            windows = windows ?? Windows { Rules.shared.happened(.window, $0, ends: $1) }
            windows?.listen(Set(Rules.shared.parts.filter { $0.on && $0.when.kind == .window }.map(\.when.value)))
        } else { windows = nil }
        if kinds.contains(.front) { front = front ?? Front { Rules.shared.happened(.front, $0, ends: $1) } } else { front = nil }
        func ids(_ kind: When.Kind) -> Set<String> { Set(Rules.shared.parts.filter { $0.on && $0.when.kind == kind }.map(\.when.value)) }
        if kinds.contains(.plays) { players = players ?? Players { Senses.shared.app(.plays, $0, $1) }; players?.listen(ids(.plays)) } else { players = nil }
        if kinds.contains(.awake) { wakers = wakers ?? Wakers { Senses.shared.app(.awake, $0, $1) }; wakers?.listen(ids(.awake)) } else { wakers = nil }
        if kinds.contains(.shortcut) {
            shortcuts = shortcuts ?? Shortcuts { Rules.shared.happened(.shortcut, $0) }
            shortcuts?.listen(Set(Rules.shared.parts.filter { $0.on && $0.when.kind == .shortcut }.map(\.when.value)))
        } else { shortcuts = nil }
        Breaks.shared.listen()
        Scripts.shared.sync()
        plan()
    }

    /// The Mac woke up or was unlocked: "every 50 minutes" is about time spent in front of it.
    func woke() { since = Date(); if listening { Breaks.shared.woke(); plan() } }
    func clockChanged() {
        NSTimeZone.resetSystemTimeZone()
        since = min(since, Date())
        if listening { plan() }
    }

    // MARK: time

    /// The next moment a rule about time falls due after `now`, and which rules those are.
    nonisolated static func next(_ rules: [Rule], after now: Date, since: Date, calendar: Calendar = .current) -> (at: Date, rules: [Rule])? {
        let due: [(Date, Rule)] = rules.filter(\.on).compactMap { r in
            if let m = r.when.clock { return calendar.nextDate(after: now, matching: DateComponents(hour: m / 60, minute: m % 60, second: 0), matchingPolicy: .nextTime).map { ($0, r) } }
            guard r.when.kind == .every, let n = Int(r.when.value), n > 0 else { return nil }
            let step = Double(n) * 60, passed = max(0, now.timeIntervalSince(since))
            return (since.addingTimeInterval((floor(passed / step) + 1) * step), r)
        }
        guard let first = due.map(\.0).min() else { return nil }
        return (first, due.filter { $0.0.timeIntervalSince(first) < 1 }.map(\.1))
    }

    private func plan() {
        timer?.invalidate(); timer = nil
        guard let next = Self.next(Rules.shared.parts.filter { $0.when.kind != .every }, after: Date(), since: since) else { return }
        let t = Timer(fire: next.at, interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated {
                // Late means that the Mac was asleep; then the moment has passed.
                if Date().timeIntervalSince(next.at) < 60 {
                    for r in next.rules where Rules.shared.happened(r.when.kind, r.when.value) { break }
                }
                Senses.shared.plan()
            }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// Calls back when an answer changes, once it has held still for a moment. What already holds at the start is not news.
@MainActor final class Settled {
    private var known: Bool?, next: Bool?, waiting: DispatchWorkItem?
    private let delay: Double, off: Double, changed: @MainActor (Bool) -> Void
    /// With `off`, going off has to hold still for that long instead.
    init(_ delay: Double, off: Double? = nil, _ changed: @escaping @MainActor (Bool) -> Void) { self.delay = delay; self.off = off ?? delay; self.changed = changed }
    var current: Bool? { known }

    func now(_ on: Bool) {
        guard let was = known else { known = on; return }
        guard next != on else { return }                     // heard already, and it's being given time
        waiting?.cancel(); waiting = nil; next = nil
        guard on != was else { return }
        next = on
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.known = on; self?.next = nil; self?.changed(on) } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (on ? delay : off), execute: work)
    }
    deinit { waiting?.cancel() }
}

/// Apps that open and close, the ones in the menu bar too, which NSWorkspace sends no notification for.
@MainActor final class Apps {
    private var watching: NSKeyValueObservation?, known: Set<String> = []
    private static var open: Set<String> { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) }

    init(_ changed: @escaping @MainActor (_ id: String, _ closed: Bool) -> Void) {
        known = Self.open
        watching = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let was = self.known, now = Self.open
                    self.known = now
                    for id in now.subtracting(was).sorted() { changed(id, false) }
                    for id in was.subtracting(now).sorted() { changed(id, true) }
                }
            }
        }
    }
}

/// Whether there is a way out: over Wi‑Fi, or over anything.
@MainActor private final class Reach {
    private let monitor: NWPathMonitor, state: Settled
    init(_ over: NWPathMonitor, _ changed: @escaping @MainActor (Bool) -> Void) {
        monitor = over
        state = Settled(1.5, changed)
        monitor.pathUpdateHandler = { [weak self] path in MainActor.assumeIsolated { self?.state.now(path.status == .satisfied) } }
        monitor.start(queue: .main)
    }
    deinit { monitor.cancel() }
}

/// Something the Mac says about itself, with a notification for when it changes.
@MainActor private final class MacState {
    private let state: Settled
    private var watching: NSObjectProtocol?

    private init(_ name: Notification.Name, _ delay: Double, _ now: @escaping @Sendable () -> Bool, _ changed: @escaping @MainActor (Bool) -> Void) {
        state = Settled(delay, changed)
        state.now(now())
        watching = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.state.now(now()) } }
    }
    static func lowPower(_ changed: @escaping @MainActor (Bool) -> Void) -> MacState {
        MacState(.NSProcessInfoPowerStateDidChange, 0.3, { ProcessInfo.processInfo.isLowPowerModeEnabled }, changed)
    }
    /// From where macOS itself slows things down. It goes back and forth around there, so it has to last.
    static func heat(_ changed: @escaping @MainActor (Bool) -> Void) -> MacState {
        MacState(ProcessInfo.thermalStateDidChangeNotification, 10, { [.serious, .critical].contains(ProcessInfo.processInfo.thermalState) }, changed)
    }
    deinit { if let watching { NotificationCenter.default.removeObserver(watching) } }
}

/// macOS tells only programs that may watch the keyboard, which Glow doesn't ask for. Anyone may ask whether the light is on,
/// so this does, four times a second. It costs about 0.1% of a processor core, and only while a rule needs it.
@MainActor private final class CapsLock {
    private let state: Settled
    private var timer: Timer?

    init(_ changed: @escaping @MainActor (Bool) -> Void) {
        state = Settled(0, changed)
        look()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer?.tolerance = 0.08
    }
    private func look() { state.now(CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)) }
    deinit { timer?.invalidate() }
}

/// A tunnel with an IPv4 address of its own. macOS keeps several without one, for its own use.
@MainActor private final class VPN {
    private let state: Settled
    private var store: SCDynamicStore?, source: CFRunLoopSource?
    private static let pattern = "State:/Network/Interface/(utun|ipsec|ppp)[0-9]+/IPv4" as CFString

    init(_ changed: @escaping @MainActor (Bool) -> Void) {
        state = Settled(1.5, changed)
        var context = SCDynamicStoreContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        store = SCDynamicStoreCreate(nil, "Glow VPN" as CFString, { _, _, info in
            guard let info else { return }
            MainActor.assumeIsolated { Unmanaged<VPN>.fromOpaque(info).takeUnretainedValue().look() }
        }, &context)
        guard let store else { return }
        SCDynamicStoreSetNotificationKeys(store, nil, [Self.pattern] as CFArray)
        source = SCDynamicStoreCreateRunLoopSource(nil, store, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        look()
    }
    private func look() { state.now((SCDynamicStoreCopyKeyList(store, Self.pattern) as? [String])?.isEmpty == false) }
    deinit { if let source { CFRunLoopSourceInvalidate(source) } }
}

// Functions and not blocks: Swift wraps a block anew each time it is passed, so the system never finds the one to remove.
// They are called on the system's own threads.
private func cameraChanged(_: CMIOObjectID, _: UInt32, _: UnsafePointer<CMIOObjectPropertyAddress>?, _: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async { MainActor.assumeIsolated { Camera.current?.look() } }
    return noErr
}
private func microphoneChanged(_: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>, _: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async { MainActor.assumeIsolated { Microphone.current?.look() } }
    return noErr
}

private func soundMoved(_: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>, _: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async { MainActor.assumeIsolated { Sound.current?.look() } }
    return noErr
}

/// Where sound goes. New headphones make macOS change its mind more than once, so it waits for the last word.
@MainActor private final class Sound {
    fileprivate static weak var current: Sound?
    private var known = Headphones.output(), waiting: DispatchWorkItem?
    private var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private let moved: @MainActor (String) -> Void

    init(_ moved: @escaping @MainActor (String) -> Void) {
        self.moved = moved
        Self.current = self
        AudioObjectAddPropertyListener(AudioObjectID(kAudioObjectSystemObject), &address, soundMoved, nil)
    }

    fileprivate func look() {
        waiting?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let now = Headphones.output(), now != self.known else { return }
                self.known = now
                self.moved(now)
            }
        }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }
    deinit { waiting?.cancel(); AudioObjectRemovePropertyListener(AudioObjectID(kAudioObjectSystemObject), &address, soundMoved, nil) }
}

/// Whether any app is using a camera.
@MainActor private final class Camera {
    private let state: Settled
    private var heard: [(id: CMIOObjectID, address: CMIOObjectPropertyAddress)] = []
    fileprivate static weak var current: Camera?

    init(_ changed: @escaping @MainActor (Bool) -> Void) {
        state = Settled(0.5, changed)
        Self.current = self
        listen(CMIOObjectID(kCMIOObjectSystemObject), Self.address(kCMIOHardwarePropertyDevices))
        look()
    }

    private static func address(_ s: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(s), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private func listen(_ id: CMIOObjectID, _ address: CMIOObjectPropertyAddress) {
        guard !heard.contains(where: { $0.id == id }) else { return }
        var a = address
        if CMIOObjectAddPropertyListener(id, &a, cameraChanged, nil) == noErr { heard.append((id, a)) }
    }

    fileprivate func look() {
        var a = Self.address(kCMIOHardwarePropertyDevices), size: UInt32 = 0, used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard ids.isEmpty || CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) == noErr else { return }
        heard.removeAll { h in h.id != system && !ids.contains(h.id) }
        var on = false
        for id in ids {
            var running = Self.address(kCMIODevicePropertyDeviceIsRunningSomewhere), value: UInt32 = 0
            listen(id, running)
            if CMIOObjectGetPropertyData(id, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr, value != 0 { on = true }
        }
        state.now(on)
    }
    deinit { for var h in heard { CMIOObjectRemovePropertyListener(h.id, &h.address, cameraChanged, nil) } }
}

/// Whether any app is listening to a microphone. Looks at the apps and not at the devices, which also run for playing sound.
@MainActor final class Microphone {
    fileprivate let state: Settled
    private var heard: [(id: AudioObjectID, address: AudioObjectPropertyAddress)] = []
    fileprivate static weak var current: Microphone?

    init(_ changed: @escaping @MainActor (Bool) -> Void) {
        state = Settled(0.5, changed)
        Self.current = self
        listen(AudioObjectID(kAudioObjectSystemObject), Self.address(kAudioHardwarePropertyProcessObjectList))
        look()
    }

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private func listen(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) {
        guard !heard.contains(where: { $0.id == id }) else { return }
        var a = address
        if AudioObjectAddPropertyListener(id, &a, microphoneChanged, nil) == noErr { heard.append((id, a)) }
    }

    /// Parts of macOS listen all the time, for Siri and the like; that isn't someone using the microphone.
    private static func isSystem(_ id: AudioObjectID) -> Bool {
        var a = address(kAudioProcessPropertyPID), pid: pid_t = 0, size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &pid) == noErr else { return false }
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return false }
        return isSystem(path: String(cString: path))
    }

    /// FaceTime and Safari listen by way of such a part, so those two do count.
    static func isSystem(path: String) -> Bool {
        guard !path.contains("avconferenced"), !path.contains("WebKit") else { return false }
        return ["/System/Library/", "/usr/libexec/", "/usr/sbin/"].contains { path.hasPrefix($0) }
    }

    fileprivate func look() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = Self.address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard ids.isEmpty || AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return }
        heard.removeAll { h in h.id != system && !ids.contains(h.id) }
        var on = false
        for id in ids {
            var running = Self.address(kAudioProcessPropertyIsRunningInput), value: UInt32 = 0, n = UInt32(MemoryLayout<UInt32>.size)
            listen(id, running)
            if AudioObjectGetPropertyData(id, &running, 0, nil, &n, &value) == noErr, value != 0, !Self.isSystem(id) { on = true }
        }
        state.now(on)
    }
    deinit { for var h in heard { AudioObjectRemovePropertyListener(h.id, &h.address, microphoneChanged, nil) } }
}

extension Camera { var on: Bool? { state.current } }
extension Microphone { fileprivate var on: Bool? { state.current } }

extension Reach { fileprivate var on: Bool? { state.current } }
extension VPN { fileprivate var on: Bool? { state.current } }
extension MacState { fileprivate var on: Bool? { state.current } }
extension CapsLock { fileprivate var on: Bool? { state.current } }

extension Senses {
    /// Whether it is so right now, as far as anyone can tell.
    func says(_ w: When) -> Bool? {
        let on: Bool? = switch w.kind {
        case .camera: camera?.on
        case .microphone: microphone?.on
        case .wifi: wifi?.on
        case .internet: internet?.on
        case .vpn: vpn?.on
        case .lowpower: lowPower?.on
        case .heat: heat?.on
        case .capslock: capsLock?.on
        case .app: NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == w.value }
        case .plays: players?.on(w.value)
        case .awake: wakers?.on(w.value)
        case .script: Scripts.shared.on(w.value)
        case .front: NSWorkspace.shared.frontmostApplication?.bundleIdentifier == w.value
        default: nil
        }
        return on.map { $0 != w.ends }
    }
}

#if TOOLS
extension Senses {
    /// Who is listening to the camera and the microphone, if anyone.
    var ears: [ObjectIdentifier?] { [camera.map { ObjectIdentifier($0) }, microphone.map { ObjectIdentifier($0) }] }

    /// What each sense says now, for checking by hand.
    static func list() {
        let camera = Camera { _ in }, microphone = Microphone { _ in }, wifi = Reach(NWPathMonitor(requiredInterfaceType: .wifi)) { _ in }, internet = Reach(NWPathMonitor()) { _ in }, vpn = VPN { _ in }
        let lowPower = MacState.lowPower { _ in }, heat = MacState.heat { _ in }, caps = CapsLock { _ in }
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        for (name, on) in [("camera", camera.on), ("microphone", microphone.on), ("wifi", wifi.on), ("internet", internet.on), ("vpn", vpn.on), ("low power", lowPower.on), ("heat", heat.on), ("caps lock", caps.on)] {
            print("\(name):", on.map { $0 ? "on" : "off" } ?? "unknown")
        }
        print("sound goes to:", Headphones.output() ?? "unknown", "of", Headphones.outputs().map(\.name))
    }
}
#endif
