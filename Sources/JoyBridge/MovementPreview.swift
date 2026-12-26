import JoyConKit
import SwiftUI

/// Moves a mark in the window the way the pointer would move, and nothing on
/// the Mac. It works while JoyBridge is paused.
final class MovementPreview: ObservableObject {
    private static let interval = 1.0 / 60
    private static let trailLength = 26
    /// How long the mark stays where it stopped, when it goes back at all.
    private static let restTime: TimeInterval = 0.6

    /// The newest position is last. Zero is the middle, and y points down.
    @Published private(set) var trail = [CGPoint.zero]

    private let returnsToMiddle: Bool
    private var limit = CGSize.zero
    private var mapper: InputMapper?
    private var map = KeyMap.standard
    private var timer: Timer?
    private var movedAt: TimeInterval = 0
    private var activeAt: TimeInterval = 0

    init(returnsToMiddle: Bool) {
        self.returnsToMiddle = returnsToMiddle
    }

    /// - Parameter limit: how far from the middle the mark may go.
    func use(_ map: KeyMap, mouseMode: Bool, gyroAiming: Bool, limit: CGSize) {
        self.limit = limit
        self.map = map
        if (try? mapper?.use(map, mouseMode: mouseMode, gyroAiming: gyroAiming)) == nil {
            mapper = try? InputMapper(map, mouseMode: mouseMode, gyroAiming: gyroAiming)
        }
    }

    func update(_ state: GamepadState) {
        _ = mapper?.update(map.withoutDeadZones(state))
        guard mapper?.isPointerActive == true, timer == nil else { return }
        movedAt = ProcessInfo.processInfo.systemUptime
        activeAt = movedAt
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in self?.advance() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        mapper = nil
        trail = [.zero]
    }

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        let step = mapper?.advance(by: min(now - movedAt, 0.1)).move ?? .zero
        movedAt = now
        if mapper?.isPointerActive == true { activeAt = now }
        if now - activeAt > Self.restTime {
            timer?.invalidate()
            timer = nil
            trail = [returnsToMiddle ? .zero : trail.last ?? .zero]
            return
        }
        guard let last = trail.last else { return }
        // Real distances would leave the small preview at once.
        let next = CGPoint(
            x: min(max(last.x + CGFloat(step.x) * 0.35, -limit.width), limit.width),
            y: min(max(last.y + CGFloat(step.y) * 0.35, -limit.height), limit.height)
        )
        trail = trail.suffix(Self.trailLength - 1) + [next]
    }
}

/// The trail behind the mark, fading out.
struct TrailView<Mark: View>: View {
    @ObservedObject var preview: MovementPreview
    @ViewBuilder let mark: Mark

    var body: some View {
        ZStack {
            Canvas { context, size in
                for (index, point) in preview.trail.dropLast().enumerated() {
                    let age = CGFloat(index + 1) / CGFloat(preview.trail.count)
                    let radius = 1 + 2 * age
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: size.width / 2 + point.x - radius, y: size.height / 2 + point.y - radius,
                            width: 2 * radius, height: 2 * radius
                        )),
                        with: .color(Theme.mint.opacity(Double(age) * 0.8))
                    )
                }
            }
            mark.offset(x: preview.trail.last?.x ?? 0, y: preview.trail.last?.y ?? 0)
        }
        .accessibilityHidden(true)
    }
}

/// A preview on the left and its settings on the right.
struct PreviewLayout<Preview: View, Settings: View>: View {
    let title: String
    @ViewBuilder let preview: Preview
    @ViewBuilder let settings: Settings

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 19, weight: .semibold)).padding([.top, .leading], 28)
                preview.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: 610)
            .background(Color(hex: 0x203040).opacity(0.75))
            Theme.line.frame(width: 1)
            VStack(alignment: .leading, spacing: 18) { settings }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Theme.bar.opacity(0.7))
        }
    }
}

/// One switch of the key map.
struct SwitchRow: View {
    let title: String
    let path: WritableKeyPath<KeyMap, Bool>
    @ObservedObject var bridge: Bridge

    var body: some View {
        Toggle(isOn: Binding(get: { bridge.keyMap[keyPath: path] }, set: { isOn in
            var map = bridge.keyMap
            map[keyPath: path] = isOn
            bridge.use(map, change: title)
        })) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.system(size: 14))
    }
}

/// One number of the key map as a slider.
struct NumberRow: View {
    let title: String
    let unit: String
    let path: WritableKeyPath<KeyMap, Float>
    let range: ClosedRange<Float>
    let step: Float
    /// How much of the unit shown one in the key map is.
    var scale: Float = 1
    @ObservedObject var bridge: Bridge

    var body: some View {
        SliderRow(
            title: title, unit: unit,
            value: Binding(get: { bridge.keyMap[keyPath: path] * scale }, set: { value in
                var map = bridge.keyMap
                map[keyPath: path] = value / scale
                bridge.use(map, change: title, slider: path)
            }),
            range: range.lowerBound * scale...range.upperBound * scale, step: step,
            standard: KeyMap.standard[keyPath: path] * scale
        )
    }
}
