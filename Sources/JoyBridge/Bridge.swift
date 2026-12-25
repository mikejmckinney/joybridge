import AppKit
import JoyConKit

/// Connects the Joy-Cons to the chosen output and publishes what the menu shows.
final class Bridge: ObservableObject {
    enum OutputKind {
        case keyboard, gamepad
    }

    @Published private(set) var links: [Side: JoyConCentral.LinkState] = [:]
    @Published private(set) var problem: String?
    @Published private(set) var outputKind: OutputKind = GamepadOutput.isEntitled ? .gamepad : .keyboard
    @Published private(set) var isPaused = false

    private let central = JoyConCentral()
    private let keyMapURL = URL.applicationSupportDirectory.appending(path: "JoyBridge/keymap.json")
    private var state = GamepadState()
    private var output: Output?
    private var outputProblem: String?
    private var hasAskedForKeyboard = false

    init() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "development build"
        Log.write("JoyBridge \(version), \(ProcessInfo.processInfo.operatingSystemVersionString)")
        central.onInput = { [weak self] side, input in
            guard let self else { return }
            self.state.apply(input, from: side)
            self.output?.update(self.state)
        }
        central.onDisconnect = { [weak self] side in
            guard let self else { return }
            self.state.clear(side)
            self.output?.update(self.state)
        }
        central.onChange = { [weak self] in self?.refresh() }
        startOutput()
        central.start()
        // Without this, quitting mid-press would leave a key held down.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.output?.stop() }
    }

    var isConnected: Bool {
        links.values.contains { if case .connected = $0 { true } else { false } }
    }

    func choose(_ kind: OutputKind) {
        outputKind = kind
        startOutput()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        startOutput()
    }

    func reloadKeyMap() {
        startOutput()
    }

    /// Opens the key map in the user's editor, writing the default one first.
    func editKeyMap() {
        do {
            if !FileManager.default.fileExists(atPath: keyMapURL.path) {
                let folder = keyMapURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try KeyMap.standard.json().write(to: keyMapURL)
            }
            // Finder steps in when no app is set to open .json files.
            if !NSWorkspace.shared.open(keyMapURL) {
                NSWorkspace.shared.activateFileViewerSelecting([keyMapURL])
            }
        } catch {
            outputProblem = error.localizedDescription
            refresh()
        }
    }

    func testRumble() {
        central.play(.full, for: 0.6)
    }

    func showLog() {
        NSWorkspace.shared.open(Log.url)
    }

    func rememberThisMac() {
        let alert = NSAlert()
        alert.messageText = "Pair these Joy-Cons with this Mac?"
        alert.informativeText = """
            After this, pressing a button reconnects them here without holding SYNC.

            It replaces their pairing with your Switch 2. To use them there again, \
            attach them to the console once.
            """
        alert.addButton(withTitle: "Pair")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        central.rememberThisMac { stored in
            let result = NSAlert()
            result.messageText = stored.isEmpty
                ? "The Joy-Cons did not accept the pairing."
                : "Paired: \(stored.map(\.rawValue).sorted().joined(separator: " and ")) Joy-Con."
            result.runModal()
        }
    }

    private func startOutput() {
        output?.stop()
        output = nil
        outputProblem = nil
        // A game can't end its own rumble once its gamepad is gone.
        central.play(.off, for: 0)
        defer { refresh() }
        guard !isPaused else { return }
        do {
            switch outputKind {
            case .keyboard: output = try KeyboardOutput(loadKeyMap())
            case .gamepad: output = try GamepadOutput(onRumble: central.play)
            }
        } catch {
            Log.write("output: \(error.localizedDescription)")
            outputProblem = error.localizedDescription
        }
    }

    private func loadKeyMap() throws -> KeyMap {
        guard FileManager.default.fileExists(atPath: keyMapURL.path) else { return .standard }
        return try KeyMap.load(from: Data(contentsOf: keyMapURL))
    }

    private func refresh() {
        let newLinks = Dictionary(uniqueKeysWithValues: Side.allCases.map { ($0, central.state(of: $0)) })
        let newProblem = central.problem ?? outputProblem ?? keyboardPermissionProblem
        // Publishing an unchanged value would redraw an open menu every second.
        if newLinks != links { links = newLinks }
        if newProblem != problem { problem = newProblem }
        // Asked once a Joy-Con is there, so it doesn't cover the Bluetooth prompt.
        if isConnected, outputKind == .keyboard, !hasAskedForKeyboard {
            hasAskedForKeyboard = true
            _ = KeyboardOutput.isAllowed(askingUser: true)
        }
    }

    private var keyboardPermissionProblem: String? {
        guard outputKind == .keyboard, !KeyboardOutput.isAllowed(askingUser: false) else { return nil }
        return "Allow JoyBridge in System Settings > Privacy & Security > Accessibility."
    }
}
