import JoyConKit
import SwiftUI

/// Shows what the Joy-Cons send, to tell a problem with one of them from a
/// problem with a game.
struct SensorsView: View {
    static let testPage = URL(string: "https://hardwaretester.com/gamepad")!

    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor

    var body: some View {
        HStack(spacing: 0) {
            SensorPanel(side: .left, bridge: bridge, monitor: monitor, motion: monitor.motion)
            Theme.line.frame(width: 1).padding(.vertical, 24)
            SensorPanel(side: .right, bridge: bridge, monitor: monitor, motion: monitor.motion)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Text("This is what reaches JoyBridge. To see what games get, \(bridge.isPaused ? "resume and " : "")open the test page.")
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button { NSWorkspace.shared.open(Self.testPage) } label: { Text("Open Gamepad Test Page…").capLabel() }
                    .buttonStyle(KeyCap())
            }
            .font(.system(size: 13))
            .padding(.horizontal, 36)
            .padding(.bottom, 16)
        }
    }
}

private struct SensorPanel: View {
    let side: Side
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    @ObservedObject var motion: MotionMonitor

    var body: some View {
        let reading = motion.state.reading(side)
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text(side.name).font(.system(size: 19, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            StickDial(position: reading?.stick, deadZone: bridge.keyMap.deadZone(side), color: Theme.accentText(side, bridge.colors))
            NumberRow(
                title: "Dead zone", unit: "%", path: side == .left ? \.leftDeadZone : \.rightDeadZone,
                range: KeyMap.deadZones, step: 1, scale: 100, bridge: bridge
            )
            VStack(spacing: 0) {
                row("Stick", reading.map { String(format: "%.2f across, %.2f up", $0.stick.x, $0.stick.y) })
                Rule()
                row("Turning", reading.map { "\(Int($0.turning.rounded()))°/s" })
                Rule()
                row("Mouse sensor", reading.map { _ in monitor.surfaces.contains(side) ? "On a surface" : "In the air" })
            }
            TestRumble(side: side, bridge: bridge)
        }
        .padding(.horizontal, 60)
        .frame(maxWidth: .infinity)
    }

    private var detail: String {
        guard case .connected(_, let battery, let rate) = bridge.links[side] else {
            return "Not connected. Hold SYNC until its lights run."
        }
        return (battery.summary.map { "Battery \($0) · " } ?? "") + "\(rate) updates/s"
    }

    private func row(_ title: String, _ value: String?) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.muted)
            Spacer()
            Text(value ?? "–").fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(size: 14))
        .frame(height: 34)
        .accessibilityElement(children: .combine)
    }
}

private struct StickDial: View {
    let position: SIMD2<Float>?
    let deadZone: Float
    let color: Color
    private let radius: CGFloat = 96

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            func circle(_ point: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
            }
            context.fill(circle(center, radius), with: .color(Color(hex: 0x131E28)))
            var cross = Path()
            cross.addLines([CGPoint(x: center.x - radius, y: center.y), CGPoint(x: center.x + radius, y: center.y)])
            cross.move(to: CGPoint(x: center.x, y: center.y - radius))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
            context.stroke(cross, with: .color(Theme.line), lineWidth: 1)
            context.stroke(circle(center, radius / 2), with: .color(Theme.line), lineWidth: 1)
            if deadZone > 0 {
                let zone = circle(center, radius * CGFloat(deadZone))
                context.fill(zone, with: .color(Theme.mint.opacity(0.12)))
                context.stroke(zone, with: .color(Theme.mint.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            context.stroke(circle(center, radius), with: .color(Color(hex: 0x6D7D8D)), lineWidth: 1.5)
            guard let position else { return }
            let tip = CGPoint(
                x: center.x + CGFloat(position.x) * radius, y: center.y - CGFloat(position.y) * radius
            )
            var line = Path()
            line.addLines([center, tip])
            context.stroke(line, with: .color(color), lineWidth: 2)
            context.fill(circle(tip, 9), with: .color(color))
            context.stroke(circle(tip, 9), with: .color(.white), lineWidth: 1)
        }
        .frame(width: 2 * radius + 20, height: 2 * radius + 20)
        .accessibilityHidden(true)
    }
}
