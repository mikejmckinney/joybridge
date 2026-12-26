import JoyConKit
import SwiftUI

struct TestRumble: View {
    let side: Side
    @ObservedObject var bridge: Bridge

    private var obstacle: String? {
        guard case .connected = bridge.links[side] else { return "The \(side.name) isn't connected." }
        return bridge.keyMap.rumbleStrength == 0 ? "Rumble is off." : nil
    }

    var body: some View {
        Button { bridge.testRumble(on: [side]) } label: { Text("Test rumble").capLabel() }
            .buttonStyle(KeyCap())
            .disabled(obstacle != nil)
            .opacity(obstacle == nil ? 1 : 0.5)
            .help(obstacle ?? "Shakes the \(side.name).")
    }
}

/// How strongly games and Test rumble shake the Joy-Cons.
struct RumbleStrength: View {
    @ObservedObject var bridge: Bridge

    private var strength: Float { bridge.keyMap.rumbleStrength }

    var body: some View {
        HStack(spacing: 8) {
            Text("Rumble").foregroundStyle(Theme.muted)
            Slider(value: Binding(get: { strength }, set: { value in
                var map = bridge.keyMap
                map.rumbleStrength = (value * 20).rounded() / 20
                bridge.use(map, change: "Rumble", slider: "rumble")
            }), in: KeyMap.rumbleStrengths) { Text("Rumble strength") }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 74)
            Text(strength == 0 ? "Off" : "\(Int((strength * 100).rounded()))%")
                .monospacedDigit()
                .frame(width: 36, alignment: .trailing)
        }
        .font(.system(size: 13))
        .frame(height: 30)
        .help("100% is the strongest that is safe for the motors.")
    }
}
