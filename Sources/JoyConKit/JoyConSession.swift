import Foundation

/// The conversation with one connected Joy-Con. It knows nothing about
/// CoreBluetooth: the owner passes bytes in and sends the bytes it emits.
/// Call every method from one queue.
public final class JoyConSession {
    public let side: Side
    public private(set) var isReady = false
    /// Whether any input came since setup.
    public private(set) var hasInput = false
    /// Nil until they are read, and for a Joy-Con that doesn't say.
    public private(set) var colors: JoyConColors?
    /// Nil for about a second, until there is something to go by.
    public var battery: Battery? { meter.battery }
    /// The player lights that are on, as `PlayerLights` gives them.
    public var lights: UInt8 = 0b0001 {
        didSet {
            if isReady, lights != oldValue { enqueue(.setPlayerLEDs(lights)) { _ in } }
        }
    }

    public var onSend: ([UInt8]) -> Void = { _ in }
    public var onReady: () -> Void = {}
    /// The Joy-Con stopped answering during setup. Disconnect and try again.
    public var onFailure: () -> Void = {}
    public var onLog: (String) -> Void = { _ in }

    private struct Request {
        let command: Command
        let completion: (Response?) -> Void
    }

    /// Buttons, sticks, motion, mouse and rumble: the set a Switch 2 enables.
    private static let features: UInt8 = 0x37
    private static let replyTimeout: TimeInterval = 1
    private static let maxAttempts = 3
    /// Long enough to ride out a glitch. An unpaired Joy-Con needs SYNC again
    /// after a disconnect, so giving up early would cost the user more.
    private static let stallLimit: TimeInterval = 5

    private let clock: () -> TimeInterval
    private var calibration = StickCalibration.typical
    private var rotationBias = SIMD3<Float>.zero
    private var meter = BatteryMeter()
    private var hasLoggedBattery = false
    private var waiting: [Request] = []
    private var current: Request?
    private var attempts = 0
    private var sentAt: TimeInterval = 0
    private var lastInputAt: TimeInterval = 0

    public init(side: Side, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.side = side
        self.clock = clock
    }

    /// Reads what is stored in the Joy-Con, turns on input and the lights.
    public func start() {
        readCalibration(at: StickCalibration.factoryAddress, parse: StickCalibration.init(factory:))
        readCalibration(at: StickCalibration.userAddress, parse: StickCalibration.init(user:))
        read(rotationBiasAddress, name: "gyro calibration") { session, block in
            if let bias = parseRotationBias(block) { session.rotationBias = bias }
        }
        read(JoyConColors.address, name: "colors") { session, block in
            session.colors = JoyConColors(block)
        }
        read(BatteryScale.address, name: "battery scale") { session, block in
            session.meter.scale = BatteryScale(block)
            let edges = session.meter.scale.map { $0.millivolts.map(String.init).joined(separator: " ") }
            session.onLog("battery scale: \(edges ?? "not one, using the published one")")
        }
        enqueue(.setFeatureMask(Self.features)) { _ in }
        enqueue(.prepareVibration) { _ in }
        enqueue(.enableFeatures(Self.features)) { [weak self] reply in
            guard let self else { return }
            guard reply != nil else { return self.onFailure() }
            self.enqueue(.setPlayerLEDs(self.lights)) { _ in }
            self.enqueue(.playConnectSample) { _ in }
            self.isReady = true
            self.lastInputAt = self.clock()
            self.onReady()
        }
    }

    /// Stores this Mac in the Joy-Con so a button press reconnects it. This
    /// replaces the console it was paired with.
    public func remember(
        host: BluetoothAddress,
        key: [UInt8] = JoyConSession.randomKey(),
        challenge: [UInt8] = JoyConSession.randomKey(),
        completion: @escaping (Bool) -> Void
    ) {
        // The reply to the challenge proves the controller derived the same
        // link key. macOS never encrypts this link, so nothing here checks it.
        var linkKey: [UInt8] = []
        run([
            { _ in .exchangeAddresses(host) },
            { _ in .exchangeKeys(key) },
            { reply in
                guard let controllerKey = reply?.pairingKey else { return nil }
                linkKey = zip(key, controllerKey).map { $0 ^ $1 }
                return .challenge(challenge)
            },
            { _ in .finishPairing },
            { _ in .sendPairingInfo(host.alternate, key: linkKey.reversed()) },
            { _ in .storePairingInfo },
        ], completion: completion)
    }

