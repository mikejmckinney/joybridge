import CoreBluetooth
import IOBluetooth
import JoyConKit

/// Finds Joy-Cons over Bluetooth LE and keeps one connection per side.
/// Everything here runs on the main queue.
final class JoyConCentral: NSObject {
    enum LinkState: Equatable {
        case searching
        case connecting
        case connected(id: UUID, battery: Battery?, reportsPerSecond: Int)
    }

    /// Whether a Joy-Con may control the Mac.
    var isApproved: (UUID) -> Bool = { _ in false }
    var onReady: (Side, UUID) -> Void = { _, _ in }
    var onInput: (Side, UUID, JoyConInput) -> Void = { _, _, _ in }
    /// Runs four times a second.
    var onTick: () -> Void = {}
    var onDisconnect: (Side) -> Void = { _ in }
    var onChange: () -> Void = {}
    /// The player lights of each Joy-Con. Kept for the ones that connect later.
    var lights: [Side: UInt8] = [:] {
        didSet { links.values.forEach(setLights) }
    }

    private final class Link {
        let peripheral: CBPeripheral
        let session: JoyConSession
        var id: UUID { peripheral.identifier }
        let startedAt = ProcessInfo.processInfo.systemUptime
        var command: CBCharacteristic?
        var rumble: CBCharacteristic?
        var input: CBCharacteristic?
        /// The report with the battery gauge while it is being asked for. A
        /// Joy-Con sends either that or the input.
        var status: CBCharacteristic?
        /// When the Joy-Con was last asked for one or the other. Counts from
        /// the end of setup, before which it may send neither.
        var askedAt: TimeInterval = 0
        /// When it was told to turn off.
        var offAt: TimeInterval?
        var reports = 0
        var reportsPerSecond = 0
        var loggedRate = 0

        init(peripheral: CBPeripheral, side: Side) {
            self.peripheral = peripheral
            session = JoyConSession(side: side)
        }
    }

    private static let setupLimit: TimeInterval = 15
    /// The gauge normally arrives 0.1 to 0.2 seconds after it is asked for.
    private static let gaugeLimit: TimeInterval = 1
    /// Without input for this long, it is asked for again.
    private static let inputLimit: TimeInterval = 1.5
    /// A Joy-Con still connected this long after it was told to turn off is
    /// disconnected instead.
    private static let offLimit: TimeInterval = 2

    private var manager: CBCentralManager!
    private var links: [Side: Link] = [:] {
        didSet { keepAwake(!links.isEmpty) }
    }
    private var activity: NSObjectProtocol?
    private var ignored: Set<UUID> = []
    /// Joy-Cons that sent no input after they were asked for their gauge.
    private var gaugeless: Set<UUID> = []
    private var turnedOff = TurnedOff()
    private var lastRateUpdate = ProcessInfo.processInfo.systemUptime

    /// The address a Joy-Con paired with this Mac calls for. Read once
    /// Bluetooth is on, because macOS hides it until the user allows access.
    private var macAddress: BluetoothAddress?
    private var rumblePlayers: [Side: RumblePlayer] = [.left: RumblePlayer(), .right: RumblePlayer()]
    private var rumbleTimer: Timer?

    func start() {
        manager = CBCentralManager(delegate: self, queue: .main)
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        // Common modes keep it running while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
    }

    func state(of side: Side) -> LinkState {
        guard let link = links[side] else { return .searching }
        guard link.session.isReady else { return .connecting }
        return .connected(id: link.id, battery: link.session.battery, reportsPerSecond: link.reportsPerSecond)
    }

    /// Nil while that Joy-Con isn't connected, and if it doesn't say.
    func colors(of side: Side) -> JoyConColors? {
        links[side]?.session.colors
    }

    private func setLights(_ link: Link) {
        if let pattern = lights[link.session.side] { link.session.lights = pattern }
    }

    /// Why Bluetooth can't be used, or nil when it can.
    var problem: String? {
        switch manager?.state {
        case .poweredOff: "Bluetooth is off."
        case .unauthorized: "Allow JoyBridge in System Settings > Privacy & Security > Bluetooth."
        case .unsupported: "This Mac has no Bluetooth LE."
        default: nil
        }
    }

    /// Disconnects a Joy-Con and leaves it alone until JoyBridge restarts.
    func ignore(_ joyCon: UUID) {
        ignored.insert(joyCon)
        links.values.filter { $0.id == joyCon }.forEach(drop)
    }

    func disconnectAll() {
        links.values.forEach(drop)
    }

    /// Turns off the connected Joy-Cons that may control the Mac.
    func turnOff() {
        for link in links.values where link.session.isReady && isApproved(link.id) && link.offAt == nil {
            Log.write("\(link.session.side): turning off")
            link.offAt = ProcessInfo.processInfo.systemUptime
            link.session.turnOff()
        }
    }

