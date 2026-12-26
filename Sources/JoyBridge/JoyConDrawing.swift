import JoyConKit
import SwiftUI

/// Where everything is on a Joy-Con seen from the front, in the drawing's own
/// units. The right one is the left one's shell turned over, with its own
/// buttons.
enum JoyConLayout {
    static let size = CGSize(width: 234, height: 650)
    /// Room above for the tab that stands for ZL or ZR, which is behind.
    static let tabHeight: CGFloat = 76
    static let center = CGPoint(x: 117, y: 325)

    static func stick(_ side: Side) -> CGPoint {
        side == .left ? CGPoint(x: 105, y: 169) : CGPoint(x: 129, y: 330)
    }

    /// The middle of each button, named as in the key map.
    static let buttons: [String: CGPoint] = [
        "minus": CGPoint(x: 157, y: 74), "leftStick": CGPoint(x: 105, y: 169),
        "up": CGPoint(x: 105, y: 280), "right": CGPoint(x: 155, y: 330),
        "left": CGPoint(x: 55, y: 330), "down": CGPoint(x: 105, y: 380), "capture": CGPoint(x: 146, y: 452),
        "l": CGPoint(x: 80, y: 28), "zl": CGPoint(x: 103, y: -31),
        "leftSL": CGPoint(x: 233, y: 162), "leftSR": CGPoint(x: 233, y: 493),
        "plus": CGPoint(x: 77, y: 74), "x": CGPoint(x: 129, y: 119), "y": CGPoint(x: 79, y: 169),
        "a": CGPoint(x: 179, y: 169), "b": CGPoint(x: 129, y: 219), "rightStick": CGPoint(x: 129, y: 330),
        "home": CGPoint(x: 88, y: 452), "c": CGPoint(x: 88, y: 519),
        "r": CGPoint(x: 154, y: 28), "zr": CGPoint(x: 131, y: -31),
        "rightSR": CGPoint(x: 1, y: 162), "rightSL": CGPoint(x: 1, y: 493),
    ]
}

/// One Joy-Con in its own colors, showing what is pressed and how far the stick
/// is tilted.
struct JoyConDrawing: View {
    let side: Side
    let colors: JoyConColors?
    let accent: Color
    /// As `PlayerLights` gives them.
    let lights: UInt8
    let pressed: Set<String>
    let motion: MotionMonitor
    /// Points for each unit of the drawing.
    let scale: CGFloat
    /// Whether ZL or ZR stands out above the shoulder.
    var showsTrigger = true

    private var top: CGFloat { showsTrigger ? JoyConLayout.tabHeight : 0 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: 0, y: top)
                JoyConArtist(
                    side: side, body: colors.map { Color($0.body) } ?? Color(hex: 0x30343C),
                    accent: accent, lights: lights, pressed: pressed
                ).draw(in: context, showsTrigger: showsTrigger)
            }
            StickCap(side: side, isPressed: pressed.contains(side.stick), motion: motion, scale: scale)
                .offset(
                    x: (JoyConLayout.stick(side).x - StickCap.radius) * scale,
                    y: (JoyConLayout.stick(side).y + top - StickCap.radius) * scale
                )
        }
        .frame(width: JoyConLayout.size.width * scale, height: (JoyConLayout.size.height + top) * scale)
        .accessibilityHidden(true)
    }
}

/// The part of the stick that moves.
private struct StickCap: View {
    static let radius: CGFloat = 48
    private static let travel: CGFloat = 11

    let side: Side
    let isPressed: Bool
    @ObservedObject var motion: MotionMonitor
    let scale: CGFloat

    var body: some View {
        let tilt = motion.state.reading(side)?.stick ?? .zero
        Circle()
            .fill(shade(0x34383F, 0x181B1F))
            .stroke(Color(hex: 0x0C0D11), lineWidth: 3 * scale)
            .overlay { Circle().fill(shade(0x45484F, 0x191B20)).padding(8 * scale) }
            .overlay { Circle().fill(shade(0x2A2E35, 0x1A1D22)).stroke(.white.opacity(0.12)).padding(11 * scale) }
            .overlay {
                if isPressed { Circle().fill(Theme.mint.opacity(0.3)).stroke(Theme.mint, lineWidth: 2) }
            }
            .frame(width: 2 * Self.radius * scale, height: 2 * Self.radius * scale)
            .offset(x: CGFloat(tilt.x) * Self.travel * scale, y: -CGFloat(tilt.y) * Self.travel * scale)
    }

    private func shade(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom)
    }
}

/// Draws everything on a Joy-Con that stays in place.
private struct JoyConArtist {
    let side: Side
    let body: Color
    let accent: Color
    let lights: UInt8
    let pressed: Set<String>

    private static let outline = Color(hex: 0x080B10)
    private static let symbol = Color(hex: 0xE4E7EA)
    private static let face = Gradient(colors: [Color(hex: 0x45484F), Color(hex: 0x25272C), Color(hex: 0x191B20)])

