// From Veylit, MIT. See LICENSE.
import AppKit

/// A window space above the lock screen. Used by the card and by the charging light.
final class LockSpace {
    typealias Connection = @convention(c) () -> Int32
    typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    typealias Level = @convention(c) (Int32, Int32, Int32) -> Int32
    // These three answer nothing. Since macOS 27 what looks like their result is noise
    // (it used to happen to be 0), so success is judged by where the card ends up.
    typealias Spaces = @convention(c) (Int32, CFArray) -> Void
    typealias Move = @convention(c) (Int32, Int32, CFArray, Int32) -> Void
    typealias Where = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private let handle: UnsafeMutableRawPointer
    private let connection: Int32
    private let space: Int32
    private let showSpaces: Spaces
    private let hideSpaces: Spaces
    private let move: Move
    private let spacesOf: Where?
    private var visible = false

    init?() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW | RTLD_LOCAL) else { return nil }
        guard let c = dlsym(h, "SLSMainConnectionID"), let s = dlsym(h, "SLSSpaceCreate"), let l = dlsym(h, "SLSSpaceSetAbsoluteLevel"),
              let show = dlsym(h, "SLSShowSpaces"), let hide = dlsym(h, "SLSHideSpaces"), let m = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { dlclose(h); return nil }
        handle = h
        connection = unsafeBitCast(c, to: Connection.self)()
        space = unsafeBitCast(s, to: Create.self)(connection, 1, 0)
        showSpaces = unsafeBitCast(show, to: Spaces.self)
        hideSpaces = unsafeBitCast(hide, to: Spaces.self)
        move = unsafeBitCast(m, to: Move.self)
        spacesOf = dlsym(h, "SLSCopySpacesForWindows").map { unsafeBitCast($0, to: Where.self) }
        guard space > 0, unsafeBitCast(l, to: Level.self)(connection, space, 400) == 0 else { dlclose(h); return nil }
    }

    func show(_ panel: NSPanel) {
        showSpaces(connection, [space] as CFArray)
        move(connection, space, [panel.windowNumber] as CFArray, 7)
        visible = true
    }

    /// The card has left the ordinary desktops, so it is in the space above the lock screen.
    func holds(_ panel: NSPanel) -> Bool {
        guard let spacesOf else { return true }
        return (spacesOf(connection, 7, [panel.windowNumber] as CFArray)?.takeRetainedValue() as? [Int] ?? []).isEmpty
    }

    func hide() { if visible { hideSpaces(connection, [space] as CFArray); visible = false } }
}

