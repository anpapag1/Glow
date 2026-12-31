// Whether something fills the screen: a film, a game, a presentation. Needs no permission.
import AppKit

@MainActor enum FullScreen {
    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let calls: (Connection, CopySpaces)? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW | RTLD_LOCAL),
              let c = dlsym(h, "SLSMainConnectionID"), let s = dlsym(h, "SLSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(c, to: Connection.self), unsafeBitCast(s, to: CopySpaces.self))
    }()

    static func isActive(on screen: NSScreen) -> Bool { inOwnSpace(screen) || covered(screen) }

    /// The green button: the app gets a desktop of its own, which macOS marks as type 4.
    private static func inOwnSpace(_ screen: NSScreen) -> Bool {
        guard let calls, let displays = calls.1(calls.0())?.takeRetainedValue() as? [[String: Any]] else { return false }
        let id = CGDisplayCreateUUIDFromDisplayID(IslandController.displayID(screen))?.takeRetainedValue()
        let name = id.flatMap { CFUUIDCreateString(nil, $0) as String? }
        let mine = displays.first { $0["Display Identifier"] as? String == name } ?? (displays.count == 1 ? displays[0] : nil)
        return (mine?["Current Space"] as? [String: Any])?["type"] as? Int == 4
    }

    /// Games and players that put one plain window over everything, menu bar included.
    private static func covered(_ screen: NSScreen) -> Bool {
        let whole = CGDisplayBounds(IslandController.displayID(screen)), me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { w in
            guard w[kCGWindowLayer as String] as? Int == 0, w[kCGWindowOwnerPID as String] as? Int32 != me, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.9,
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
            return r.contains(whole)
        }
    }
}
