import JoyConKit
import SwiftUI

struct GyroView: View {
    private static let dial: CGFloat = 200

    @ObservedObject var bridge: Bridge
    let motion: MotionMonitor
    @StateObject private var preview = MovementPreview(returnsToMiddle: true)

    var body: some View {
        PreviewLayout(title: "Aim preview") {
            VStack(spacing: 22) {
                ZStack {
                    DialFace(radius: Self.dial)
                    TrailView(preview: preview) {
                        Image(systemName: "plus").font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.mint)
                    }
                }
                .frame(width: 2 * Self.dial, height: 2 * Self.dial)
                Text(hint).font(.system(size: 14)).foregroundStyle(Theme.muted)
            }
        } settings: {
            Heading(title: "Gyro aiming", isOn: Binding(get: { bridge.isGyroOn }, set: bridge.setGyro))
            if bridge.outputKind == .twoGamepads {
                Text("Gyro aiming is off with two gamepads. One Joy-Con has no second stick to aim with.")
                    .foregroundStyle(Theme.muted)
            } else {
                settings
            }
        }
        .onAppear(perform: setUp)
        .onDisappear(perform: preview.stop)
        .onChange(of: bridge.profiles) { setUp() }
        .onReceive(motion.$state, perform: preview.update)
    }

    @ViewBuilder private var settings: some View {
        HStack {
            Text("Hold to aim").font(.system(size: 14))
            Spacer()
            CapMenu(title: button.isEmpty ? "Nothing, always aim" : fullButtonLabel(button), width: 170) {
                Picker("Hold to aim", selection: Binding(get: { button }, set: { name in
                    var map = bridge.keyMap
                    map.gyroButton = name
                    bridge.use(map, change: "Hold to aim")
                })) {
                    Text("Nothing, always aim").tag("")
                    ForEach(KeyMap.buttons(on: .left) + KeyMap.buttons(on: .right), id: \.self) { name in
                        Text(fullButtonLabel(name)).tag(name)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        NumberRow(
            title: "Smoothing", unit: "%", path: \.gyroSmoothing, range: KeyMap.gyroSmoothings, step: 5, scale: 100,
            bridge: bridge
        )
        .help("Steadies slow turns, and makes them lag a little. Quick turns stay direct.")
        SwitchRow(title: "Invert up and down", path: \.invertGyro, bridge: bridge)
        Rule()
        if bridge.outputKind == .keyboard {
            Heading(title: "Pointer")
            NumberRow(
                title: "Pointer speed", unit: "pt per degree", path: \.gyroSpeed, range: KeyMap.gyroSpeeds, step: 1,
                bridge: bridge
            )
        } else {
            Heading(title: "Gamepad")
            NumberRow(
                title: "Game view speed", unit: "×", path: \.gyroStickSpeed, range: KeyMap.gyroStickSpeeds, step: 0.05,
                bridge: bridge
            )
            NumberRow(
                title: "Smallest tilt the game notices", unit: "%", path: \.gyroStickStart, range: KeyMap.gyroStickStarts, step: 1, scale: 100,
                bridge: bridge
            )
            NumberRow(
                title: "Game's top turning speed", unit: "°/s", path: \.gyroStickFullTurn, range: KeyMap.gyroStickFullTurns, step: 1,
                bridge: bridge
            )
            Button(action: bridge.matchGyro) { Text("Match Gyro to Game…").capLabel() }
                .buttonStyle(KeyCap())
                .disabled(bridge.matchObstacle != nil)
                .opacity(bridge.matchObstacle == nil ? 1 : 0.5)
            Text(bridge.matchObstacle
                ?? "This measures the last two for your game. The view then turns as far as you turn the Joy-Con.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var button: String { bridge.keyMap.gyroButton }

    private var hint: String {
        button.isEmpty ? "Turn the right Joy-Con." : "Hold \(fullButtonLabel(button)) and turn the right Joy-Con."
    }

    private func setUp() {
        var map = bridge.keyMap
        // Only the gyro moves this preview.
        map.leftStick.mouse = false
        map.rightStick.mouse = false
        if bridge.outputKind == .gamepad { map.gyroSpeed = KeyMap.standard.gyroSpeed * map.gyroStickSpeed }
        let limit = Self.dial * 0.7
        preview.use(map, mouseMode: false, gyroAiming: true, limit: CGSize(width: limit, height: limit))
    }
}

private struct DialFace: View {
    let radius: CGFloat

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for share in [CGFloat(0.25), 0.5, 0.75, 1] {
                let reach = radius * share - 1
                context.stroke(
                    Path(ellipseIn: CGRect(x: center.x - reach, y: center.y - reach, width: 2 * reach, height: 2 * reach)),
                    with: .color(share == 1 ? Color(hex: 0x7A8A99) : Theme.line), lineWidth: 1
                )
            }
            for step in 0..<72 {
                let angle = CGFloat(step) * .pi / 36
                let isMain = step % 18 == 0
                var tick = Path()
                tick.addLines([radius - (isMain ? 22 : 12), radius - 5].map {
                    CGPoint(x: center.x + cos(angle) * $0, y: center.y + sin(angle) * $0)
                })
                context.stroke(
                    tick, with: .color(isMain ? Theme.text : Color(hex: 0x7A8A99)), lineWidth: isMain ? 2 : 1
                )
            }
            var cross = Path()
            cross.addLines([CGPoint(x: center.x - radius * 0.8, y: center.y), CGPoint(x: center.x + radius * 0.8, y: center.y)])
            cross.move(to: CGPoint(x: center.x, y: center.y - radius * 0.8))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + radius * 0.8))
            context.stroke(cross, with: .color(Theme.line), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
