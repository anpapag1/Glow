// Tells when a wired network link comes up or goes away: an Ethernet cable or adapter,
// or a phone sharing its internet over USB. Reading this needs no permission.
import Foundation
import SystemConfiguration

@MainActor final class Wired {
    static let shared = Wired()
    private var store: SCDynamicStore?
    private var known: Set<String> = []
    private var last: (out: Bool, at: Date)?
    private var changed: ((_ out: Bool) -> Void)?

    func watch(_ changed: @escaping (_ out: Bool) -> Void) {
        self.changed = changed
        store = SCDynamicStoreCreate(nil, "Glow" as CFString, { _, _, _ in
            MainActor.assumeIsolated { Wired.shared.update() }
        }, nil)
        guard let store else { return }
        known = active()
        SCDynamicStoreSetNotificationKeys(store, ["State:/Network/Interface"] as CFArray,
                                          ["State:/Network/Interface/[^/]+/Link"] as CFArray)
        CFRunLoopAddSource(CFRunLoopGetMain(), SCDynamicStoreCreateRunLoopSource(nil, store, 0), .commonModes)
    }

    /// Answers at once. One cable can bring up several interfaces, so the same news within a second counts once.
    private func update() {
        let now = active(), out: Bool
        if !now.subtracting(known).isEmpty { out = false }
        else if !known.subtracting(now).isEmpty { out = true }
        else { return }
        known = now
        if let last, last.out == out, Date().timeIntervalSince(last.at) < 1 { return }
        last = (out, Date())
        changed?(out)
    }

    /// Interfaces with a live link, leaving out Wi-Fi. feth* is what USB tethering tools create.
    func active() -> Set<String> {
        let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let wifi = Set(all.filter { SCNetworkInterfaceGetInterfaceType($0) == kSCNetworkInterfaceTypeIEEE80211 }
            .compactMap { SCNetworkInterfaceGetBSDName($0) as String? })
        guard let keys = SCDynamicStoreCopyKeyList(store, "State:/Network/Interface/(en|feth)[0-9]+/Link" as CFString) as? [String] else { return [] }
        // Other software makes feth* too (ZeroTier for one), so there has to be a phone or adapter behind it.
        let tethered = USB.hasNetworkDevice()
        return Set(keys.compactMap { key in
            let name = String(key.split(separator: "/")[3])
            guard !wifi.contains(name), tethered || !name.hasPrefix("feth"), let value = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                  value["Active"] as? Bool == true else { return nil }
            return name
        })
    }

    #if TOOLS
    /// Prints the live wired links, for checking the detection.
    func list() {
        store = SCDynamicStoreCreate(nil, "Glow" as CFString, nil, nil)
        print("wired: \(active().sorted())")
    }
    #endif
}