    func draw(in context: GraphicsContext, showsTrigger: Bool) {
        var shell = context
        if side == .right {
            shell.translateBy(x: JoyConLayout.size.width, y: 0)
            shell.scaleBy(x: -1, y: 1)
        }
        if showsTrigger { drawTrigger(in: context) }
        drawRail(in: shell)
        drawShell(in: shell)
        drawStickWell(in: context)
        for (name, center) in JoyConLayout.buttons { drawButton(name, at: center, in: context) }
    }

    private func isLit(_ left: String, _ right: String) -> Bool {
        pressed.contains(side == .left ? left : right)
    }

    /// ZL or ZR, drawn as a tab above the shoulder that hides it.
    private func drawTrigger(in context: GraphicsContext) {
        let isLit = isLit("zl", "zr")
        guard let center = JoyConLayout.buttons[side == .left ? "zl" : "zr"] else { return }
        var tab = context
        tab.translateBy(x: center.x, y: center.y)
        tab.rotate(by: .degrees(side == .left ? -19 : 19))
        let shape = Path(roundedRect: CGRect(x: -50, y: -31, width: 100, height: 98), cornerRadius: 23)
        let colors = isLit ? [Color(hex: 0xB6FFE0), Color(hex: 0x58DCB1)] : [Color(hex: 0x545F6D), Color(hex: 0x1C2632)]
        tab.fill(shape, with: .linearGradient(
            Gradient(colors: colors), startPoint: CGPoint(x: 0, y: -31), endPoint: CGPoint(x: 0, y: 67)
        ))
        tab.stroke(shape, with: .color(isLit ? Theme.mint : Color(hex: 0x788695)), lineWidth: 1.5)
        tab.draw(
            Text(side == .left ? "ZL" : "ZR").font(.system(size: 23, weight: .bold))
                .foregroundStyle(isLit ? Theme.ink : Theme.text),
            at: CGPoint(x: 0, y: -8)
        )
    }

    private func drawRail(in shell: GraphicsContext) {
        let rail = Path(roundedRect: CGRect(x: 188, y: 41, width: 46, height: 574), cornerRadius: 8)
        shell.fill(rail, with: .linearGradient(
            Gradient(colors: [
                accent.mix(with: .black, by: 0.38), accent, accent.mix(with: .white, by: 0.16),
                accent.mix(with: .black, by: 0.18),
            ]),
            startPoint: CGPoint(x: 188, y: 0), endPoint: CGPoint(x: 234, y: 0)
        ))
        shell.stroke(rail, with: .color(Color(hex: 0x0E151B)), lineWidth: 2)

        for (index, y) in [CGFloat(295), 314, 333, 352].enumerated() {
            let window = Path(roundedRect: CGRect(x: 212, y: y, width: 9, height: 10), cornerRadius: 2)
            if lights >> index & 1 == 1 {
                var glow = shell
                glow.addFilter(.shadow(color: Color(hex: 0xE3FF6D), radius: 7))
                glow.fill(window, with: .color(Color(hex: 0xF0FF9F)))
            } else {
                shell.fill(window, with: .color(Color(hex: 0x23303A)))
            }
        }
        // From the top, the left rail has SL and SR and the right one SR and SL.
        for (y, isLit) in [(CGFloat(114), isLit("leftSL", "rightSR")), (445, isLit("leftSR", "rightSL"))] {
            let button = Path(roundedRect: CGRect(x: 229, y: y, width: 8, height: 96), cornerRadius: 3)
            shell.fill(button, with: .color(isLit ? Theme.mint : accent.mix(with: .white, by: 0.12)))
            shell.stroke(button, with: .color(isLit ? Theme.mint : accent.mix(with: .black, by: 0.45)), lineWidth: 1.4)
        }
    }

    private func drawShell(in shell: GraphicsContext) {
        var shoulder = Path()
        shoulder.move(to: CGPoint(x: 3, y: 137))
        shoulder.addQuadCurve(to: CGPoint(x: 181, y: 0), control: CGPoint(x: 21, y: -6))
        shoulder.addLine(to: CGPoint(x: 181, y: 30))
        shoulder.addLine(to: CGPoint(x: 25, y: 151))
        shoulder.closeSubpath()
        let isLit = isLit("l", "r")
        shell.fill(shoulder, with: isLit ? .color(Theme.mint) : .linearGradient(
            Self.face, startPoint: .zero, endPoint: CGPoint(x: 0, y: 150)
        ))
        shell.stroke(shoulder, with: .color(isLit ? Theme.mint : Self.outline), lineWidth: 3)

        let front = Self.front(inset: 0)
        shell.fill(front, with: .radialGradient(
            Gradient(stops: [
                .init(color: body.mix(with: .white, by: 0.14), location: 0), .init(color: body, location: 0.54),
                .init(color: body.mix(with: .black, by: 0.5), location: 1),
            ]),
            center: CGPoint(x: 127, y: 85), startRadius: 0, endRadius: 620
        ))
        shell.stroke(front, with: .color(Self.outline), lineWidth: 3)
        shell.stroke(Self.front(inset: 4), with: .color(.white.opacity(0.2)), lineWidth: 2)
    }

