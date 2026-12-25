import JoyConKit
import SwiftUI

/// What the Joy-Cons are doing, for the tester window. Kept apart from Bridge,
/// so that a report redraws only that window, and only while it is open.
final class InputMonitor: ObservableObject {
    @Published private(set) var state = GamepadState()
    /// Starts empty, so a Joy-Con that left while the window was closed isn't shown.
    var isWatched = false {
        didSet { state = GamepadState() }
    }

    func show(_ state: GamepadState) {
        if isWatched { self.state = state }
    }
}

/// Shows what the Joy-Cons send, to tell a problem with one of them from a
/// problem with a game.
struct TesterView: View {
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor

    private static let testPage = URL(string: "https://hardwaretester.com/gamepad")!

    var body: some View {
        Form {
            ForEach(Side.allCases, id: \.self) { side in
                Section {
                    if let reading = monitor.state.reading(side) {
                        JoyConPanel(side: side, reading: reading) { bridge.testRumble(on: [side]) }
                    }
                } header: {
                    Text(bridge.summary(of: side))
                }
            }
            Section {
                Toggle("Pause, so presses do nothing on this Mac", isOn: Binding(
                    get: { bridge.isPaused }, set: bridge.setPaused
                ))
                Button("Open Gamepad Test Page…") { NSWorkspace.shared.open(Self.testPage) }
            } footer: {
                Text("""
                    This window shows what the Joy-Cons send to JoyBridge. The test page shows what games get \
                    from JoyBridge in a gamepad mode, and needs Pause off.
                    """)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 620)
        .onAppear { monitor.isWatched = true }
        .onDisappear { monitor.isWatched = false }
    }
}

private struct JoyConPanel: View {
    let side: Side
    let reading: JoyConReading
    let shake: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack {
                StickDial(position: reading.stick)
                Text("\(reading.stick.x, specifier: "%.2f"), \(reading.stick.y, specifier: "%.2f")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 66))], spacing: 8) {
                ForEach(KeyMap.buttons(on: side), id: \.self) { name in
                    let isPressed = reading.pressed.contains(name)
                    Text(Self.label(name))
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .foregroundStyle(isPressed ? Color.white : .primary)
                        .background(isPressed ? Color.accentColor : Color.secondary.opacity(0.15), in: .capsule)
                        .accessibilityValue(isPressed ? "pressed" : "not pressed")
                }
            }
        }
        HStack {
            Text("Turning \(Int(reading.turning.rounded()))°/s")
                .monospacedDigit()
                .frame(width: 130, alignment: .leading)
            Text(reading.isOnSurface ? "Mouse sensor on a surface" : "Mouse sensor in the air")
            Spacer()
            Button("Test Rumble", action: shake)
        }
    }

    private static func label(_ name: String) -> String {
        switch name {
        case "leftStick", "rightStick": "Stick"
        case "leftSL", "rightSL": "SL"
        case "leftSR", "rightSR": "SR"
        case "l", "r", "zl", "zr", "a", "b", "x", "y", "c": name.uppercased()
        default: name.prefix(1).uppercased() + name.dropFirst()
        }
    }
}

private struct StickDial: View {
    let position: SIMD2<Float>
    private let size: CGFloat = 92

    var body: some View {
        Circle()
            .strokeBorder(.secondary.opacity(0.5))
            .overlay {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 16, height: 16)
                    .offset(x: CGFloat(position.x) * (size / 2 - 8), y: CGFloat(-position.y) * (size / 2 - 8))
            }
            .frame(width: size, height: size)
            .accessibilityLabel("Stick")
    }
}
