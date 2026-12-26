import JoyConKit
import SwiftUI

/// Each Joy-Con the way its player holds it, with what games get from it.
struct TwoPlayersView: View {
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor

    var body: some View {
        VStack(spacing: 14) {
            Text("Hold each Joy-Con with SL and SR on top. The labels are what games get, on an Xbox controller.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
            HStack(spacing: 0) {
                PlayerPanel(side: .left, bridge: bridge, monitor: monitor)
                Theme.line.frame(width: 1)
                PlayerPanel(side: .right, bridge: bridge, monitor: monitor)
            }
        }
        .padding(.vertical, 20)
    }
}

private struct PlayerPanel: View {
    let side: Side
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor

    private static let scale: CGFloat = 0.62
    private static let stage = CGSize(width: 490, height: 236)

    private var accent: Color { Theme.accentText(side, bridge.colors) }

    private var isConnected: Bool {
        if case .connected = bridge.links[side] { true } else { false }
    }

    /// The four buttons beside the stick, by their place in this grip.
    private var diamond: [(name: String, label: CGSize)] {
        side == .left
            ? [("right", CGSize(width: -62, height: -84)), ("down", CGSize(width: 100, height: 0)),
               ("left", CGSize(width: 62, height: 82)), ("up", CGSize(width: -74, height: 82))]
            : [("y", CGSize(width: -62, height: -84)), ("x", CGSize(width: 100, height: 0)),
               ("a", CGSize(width: 62, height: 82)), ("b", CGSize(width: -74, height: 82))]
    }

    private var rows: [[String]] {
        side == .left
            ? [["leftStick"], ["leftSL", "leftSR"], ["l", "zl"], ["minus", "capture"]]
            : [["rightStick"], ["rightSL", "rightSR"], ["r", "zr"], ["plus", "c"], ["home"]]
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Player \(bridge.player(of: side))").font(.system(size: 18, weight: .semibold))
                Text(side.name).font(.system(size: 14)).foregroundStyle(accent)
                Spacer()
                if case .connected(_, let battery, _) = bridge.links[side] {
                    BatteryLabel(battery: battery).font(.system(size: 13))
                    Button { bridge.testRumble(on: [side]) } label: { Text("Test rumble").capLabel() }
                        .buttonStyle(KeyCap())
                } else {
                    Text("Hold SYNC until its lights run").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
            }
            .frame(height: 30)
            stage
            table
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
    }

    private var stage: some View {
        ZStack {
            JoyConDrawing(
                side: side, colors: bridge.colors[side], accent: Theme.accent(side, bridge.colors),
                lights: isConnected ? bridge.lights(of: side) : 0,
                pressed: monitor.pressed, motion: monitor.motion, scale: Self.scale, showsTrigger: false
            )
            .rotationEffect(.degrees(side == .left ? -90 : 90))
            .opacity(isConnected ? 1 : 0.35)
            // Turning a view doesn't turn the space it takes.
            .frame(width: Self.stage.width, height: Self.stage.height)
            Canvas { context, size in
                for (name, label) in diamond {
                    let start = place(name, in: size)
                    var line = Path()
                    line.move(to: start)
                    line.addLine(to: CGPoint(x: start.x + label.width, y: start.y + label.height))
                    let isLit = monitor.pressed.contains(name)
                    context.stroke(line, with: .color(isLit ? Theme.mint : .white.opacity(0.8)), lineWidth: isLit ? 2.2 : 1.2)
                }
            }
            ForEach(diamond, id: \.name) { name, label in
                let spot = place(name, in: Self.stage)
                KeyChip(text: bridge.actionLabel(for: name), isLit: monitor.pressed.contains(name), color: accent)
                    .position(x: spot.x + label.width, y: spot.y + label.height)
            }
        }
        .frame(width: Self.stage.width, height: Self.stage.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(diamond.map { "\(fullButtonLabel($0.name)) is \(bridge.actionLabel(for: $0.name))" }.joined(separator: ", "))
    }

    /// Where a button is once the drawing is turned.
    private func place(_ name: String, in size: CGSize) -> CGPoint {
        let button = JoyConLayout.buttons[name] ?? JoyConLayout.center
        let x = (button.x - JoyConLayout.center.x) * Self.scale, y = (button.y - JoyConLayout.center.y) * Self.scale
        let turned = side == .left ? CGPoint(x: y, y: -x) : CGPoint(x: -y, y: x)
        return CGPoint(x: size.width / 2 + turned.x, y: size.height / 2 + turned.y)
    }

    private var table: some View {
        VStack(spacing: 0) {
            row([(isLit: monitor.tilted.contains(side), "Stick", bridge.actionLabel(for: side.stick, isStickMove: true))])
            ForEach(rows, id: \.self) { names in
                Rule()
                row(names.map { (monitor.pressed.contains($0), buttonLabel($0), bridge.actionLabel(for: $0)) })
            }
        }
    }

    private func row(_ controls: [(isLit: Bool, input: String, output: String)]) -> some View {
        HStack(spacing: 5) {
            ForEach(controls, id: \.input) { control in
                if control.input != controls[0].input { Text("/").foregroundStyle(Theme.muted) }
                Text(control.input).fontWeight(.semibold).foregroundStyle(control.isLit ? Theme.mint : accent)
            }
            Spacer()
            ForEach(controls, id: \.input) { control in
                if control.input != controls[0].input { Text("/").foregroundStyle(Theme.muted) }
                Text(control.output).foregroundStyle(control.isLit ? Theme.mint : Theme.text)
            }
        }
        .font(.system(size: 14))
        .frame(height: 33)
        .accessibilityElement(children: .combine)
    }
}

private struct KeyChip: View {
    let text: String
    let isLit: Bool
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(isLit ? Theme.ink : color)
            .frame(width: 32, height: 27)
            .background(isLit ? AnyShapeStyle(Theme.lit) : AnyShapeStyle(Color(hex: 0x182634)), in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(isLit ? Theme.mint : color, lineWidth: 1.2) }
    }
}
