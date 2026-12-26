import AppKit
import ServiceManagement

/// The permission to control the Mac. macOS wants it for key presses, for the
/// pointer and for creating a virtual gamepad.
enum Accessibility {
    static func isAllowed(askingUser ask: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): ask] as CFDictionary)
    }
}

/// Pages of System Settings that JoyBridge sends people to.
enum SettingsPage: String {
    /// The apps that may control the Mac. System Settings has another page
    /// called Accessibility, which is easy to end up on instead.
    case accessibility = "com.apple.preference.security?Privacy_Accessibility"
    case notifications = "com.apple.Notifications-Settings.extension"
    case bluetooth = "com.apple.preference.security?Privacy_Bluetooth"
    /// macOS hides this page until a gamepad has been connected once.
    case gameControllers = "com.apple.Game-Controller-Settings.extension"

    func open() {
        if let url = URL(string: "x-apple.systempreferences:" + rawValue) { NSWorkspace.shared.open(url) }
    }
}

/// Starting JoyBridge when the user logs in. macOS keeps this setting and shows
/// it in System Settings too, so it is always read from there.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns what went wrong, if anything.
    static func set(_ isOn: Bool) -> String? {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Log.write("start at login: \(error.localizedDescription)")
            // Someone who turned it off in System Settings has to turn it on there.
            guard SMAppService.mainApp.status == .requiresApproval else { return error.localizedDescription }
        }
        guard isOn, SMAppService.mainApp.status == .requiresApproval else { return nil }
        SMAppService.openSystemSettingsLoginItems()
        return "Turn JoyBridge on in System Settings > General > Login Items."
    }
}
