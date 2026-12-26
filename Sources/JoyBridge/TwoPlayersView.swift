import JoyConKit
import SwiftUI

/// Each Joy-Con the way its player holds it, with what games get from it.
struct TwoPlayersView: View {
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    @State private var editing: EditTarget?
    @State private var selected: String?

    var body: some View {
        VStack(spacing: 12) {
            Text("Hold each Joy-Con with SL and SR on top.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .overlay(alignment: .leading) {
                    ChangeButton(selected: $selected, editing: $editing, bridge: bridge, monitor: monitor)
                        .padding(.leading, 28)
                }
            HStack(spacing: 0) {
                panel(.left)
                Theme.line.frame(width: 1)
                panel(.right)
            }
            HStack {
                Button(action: bridge.swapPlayers) {
                    Label("Swap Players", systemImage: "arrow.left.arrow.right").capLabel()
                }
                .buttonStyle(KeyCap())
                .help("Gives each player the other Joy-Con, with its lights and rumble. Games keep both players.")
                Spacer()
                RumbleStrength(bridge: bridge)
            }
            .padding(.horizontal, 28)
        }
        .padding(.vertical, 16)
        // An open editor belongs to the profile it was opened for.
        .onChange(of: bridge.profiles.active.name) { editing = nil }
    }

    private func panel(_ side: Side) -> some View {
        PlayerPanel(side: side, bridge: bridge, monitor: monitor, editing: $editing, selected: selected)
    }
}

private struct PlayerPanel: View {
    let side: Side
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    @Binding var editing: EditTarget?
    let selected: String?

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
            // Between Y and Plus, because ZR is on the right.
            : [("y", CGSize(width: -62, height: -84)), ("x", CGSize(width: 10, height: -115)),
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
                    TestRumble(side: side, bridge: bridge)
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
                pressed: monitor.pressed, motion: monitor.motion, scale: Self.scale
            )
            .rotationEffect(.degrees(side == .left ? -90 : 90))
            .opacity(isConnected ? 1 : 0.35)
            // Turning a view doesn't turn the space it takes.
            .frame(width: Self.stage.width, height: Self.stage.height)
            targets
            Canvas { context, size in
                for (name, label) in diamond {
                    let start = place(name, in: size)
                    var line = Path()
                    line.move(to: start)
                    line.addLine(to: CGPoint(x: start.x + label.width, y: start.y + label.height))
                    let isLit = monitor.pressed.contains(name)
                    context.stroke(line, with: .color(isLit ? Theme.mint : Theme.leader), lineWidth: isLit ? 2.2 : 1.2)
                }
            }
            .allowsHitTesting(false)
            ForEach(diamond, id: \.name) { name, label in
                let spot = place(name, in: Self.stage)
                key(name, size: CGSize(width: 34, height: 27), color: accent)
                    .position(x: spot.x + label.width, y: spot.y + label.height)
            }
        }
        .frame(width: Self.stage.width, height: Self.stage.height)
    }

    /// The buttons in the drawing can be clicked too. VoiceOver and the keyboard
    /// use the labels instead.
    private var targets: some View {
        ForEach(KeyMap.buttons(on: side), id: \.self) { name in
            Color.clear
                .frame(width: 28, height: 28)
                .contentShape(.circle)
                .onTapGesture { editing = .button(name) }
                .position(place(name, in: Self.stage))
        }
        .accessibilityHidden(true)
    }

    /// What a button does. Clicking it changes that.
    private func key(_ name: String, size: CGSize, color: Color? = nil) -> some View {
        let isLit = monitor.pressed.contains(name)
        return Button { editing = .button(name) } label: {
            KeyFace(text: bridge.actionLabel(for: name), isLit: isLit, isSelected: selected == name, color: color)
                .frame(width: size.width, height: size.height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .editor(for: .button(name), editing: $editing, bridge: bridge, monitor: monitor, edge: .bottom)
        .accessibilityLabel(fullButtonLabel(name))
        .accessibilityValue("\(bridge.actionLabel(for: name))\(isLit ? ", pressed" : "")")
    }

    /// Where a button is once the drawing is turned.
    private func place(_ name: String, in size: CGSize) -> CGPoint {
        let button = JoyConLayout.buttons[name] ?? JoyConLayout.center
        let x = (button.x - JoyConLayout.center.x) * Self.scale, y = (button.y - JoyConLayout.center.y) * Self.scale
        // ZL or ZR takes room at one end, which moves the rest.
        let shift = JoyConLayout.tabHeight / 2 * Self.scale
        let turned = side == .left ? CGPoint(x: y + shift, y: -x) : CGPoint(x: -y - shift, y: x)
        return CGPoint(x: size.width / 2 + turned.x, y: size.height / 2 + turned.y)
    }

    private var table: some View {
        VStack(spacing: 0) {
            row([(monitor.tilted.contains(side), "Stick")]) {
                Text(bridge.actionLabel(for: side.stick, isStickMove: true))
                    .foregroundStyle(monitor.tilted.contains(side) ? Theme.mintText : Theme.text)
            }
            ForEach(rows, id: \.self) { names in
                Rule()
                row(names.map { (monitor.pressed.contains($0), buttonLabel($0)) }) {
                    ForEach(names, id: \.self) { key($0, size: CGSize(width: 72, height: 25)) }
                }
            }
        }
    }

    private func row(_ controls: [(isLit: Bool, name: String)], @ViewBuilder actions: () -> some View) -> some View {
        HStack(spacing: 5) {
            ForEach(controls, id: \.name) { control in
                if control.name != controls[0].name { Text("/").foregroundStyle(Theme.muted) }
                Text(control.name).fontWeight(.semibold).foregroundStyle(control.isLit ? Theme.mintText : accent)
            }
            Spacer()
            actions()
        }
        .font(.system(size: 14))
        .frame(height: 35)
    }
}
