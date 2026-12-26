import CoreHID
import Foundation
import JoyConKit
import Security

struct GamepadNotAllowed: LocalizedError {
    let errorDescription: String? = "macOS refused to create a virtual gamepad for this build."
}

/// Presents the Joy-Cons to every app as one gamepad. macOS only allows this
/// for apps signed with an entitlement that Apple grants per developer.
final class GamepadOutput: Output {
    private static let entitlement = "com.apple.developer.hid.virtual.device"

    private let device: HIDVirtualDevice
    private let requests: RequestHandler
    private let reports: AsyncStream<Data>.Continuation
    private var nextMove: Timer?
    /// Which gamepad button each Joy-Con button presses.
    var map: GamepadMap
    /// Aims with the right stick when set.
    var gyro: GyroStick?
    /// Measures the game when set, instead of passing input on.
    var match: GyroMatch?
    var onMatch: (GyroMatch.Progress) -> Void = { _ in }

    /// Whether this build carries the entitlement.
    static let isEntitled: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil) as? Bool ?? false
    }()

    /// - Parameters:
    ///   - name: what games call it.
    ///   - gyro: aims with the right stick when set.
    ///   - onRumble: called on the main queue when a game wants the controller
    ///     to shake.
    init(
        name: String = "Joy-Con 2 (JoyBridge)", map: GamepadMap, gyro: GyroStick?,
        onRumble: @escaping (Rumble, TimeInterval) -> Void
    ) throws {
        let properties = HIDVirtualDevice.Properties(
            descriptor: XboxReport.descriptor,
            vendorID: XboxReport.vendorID,
            productID: XboxReport.productID,
            transport: .bluetoothLowEnergy,
            product: name,
            serialNumber: name
        )
        guard let device = HIDVirtualDevice(properties: properties) else { throw GamepadNotAllowed() }
        self.device = device
        self.map = map
        self.gyro = gyro
        requests = RequestHandler(onRumble: onRumble)

        let (stream, continuation) = AsyncStream<Data>.makeStream()
        reports = continuation
        Task { [requests] in
            await device.activate(delegate: requests)
            for await report in stream {
                do {
                    try await device.dispatchInputReport(data: report, timestamp: .now)
                } catch {
                    Log.write("gamepad report failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func update(_ state: GamepadState) {
        nextMove?.invalidate()
        nextMove = nil
        let now = ProcessInfo.processInfo.systemUptime
        if let (seen, rightStick, progress) = match?.update(state, now: now) {
            reports.yield(XboxReport.encode(seen, map: map, rightStick: rightStick))
            if progress != .running, progress != .step { match = nil }
            return onMatch(progress)
        }
        let rightStick = gyro?.rightStick(state, now: now)
        reports.yield(XboxReport.encode(state, map: map, rightStick: rightStick))
        guard let end = gyro?.movesUntil else { return }
        // The next report normally gets here first and cancels this.
        let timer = Timer(timeInterval: max(0, end - now), repeats: false) { [weak self] _ in self?.update(state) }
        RunLoop.main.add(timer, forMode: .common)
        nextMove = timer
    }

    func stop() {
        match = nil
        update(GamepadState())
        reports.finish()
    }
}

/// Two gamepads, one for each Joy-Con held sideways, so two people can play.
final class TwoPlayerOutput: Output {
    private let left, right: GamepadOutput

    var map: GamepadMap {
        didSet {
            left.map = map
            right.map = map
        }
    }

    /// The left one comes first, because games number players in that order.
    init(map: GamepadMap, onRumble: @escaping (Side, Rumble, TimeInterval) -> Void) throws {
        self.map = map
        left = try GamepadOutput(name: "Left Joy-Con 2 (JoyBridge)", map: map, gyro: nil) { onRumble(.left, $0, $1) }
        do {
            right = try GamepadOutput(name: "Right Joy-Con 2 (JoyBridge)", map: map, gyro: nil) { onRumble(.right, $0, $1) }
        } catch {
            left.stop()
            throw error
        }
    }

    func update(_ state: GamepadState) {
        left.update(state.sideways(.left))
        right.update(state.sideways(.right))
    }

    func stop() {
        left.stop()
        right.stop()
    }
}

/// Receives what games send to the gamepad. Rumble is all it understands.
/// Unchecked, because `onRumble` never changes and only runs on the main queue.
private final class RequestHandler: HIDVirtualDeviceDelegate, @unchecked Sendable {
    private let onRumble: (Rumble, TimeInterval) -> Void

    init(onRumble: @escaping (Rumble, TimeInterval) -> Void) {
        self.onRumble = onRumble
    }

    func hidVirtualDevice(
        _ device: HIDVirtualDevice, receivedSetReportRequestOfType type: HIDReportType, id: HIDReportID?, data: Data
    ) throws {
        // Apple doesn't document whether the data starts with the report ID.
        let report = data.count == 8 ? Data([3]) + data : data
        guard type == .output, let (rumble, duration) = XboxReport.decodeRumble(report) else { return }
        DispatchQueue.main.async { [onRumble] in onRumble(rumble, duration) }
    }

    func hidVirtualDevice(
        _ device: HIDVirtualDevice, receivedGetReportRequestOfType type: HIDReportType, id: HIDReportID?, maxSize: size_t
    ) throws -> Data {
        Data()
    }
}
