// Tells when a USB device or stick is plugged in or pulled out. IOKit needs no permission for this.
import Foundation
import IOKit
import IOKit.usb

@MainActor final class USB {
    static let shared = USB()
    private var port: IONotificationPortRef?
    private var known: [UInt64: (kind: CableKind, side: Float, model: String)] = [:]        // what each attached device turned out to be
    private var waiting: Set<UInt64> = []          // attached, not yet known what they are
    private var changed: ((_ kind: CableKind, _ out: Bool, _ side: Float, _ model: String) -> Void)?
    private var added: io_iterator_t = 0, removed: io_iterator_t = 0

    func watch(_ changed: @escaping (_ kind: CableKind, _ out: Bool, _ side: Float, _ model: String) -> Void) {
        self.changed = changed
        port = IONotificationPortCreate(kIOMainPortDefault)
        guard let port else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOUSBHostDevice"),
            { _, it in MainActor.assumeIsolated { USB.shared.attached(it, quietly: false) } }, nil, &added)
        attached(added, quietly: true)             // what is already there at launch; also arms the notification
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching("IOUSBHostDevice"),
            { _, it in MainActor.assumeIsolated { USB.shared.detached(it) } }, nil, &removed)
        detached(removed)
    }

    private func attached(_ it: io_iterator_t, quietly: Bool) {
        while case let device = IOIteratorNext(it), device != 0 {
            var entry: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(device, &entry)
            let id = entry
            if Self.number(device, "bDeviceClass") == 9 { IOObjectRelease(device); continue }   // hubs
            if quietly { known[id] = (Self.kind(of: device), Self.side(of: device), Self.id(of: device)); IOObjectRelease(device); continue }
            waiting.insert(id)
            identify(device, id, tries: 30)
        }
    }

    /// The interfaces, which say whether it is storage, appear a moment after the device.
    /// Looks every 20 ms and answers as soon as they are there, or after 0.6 s without them.
    private func identify(_ device: io_registry_entry_t, _ id: UInt64, tries: Int, seen: Bool = false) {
        guard waiting.contains(id) else { IOObjectRelease(device); return }      // already pulled out again
        let kind = Self.kind(of: device)
        if kind == .storage || seen || tries == 0 {
            let side = Self.side(of: device), model = Self.id(of: device)
            IOObjectRelease(device)
            waiting.remove(id)
            known[id] = (kind, side, model)
            changed?(kind, false, side, model)
            return
        }
        let found = !Self.interfaceClasses(device).isEmpty      // one more look after the first, for the rest of them
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            MainActor.assumeIsolated { self.identify(device, id, tries: tries - 1, seen: found) }
        }
    }

    private static func interfaceClasses(_ device: io_registry_entry_t) -> Set<Int> {
        var it: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(device, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var found: Set<Int> = []
        while case let child = IOIteratorNext(it), child != 0 {
            if let kind = number(child, "bInterfaceClass") { found.insert(kind) }
            IOObjectRelease(child)
        }
        return found
    }

    private func detached(_ it: io_iterator_t) {
        while case let device = IOIteratorNext(it), device != 0 {
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(device, &id)
            IOObjectRelease(device)
            waiting.remove(id)
            if let was = known.removeValue(forKey: id) { changed?(was.kind, true, was.side, was.model) }
        }
    }

    private static func number(_ entry: io_registry_entry_t, _ key: String) -> Int? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
    }

    /// Its make and model, "05ac:12a8". Two of the same model are the same to a rule; serial numbers stay unread.
    private static func id(of device: io_registry_entry_t) -> String { String(format: "%04x:%04x", number(device, "idVendor") ?? 0, number(device, "idProduct") ?? 0) }

    /// What is plugged in now, hubs left out.
    static func devices() -> [(id: String, name: String)] {
        var it: io_iterator_t = 0, found: [(id: String, name: String)] = []
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        while case let d = IOIteratorNext(it), d != 0 {
            defer { IOObjectRelease(d) }
            let id = id(of: d)
            guard number(d, "bDeviceClass") != 9, !found.contains(where: { $0.id == id }) else { continue }
            let name = IORegistryEntryCreateCFProperty(d, "USB Product Name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            found.append((id, name?.trimmingCharacters(in: .whitespaces) ?? id))
        }
        return found
    }

    private static func kind(of device: io_registry_entry_t) -> CableKind {
        if isStorage(device) { return .storage }
        let all = interfaceClasses(device)
        return all.contains(1) && !all.contains(14) ? .audio : .device        // sound, but not a webcam with a microphone
    }

    /// True for files or pictures: mass storage (class 8), or a phone or camera sharing them (PTP and MTP).
    private static func isStorage(_ device: io_registry_entry_t) -> Bool {
        var it: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(device, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(it) }
        var found = false
        while case let child = IOIteratorNext(it), child != 0 {
            if let kind = number(child, "bInterfaceClass") {
                let name = IORegistryEntryCreateCFProperty(child, "kUSBString" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
                if kind == 8 || kind == 6 || name == "MTP" { found = true }
            }
            IOObjectRelease(child)
        }
        return found
    }

    private static let model: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }()

    private static let onlyLeft = ChargerSide.portsOnlyOnLeft(model: model)

    /// Which side of the Mac a device is plugged into, through a hub too: 0 left, 1 right, 2 not known.
    /// The top byte of its location is the port, counting from 0.
    private static func side(of device: io_registry_entry_t) -> Float {
        if onlyLeft { return 0 }
        guard model.hasPrefix("MacBookPro18,"), let location = number(device, "locationID") else { return 2 }
        return location >> 24 < 2 ? 0 : 1                                  // ports 1 and 2 left, 3 right
    }

    /// The side of a USB-C port by the number macOS gives it, counting from 1.
    static func side(ofPort n: Int) -> Float {
        onlyLeft ? 0 : model.hasPrefix("MacBookPro18,") ? (n < 3 ? 0 : 1) : 2
    }

    /// The headphone socket's side: left on the 14 and 16 inch MacBook Pro, right on the Air.
    static var jackSide: Float { model.hasPrefix("MacBookPro18,") ? 0 : onlyLeft ? 1 : 2 }

    /// The side the network cable is on.
    static func networkSide() -> Float { let found = network(); return found.adapter ?? found.other ?? 2 }

    static func hasNetworkDevice() -> Bool { network().adapter != nil }

    private static func network() -> (adapter: Float?, other: Float?) {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS else { return (nil, nil) }
        defer { IOObjectRelease(it) }
        var best: Float?, fallback: Float?
        while case let device = IOIteratorNext(it), device != 0 {
            defer { IOObjectRelease(device) }
            guard number(device, "bDeviceClass") != 9 else { continue }
            if isNetwork(device) { best = side(of: device) } else { fallback = side(of: device) }
        }
        return (best, fallback)
    }

    /// RNDIS, or the standard USB Ethernet kinds.
    private static func isNetwork(_ device: io_registry_entry_t) -> Bool {
        var it: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(device, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(it) }
        var found = false
        while case let child = IOIteratorNext(it), child != 0 {
            let kind = number(child, "bInterfaceClass"), sub = number(child, "bInterfaceSubClass")
            if kind == 224 || (kind == 2 && (sub == 6 || sub == 13)) { found = true }
            IOObjectRelease(child)
        }
        return found
    }

    #if TOOLS
    /// Prints what is plugged in now, for checking the detection.
    func list() {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(it) }
        var count = 0
        while case let device = IOIteratorNext(it), device != 0 {
            let name = IORegistryEntryCreateCFProperty(device, "USB Product Name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            print("\(name ?? "?") hub=\(Self.number(device, "bDeviceClass") == 9) kind=\(Self.kind(of: device)) side=\(Self.side(of: device))")
            IOObjectRelease(device); count += 1
        }
        print("devices: \(count), network side: \(Self.networkSide())")
    }
    #endif
}
