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

    static func test() {
        func run(_ name: String, _ start: Reading, _ steps: [Reading], missing: Set<Int> = []) {
            var rules = BatteryRules(start), out: [String] = []
            for (i, r) in steps.enumerated() {
                guard let n = rules.news(r) else { continue }
                if missing.contains(i) { out.append("(\(n) missed)"); continue }
                rules.shown(n, r); out.append("\(n)@\(r.percent)")
            }
            print("\(name): \(out.joined(separator: " "))")
        }
        func down(_ p: [Int]) -> [Reading] { p.map { Reading(percent: $0, plugged: false, charged: false) } }
        func up(_ p: [Int]) -> [Reading] { p.map { Reading(percent: $0, plugged: true, charged: $0 >= 100) } }
        run("drain 25 to 5", down([25])[0], down(Array((5...24).reversed())))
        run("jitter", down([25])[0], down([21, 20, 21, 20, 22, 20, 19]))
        run("asleep past both", down([30])[0], down([8, 7]))
        run("opened at 15", down([15])[0], down([14, 12, 10, 9]))
        run("charge, stay, dip", up([90])[0], up([95, 99, 100, 100, 99, 100]))
        run("opened full", up([100])[0], up([100, 99, 100]))
        run("two rounds", down([30])[0], down([20, 10]) + up([40, 100]) + down([60, 20, 10]) + up([100]))
        run("behind a film", down([25])[0], down([20, 19, 18, 17]), missing: [0, 1])
        run("low but plugged", up([25])[0], up([19, 9, 12]))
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
