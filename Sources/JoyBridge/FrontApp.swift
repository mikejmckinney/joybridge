import AppKit
import UniformTypeIdentifiers

/// Reports which app comes to the front.
final class FrontApp {
    private var observer: NSObjectProtocol?

    /// - Parameter onChange: gets the app's identifier.
    func watch(_ onChange: @escaping (String) -> Void) {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let identifier = app.flatMap(Self.identifier) { onChange(identifier) }
        }
    }

    /// The bundle ID, or the path of a program that has none, as some games do.
    static func identifier(of app: NSRunningApplication) -> String? {
        app.bundleIdentifier ?? app.executableURL?.path
    }
}

/// An app that a profile belongs to.
struct AppInfo: Identifiable {
    let id: String
    let name: String
    let icon: NSImage

    init(_ identifier: String) {
        id = identifier
        let path = identifier.hasPrefix("/")
            ? identifier : NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier)?.path
        // A profile from another Mac can name an app that isn't here.
        name = path.map { FileManager.default.displayName(atPath: $0) } ?? identifier
        icon = path.map { NSWorkspace.shared.icon(forFile: $0) } ?? NSWorkspace.shared.icon(for: .application)
    }

    /// The apps with a window that are open now, without JoyBridge.
    static var running: [AppInfo] {
        let identifiers = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0 != .current }
            .compactMap(FrontApp.identifier)
        return Set(identifiers).map(AppInfo.init).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