    /// The Joy-Con ends the connection itself, so this waits for no reply.
    public func turnOff() {
        onSend(Command.turnOff.bytes)
    }

    public func receiveResponse(_ data: Data) {
        guard let response = Response(data), let request = current, response.answers(request.command) else {
            onLog("unexpected reply \(hex(data.prefix(8)))")
            return
        }
        finish(request, with: response)
    }

    /// Nil until setup is done, and for reports too short to decode.
    public func receiveInput(_ data: Data) -> JoyConInput? {
        guard isReady else { return nil }
        guard let input = JoyConInput(
            report: data, side: side, calibration: calibration, rotationBias: rotationBias
        ) else { return nil }
        lastInputAt = clock()
        hasInput = true
        meter.add(volts: input.batteryVolts)
        if !hasLoggedBattery, let comparison = meter.comparison {
            hasLoggedBattery = true
            onLog("battery: \(comparison)")
        }
        return input
    }

    /// Takes input report 0x07 or 0x08, for the battery gauge alone.
    /// - Returns: whether the gauge was in it.
    public func receiveStatus(_ data: Data) -> Bool {
        meter.add(status: data)
    }

    /// The Joy-Con is still connected but stopped sending input.
    public var hasStalled: Bool {
        isReady && clock() - lastInputAt >= Self.stallLimit
    }

    /// Call a few times a second. Resends a command that got no reply.
    public func tick() {
        guard let request = current, clock() - sentAt >= Self.replyTimeout else { return }
        if attempts < Self.maxAttempts {
            send(request)
        } else {
            onLog("no reply to \(hex(request.command.bytes.prefix(4))) after \(attempts) tries")
            finish(request, with: nil)
        }
    }

    /// Fails every command still waiting. Call it when the Joy-Con is gone.
    public func cancel() {
        onSend = { _ in }
        onFailure = {}
        let abandoned = [current].compactMap { $0 } + waiting
        current = nil
        waiting = []
        abandoned.forEach { $0.completion(nil) }
    }

    public static func randomKey() -> [UInt8] {
        (0..<16).map { _ in UInt8.random(in: .min ... .max) }
    }

    private func readCalibration(at address: UInt32, parse: @escaping (FlashBlock) -> StickCalibration?) {
        read(address, name: "stick calibration") { session, block in
            if let calibration = parse(block) { session.calibration = calibration }
        }
    }

    private func read(_ address: UInt32, name: String, completion: @escaping (JoyConSession, FlashBlock) -> Void) {
        enqueue(.readFlash(address)) { [weak self] reply in
            guard let self else { return }
            guard let block = reply.flatMap(FlashBlock.init) else {
                self.onLog("\(name) at \(String(address, radix: 16)) could not be read")
                return
            }
            completion(self, block)
        }
    }

    /// Sends each command after the one before it was answered. A step that
    /// returns nil, or a missing reply, ends the run as a failure.
    private func run(_ steps: [(Response?) -> Command?], previous: Response? = nil, completion: @escaping (Bool) -> Void) {
        guard let step = steps.first else { return completion(true) }
        guard let command = step(previous) else { return completion(false) }
        enqueue(command) { [weak self] reply in
            guard let self, let reply else { return completion(false) }
            self.run(Array(steps.dropFirst()), previous: reply, completion: completion)
        }
    }

    private func enqueue(_ command: Command, completion: @escaping (Response?) -> Void) {
        waiting.append(Request(command: command, completion: completion))
        sendNext()
    }

    private func sendNext() {
        guard current == nil, !waiting.isEmpty else { return }
        let request = waiting.removeFirst()
        current = request
        attempts = 0
        send(request)
    }

    private func send(_ request: Request) {
        attempts += 1
        sentAt = clock()
        onSend(request.command.bytes)
    }

    private func finish(_ request: Request, with response: Response?) {
        current = nil
        request.completion(response)
        sendNext()
    }
}

private func hex(_ bytes: some Sequence<UInt8>) -> String {
    bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
}
