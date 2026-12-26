import JoyConKit
import SwiftUI

/// Chooses what one button or stick does as a keyboard and mouse. It stays open
/// while buttons are pressed, so a change can be tried out right away.
struct BindingEditor: View {
    let name: String
    let side: Side
    let isStickMove: Bool
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    let close: () -> Void

    private var isPressed: Bool {
        isStickMove ? monitor.tilted.contains(side) : monitor.pressed.contains(name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(isStickMove ? "\(side == .left ? "Left" : "Right") stick" : fullButtonLabel(name))
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                if isPressed {
                    Label(isStickMove ? "Moved" : "Pressed", systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 12, weight: .semibold))
                        .imageScale(.small)
                        .foregroundStyle(Theme.mint)
                }
            }
            if isStickMove {
                StickEditor(stick: Binding(
                    get: { side == .left ? bridge.keyMap.leftStick : bridge.keyMap.rightStick },
                    set: { stick in edit { if side == .left { $0.leftStick = stick } else { $0.rightStick = stick } } }
                ))
            } else {
                KeyBoard(selection: bridge.keyMap.buttons[name]) { key in
                    edit { $0.buttons[name] = key }
                    close()
                }
            }
        }
        .padding(16)
        .frame(width: 404)
        .foregroundStyle(Theme.text)
    }

    private func edit(_ change: (inout KeyMap) -> Void) {
        var map = bridge.keyMap
        change(&map)
        bridge.use(map)
    }
}

/// Everything a button can press, all in view.
private struct KeyBoard: View {
    let selection: String?
    let choose: (String?) -> Void

    /// How many keys fit in a row of each group.
    private static let columns = [3, 5, 4, 9, 11, 6]

    var body: some View {
        VStack(spacing: 10) {
            key(nil)
            ForEach(Array(zip(KeyMap.keyGroups, Self.columns)), id: \.0) { names, count in
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: count), spacing: 5) {
                    ForEach(names, id: \.self) { key($0) }
                }
            }
        }
    }

    private func key(_ name: String?) -> some View {
        Button { choose(name) } label: {
            Text(actionLabel(name))
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 25)
        }
        .buttonStyle(KeyCap(radius: 5))
        .overlay {
            if name == selection { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.mint, lineWidth: 2) }
        }
        .accessibilityAddTraits(name == selection ? .isSelected : [])
    }
}

private struct StickEditor: View {
    @Binding var stick: KeyMap.Stick

    var body: some View {
        Picker("Works as", selection: Binding(get: { stick.mouse == true }, set: { stick.mouse = $0 })) {
            Text("Pointer").tag(true)
            Text("Keys").tag(false)
        }
        .pickerStyle(.segmented)
        if stick.mouse == true {
            Text("Set the speed under Pointer.").foregroundStyle(Theme.muted)
        } else {
            KeyMenu(title: "Up", key: $stick.up)
            KeyMenu(title: "Left", key: $stick.left)
            KeyMenu(title: "Down", key: $stick.down)
            KeyMenu(title: "Right", key: $stick.right)
        }
    }
}

private struct KeyMenu: View {
    let title: String
    @Binding var key: String?

    var body: some View {
        HStack {
            Text(title).frame(width: 46, alignment: .leading)
            CapMenu(title: actionLabel(key), width: 170) {
                Picker(title, selection: $key) {
                    Text(noAction).tag(String?.none)
                    ForEach(KeyMap.keyGroups, id: \.self) { names in
                        Divider()
                        ForEach(names, id: \.self) { Text(actionLabel($0)).tag(String?.some($0)) }
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
    }
}
