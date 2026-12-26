import JoyConKit
import SwiftUI

/// Both Joy-Cons with a line from every button to what it does. Pressing one
/// lights it up, and clicking it changes what it does.
struct ControlsView: View {
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    @State private var editing: String?

    /// The positions below are in the units of the design, which is 1536 wide.
    private static let scale: CGFloat = 1100.0 / 1536
    private static let top: CGFloat = 60
    private static let drawingScale = 1.0189 * scale

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Side.allCases, id: \.self) { drawing($0) }
            Canvas { context, _ in
                for callout in Callout.all { drawLine(to: callout, in: context) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            ForEach(Callout.all) { callout in
                if callout.isOnRail { railTab(callout) } else { label(callout) }
            }
            ForEach(Side.allCases, id: \.self) { status($0) }
            if bridge.outputKind == .gamepad {
                Text("Player 1, with both Joy-Cons")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: bridge.outputKind) { editing = nil }
    }

    private static func at(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * scale, y: (point.y - top) * scale)
    }

    private func isConnected(_ side: Side) -> Bool {
        if case .connected = bridge.links[side] { true } else { false }
    }

    // MARK: The Joy-Cons

    private func drawing(_ side: Side) -> some View {
        let origin = Self.at(CGPoint(x: side == .left ? 415.3 : 882.3, y: 197.1 - JoyConLayout.tabHeight * 1.0189))
        return JoyConDrawing(
            side: side, colors: bridge.colors[side], accent: Theme.accent(side, bridge.colors),
            lights: isConnected(side) ? bridge.lights(of: side) : 0,
            pressed: monitor.pressed, motion: monitor.motion, scale: Self.drawingScale
        )
        .opacity(isConnected(side) ? 1 : 0.35)
        .overlay(alignment: .topLeading) { targets(side) }
        .offset(x: origin.x, y: origin.y)
    }

    /// The buttons in the drawing can be clicked too. VoiceOver and the keyboard
    /// use the labels instead.
    private func targets(_ side: Side) -> some View {
        ForEach(KeyMap.buttons(on: side), id: \.self) { name in
            if let center = JoyConLayout.buttons[name] {
                Color.clear
                    .frame(width: 34, height: 34)
                    .contentShape(.circle)
                    .onTapGesture { edit(name) }
                    .offset(
                        x: center.x * Self.drawingScale - 17,
                        y: (center.y + JoyConLayout.tabHeight) * Self.drawingScale - 17
                    )
            }
        }
        .accessibilityHidden(true)
    }

    private func status(_ side: Side) -> some View {
        let origin = Self.at(CGPoint(x: side == .left ? 162 : 906, y: 874))
        return HStack(spacing: 10) {
            Circle().fill(isConnected(side) ? Theme.mint : Theme.line).frame(width: 8, height: 8)
            Text(side.name).font(.system(size: 14, weight: .semibold))
            switch bridge.links[side] {
            case .connected(let id, let battery, _) where bridge.isApproved(id):
                BatteryLabel(battery: battery)
                Button { bridge.testRumble(on: [side]) } label: { Text("Test rumble").capLabel() }
                    .buttonStyle(KeyCap())
            case .connected: Text("Waiting for you to allow it").foregroundStyle(Theme.muted)
            case .connecting: Text("Connecting…").foregroundStyle(Theme.muted)
            default: Text("Hold SYNC until its lights run").foregroundStyle(Theme.muted)
            }
        }
        .font(.system(size: 13))
        .frame(height: 30)
        .offset(x: origin.x, y: origin.y)
    }

    // MARK: Labels

    private func isLit(_ callout: Callout) -> Bool {
        callout.isStickMove ? monitor.tilted.contains(callout.side) : monitor.pressed.contains(callout.name)
    }

    /// What the button does right now. On a surface, a Joy-Con in mouse mode
    /// has actions of its own.
    private func action(_ callout: Callout) -> String {
        bridge.actionLabel(
            for: callout.name, isStickMove: callout.isStickMove, isOnSurface: monitor.surfaces.contains(callout.side)
        )
    }

    private func edit(_ name: String) {
        if bridge.outputKind == .keyboard { editing = name }
    }

    private func label(_ callout: Callout) -> some View {
        let isLit = isLit(callout)
        let isLeft = callout.side == .left
        let origin = Self.at(CGPoint(x: isLeft ? 43 : 1238, y: callout.y - 20))
        return Button { edit(callout.id) } label: {
            HStack(spacing: 0) {
                Text(callout.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(isLit ? Theme.mint : Theme.text)
                    .frame(width: 86, alignment: .leading)
                KeyFace(text: action(callout), isLit: isLit).frame(width: 98, height: 29)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .editor(callout, editing: $editing, bridge: bridge, monitor: monitor, edge: isLeft ? .trailing : .leading)
        .accessibilityLabel(fullTitle(callout))
        .accessibilityValue("\(action(callout))\(isLit ? ", pressed" : "")")
        .offset(x: origin.x, y: origin.y)
    }

    private func railTab(_ callout: Callout) -> some View {
        let isLit = isLit(callout)
        let center = Self.at(CGPoint(x: callout.side == .left ? 717 : 819, y: callout.y))
        return Button { edit(callout.id) } label: {
            VStack(spacing: 2) {
                Text(callout.title).font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isLit ? Theme.ink : Theme.accentText(callout.side, bridge.colors))
                Text(action(callout)).font(.system(size: 12)).minimumScaleFactor(0.7).lineLimit(1)
                    .padding(.horizontal, 3)
            }
            .frame(width: 56, height: 50)
        }
        .buttonStyle(KeyCap(isLit: isLit, radius: 9))
        .editor(callout, editing: $editing, bridge: bridge, monitor: monitor, edge: .bottom)
        .accessibilityLabel(fullTitle(callout))
        .accessibilityValue("\(action(callout))\(isLit ? ", pressed" : "")")
        .offset(x: center.x - 28, y: center.y - 25)
    }

    private func fullTitle(_ callout: Callout) -> String {
        callout.isStickMove ? "\(callout.side == .left ? "Left" : "Right") stick" : fullButtonLabel(callout.name)
    }

    private func drawLine(to callout: Callout, in context: GraphicsContext) {
        let isLit = isLit(callout)
        let plain = callout.isOnRail ? Theme.accentText(callout.side, bridge.colors) : Theme.muted
        let color = isLit ? Theme.mint : plain.opacity(isConnected(callout.side) ? 0.85 : 0.35)
        var line = Path()
        line.addLines(callout.line.map(Self.at))
        context.stroke(line, with: .color(color), lineWidth: isLit ? 2.2 : 1.1)
        guard let end = callout.line.last.map(Self.at) else { return }
        let radius: CGFloat = isLit ? 3.8 : 2.8
        let dot = Path(ellipseIn: CGRect(x: end.x - radius, y: end.y - radius, width: 2 * radius, height: 2 * radius))
        context.fill(dot, with: .color(color))
    }
}

/// A key as it looks in a label, without being a button itself.
private struct KeyFace: View {
    let text: String
    let isLit: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 13.5, weight: isLit ? .semibold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isLit ? Theme.ink : Theme.text)
            .background(isLit ? Theme.lit : Theme.cap, in: .rect(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(isLit ? Theme.mint : Color(hex: 0x5B6775), lineWidth: 1)
            }
    }
}