    /// Stores this Mac in the connected Joy-Cons among `joyCons`. Calls back
    /// with the sides that took it.
    func rememberThisMac(in joyCons: Set<UUID>, completion: @escaping (Set<Side>) -> Void) {
        let ready = links.values.filter { $0.session.isReady && joyCons.contains($0.id) }
        guard let macAddress, !ready.isEmpty else { return completion([]) }
        var pending = ready.count
        var stored: Set<Side> = []
        for link in ready {
            link.session.remember(host: macAddress) { succeeded in
                Log.write("\(link.session.side): remember this Mac \(succeeded ? "succeeded" : "failed")")
                if succeeded { stored.insert(link.session.side) }
                pending -= 1
                if pending == 0 { completion(stored) }
            }
        }
    }

    /// Shakes the Joy-Cons that may control the Mac, replacing any rumble still
    /// playing.
    func play(_ rumble: Rumble, for duration: TimeInterval, on sides: [Side] = Side.allCases) {
        let now = ProcessInfo.processInfo.systemUptime
        for side in sides { rumblePlayers[side]?.play(rumble, for: duration, now: now) }
        guard rumbleTimer == nil else { return }
        let timer = Timer(timeInterval: RumblePlayer.interval, repeats: true) { [weak self] _ in self?.sendRumble() }
        RunLoop.main.add(timer, forMode: .common)
        rumbleTimer = timer
    }

    private func sendRumble() {
        let now = ProcessInfo.processInfo.systemUptime
        var isDone = true
        for side in Side.allCases {
            guard let packet = rumblePlayers[side]?.nextPacket(now: now) else { continue }
            isDone = false
            guard let link = links[side], link.session.isReady, isApproved(link.id), let rumble = link.rumble
            else { continue }
            link.peripheral.writeValue(Data(packet), for: rumble, type: .withoutResponse)
        }
        if isDone {
            rumbleTimer?.invalidate()
            rumbleTimer = nil
        }
    }

    private func scan() {
        guard manager.state == .poweredOn else { return }
        guard links.count < Side.allCases.count else { return manager.stopScan() }
        // Duplicates matter: a Joy-Con ignored while calling for its console
        // must be seen again once SYNC is held.
        manager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func tick() {
        onTick()
        let now = ProcessInfo.processInfo.systemUptime
        for (side, link) in links {
            link.session.tick()
            if let offAt = link.offAt {
                guard now - offAt > Self.offLimit else { continue }
                Log.write("\(side): didn't turn off, disconnecting")
                drop(link)
            } else if !link.session.isReady, now - link.startedAt > Self.setupLimit {
                Log.write("\(side): setup took over \(Int(Self.setupLimit)) s, retrying")
                drop(link)
            } else if link.session.hasStalled {
                Log.write("\(side): stopped sending input, reconnecting")
                if !link.session.hasInput { gaugeless.insert(link.id) }
                drop(link)
            } else if link.session.isReady, link.status != nil, now - link.askedAt > Self.gaugeLimit {
                Log.write("\(side): no battery gauge")
                askForInput(link)
            } else if link.session.isReady, !link.session.hasInput, now - link.askedAt > Self.inputLimit {
                Log.write("\(side): no input yet, asking again")
                link.input.map { link.peripheral.setNotifyValue(false, for: $0) }
                askForInput(link)
            }
        }
        guard now - lastRateUpdate >= 1 else { return }
        for (side, link) in links {
            link.reportsPerSecond = Int((Double(link.reports) / (now - lastRateUpdate)).rounded())
            if abs(link.reportsPerSecond - link.loggedRate) >= 10 {
                link.loggedRate = link.reportsPerSecond
                Log.write("\(side): \(link.loggedRate) updates/s")
            }
            link.reports = 0
        }
        lastRateUpdate = now
        onChange()
    }

    /// macOS slows down an app that has no window in front, which would delay
    /// every button press. The Mac itself may still sleep.
    private func keepAwake(_ isNeeded: Bool) {
        if isNeeded, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Passing on Joy-Con input"
            )
        } else if !isNeeded, let running = activity {
            ProcessInfo.processInfo.endActivity(running)
            activity = nil
        }
    }

    private func drop(_ link: Link) {
        manager.cancelPeripheralConnection(link.peripheral)
        remove(link)
    }

    private func remove(_ link: Link) {
        let side = link.session.side
        guard links[side] === link else { return }
        links[side] = nil
        if link.offAt != nil { turnedOff.add(link.id, now: ProcessInfo.processInfo.systemUptime) }
        // First, so held keys are released whatever cancelling leads to.
        onDisconnect(side)
        link.session.cancel()
        onChange()
        scan()
    }

    private func link(for peripheral: CBPeripheral) -> Link? {
        links.values.first { $0.peripheral === peripheral }
    }
}

