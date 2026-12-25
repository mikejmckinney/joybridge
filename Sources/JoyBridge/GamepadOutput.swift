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

    /// Whether this build carries the entitlement.
    static let isEntitled: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil) as? Bool ?? false
    }()

    /// - Parameter onRumble: called on the main queue when a game wants the
    ///   controller to shake.
    init(onRumble: @escaping (Rumble, TimeInterval) -> Void) throws {
        let properties = HIDVirtualDevice.Properties(
            descriptor: XboxReport.descriptor,
            vendorID: XboxReport.vendorID,
            productID: XboxReport.productID,
            transport: .bluetoothLowEnergy,
            product: "Joy-Con 2 (JoyBridge)"
        )
        guard let device = HIDVirtualDevice(properties: properties) else { throw GamepadNotAllowed() }
        self.device = device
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
        reports.yield(XboxReport.encode(state))
    }

    func stop() {
        update(GamepadState())
        reports.finish()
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