private extension View {
    func editor(
        _ callout: Callout, editing: Binding<String?>, bridge: Bridge, monitor: InputMonitor, edge: Edge
    ) -> some View {
        popover(
            isPresented: Binding(get: { editing.wrappedValue == callout.id }, set: { if !$0 { editing.wrappedValue = nil } }),
            arrowEdge: edge
        ) {
            BindingEditor(
                name: callout.name, side: callout.side, isStickMove: callout.isStickMove, bridge: bridge, monitor: monitor
            ) { editing.wrappedValue = nil }
            // It doesn't get this from the window.
            .preferredColorScheme(.dark)
        }
    }
}

/// A label and the line from it to its button.
private struct Callout: Identifiable {
    let side: Side
    /// As in the key map. A stick's movement goes by the name of its press.
    let name: String
    let title: String
    var isStickMove = false
    var isOnRail = false
    let y: CGFloat
    /// In the units of the design. The last point is on the button.
    let line: [CGPoint]

    var id: String { isStickMove ? name + "Move" : name }

    private init(_ side: Side, _ name: String, _ title: String? = nil, isStickMove: Bool = false, y: CGFloat, _ line: [(CGFloat, CGFloat)]) {
        self.side = side
        self.name = name
        self.title = title ?? buttonLabel(name)
        self.isStickMove = isStickMove
        self.y = y
        self.line = [CGPoint(x: side == .left ? 311 : 1225, y: y)] + line.map { CGPoint(x: $0.0, y: $0.1) }
    }

