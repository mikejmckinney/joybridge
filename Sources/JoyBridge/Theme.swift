import JoyConKit
import SwiftUI

enum Theme {
    static let text = Color(hex: 0xF4F7FB)
    static let muted = Color(hex: 0xB8C7D5)
    static let line = Color(hex: 0x485867)
    static let bar = Color(hex: 0x131A22)
    static let ink = Color(hex: 0x111A22)
    /// Marks what is pressed, and nothing else that could be taken for it.
    static let mint = Color(hex: 0x82F4C9)
    static let warning = Color(hex: 0xFFB45E)
    static let cap = LinearGradient(colors: [Color(hex: 0x36424F), Color(hex: 0x25303F)], startPoint: .top, endPoint: .bottom)
    static let lit = LinearGradient(colors: [Color(hex: 0xB6FFE0), Color(hex: 0x58DCB1)], startPoint: .top, endPoint: .bottom)
    static let background = RadialGradient(
        colors: [Color(hex: 0x273645), Color(hex: 0x101720)], center: UnitPoint(x: 0.5, y: 0.41),
        startRadius: 0, endRadius: 720
    )

    /// The launch colors, until a Joy-Con says what its own are.
    static func accent(_ side: Side, _ colors: [Side: JoyConColors]) -> Color {
        colors[side].map { Color($0.accent) } ?? Color(hex: side == .left ? 0x35C9E8 : 0xFF7F5C)
    }

    /// Bright enough to read on the dark background, whatever the color is.
    static func accentText(_ side: Side, _ colors: [Side: JoyConColors]) -> Color {
        accent(side, colors).mix(with: .white, by: 0.25)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }

    init(_ color: JoyConColors.RGB) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }
}

/// A raised key. Turns mint while the button it stands for is held.
struct KeyCap: ButtonStyle {
    var isLit = false
    var radius: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isLit ? Theme.ink : Theme.text)
            .background(isLit ? Theme.lit : Theme.cap, in: .rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(isLit ? Theme.mint : Color(hex: 0x5B6775), lineWidth: 1)
            }
            .brightness(configuration.isPressed ? 0.08 : 0)
            .contentShape(.rect)
    }
}

extension View {
    /// The usual size of a button in the window.
    func capLabel(width: CGFloat? = nil) -> some View {
        font(.system(size: 13)).lineLimit(1).padding(.horizontal, 11).frame(width: width, height: 28)
    }
}

/// A menu that looks like the other buttons. The system's own is hard to read
/// on these backgrounds when another app is in front.
struct CapMenu<Items: View>: View {
    let title: String
    var width: CGFloat?
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: {
            HStack(spacing: 6) {
                Text(title).truncationMode(.tail)
                if width != nil { Spacer(minLength: 0) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .capLabel(width: width)
        }
        .menuStyle(.button)
        .buttonStyle(KeyCap())
        .fixedSize(horizontal: width != nil, vertical: false)
    }
}

/// A title with a slider and the number, which can be typed too.
struct SliderRow: View {
    let title: String
    let unit: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float
    let standard: Float

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Text(title)
                if abs(value - standard) > step / 100 {
                    Button { value = standard } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .semibold))
                            .frame(width: 20, height: 17)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
                    .help("Back to \(standard.formatted(.number.precision(.fractionLength(0...2)))) \(unit)")
                    .accessibilityLabel("Reset \(title)")
                }
                Spacer()
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...2)))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 70)
                Text(unit).foregroundStyle(Theme.muted)
            }
            // The slider's own steps would draw a mark for each.
            Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range) {
                Text(title)
            }
            .labelsHidden()
        }
        .font(.system(size: 14))
    }
}

/// A heading with an optional switch beside it.
struct Heading: View {
    let title: String
    var isOn: Binding<Bool>?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 19, weight: .semibold))
            Spacer()
            if let isOn {
                Toggle(title, isOn: isOn).toggleStyle(.switch).labelsHidden()
            }
        }
    }
}

struct Rule: View {
    var body: some View {
        Theme.line.frame(height: 1)
    }
}

struct BatteryLabel: View {
    let battery: Battery?

    var body: some View {
        if let battery {
            let percent = battery.percent
            HStack(spacing: 5) {
                Image(systemName: "battery.\(symbolStep(percent))percent")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(percent <= 20 ? Theme.warning : Theme.mint, Theme.muted)
                Text(battery.source == .gauge ? "\(percent)%" : "about \(percent)%").foregroundStyle(Theme.muted)
            }
            .help("Battery \(battery.summary)")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Battery about \(percent)%")
        }
    }

    private func symbolStep(_ percent: Int) -> Int {
        [0, 25, 50, 75, 100].min { abs($0 - percent) < abs($1 - percent) } ?? 50
    }
}
