// Tells when a mouse, keyboard or trackpad is about to run out. Apple's own say how full they are in the registry, which
// anyone may read. It sends no news of a change, so this looks every 15 minutes, and only while there is such a device.
import Foundation
import IOKit

/// Decides which devices are worth a light. Like BatteryRules, it holds no clock and asks nothing of the Mac.
struct GadgetRules {
    struct Reading: Equatable { var id: String, name: String, percent: Int, charging: Bool }
    /// Some days before the end, and before the warnings of macOS itself, which come in the last few percent.
    static let low = 15
    /// By device, and kept when it goes: a mouse that falls asleep and comes back hasn't been charged.
    private var ready: [String: Bool] = [:]

    /// Whatever already holds when Glow opens is not news.
    init(_ now: [Reading]) { for r in Self.sound(now) { ready[r.id] = r.percent > Self.low } }

    /// Who should be shown now, the emptiest first. Stays the same until `shown`.
    mutating func news(_ now: [Reading]) -> [Reading] {
        Self.sound(now).filter { r in
            // A few percent of slack, so that a reading going back and forth doesn't repeat it.
            if ready[r.id] == nil || r.percent >= Self.low + 5 { ready[r.id] = true }
            return !r.charging && r.percent <= Self.low && ready[r.id] == true
        }
    }

    mutating func shown(_ due: [Reading]) { for r in due { ready[r.id] = false } }

    /// A device says 0 until it has been asked, and can be there twice, by cable and by Bluetooth.
    private static func sound(_ now: [Reading]) -> [Reading] {
        Dictionary(grouping: now.filter { (1...100).contains($0.percent) }, by: \.id).values.map { same in
            var r = same.min { $0.percent < $1.percent }!
            r.charging = same.contains(where: \.charging)
            return r
        }
        .sorted { ($0.percent, $0.id) < ($1.percent, $1.id) }
    }
}

@MainActor final class Gadgets {
    static let shared = Gadgets()
    nonisolated static let key = "light.gadgets"
    private var rules: GadgetRules?
    private var port: IONotificationPortRef?, arrived: io_iterator_t = 0
    private var timer: Timer?, waiting: DispatchWorkItem?

    /// Listens while the card is on. Call it when the settings change.
    func check() {
        let wanted = P.livingLight && P.bool(Self.key, true)
        guard wanted != (port != nil) else { return }
        if wanted { listen() } else { stop() }
    }

    private func listen() {
        port = IONotificationPortCreate(kIOMainPortDefault)
        guard let port else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOHIDDevice"),
            { _, it in MainActor.assumeIsolated { Gadgets.drain(it); Gadgets.shared.soon() } }, nil, &arrived)
        Self.drain(arrived)                        // also arms the notification
        look()
    }

    private func stop() {
        timer?.invalidate(); timer = nil
        waiting?.cancel(); waiting = nil
        if let port { IONotificationPortDestroy(port) }
        port = nil
        if arrived != 0 { IOObjectRelease(arrived); arrived = 0 }
    }

    private static func drain(_ it: io_iterator_t) { while case let s = IOIteratorNext(it), s != 0 { IOObjectRelease(s) } }

    /// Something connected or the Mac woke up. A device needs a moment to say how full it is.
    func soon() {
        guard port != nil else { return }
        waiting?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { Gadgets.shared.look() } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    private func look() {
        let now = Self.readings()
        if rules == nil { rules = GadgetRules(now) }
        if let due = rules?.news(now), !due.isEmpty, show(due) { rules?.shown(due) }
        if now.isEmpty { timer?.invalidate(); timer = nil }
        else if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { _ in MainActor.assumeIsolated { Gadgets.shared.look() } }
            timer?.tolerance = 5 * 60
        }
    }

    /// False if it can't be seen just now; the next look offers it again.
    private func show(_ due: [GadgetRules.Reading]) -> Bool {
        let light = LivingLight.shared
        guard light.hearsRules, light.isIdle, light.show(Self.key, .gadget) else { return false }
        LivingLight.about = due.map { "\($0.name), \($0.percent)%" }.joined(separator: " · ")
        return true
    }

    /// Everything connected that says how full it is.
    static func readings() -> [GadgetRules.Reading] {
        each { _, prop in
            guard let percent = prop("BatteryPercent") as? Int else { return nil }
            let name = (prop("Product") as? String).flatMap { $0.isEmpty ? nil : $0 } ?? t("Συσκευή", "Device")
            // The lowest bit is set while it has power from a cable; macOS keeps its own warning back then too.
            let cable = (prop("BatteryStatusFlags") as? Int ?? 0) & 1 == 1 || prop("Transport") as? String == "USB"
            return .init(id: prop("DeviceAddress") as? String ?? "\(name) \(prop("LocationID") as? Int ?? 0)", name: name, percent: percent, charging: cable)
        }
    }

    /// Mice, keyboards and trackpads have drivers of different kinds, so it goes by what they say and not by their class.
    private static func each<T>(_ read: (io_service_t, (String) -> Any?) -> T?) -> [T] {
        var it: io_iterator_t = 0, found: [T] = []
        let what = ["IOProviderClass": "IOService", "IOPropertyExistsMatch": "BatteryPercent"] as CFDictionary
        guard IOServiceGetMatchingServices(kIOMainPortDefault, what, &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            if let r = read(s, { IORegistryEntryCreateCFProperty(s, $0 as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }) { found.append(r) }
        }
        return found
    }

    #if TOOLS
    /// Prints every mouse, keyboard and trackpad that says how full it is, for checking by hand.
    static func list() {
        let all = zip(readings(), each { s, prop in prop("BatteryPercent") as? Int == nil ? nil : "\(IOObjectCopyClass(s).takeRetainedValue()), by \(prop("Transport") as? String ?? "?"), flags \(prop("BatteryStatusFlags").map { "\($0)" } ?? "none")" })
        for (r, more) in all { print("battery of \(r.name): \(r.percent)%\(r.charging ? ", charging" : r.percent <= GadgetRules.low ? ", low" : "") (\(more))") }
        print("mice, keyboards and trackpads with a battery:", readings().count)
    }
    #endif
}
