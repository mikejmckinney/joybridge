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
        Picker("Hold to aim", selection: Binding(get: { bridge.keyMap.gyroButton }, set: { name in
            var map = bridge.keyMap
            map.gyroButton = name
            bridge.use(map)
        })) {
            Text("Nothing, always aim").tag("")
            ForEach(KeyMap.buttons(on: .left) + KeyMap.buttons(on: .right), id: \.self) { name in
                Text(fullButtonLabel(name)).tag(name)
            }
        }
        .font(.system(size: 14))
        Rule()
        if bridge.outputKind == .keyboard {
            Heading(title: "Pointer")
            SliderRow(
                title: "Pointer speed", unit: "pt per degree", value: bridge.number(\.gyroSpeed),
                range: KeyMap.gyroSpeeds, step: 1
            )
        } else {
            Heading(title: "Gamepad")
            SliderRow(
                title: "Game view speed", unit: "×", value: bridge.number(\.gyroStickSpeed),
                range: KeyMap.gyroStickSpeeds, step: 0.05
            )
            SliderRow(
                title: "Smallest tilt the game notices", unit: "%", value: percent(\.gyroStickStart),
                range: KeyMap.gyroStickStarts.lowerBound * 100...KeyMap.gyroStickStarts.upperBound * 100, step: 1
            )
            SliderRow(
                title: "Game's top turning speed", unit: "°/s", value: bridge.number(\.gyroStickFullTurn),
                range: KeyMap.gyroStickFullTurns, step: 1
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

    private var hint: String {
        let button = bridge.keyMap.gyroButton
        return button.isEmpty ? "Turn the right Joy-Con." : "Hold \(fullButtonLabel(button)) and turn the right Joy-Con."
    }

    private func percent(_ path: WritableKeyPath<KeyMap, Float>) -> Binding<Float> {
        let share = bridge.number(path)
        return Binding(get: { share.wrappedValue * 100 }, set: { share.wrappedValue = $0 / 100 })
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
