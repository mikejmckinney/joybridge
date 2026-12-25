import Foundation
import Sparkle

/// Installs new versions by itself, in the builds that GitHub publishes.
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    private var install: (() -> Void)?

    /// Whether the app may restart. Updates wait while a Joy-Con is in use.
    var isIdle = false {
        didSet { installIfIdle() }
    }

    /// Nil in other builds, which don't know where updates are.
    static func make() -> Updater? {
        Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") == nil ? nil : Updater()
    }

    override private init() {
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil
        )
    }

    func check() {
        controller?.checkForUpdates(nil)
    }

    /// Called once a new version is downloaded and verified.
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock installNow: @escaping () -> Void
    ) -> Bool {
        Log.write("update: \(item.displayVersionString) is ready")
        install = installNow
        installIfIdle()
        return true
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        // Finding nothing new counts as an error too.
        guard (error as NSError).code != SUError.noUpdateError.rawValue else { return }
        Log.write("update: \(error.localizedDescription)")
    }

    private func installIfIdle() {
        guard isIdle, let install else { return }
        self.install = nil
        install()
    }
}
