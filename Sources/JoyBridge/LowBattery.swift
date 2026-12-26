import JoyConKit
import UserNotifications

/// Tells the user about a low battery with a notification, if they want that.
final class LowBattery: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private static let key = "lowBatteryNotifications"

    @Published private(set) var isOn = UserDefaults.standard.bool(forKey: key)
    /// macOS doesn't let JoyBridge show notifications.
    @Published private(set) var isRefused = false

    private var watch = BatteryWatch()

    /// Asks macOS right away, and shows that it works, instead of finding out
    /// when a battery runs low.
    func turn(_ isOn: Bool) {
        set(isOn)
        isRefused = false
        guard isOn else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { isAllowed, error in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isOn else { return }
                if isAllowed {
                    self.post("Low battery notifications are on", "You get one at 20% and one at 10%.", id: "on")
                } else {
                    Log.write("notifications not allowed\(error.map { ": \($0.localizedDescription)" } ?? "")")
                    self.set(false)
                    self.isRefused = true
                }
            }
        }
    }

    /// Reads what System Settings says now, because the user can change it there.
    func refresh() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status = settings.authorizationStatus
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.isOn, status == .denied {
                    self.set(false)
                    self.isRefused = true
                } else if status == .authorized {
                    self.isRefused = false
                }
            }
        }
    }

    func check(_ side: Side, joyCon: UUID, _ battery: Battery) {
        guard isOn, let percent = watch.warning(for: joyCon, battery) else { return }
        Log.write("\(side): battery low, \(percent)%")
        // A later one for the same Joy-Con takes the place of the first.
        post("\(side.name): \(percent)% battery left", "It charges on the Switch 2 or in a charging grip.", id: side.rawValue)
    }

    private func set(_ isOn: Bool) {
        self.isOn = isOn
        UserDefaults.standard.set(isOn, forKey: Self.key)
    }

    private func post(_ title: String, _ text: String, id: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.add(UNNotificationRequest(identifier: "battery-\(id)", content: content, trigger: nil)) { error in
            if let error { Log.write("notification: \(error.localizedDescription)") }
        }
    }

    /// Without this, macOS keeps quiet while JoyBridge's own window is in front.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