    private static func front(inset: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 199, y: 9 + inset))
        path.addLine(to: CGPoint(x: 172, y: 9 + inset))
        path.addQuadCurve(to: CGPoint(x: inset, y: 191), control: CGPoint(x: inset, y: 9 + inset))
        path.addLine(to: CGPoint(x: inset, y: 469))
        path.addQuadCurve(to: CGPoint(x: 173, y: 646 - inset), control: CGPoint(x: inset, y: 646 - inset))
        path.addLine(to: CGPoint(x: 199, y: 646 - inset))
        if inset == 0 { path.closeSubpath() }
        return path
    }

    private func drawStickWell(in context: GraphicsContext) {
        let center = JoyConLayout.stick(side)
        context.fill(circle(CGPoint(x: center.x, y: center.y + 6), 60), with: .color(Color(hex: 0x111317)))
        context.fill(circle(center, 59), with: .color(Color(hex: 0x0C0F14)))
        context.stroke(circle(center, 59), with: .color(Color(hex: 0x4D525A)), lineWidth: 2)
        context.fill(circle(center, 54), with: .color(accent.mix(with: .white, by: 0.12)))
    }

    private func drawButton(_ name: String, at center: CGPoint, in context: GraphicsContext) {
        guard KeyMap.buttons(on: side).contains(name) else { return }
        let isLit = pressed.contains(name)
        switch name {
        case "up", "down", "left", "right":
            drawRound(center, 23, isLit, in: context)
            let turn: Double = ["up": 0, "right": 90, "down": 180, "left": 270][name] ?? 0
            var arrow = context
            arrow.translateBy(x: center.x, y: center.y)
            arrow.rotate(by: .degrees(turn))
            var shape = Path()
            shape.addLines([CGPoint(x: -8, y: 5), CGPoint(x: 0, y: -8), CGPoint(x: 8, y: 5)])
            shape.closeSubpath()
            arrow.fill(shape, with: .color(Self.symbol))
        case "a", "b", "x", "y":
            drawRound(center, 23, isLit, in: context)
            drawText(name.uppercased(), 23, at: center, in: context)
        case "home":
            drawRound(center, 20, isLit, in: context)
            context.draw(
                Text(Image(systemName: "house.fill")).font(.system(size: 17)).foregroundStyle(Self.symbol), at: center
            )
        case "capture", "c":
            let shape = Path(
                roundedRect: CGRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36), cornerRadius: 7
            )
            drawFace(shape, from: center.y - 18, to: center.y + 18, isLit, in: context)
            if name == "c" {
                drawText("C", 20, at: center, in: context)
            } else {
                context.stroke(circle(center, 10), with: .color(Self.symbol), lineWidth: 2)
            }
        case "plus", "minus":
            var cross = Path()
            cross.move(to: CGPoint(x: center.x - 15, y: center.y))
            cross.addLine(to: CGPoint(x: center.x + 15, y: center.y))
            if name == "plus" {
                cross.move(to: CGPoint(x: center.x, y: center.y - 15))
                cross.addLine(to: CGPoint(x: center.x, y: center.y + 15))
            }
            context.stroke(cross, with: .color(Self.outline), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            context.stroke(
                cross, with: .color(isLit ? Theme.mint : Color(hex: 0x6A6E74)),
                style: StrokeStyle(lineWidth: 7, lineCap: .round)
            )
        // The stick has a view of its own. The others are drawn with the shell.
        default: break
        }
    }

    private func drawRound(_ center: CGPoint, _ radius: CGFloat, _ isLit: Bool, in context: GraphicsContext) {
        context.fill(circle(CGPoint(x: center.x, y: center.y + 4), radius + 1), with: .color(.black.opacity(0.45)))
        drawFace(circle(center, radius), from: center.y - radius, to: center.y + radius, isLit, in: context)
    }

    private func drawFace(
        _ shape: Path, from top: CGFloat, to bottom: CGFloat, _ isLit: Bool, in context: GraphicsContext
    ) {
        context.fill(shape, with: .linearGradient(
            Self.face, startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)
        ))
        if isLit { context.fill(shape, with: .color(Theme.mint.opacity(0.35))) }
        context.stroke(shape, with: .color(isLit ? Theme.mint : Color(hex: 0x4F545C)), lineWidth: isLit ? 3.5 : 1.6)
    }

    private func drawText(_ text: String, _ size: CGFloat, at center: CGPoint, in context: GraphicsContext) {
        context.draw(Text(text).font(.system(size: size, weight: .bold)).foregroundStyle(Self.symbol), at: center)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }
}
