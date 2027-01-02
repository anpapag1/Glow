// Two things an app does that anyone may notice: it plays sound, or it keeps the Mac awake.
// macOS tells both to any program without a permission. Only that it plays, never what.
import AppKit
import CoreAudio
import IOKit.pwr_mgt

/// Which app a running program belongs to.
enum Owner {
    /// Safari plays through a part of macOS. This is how Activity Monitor and the privacy settings know whose it is; without it,
    /// such a part belongs to nobody.
    private static let responsible: (@convention(c) (pid_t) -> pid_t)? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }

    /// Its bundle id: of the app it's inside, or else of the one that started it.
    static func app(_ pid: pid_t) -> String? {
        if let id = inside(pid) { return id }
        guard let other = responsible?(pid), other > 0, other != pid else { return nil }
        return inside(other)
    }
    private static func inside(_ pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
        return BreakCount.app(String(cString: path)).flatMap { Bundle(path: $0)?.bundleIdentifier }
    }
}

private func playersChanged(_: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>, _: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async { MainActor.assumeIsolated { Players.current?.look() } }
    return noErr
}

/// Which of some apps play sound. The sound has to stop for two seconds to be over: between two songs, or two rings of an alarm, it isn't.
@MainActor final class Players {
    fileprivate static weak var current: Players?
    private var apps: [String: Settled] = [:], owners: [AudioObjectID: String] = [:]
    private var heard: [(id: AudioObjectID, address: AudioObjectPropertyAddress)] = []
    private let changed: @MainActor (_ app: String, _ on: Bool) -> Void

    init(_ changed: @escaping @MainActor (_ app: String, _ on: Bool) -> Void) {
        self.changed = changed
        Self.current = self
        listen(AudioObjectID(kAudioObjectSystemObject), Self.address(kAudioHardwarePropertyProcessObjectList))
    }

    func listen(_ ids: Set<String>) {
        apps = apps.filter { ids.contains($0.key) }
        for id in ids where apps[id] == nil { apps[id] = Settled(0.1, off: 2) { [weak self] on in self?.changed(id, on) } }
        look()
    }
    func on(_ app: String) -> Bool? { apps[app]?.current }

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    private static func number(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32? {
        var a = address(s), value: UInt32 = 0, n = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &value) == noErr ? value : nil
    }
    private func listen(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) {
        guard !heard.contains(where: { $0.id == id }) else { return }
        var a = address
        if AudioObjectAddPropertyListener(id, &a, playersChanged, nil) == noErr { heard.append((id, a)) }
    }

    fileprivate func look() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = Self.address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard ids.isEmpty || AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return }
        heard.removeAll { h in h.id != system && !ids.contains(h.id) }
        owners = owners.filter { ids.contains($0.key) }
        var playing: Set<String> = []
        for id in ids {
            if owners[id] == nil { owners[id] = Self.number(id, kAudioProcessPropertyPID).flatMap { Owner.app(pid_t(bitPattern: $0)) } ?? "" }
            guard let app = owners[id], apps[app] != nil else { continue }
            listen(id, Self.address(kAudioProcessPropertyIsRunning))          // macOS never announces the one for output alone
            if Self.number(id, kAudioProcessPropertyIsRunningOutput) == 1 { playing.insert(app) }
        }
        for (app, state) in apps { state.now(playing.contains(app)) }
    }
    deinit { for var h in heard { AudioObjectRemovePropertyListener(h.id, &h.address, playersChanged, nil) } }
}

/// Which of some apps keep the Mac or its display awake. macOS announces a change only when nobody else does too, so this asks once
/// a second, and only while a rule needs it. Some apps let go and take hold again every minute, so it's over after four seconds.
@MainActor final class Wakers {
    private var apps: [String: Settled] = [:], owners: [pid_t: String] = [:], timer: Timer?
    private let changed: @MainActor (_ app: String, _ on: Bool) -> Void

    init(_ changed: @escaping @MainActor (_ app: String, _ on: Bool) -> Void) {
        self.changed = changed
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer?.tolerance = 0.3
    }

    func listen(_ ids: Set<String>) {
        apps = apps.filter { ids.contains($0.key) }
        for id in ids where apps[id] == nil { apps[id] = Settled(0, off: 4) { [weak self] on in self?.changed(id, on) } }
        look()
    }
    func on(_ app: String) -> Bool? { apps[app]?.current }

    nonisolated static func holds(_ a: [String: Any]) -> Bool {
        guard let type = (a["AssertionTrueType"] ?? a[kIOPMAssertionTypeKey]) as? String, a[kIOPMAssertionLevelKey] as? Int ?? 0 > 0 else { return false }
        return [kIOPMAssertPreventUserIdleSystemSleep, kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertionTypePreventSystemSleep, kIOPMAssertionTypeNoIdleSleep, kIOPMAssertionTypeNoDisplaySleep].contains(type)
    }

    private func look() {
        var all: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess, let held = all?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return }
        let pids = Set(held.filter { $0.value.contains(where: Self.holds) }.map(\.key.int32Value))
        owners = owners.filter { pids.contains($0.key) }
        for pid in pids where owners[pid] == nil { owners[pid] = Owner.app(pid) ?? "" }
        let holding = Set(owners.values)
        for (app, state) in apps { state.now(holding.contains(app)) }
    }
    deinit { timer?.invalidate() }
}

extension Senses {
    /// What an app or a script began or stopped doing. One that plays until it stops waits like a signal does, and its end is the answer.
    func app(_ kind: When.Kind, _ app: String, _ on: Bool) {
        if on { Answers.shared.heard(kind, app) } else {
            Answers.shared.clear(app, hue: nil, kind: kind)
            Rules.shared.happened(kind, app, ends: true)
        }
    }
}

#if TOOLS
extension Senses {
    /// Prints what some apps do, for checking by hand: --hear <seconds> <bundle id> ...
    static func hear(_ seconds: Double, _ apps: Set<String>) {
        let start = Date()
        func say(_ what: String) -> @MainActor (String, Bool) -> Void { { print(String(format: "%5.1f s", -start.timeIntervalSinceNow), $0, what, $1 ? "on" : "off") } }
        let players = Players(say("plays")), wakers = Wakers(say("awake"))
        players.listen(apps); wakers.listen(apps)
        for a in apps.sorted() { print("at first:", a, "plays", players.on(a) == true ? "on" : "off", "awake", wakers.on(a) == true ? "on" : "off") }
        var before = rusage(), after = rusage(); getrusage(RUSAGE_SELF, &before)
        RunLoop.main.run(until: start.addingTimeInterval(seconds))
        getrusage(RUSAGE_SELF, &after)
        func s(_ r: rusage) -> Double { Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
        print(String(format: "processor: %.2f%%", (s(after) - s(before)) / seconds * 100))
    }
}
#endif
