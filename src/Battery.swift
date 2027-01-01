// Tells when the battery runs low, twice, and when it has charged as far as it should.
import Foundation
import IOKit
import IOKit.ps

enum BatteryNews: Int, CaseIterable {
    case low, critical, full                 // in the shader's order
    var key: String { "light.battery.\(self)" }
}

/// Decides what is worth showing. Holds no clock and asks nothing of the Mac, so it can be stepped through.
struct BatteryRules {
    struct Reading { var percent: Int, plugged: Bool, charged: Bool, charging = false }
    private var levels: Levels
    private var lowReady: Bool, criticalReady: Bool, fullReady: Bool
    private var fullAt: Int
    private var filling: Bool, last: Reading     // whether it has been charging since the power went in, and the reading before this one

    /// Whatever already holds when Glow opens is not news.
    init(_ r: Reading, _ l: Levels = Levels()) {
        levels = l; last = r; filling = r.charging
        lowReady = r.percent > l.low; criticalReady = r.percent > l.critical
        fullReady = !(r.plugged && (r.charged || r.percent >= l.full)); fullAt = min(l.full, r.percent)
    }

    /// Someone chose other levels. What already holds then isn't news either.
    mutating func use(_ l: Levels) {
        if l.low != levels.low { lowReady = last.percent > l.low }
        if l.critical != levels.critical { criticalReady = last.percent > l.critical }
        if l.full != levels.full { fullReady = !(last.plugged && (last.charged || last.percent >= l.full)); fullAt = min(l.full, last.percent) }
        levels = l
    }

    /// At a charge limit macOS stops charging, a few percent early at times, and doesn't call the battery charged.
    /// It isn't charging for a moment after the power goes in either, so it has to have been charging first.
    private func isFull(_ r: Reading) -> Bool {
        r.charged || r.percent >= levels.full || (levels.full < 100 && filling && !r.charging && r.percent >= levels.full - 3)
    }

    /// What should be shown now. Stays the same until `shown`, so a moment missed behind a film comes later.
    mutating func news(_ r: Reading) -> BatteryNews? {
        // A few percent of slack, so that a reading going back and forth doesn't repeat it.
        last = r
        if r.percent >= levels.low + 3 { lowReady = true }
        if r.percent >= levels.critical + 3 { criticalReady = true }
        if r.percent <= fullAt - 3 { fullReady = true }
        filling = r.plugged && (filling || r.charging)
        if r.plugged { return fullReady && isFull(r) ? .full : nil }
        if r.percent <= levels.critical { return criticalReady ? .critical : nil }
        return r.percent <= levels.low && lowReady ? .low : nil
    }

    mutating func shown(_ n: BatteryNews, _ r: Reading) {
        switch n {
        case .low: lowReady = false
        case .critical: lowReady = false; criticalReady = false
        case .full: fullReady = false; fullAt = r.percent
        }
    }
}

extension BatteryRules {
    /// Where the warnings come, and what counts as full.
    struct Levels: Equatable {
        static let lows = [10, 15, 20, 25, 30, 40, 50], criticals = [5, 10, 15, 20, 25], fulls = [80, 85, 90, 95, 100]
        var low = 20, critical = 10, full = 100

        init() {}
        /// What was saved. A level Glow doesn't offer goes back to its own, and so do two in the wrong order.
        init(low: Int?, critical: Int?, full: Int?) {
            if let full, Self.fulls.contains(full) { self.full = full }
            let l = low.flatMap { Self.lows.contains($0) ? $0 : nil } ?? self.low, c = critical.flatMap { Self.criticals.contains($0) ? $0 : nil } ?? self.critical
            if l > c { self.low = l; self.critical = c }
        }
    }
}

extension P {
    static let batteryLow = "batteryLow"
    static let batteryCritical = "batteryCritical"
    static let batteryFull = "batteryFull"
    static var levels: BatteryRules.Levels {
        func saved(_ k: String) -> Int? { defaults.object(forKey: k) as? Int }
        return .init(low: saved(batteryLow), critical: saved(batteryCritical), full: saved(batteryFull))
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
                     charged: d[kIOPSIsChargedKey] as? Bool ?? false, charging: d[kIOPSIsChargingKey] as? Bool ?? false)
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
        if rules == nil { rules = BatteryRules(r, P.levels) } else { rules?.use(P.levels) }
        if let n = rules?.news(r), show(n) { rules?.shown(n, r) }
    }
}
