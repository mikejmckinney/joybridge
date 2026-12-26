import JoyConKit
import SwiftUI

/// A key as it looks in a label, without being a button itself.
struct KeyFace: View {
    let text: String
    let isLit: Bool
    var isSelected = false
    /// Of the text and the edge, when it isn't lit.
    var color: Color?

    var body: some View {
        Text(text)
            .font(.system(size: 13.5, weight: isLit ? .semibold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(isLit ? Theme.ink : color ?? Theme.text)
            .background(isLit ? Theme.lit : Theme.cap, in: .rect(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isLit ? Theme.mint : color ?? Color(hex: 0x5B6775), lineWidth: 1)
            }
            .overlay { if isSelected { SelectionRing(radius: 6) } }
    }
}

/// Marks the button that was pressed last.
struct SelectionRing: View {
    let radius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius + 3).strokeBorder(Theme.mint, lineWidth: 2).padding(-3.5)
    }
}

/// Opens the editor of the Joy-Con button that was pressed last, so nobody has
/// to look for it in the drawing.
struct ChangeButton: View {
    @Binding var selected: String?
    @Binding var editing: EditTarget?
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor

    /// Presses that also type or click would get in the way.
    private var canSelect: Bool { bridge.isPaused || bridge.outputKind != .keyboard }

    var body: some View {
        Group {
            if let selected {
                Button { editing = .button(selected) } label: { Text("Change \(fullButtonLabel(selected))…").capLabel() }
                    .buttonStyle(KeyCap())
            } else {
                Text(canSelect ? "Press a Joy-Con button to select it." : "Pause to select buttons by pressing them.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
                    .frame(height: 28)
            }
        }
        .onChange(of: monitor.pressed) { before, now in
            // An open editor shows presses of its own button.
            if canSelect, editing == nil, let name = now.subtracting(before).sorted().first { selected = name }
        }
        .onChange(of: canSelect) { if !canSelect { selected = nil } }
    }
}
