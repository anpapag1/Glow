// Tells when Bluetooth headphones or speakers appear, and when something goes in or out of the headphone socket. CoreAudio needs no permission for this.
import CoreAudio
import Foundation

@MainActor final class Headphones {
    static let shared = Headphones()
    private var known: Set<String> = []
    private var last = Date.distantPast
    private var jackIn = false

    func watch(_ connected: @escaping @MainActor () -> Void, named: @escaping @MainActor (_ name: String, _ out: Bool) -> Bool, jack: @escaping @MainActor (_ out: Bool) -> Void) {
        known = Self.current()
        jackIn = Self.inJack()
        var address = Self.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in
            MainActor.assumeIsolated {
                let plugged = Self.inJack()
                if plugged != self.jackIn { self.jackIn = plugged; jack(!plugged) }
                // One pair of headphones shows up as several devices; answer the first, skip the rest.
                let now = Self.current()
                let added = now.subtracting(self.known), gone = self.known.subtracting(now), new = !added.isEmpty
                self.known = now
                // A rule for this very pair goes before what every pair gets.
                if added.map({ named($0, false) }).contains(true) { self.last = Date(); return }
                if gone.map({ named($0, true) }).contains(true) { return }
                guard new, Date().timeIntervalSince(self.last) > 2 else { return }
                self.last = Date()
                connected()
            }
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// The socket has a built-in sound device of its own, next to the speakers, that exists only while something is plugged in.
    static func inJack() -> Bool { builtInOutputs().contains { !$0.contains("Speaker") } }

    /// Identifiers of the Mac's own sound outputs.
    static func builtInOutputs() -> [String] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var transport: UInt32 = 0, n = UInt32(MemoryLayout<UInt32>.size), a = address(kAudioDevicePropertyTransportType)
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &transport) == noErr, transport == kAudioDeviceTransportTypeBuiltIn else { return nil }
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0 else { return nil }
            var uid: Unmanaged<CFString>?, m = UInt32(MemoryLayout<Unmanaged<CFString>?>.size), u = address(kAudioDevicePropertyDeviceUID)
            guard AudioObjectGetPropertyData(id, &u, 0, nil, &m, &uid) == noErr else { return nil }
            return uid?.takeRetainedValue() as String?
        }
    }

    /// What sound goes to now.
    static func output() -> String? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice), id = AudioDeviceID(0), n = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &id) == noErr else { return nil }
        return outputs().first { $0.id == id }?.name
    }

    /// Names of the Bluetooth devices that can play sound.
    static func current() -> Set<String> {
        Set(outputs().filter { [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains($0.transport) }.map(\.name))
    }

    /// Everything that can play sound.
    static func outputs() -> [(id: AudioDeviceID, name: String, transport: UInt32)] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var transport: UInt32 = 0, n = UInt32(MemoryLayout<UInt32>.size)
            var a = address(kAudioDevicePropertyTransportType)
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &transport) == noErr else { return nil }
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0 else { return nil }
            var name: Unmanaged<CFString>?, m = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var na = address(kAudioObjectPropertyName)
            guard AudioObjectGetPropertyData(id, &na, 0, nil, &m, &name) == noErr, let value = name?.takeRetainedValue() else { return nil }
            return (id, value as String, transport)
        }
    }
}
