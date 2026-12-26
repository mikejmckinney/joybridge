import JoyConKit
import UserNotifications

/// Tells the user about a low battery with a notification, if they want that.
final class LowBattery: ObservableObject {
    /// What macOS lets JoyBridge show.
    enum Permission { case unknown, asking, refused, allowed }

    private static let key = "lowBatteryNotifications"
    /// How often to see if macOS allows them now, in seconds. The window, which
    /// looks each time it comes to the front, may be closed.
    private static let interval: TimeInterval = 60

    /// What the user wants. Stays on while macOS refuses, so allowing it there
    /// is enough.
    @Published private(set) var isOn: Bool
    @Published private(set) var permission = Permission.unknown

    private var watch = BatteryWatch()
    private var refreshedAt = -TimeInterval.infinity
    private let mac: MacNotifications
    private let defaults: UserDefaults
    private let clock: () -> TimeInterval

    init(
        mac: MacNotifications = .real, defaults: UserDefaults = .standard,
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.mac = mac
        self.defaults = defaults
        self.clock = clock
        isOn = defaults.bool(forKey: Self.key)
    }

    /// Asks macOS right away, instead of finding out when a battery runs low.
    func turn(_ isOn: Bool) {
        self.isOn = isOn
        defaults.set(isOn, forKey: Self.key)
        guard isOn else { return }
        permission = .asking
        mac.ask { [weak self] isAllowed in self?.update(isAllowed ? .allowed : .refused) }
    }

    /// Reads what System Settings says now, because the user can change it there.
    func refresh() {
        refreshedAt = clock()
        mac.status { [weak self] status in
            switch status {
            case .denied: self?.update(.refused)
            case .notDetermined: break
            default: self?.update(.allowed)
            }
        }
    }

    /// Call it often, also while the battery is full.
    func check(_ side: Side, joyCon: UUID, _ battery: Battery) {
        if isOn, permission != .allowed, clock() - refreshedAt >= Self.interval { refresh() }
        let canTell = isOn && permission == .allowed
        guard let percent = watch.warning(for: joyCon, battery, canTell: canTell) else { return }
        Log.write("\(side): battery low, \(percent)%")
        // A later one for the same Joy-Con takes the place of the first.
        mac.show("\(side.name): \(percent)% battery left", "It charges on the Switch 2 or in a charging grip.", side.rawValue)
    }

    private func update(_ new: Permission) {
        let isNews = permission == .asking || permission == .refused
        permission = new
        if isOn, isNews, new == .allowed {
            mac.show("Low battery notifications are on", "You get one at 20% and one at 10%.", "on")
        }
    }
}

/// The part of macOS that shows notifications. It can't run in a test.
struct MacNotifications {
    /// Asks the user, unless they already answered.
    let ask: (@escaping (Bool) -> Void) -> Void
    let status: (@escaping (UNAuthorizationStatus) -> Void) -> Void
    /// Takes the title, the text and the name of what it replaces.
    let show: (String, String, String) -> Void

    private static let delegate = Delegate()

    static let real = MacNotifications(
        ask: { answer in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { isAllowed, error in
                if !isAllowed { Log.write("notifications not allowed\(error.map { ": \($0.localizedDescription)" } ?? "")") }
                DispatchQueue.main.async { answer(isAllowed) }
            }
        },
        status: { answer in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let status = settings.authorizationStatus
                DispatchQueue.main.async { answer(status) }
            }
        },
        show: { title, text, id in
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = text
            let center = UNUserNotificationCenter.current()
            center.delegate = delegate
            center.add(UNNotificationRequest(identifier: "battery-\(id)", content: content, trigger: nil)) { error in
                if let error { Log.write("notification: \(error.localizedDescription)") }
            }
        }
    )

    /// Without this, macOS keeps quiet while JoyBridge's own window is in front.
    private final class Delegate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(
            _ center: UNUserNotificationCenter, willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            [.banner, .list]
        }
    }
}
