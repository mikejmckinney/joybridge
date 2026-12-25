import AppKit
import JoyConKit

/// Connects the Joy-Cons to the chosen output and publishes what the menu shows.
final class Bridge: ObservableObject {
    enum OutputKind {
        case keyboard, gamepad
        /// Each Joy-Con is a gamepad of its own.
        case twoGamepads
    }

    @Published private(set) var links: [Side: JoyConCentral.LinkState] = [:]
    @Published private(set) var problem: String?
    @Published private(set) var outputKind: OutputKind = GamepadOutput.isEntitled ? .gamepad : .keyboard
    @Published private(set) var isPaused = false
    @Published private(set) var isMouseModeOn = UserDefaults.standard.bool(forKey: Bridge.mouseModeKey)
    @Published private(set) var isGyroOn = UserDefaults.standard.bool(forKey: Bridge.gyroKey)
    @Published private(set) var keyMap = KeyMap.standard
    /// Whether the user lets JoyBridge control the Mac. Nothing works without it.
    @Published private(set) var isAllowed = Accessibility.isAllowed(askingUser: false)

    let updater = Updater.make()
    let monitor = InputMonitor()
    private let central = JoyConCentral()
    private static let approvedKey = "approvedJoyCons"
    private static let mouseModeKey = "mouseMode"
    private static let gyroKey = "gyroAiming"
    private let keyMapURL = URL.applicationSupportDirectory.appending(path: "JoyBridge/keymap.json")
    private var gate: InputGate
    /// Joy-Cons with a question on screen, so a shaky connection asks once.
    private var asking: Set<UUID> = []
    private var output: Output?
    private var outputProblem: String?
    private var keyMapProblem: String?
    private var hasAskedToBeAllowed = false