extension JoyConCentral: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Log.write("bluetooth state \(central.state.rawValue), authorization \(CBCentralManager.authorization.rawValue)")
        if central.state == .poweredOn {
            macAddress = IOBluetoothHostController.default()?.addressAsString().flatMap(BluetoothAddress.init)
            if macAddress == nil { Log.write("this Mac's Bluetooth address is unavailable") }
        } else {
            links.values.forEach(remove)
        }
        scan()
        onChange()
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi: NSNumber
    ) {
        guard let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
              let advertisement = Advertisement(manufacturerData: data),
              links[advertisement.side] == nil,
              !ignored.contains(peripheral.identifier),
              advertisement.isMeant(for: macAddress),
              turnedOff.shouldAnswer(
                  peripheral.identifier, isInSync: advertisement.bondedHost == nil,
                  now: ProcessInfo.processInfo.systemUptime
              )
        else { return }

        let side = advertisement.side
        let link = Link(peripheral: peripheral, side: side)
        link.session.onLog = { Log.write("\(side): \($0)") }
        link.session.onSend = { [weak link] bytes in
            guard let link, let command = link.command else { return }
            link.peripheral.writeValue(Data(bytes), for: command, type: .withoutResponse)
        }
        link.session.onReady = { [weak self, weak link] in
            link?.askedAt = ProcessInfo.processInfo.systemUptime
            Log.write("\(side): ready")
            self?.onReady(side, peripheral.identifier)
            self?.onChange()
        }
        link.session.onFailure = { [weak self, weak link] in
            if let link { self?.drop(link) }
        }
        setLights(link)
        links[side] = link
        scan()
        peripheral.delegate = self
        Log.write("\(side): found, signal \(rssi) dBm, connecting")
        central.connect(peripheral)
        onChange()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([CBUUID(string: GATT.service)])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        lost(peripheral, error)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        lost(peripheral, error)
    }

    private func lost(_ peripheral: CBPeripheral, _ error: Error?) {
        guard let link = link(for: peripheral) else { return }
        Log.write("\(link.session.side): disconnected, \(error?.localizedDescription ?? "no error")")
        remove(link)
    }
}

extension JoyConCentral: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let link = link(for: peripheral) else { return }
        guard let service = peripheral.services?.first else {
            Log.write("\(link.session.side): no controller service, \(error?.localizedDescription ?? "no error")")
            return drop(link)
        }
        let wanted = [GATT.input, GATT.command, GATT.response, GATT.rumble(link.session.side), GATT.status(link.session.side)].map { CBUUID(string: $0) }
        peripheral.discoverCharacteristics(wanted, for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let link = link(for: peripheral) else { return }
        let found = Dictionary(
            (service.characteristics ?? []).map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first }
        )
        guard let command = found[CBUUID(string: GATT.command)],
              let input = found[CBUUID(string: GATT.input)],
              let response = found[CBUUID(string: GATT.response)]
        else {
            Log.write("\(link.session.side): characteristics missing, \(error?.localizedDescription ?? "no error")")
            return drop(link)
        }
        link.command = command
        link.rumble = found[CBUUID(string: GATT.rumble(link.session.side))]
        link.input = input
        link.status = found[CBUUID(string: GATT.status(link.session.side))]
        if link.rumble == nil { Log.write("\(link.session.side): no vibration characteristic, rumble is off") }
        peripheral.setNotifyValue(true, for: response)
        // The gauge first, while nobody is playing yet.
        if let status = link.status, !gaugeless.contains(link.id) {
            peripheral.setNotifyValue(true, for: status)
        } else {
            askForInput(link)
        }
    }

    /// Ends the report with the gauge and starts the one with everything else.
    private func askForInput(_ link: Link) {
        if let status = link.status { link.peripheral.setNotifyValue(false, for: status) }
        link.status = nil
        link.askedAt = ProcessInfo.processInfo.systemUptime
        link.input.map { link.peripheral.setNotifyValue(true, for: $0) }
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard let link = link(for: peripheral) else { return }
        if let error {
            Log.write("\(link.session.side): notifications refused, \(error.localizedDescription)")
            guard characteristic.uuid == CBUUID(string: GATT.status(link.session.side)) else { return drop(link) }
            // The gauge can be done without.
            if link.status != nil { askForInput(link) }
        }
        if characteristic.uuid == CBUUID(string: GATT.response) { link.session.start() }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let link = link(for: peripheral) else { return }
        guard let data = characteristic.value else { return }
        if characteristic.uuid == CBUUID(string: GATT.status(link.session.side)) {
            if link.status != nil, link.session.receiveStatus(data) { askForInput(link) }
            return
        }
        if characteristic.uuid == CBUUID(string: GATT.response) {
            link.session.receiveResponse(data)
        } else if let input = link.session.receiveInput(data) {
            link.reports += 1
            onInput(link.session.side, link.id, input)
        }
    }
}
