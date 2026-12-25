import CoreBluetooth
import IOBluetooth
import JoyConKit

/// Finds Joy-Cons over Bluetooth LE and keeps one connection per side.
/// Everything here runs on the main queue.
final class JoyConCentral: NSObject {
    enum LinkState: Equatable {
        case searching
        case connecting
        case connected(id: UUID, battery: String?, reportsPerSecond: Int)
    }

    /// Whether a Joy-Con may control the Mac.
    var isApproved: (UUID) -> Bool = { _ in false }
    var onReady: (Side, UUID) -> Void = { _, _ in }
    var onInput: (Side, UUID, JoyConInput) -> Void = { _, _, _ in }
    /// Runs four times a second.
    var onTick: () -> Void = {}
    var onDisconnect: (Side) -> Void = { _ in }
    var onChange: () -> Void = {}

    private final class Link {
        let peripheral: CBPeripheral
        let session: JoyConSession
        var id: UUID { peripheral.identifier }
        let startedAt = ProcessInfo.processInfo.systemUptime
        var command: CBCharacteristic?
        var rumble: CBCharacteristic?
        var battery = Battery()
        /// Holds the battery level. Read now and then, because subscribing to
        /// it would double what the Joy-Con sends.
        var status: CBCharacteristic?
        var statusReadAt: TimeInterval = 0
        var reports = 0
        var reportsPerSecond = 0
        var loggedRate = 0

        init(peripheral: CBPeripheral, side: Side) {
            self.peripheral = peripheral
            session = JoyConSession(side: side)
        }
    }

    private static let setupLimit: TimeInterval = 15
    private static let batteryInterval: TimeInterval = 60

    private var manager: CBCentralManager!
    private var links: [Side: Link] = [:] {
        didSet { keepAwake(!links.isEmpty) }
    }
    private var activity: NSObjectProtocol?
    private var ignored: Set<UUID> = []
    private var lastRateUpdate = ProcessInfo.processInfo.systemUptime

    /// The address a Joy-Con paired with this Mac calls for. Read once
    /// Bluetooth is on, because macOS hides it until the user allows access.
    private var macAddress: BluetoothAddress?
    private var rumblePlayer = RumblePlayer()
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
        return .connected(id: link.id, battery: link.battery.summary, reportsPerSecond: link.reportsPerSecond)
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
    func play(_ rumble: Rumble, for duration: TimeInterval) {
        rumblePlayer.play(rumble, for: duration, now: ProcessInfo.processInfo.systemUptime)
        guard rumbleTimer == nil else { return }
        let timer = Timer(timeInterval: RumblePlayer.interval, repeats: true) { [weak self] _ in self?.sendRumble() }
        RunLoop.main.add(timer, forMode: .common)
        rumbleTimer = timer
    }

    private func sendRumble() {
        guard let packet = rumblePlayer.nextPacket(now: ProcessInfo.processInfo.systemUptime) else {
            rumbleTimer?.invalidate()
            rumbleTimer = nil
            return
        }
        for link in links.values where link.session.isReady && isApproved(link.id) {
            guard let rumble = link.rumble else { continue }
            link.peripheral.writeValue(Data(packet), for: rumble, type: .withoutResponse)
        }
    }

    /// macOS talks to a Joy-Con every 30 ms, which limits it to 33 updates a
    /// second. This asks for less. Apple documents the request only for Macs
    /// that act as the accessory, so check that it is still what we expect.
    private func askForSpeed(_ peripheral: CBPeripheral) {
        let request = NSSelectorFromString("setDesiredConnectionLatency:forPeripheral:")
        guard let method = class_getInstanceMethod(CBCentralManager.self, request),
              let encoding = method_getTypeEncoding(method), String(cString: encoding) == "v32@0:8q16@24"
        else { return Log.write("this macOS has no request for a faster connection") }
        typealias SetLatency = @convention(c) (CBCentralManager, Selector, Int, CBPeripheral) -> Void
        let low = CBPeripheralManagerConnectionLatency.low.rawValue
        unsafeBitCast(method_getImplementation(method), to: SetLatency.self)(manager, request, low, peripheral)
        Log.write("asked for a faster connection")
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
            if !link.session.isReady, now - link.startedAt > Self.setupLimit {
                Log.write("\(side): setup took over \(Int(Self.setupLimit)) s, retrying")
                drop(link)
            } else if link.session.hasStalled {
                Log.write("\(side): stopped sending input, reconnecting")
                drop(link)
            } else if link.session.isReady, now - link.statusReadAt >= Self.batteryInterval, let status = link.status {
                link.statusReadAt = now
                link.peripheral.readValue(for: status)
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
              advertisement.isMeant(for: macAddress)
        else { return }

        let side = advertisement.side
        let link = Link(peripheral: peripheral, side: side)
        link.session.onLog = { Log.write("\(side): \($0)") }
        link.session.onSend = { [weak link] bytes in
            guard let link, let command = link.command else { return }
            link.peripheral.writeValue(Data(bytes), for: command, type: .withoutResponse)
        }
        link.session.onReady = { [weak self] in
            Log.write("\(side): ready")
            self?.askForSpeed(peripheral)
            self?.onReady(side, peripheral.identifier)
            self?.onChange()
        }
        link.session.onFailure = { [weak self, weak link] in
            if let link { self?.drop(link) }
        }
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
        link.status = found[CBUUID(string: GATT.status(link.session.side))]
        if link.rumble == nil { Log.write("\(link.session.side): no vibration characteristic, rumble is off") }
        peripheral.setNotifyValue(true, for: input)
        peripheral.setNotifyValue(true, for: response)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard let link = link(for: peripheral) else { return }
        if let error {
            Log.write("\(link.session.side): notifications refused, \(error.localizedDescription)")
            return drop(link)
        }
        if characteristic.uuid == CBUUID(string: GATT.response) { link.session.start() }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let link = link(for: peripheral) else { return }
        if characteristic === link.status {
            link.battery.update(status: characteristic.value ?? Data())
            Log.write("""
                \(link.session.side): battery level \(link.battery.level.map(String.init) ?? "unknown") of 9, \
                \(link.battery.volts) V, \(error?.localizedDescription ?? "no error")
                """)
            return
        }
        guard let data = characteristic.value else { return }
        if characteristic.uuid == CBUUID(string: GATT.response) {
            link.session.receiveResponse(data)
        } else if let input = link.session.receiveInput(data) {
            link.reports += 1
            link.battery.update(volts: input.batteryVolts)
            onInput(link.session.side, link.id, input)
        }
    }
}
