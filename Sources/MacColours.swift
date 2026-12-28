import AppKit

/// The pointer colours in System Settings, Accessibility, Display. While they're on, every app paints its own coloured
/// arrow over whatever pointer is in use, so nothing Scamp puts there can be seen.
enum MacColours {
    private static let home = "com.apple.universalaccess" as CFString
    static var areOn: Bool { CFPreferencesAppSynchronize(home); return CFPreferencesGetAppBooleanValue("cursorIsCustomized" as CFString, home, nil) }
    /// Opens Settings right at the button that turns them off.
    static func openSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?AX_POINTER_RESET_COLOR")!) }
}
