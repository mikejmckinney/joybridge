import JoyConKit
import SwiftUI

struct PointerView: View {
    private static let field = CGSize(width: 530, height: 400)

    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    @StateObject private var preview = MovementPreview(returnsToMiddle: false)

    private var isMouse: Bool { bridge.isMouseModeOn && !monitor.surfaces.isEmpty }

    var body: some View {
        PreviewLayout(title: "Pointer preview") {
            VStack(spacing: 20) {
                ZStack {
                    DotGrid()
                    TrailView(preview: preview) {
                        Image(systemName: "cursorarrow").font(.system(size: 26)).foregroundStyle(Theme.mint)
                            // The tip of the arrow marks the spot, not its middle.
                            .offset(x: 7, y: 10)
                    }
                }
                .frame(width: Self.field.width, height: Self.field.height)
                .clipped()
                Label(hint, systemImage: isMouse ? "computermouse.fill" : "computermouse")
                    .font(.system(size: 14))
                    .foregroundStyle(isMouse ? Theme.text : Theme.muted)
            }
        } settings: {
            if bridge.outputKind != .keyboard {
                Text("These apply with Keyboard & Mouse as the output.").foregroundStyle(Theme.muted)
            }
            Heading(title: "Stick")
            NumberRow(
                title: "Pointer speed", unit: "pt/s", path: \.mouseSpeed, range: KeyMap.mouseSpeeds, step: 50,
                bridge: bridge
            )
            SwitchRow(title: "Invert up and down", path: \.invertPointer, bridge: bridge)
            Rule()
            Heading(title: "Mouse mode", isOn: Binding(get: { bridge.isMouseModeOn }, set: bridge.setMouseMode))
            Text("Lay a Joy-Con on its side on a table and slide it. Lift it to use its buttons as usual.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            NumberRow(
                title: "Sensitivity", unit: "×", path: \.sensorSpeed, range: KeyMap.sensorSpeeds, step: 0.05,
                bridge: bridge
            )
            NumberRow(
                title: "Scrolling speed", unit: "pt/s", path: \.scrollSpeed, range: KeyMap.scrollSpeeds, step: 50,
                bridge: bridge
            )
            SwitchRow(title: "Natural scrolling", path: \.naturalScrolling, bridge: bridge)
            VStack(spacing: 0) {
                ForEach([
                    ("Left click", "L or R"), ("Right click", "ZL or ZR"), ("Middle click", "Stick press"),
                    ("Scroll", "Stick"),
                ], id: \.0) { action, control in
                    HStack {
                        Text(action)
                        Spacer()
                        Text(control).foregroundStyle(Theme.muted)
                    }
                    .frame(height: 29)
                    Rule()
                }
            }
            .font(.system(size: 13.5))
        }
        .onAppear(perform: setUp)
        .onDisappear(perform: preview.stop)
        .onChange(of: bridge.profiles) { setUp() }
        .onReceive(monitor.motion.$state, perform: preview.update)
    }

    private var hint: String {
        if isMouse { return "\(monitor.surfaces.contains(.right) ? "Right" : "Left") Joy-Con on a surface" }
        return bridge.isMouseModeOn ? "Tilt the stick, or slide a Joy-Con on a table" : "Tilt the stick set to Pointer"
    }

    private func setUp() {
        preview.use(
            bridge.keyMap, mouseMode: bridge.isMouseModeOn, gyroAiming: false,
            limit: CGSize(width: Self.field.width / 2 - 20, height: Self.field.height / 2 - 20)
        )
    }
}

private struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            for x in stride(from: CGFloat(5), to: size.width, by: 26.5) {
                for y in stride(from: CGFloat(5), to: size.height, by: 26.5) {
                    context.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(Color(light: 0xA3B1BE, dark: 0x5D7084))
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}
