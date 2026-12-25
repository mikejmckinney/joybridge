import AppKit

/// The permission to control the Mac. macOS wants it for key presses, for the
/// pointer and for creating a virtual gamepad.
enum Accessibility {
    static func isAllowed(askingUser ask: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): ask] as CFDictionary)
    }

    /// Opens the list of apps that may control the Mac. System Settings has
    /// another page called Accessibility, which is easy to end up on instead.
    static func openSettings() {
        let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: page) { NSWorkspace.shared.open(url) }
    }
}