    init() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "development build"
        Log.write("JoyBridge \(version), \(ProcessInfo.processInfo.operatingSystemVersionString)")
        let approved = UserDefaults.standard.stringArray(forKey: Self.approvedKey) ?? []
        gate = InputGate(approved: Set(approved.compactMap(UUID.init)))
        logPermission()
        central.isApproved = { [weak self] joyCon in self?.isApproved(joyCon) ?? false }
        central.onReady = { [weak self] side, joyCon in self?.askToApprove(joyCon, side: side) }
        central.onInput = { [weak self] side, joyCon, input in
            let now = ProcessInfo.processInfo.systemUptime
            guard let self, let state = self.gate.receive(input, from: joyCon, side: side, now: now) else { return }
            self.pass(on: state)
        }
        central.onDisconnect = { [weak self] side in
            guard let self else { return }
            self.pass(on: self.gate.disconnect(side))
        }
        central.onTick = { [weak self] in
            guard let self, let state = self.gate.releaseSilent(now: ProcessInfo.processInfo.systemUptime) else { return }
            self.pass(on: state)
        }
        central.onChange = { [weak self] in self?.refresh() }
        loadKeyMap()
        startOutput()
        central.start()
        // Without this, quitting mid-press would leave a key held down.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.output?.stop() }
    }

    private func pass(on state: GamepadState) {
        output?.update(state)
        monitor.show(state)
    }

    /// One line on how a Joy-Con is doing.
    func summary(of side: Side) -> String {
        let name = side == .left ? "Left Joy-Con" : "Right Joy-Con"
        switch links[side] ?? .searching {
        case .searching:
            return "\(name): hold SYNC until the lights run"
        case .connecting:
            return "\(name): connecting"
        case .connected(let id, _, _) where !isApproved(id):
            return "\(name): waiting for you to allow it"
        case .connected(_, let battery, let rate):
            return "\(name): connected\(battery.map { ", battery \($0)" } ?? ""), \(rate) updates/s"
        }
    }

    /// Whether a Joy-Con that may control the Mac is connected.
    var isConnected: Bool {
        links.values.contains { if case .connected(let id, _, _) = $0 { isApproved(id) } else { false } }
    }

    var hasApprovedJoyCons: Bool { !gate.approved.isEmpty }

    func isApproved(_ joyCon: UUID) -> Bool {
        gate.approved.contains(joyCon)
    }

    /// Every Joy-Con has to be allowed again after this.
    func forgetJoyCons() {
        gate.forgetAll()
        saveApproved()
        central.disconnectAll()
    }

    func choose(_ kind: OutputKind) {
        outputKind = kind
        startOutput()
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        startOutput()
    }

    func setMouseMode(_ isOn: Bool) {
        isMouseModeOn = isOn
        UserDefaults.standard.set(isOn, forKey: Self.mouseModeKey)
        startOutput()
    }

    func setGyro(_ isOn: Bool) {
        isGyroOn = isOn
        UserDefaults.standard.set(isOn, forKey: Self.gyroKey)
        startOutput()
    }

    /// Saves a key map and starts using it.
    func use(_ newMap: KeyMap) {
        let map = newMap.withinLimits()
        keyMap = map
        keyMapProblem = nil
        do {
            let folder = keyMapURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try map.json().write(to: keyMapURL)
        } catch {
            Log.write("key map: \(error.localizedDescription)")
            keyMapProblem = "The settings weren't saved. \(error.localizedDescription)"
        }
        startOutput()
    }

    private func loadKeyMap() {
        guard FileManager.default.fileExists(atPath: keyMapURL.path) else { return }
        do {
            keyMap = try KeyMap.load(from: Data(contentsOf: keyMapURL))
        } catch {
            Log.write("key map: \(error.localizedDescription)")
            // The next change in the settings window writes over the file.
            let backup = keyMapURL.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            let isKept = (try? FileManager.default.copyItem(at: keyMapURL, to: backup)) != nil
            keyMapProblem = "\(error.localizedDescription) Using the defaults."
                + (isKept ? " Your file is kept as keymap.json.bak." : "")
        }
    }

    /// Whether there is a gyro to match and a gamepad to match it with.
    var canMatchGyro: Bool { isConnected && isGyroOn && output is GamepadOutput }

    func matchGyro() {
        let map = keyMap
        guard let gamepad = output as? GamepadOutput, let match = attempt({ try GyroMatch(map) })
        else { return refresh() }
        let alert = NSAlert()
        alert.messageText = "Match the gyro to your game?"
        alert.informativeText = """
            This makes the view turn as far as you turn the Joy-Con. After Start, go back to the game:

            1. \(map.gyroButton.isEmpty ? "Press A." : "Hold \(map.gyroButton.uppercased()) until the end, and press A.")
            2. The view creeps to the right. Press A as soon as you see it move.
            3. The view spins. Press A each time the same object passes the middle, four times in all.

            A short shake confirms each press. A long one means it's done. B stops it.
            """
        alert.addButton(withTitle: "Start")
        alert.addButton(withTitle: "Cancel")
        show(alert) { [weak self, weak gamepad] answer in
            guard answer == .alertFirstButtonReturn else { return }
            gamepad?.onMatch = { self?.follow($0) }
            gamepad?.match = match
        }
    }

    private func follow(_ progress: GyroMatch.Progress) {
        switch progress {
        case .running: break
        case .step: central.play(.full, for: 0.12)
        case .stopped: Log.write("gyro: matching stopped")
        case .done(let map):
            Log.write("gyro: matched, \(map.gyroSummary)")
            use(map)
            central.play(.full, for: 0.8)
        }
    }

    func testRumble(on sides: [Side] = Side.allCases) {
        central.play(.full, for: 0.6, on: sides)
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
        show(alert) { [weak self] answer in
            guard let self, answer == .alertFirstButtonReturn else { return }
            self.central.rememberThisMac(in: self.gate.approved) { stored in
                let result = NSAlert()
                result.messageText = stored.isEmpty
                    ? "The Joy-Cons did not accept the pairing."
                    : "Paired: \(stored.map(\.rawValue).sorted().joined(separator: " and ")) Joy-Con."
                self.show(result)
            }
        }
    }

    /// Anyone nearby can put a Joy-Con in SYNC mode, so a new one controls
    /// nothing until the user says it's theirs.
    private func askToApprove(_ joyCon: UUID, side: Side) {
        guard !isApproved(joyCon), asking.insert(joyCon).inserted else { return }
        let alert = NSAlert()
        alert.messageText = "Let this \(side.rawValue) Joy-Con control your Mac?"
        alert.informativeText = """
            A Joy-Con that hasn't been used with this Mac just connected. Allow it only if \
            the one in your hand just clicked twice. It will be able to press keys and \
            move the pointer.
            """
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Don't Allow")
        // No shortcuts, so a Return meant for another app can't answer this.
        alert.buttons.forEach { $0.keyEquivalent = "" }
        show(alert) { [weak self] answer in
            guard let self else { return }
            self.asking.remove(joyCon)
            let isAllowed = answer == .alertFirstButtonReturn
            Log.write("\(side): \(isAllowed ? "allowed" : "not allowed") by the user")
            if isAllowed {
                self.gate.approve(joyCon)
                self.saveApproved()
                self.refresh()
            } else {
                self.central.ignore(joyCon)
            }
        }
    }

    private func saveApproved() {
        UserDefaults.standard.set(gate.approved.map(\.uuidString), forKey: Self.approvedKey)
    }

    /// Bluetooth events arrive on the main queue. An alert opened from one of
    /// them would hold back all the others until it closed, so the run loop
    /// opens it instead.
    private func show(_ alert: NSAlert, then: @escaping (NSApplication.ModalResponse) -> Void = { _ in }) {
        RunLoop.main.perform(inModes: [.common]) {
            NSApp.activate()
            then(alert.runModal())
        }
    }

    private func startOutput() {
        outputProblem = nil
        defer { refresh() }
        // A mistake in the key map leaves the gamepad working without the gyro.
        let gyro = outputKind == .gamepad && isGyroOn ? attempt { try GyroStick(keyMap) } : nil
        // Games would take a new gamepad for the old one being unplugged.
        if !isPaused, outputKind == .gamepad, let gamepad = output as? GamepadOutput {
            gamepad.gyro = gyro
            return
        }
        if !isPaused, outputKind == .twoGamepads, output is TwoPlayerOutput { return }
        output?.stop()
        output = nil
        // A game can't end its own rumble once its gamepad is gone.
        central.play(.off, for: 0)
        // macOS refuses to create a gamepad until the user allows JoyBridge.
        // refresh() calls this again when they do.
        guard !isPaused, isAllowed || outputKind == .keyboard else { return }
        output = switch outputKind {
        case .keyboard:
            attempt { try KeyboardOutput(keyMap, mouseMode: isMouseModeOn, gyroAiming: isGyroOn) }
        case .gamepad:
            attempt { try GamepadOutput(gyro: gyro) { [central] in central.play($0, for: $1) } }
        case .twoGamepads:
            attempt { try TwoPlayerOutput { [central] side, rumble, duration in
                central.play(rumble, for: duration, on: [side])
            } }
        }
    }

    /// Shows what went wrong in the menu instead of throwing it.
    private func attempt<Result>(_ work: () throws -> Result) -> Result? {
        do {
            return try work()
        } catch {
            Log.write("output: \(error.localizedDescription)")
            outputProblem = error.localizedDescription
            return nil
        }
    }

    private func refresh() {
        let isNowAllowed = Accessibility.isAllowed(askingUser: false)
        if isNowAllowed != isAllowed {
            isAllowed = isNowAllowed
            logPermission()
            if isAllowed, output == nil { return startOutput() }
        }
        let newLinks = Dictionary(uniqueKeysWithValues: Side.allCases.map { ($0, central.state(of: $0)) })
        let newProblem = central.problem ?? keyMapProblem ?? permissionProblem ?? outputProblem
        // Publishing an unchanged value would redraw an open menu every second.
        if newLinks != links { links = newLinks }
        updater?.isIdle = newLinks.values.allSatisfy { $0 == .searching }
        if newProblem != problem { problem = newProblem }
        // Asked once a Joy-Con is there, so it doesn't cover the Bluetooth prompt.
        if isConnected, !isAllowed, !hasAskedToBeAllowed {
            hasAskedToBeAllowed = true
            _ = Accessibility.isAllowed(askingUser: true)
        }
    }

    private func logPermission() {
        Log.write("control of this Mac: \(isAllowed ? "allowed" : "not allowed")")
    }

    private var permissionProblem: String? {
        isAllowed ? nil : "Allow JoyBridge in System Settings > Privacy & Security > Accessibility."
    }
}
