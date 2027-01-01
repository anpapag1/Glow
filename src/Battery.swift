// Tells when the battery runs low (20%, 10%) and when it has finished charging.
import Foundation
import IOKit
import IOKit.ps

enum BatteryNews: Int, CaseIterable {
    case low, critical, full                 // in the shader's order
    var key: String { "light.battery.\(self)" }
}

/// Decides what is worth showing. Holds no clock and asks nothing of the Mac, so it can be stepped through.
struct BatteryRules {
    struct Reading { var percent: Int, plugged: Bool, charged: Bool }
    static let low = 20, critical = 10
    private var lowReady: Bool, criticalReady: Bool, fullReady: Bool
    private var fullAt = 100

    /// Whatever already holds when Glow opens is not news.
    init(_ r: Reading) {
        lowReady = r.percent > Self.low; criticalReady = r.percent > Self.critical
        fullReady = !(r.plugged && (r.charged || r.percent >= 100))
    }

    /// What should be shown now. Stays the same until `shown`, so a moment missed behind a film comes later.
    mutating func news(_ r: Reading) -> BatteryNews? {
        // A few percent of slack, so that a reading going back and forth doesn't repeat it.
        if r.percent >= Self.low + 3 { lowReady = true }
        if r.percent >= Self.critical + 3 { criticalReady = true }
        if r.percent <= fullAt - 3 { fullReady = true }
        if r.plugged { return fullReady && (r.charged || r.percent >= 100) ? .full : nil }
        if r.percent <= Self.critical { return criticalReady ? .critical : nil }
        return r.percent <= Self.low && lowReady ? .low : nil
    }

    mutating func shown(_ n: BatteryNews, _ r: Reading) {
        switch n {
        case .low: lowReady = false
        case .critical: lowReady = false; criticalReady = false
        case .full: fullReady = false; fullAt = r.percent
        }
    }

}

func batteryReading() -> BatteryRules.Reading? {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for source in list {
        guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
              d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let now = d[kIOPSCurrentCapacityKey] as? Int, let most = d[kIOPSMaxCapacityKey] as? Int, most > 0 else { continue }
        return .init(percent: Int((Double(now) * 100 / Double(most)).rounded()), plugged: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                     charged: d[kIOPSIsChargedKey] as? Bool ?? false)
    }
    return nil
}

/// Where the power comes in.
enum ChargePort: Equatable {
    case magSafe, usbC(side: Float)

    /// Each port says whether it is the one taking power. A phone or a disk in another port doesn't count.
    @MainActor static func current() -> ChargePort? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOPortFeaturePowerIn"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        var found: ChargePort?
        while case let port = IOIteratorNext(it), port != 0 {
            defer { IOObjectRelease(port) }
            func prop(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(port, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            guard prop("Active") as? Bool == true else { continue }
            if (prop("ParentPortTypeDescription") as? String)?.contains("MagSafe") == true { return .magSafe }
            found = .usbC(side: USB.side(ofPort: prop("ParentPortNumber") as? Int ?? 0))
        }
        return found ?? (onACPower() == true ? only(connected()) : nil)
    }

    /// Through a hub no port says it takes power. It still has to come in by one with something in it, so when those are all on one side, that's the side.
    static func only(_ ports: [ChargePort]) -> ChargePort? {
        if ports.contains(.magSafe) { return .magSafe }                 // nothing but power comes in by it
        guard let first = ports.first, first != .usbC(side: 2) else { return nil }
        return ports.allSatisfy { $0 == first } ? first : nil
    }

    /// The ports with something in them.
    @MainActor private static func connected() -> [ChargePort] {
        var found: [ChargePort] = []
        for cls in ["AppleTCControllerType10", "AppleTCControllerType11", "AppleHPMInterfaceType10", "AppleHPMInterfaceType11"] {
            var it: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &it) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(it) }
            while case let port = IOIteratorNext(it), port != 0 {
                defer { IOObjectRelease(port) }
                func prop(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(port, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
                guard prop("ConnectionActive") as? Bool == true, let kind = prop("PortTypeDescription") as? String else { continue }
                if kind.contains("MagSafe") { found.append(.magSafe) }
                else if kind == "USB-C" { found.append(.usbC(side: USB.side(ofPort: prop("PortNumber") as? Int ?? 0))) }
            }
        }
        return found
    }
}

@MainActor final class Battery {
    static let shared = Battery()
    private var rules: BatteryRules?

    /// `show` answers false when it couldn't be shown just now; it is offered again at the next change.
    func changed(_ show: (BatteryNews) -> Bool) {
        guard let r = batteryReading() else { return }
        if rules == nil { rules = BatteryRules(r) }
        if let n = rules?.news(r), show(n) { rules?.shown(n, r) }
    }
}

/// How the Mac is charging just now, for the card that shows it.
@MainActor final class Charger: ObservableObject {
    static let shared = Charger()
    struct Now: Equatable {
        var full: Bool, port: ChargePort?            // nil when it can't be told
        var side: Float { if case .usbC(let side)? = port { side } else { port == nil ? 2 : 0 } }
        /// The state of the charger's card it stands for, and of the one for a full battery. None for a side or a charger nobody can tell.
        var state: String? { side == 0 ? "left" : side == 1 ? "right" : nil }
        var fullBy: String? { full ? port.map { $0 == .magSafe ? "magsafe" : "usb" } : nil }
    }
    @Published private(set) var now: Now?            // nil on battery
    private(set) var last: Now?                      // the one before it came out

    /// Asks the ports again. They can be a moment late, so it looks twice.
    func changed() {
        set(Self.read())
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MainActor.assumeIsolated { self.set(Self.read()) } }
    }
    func set(_ new: Now?) {
        if let new { last = new }
        if new != now { now = new }
    }

    private static func read() -> Now? {
        guard let battery = batteryReading(), battery.plugged else { return nil }
        return Now(full: battery.charged || battery.percent >= 100, port: ChargePort.current())
    }
}