    private init(rail name: String, _ side: Side, y: CGFloat) {
        self.side = side
        self.name = name
        title = buttonLabel(name)
        isOnRail = true
        self.y = y
        line = (side == .left ? [680, 654.7] : [856, 881.3]).map { CGPoint(x: $0, y: y) }
    }

    static let all: [Callout] = [
        Callout(.left, "zl", y: 183, [(410, 183), (466, 168)]),
        Callout(.left, "l", y: 242, [(429, 242), (470, 234)]),
        Callout(.left, "minus", y: 301, [(400, 301), (474, 272), (553, 272)]),
        Callout(.left, "leftStick", "Stick", isStickMove: true, y: 365, [(420, 365), (462, 370)]),
        Callout(.left, "leftStick", y: 424, [(419, 424), (481, 416)]),
        Callout(.left, "up", y: 505, [(392, 505), (454, 483), (496, 483)]),
        Callout(.left, "right", y: 564, [(376, 564), (427, 508), (556, 508), (571, 516)]),
        Callout(.left, "left", y: 623, [(367, 623), (435, 534), (445, 534)]),
        Callout(.left, "down", y: 682, [(383, 682), (476, 585), (496, 585)]),
        Callout(.left, "capture", y: 741, [(403, 741), (488, 658), (544, 658)]),
        Callout(rail: "leftSL", .left, y: 362),
        Callout(rail: "leftSR", .left, y: 699.5),
        Callout(.right, "zr", y: 183, [(1126, 183), (1070, 168)]),
        Callout(.right, "r", y: 242, [(1107, 242), (1066, 234)]),
        Callout(.right, "plus", y: 301, [(1136, 301), (1062, 272), (983, 272)]),
        Callout(.right, "x", y: 355, [(1190, 355), (1150, 318), (1040, 318)]),
        Callout(.right, "y", y: 411, [(1182, 411), (1127, 343), (989, 343), (980, 354)]),
        Callout(.right, "a", y: 467, [(1163, 467), (1115, 370), (1092, 370)]),
        Callout(.right, "b", y: 523, [(1147, 523), (1088, 420), (1040, 420)]),
        Callout(.right, "rightStick", "Stick", isStickMove: true, y: 579, [(1154, 579), (1106, 534), (1077, 534)]),
        Callout(.right, "rightStick", y: 635, [(1131, 635), (1059, 578)]),
        Callout(.right, "home", y: 691, [(1130, 691), (1067, 658), (996, 658)]),
        Callout(.right, "c", y: 747, [(1130, 747), (1072, 727), (993, 727)]),
        Callout(rail: "rightSR", .right, y: 362),
        Callout(rail: "rightSL", .right, y: 699.5),
    ]
}

extension Bridge {
    /// What a button or stick does in the current output, as written on a key.
    func actionLabel(for name: String, isStickMove: Bool = false, isOnSurface: Bool = false) -> String {
        let side: Side = KeyMap.buttons(on: .left).contains(name) ? .left : .right
        if outputKind == .keyboard {
            let isMouse = isMouseModeOn && isOnSurface
            if isStickMove { return isMouse ? "Scroll" : stickLabel(side == .left ? keyMap.leftStick : keyMap.rightStick) }
            if isMouse, let click = InputMapper.surfaceClick(for: name) { return click.label }
            return JoyBridge.actionLabel(keyMap.buttons[name])
        }
        let isSplit = outputKind == .twoGamepads
        if isStickMove { return isSplit || side == .left ? "Left stick" : "Right stick" }
        return XboxReport.label(for: name, isSideways: isSplit) ?? noAction
    }
}
