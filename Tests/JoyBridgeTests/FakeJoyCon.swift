import Foundation
@testable import JoyConKit

func bytes(_ hex: String) -> [UInt8] {
    let digits = hex.filter { !$0.isWhitespace }
    return stride(from: 0, to: digits.count, by: 2).map { offset in
        let start = digits.index(digits.startIndex, offsetBy: offset)
        return UInt8(digits[start...].prefix(2), radix: 16)!
    }
}

/// Answers a session the way a real Joy-Con 2 (R) answered a Switch 2 in
/// `btle_joycon2_pairing_decrypted.pcapng` from
/// https://github.com/ndeadly/switch2_controller_research.
final class FakeJoyCon {
    static let factoryCalibration = """
        0201010410780000 4000000080300100
        02accaaa533555933009933009d2200dd2200dccacd9ccacd9d4422dd4422d8ff4488ff4480fffff
        149882a3b4499b944bffffffffffffffffffffffffffffff
        """
    static let gyroCalibration = "0201010410780000 4000000040300100 360ad8416bb31fbcbb4b52bc707fce3a"
        + String(repeating: "ff", count: 48)
    /// Made up, in the layout of memory_layout.md in the same repository.
    static let identity = "0201010410780000 4000000000300100 0100"
        + String(repeating: "41", count: 16) + "7e056620 010601 323130 a0a0a0 ff5f53 323232"
        + String(repeating: "ff", count: 27)
    /// From 0x1FB042 on as in memory_layout.md in the same repository. The two
    /// bytes before and the rest are made up.
    static let batteryScale = "0201010410780000 4000000040b01f00 ffff 02000200c8007800"
        + "990ed40d4c0dd50c900c660cfd0bf70baa0baa0a" + String(repeating: "ff", count: 34)
    static let noUserCalibration = "0201010410780000 4000000040c01f00" + String(repeating: "ff", count: 64)

    private(set) var received: [[UInt8]] = []
    var isSilent = false
    var userCalibration = FakeJoyCon.noUserCalibration
    var identity = FakeJoyCon.identity
    var batteryScale = FakeJoyCon.batteryScale
    private let session: JoyConSession

    init(_ session: JoyConSession) {
        self.session = session
        session.onSend = { [unowned self] in self.receive($0) }
    }

    private func receive(_ command: [UInt8]) {
        received.append(command)
        guard !isSilent else { return }
        session.receiveResponse(Data(reply(to: command)))
    }

    private func reply(to command: [UInt8]) -> [UInt8] {
        switch (command[0], command[3]) {
        case (0x02, 0x04):
            switch command[12...13] {
            case [0x80, 0x30]: bytes(Self.factoryCalibration)
            case [0x40, 0x30]: bytes(Self.gyroCalibration)
            case [0x00, 0x30]: bytes(identity)
            case [0x40, 0xB0]: bytes(batteryScale)
            default: bytes(userCalibration)
            }
        case (0x0C, 0x02): bytes("0c01010210780000 00000000")
        case (0x0C, 0x04): bytes("0c01010410780000 00000000")
        case (0x15, 0x01): bytes("1501010110780000 010401 665544332211")
        // Every Joy-Con 2 returns these same 16 bytes.
        case (0x15, 0x04): bytes("1501010410780000 01 5cf6ee792cdf05e1ba2b6325c41a5f10")
        case (0x15, 0x02): bytes("1501010210780000 01 881ae4a3a04b4d75b1941445b178ef2f")
        case (0x15, 0x03): bytes("1501010310780000 01")
        default: [command[0], 0x01, 0x01, command[3], 0x10, 0x78, 0x00, 0x00]
        }
    }
}

/// A 63-byte input report. The default sticks are the captured resting value.
func report(
    buttons: Buttons = [], left: String = "164882", right: String = "164882",
    mouse: String = "0000 0000 0000 0000", millivolts: Int = 4060, motion: String = "0000 0000 0000 0000 0000 0000"
) -> Data {
    var report = [UInt8](repeating: 0, count: 63)
    for index in 0..<4 { report[4 + index] = UInt8(truncatingIfNeeded: buttons.rawValue >> (index * 8)) }
    report.replaceSubrange(0x0A..<0x0D, with: bytes(left))
    report.replaceSubrange(0x0D..<0x10, with: bytes(right))
    report.replaceSubrange(0x10..<0x18, with: bytes(mouse))
    report.replaceSubrange(0x1F..<0x21, with: [UInt8(millivolts & 0xFF), UInt8(millivolts >> 8)])
    report.replaceSubrange(0x30..<0x3C, with: bytes(motion))
    return Data(report)
}
