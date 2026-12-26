import JoyConKit
import UserNotifications

/// Tells the user about a low battery with a notification. macOS asks for the
/// permission the first time, and System Settings can turn it off later.
final class LowBattery: NSObject, UNUserNotificationCenterDelegate {
    private var watch = BatteryWatch()

    func check(_ side: Side, joyCon: UUID, _ battery: Battery) {
        guard let percent = watch.warning(for: joyCon, battery) else { return }
        Log.write("\(side): battery low, \(percent)%")
        let content = UNMutableNotificationContent()
        content.title = "\(side.name): \(percent)% battery left"
        content.body = "It charges on the Switch 2 or in a charging grip."
        // A later one for the same Joy-Con takes the place of the first.
        let request = UNNotificationRequest(identifier: "battery-\(side.rawValue)", content: content, trigger: nil)
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { isAllowed, error in
            if let error { Log.write("notifications: \(error.localizedDescription)") }
            if isAllowed { center.add(request) }
        }
    }

    /// Without this, macOS keeps quiet while JoyBridge's own window is in front.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
