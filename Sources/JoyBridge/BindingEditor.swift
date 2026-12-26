import JoyConKit
import SwiftUI

/// What an editor is open for.
enum EditTarget: Hashable {
    case button(String), stick(Side)

    var title: String {
        switch self {
        case .button(let name): fullButtonLabel(name)
        case .stick(let side): side == .left ? "Left stick" : "Right stick"
        }
    }
}

extension View {
    /// Opens the editor beside this view while `editing` is its target.
    func editor(
        for target: EditTarget, editing: Binding<EditTarget?>, bridge: Bridge, monitor: InputMonitor, edge: Edge
    ) -> some View {
        popover(
            isPresented: Binding(get: { editing.wrappedValue == target }, set: { if !$0 { editing.wrappedValue = nil } }),
            arrowEdge: edge
        ) {
            BindingEditor(target: target, bridge: bridge, monitor: monitor) { editing.wrappedValue = nil }
                // It doesn't get this from the window.
                .preferredColorScheme(.dark)
        }
    }
}

/// Chooses what one button or stick does in the output in use.
private struct BindingEditor: View {
    let target: EditTarget
    @ObservedObject var bridge: Bridge
    @ObservedObject var monitor: InputMonitor
    let close: () -> Void
    @State private var clash: Clash?

    private var isActive: Bool {
        switch target {
        case .button(let name): monitor.pressed.contains(name)
        case .stick(let side): monitor.tilted.contains(side)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(target.title).font(.system(size: 16, weight: .semibold))
                Spacer()
                if isActive {
                    Label(target.isStick ? "Moved" : "Pressed", systemImage: "circle.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 12, weight: .semibold))
                        .imageScale(.small)
                        .foregroundStyle(Theme.mint)
                }
            }
            if let clash {
                ClashView(clash: clash) { self.clash = nil }
            } else {
                editor
            }
        }
        .padding(16)
        .frame(width: 404)
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder private var editor: some View {
        switch target {
        case .stick(let side):
            StickEditor(
                stick: bridge.keyMap[stick: side], standard: KeyMap.standard[stick: side],
                set: { stick in
                    var map = bridge.keyMap
                    map[stick: side] = stick
                    bridge.use(map, change: target.title)
                },
                press: { press($0, with: .stick(side, $1), closes: false) }
            )
        case .button(let name) where bridge.outputKind == .keyboard:
            KeyEditor(current: bridge.keyMap.buttons[name], standard: KeyMap.standard.buttons[name], bridge: bridge) {
                press($0, with: .button(name), closes: $1)
            }
        case .button(let name):
            GamepadEditor(current: bridge.gamepadMap.buttons[name], standard: bridge.standardGamepadMap.buttons[name]) {
                press($0, with: name)
            }
        }
    }

    // MARK: Changes

    private func press(_ keys: String?, with slot: KeyMap.Slot, closes: Bool) {
        var map = bridge.keyMap
        let old = map[slot], others = keys.map { map.slots(pressing: $0, besides: slot) } ?? []
        guard keys != old else { return finish(closes) }
        map[slot] = keys
        let save = { (map: KeyMap) in
            bridge.use(map, change: slot.label)
            finish(closes)
        }
        guard let other = others.first else { return save(map) }
        var swapped = map
        swapped[other] = old
        clash = Clash(
            name: slot.label, action: actionLabel(keys), others: others.map(\.label), old: actionLabel(old),
            keep: { save(map) }, swap: { save(swapped) }
        )
    }

    private func press(_ button: XboxButton?, with name: String) {
        var map = bridge.gamepadMap
        let old = map.buttons[name]
        guard button != old else { return close() }
        let others = button.map { button in bridge.gamepadMates(of: name).filter { map.buttons[$0] == button } } ?? []
        map.buttons[name] = button
        let save = { (map: GamepadMap) in
            bridge.use(map, change: target.title)
            close()
        }
        guard let other = others.first else { return save(map) }
        var swapped = map
        swapped.buttons[other] = old
        clash = Clash(
            name: target.title, action: button?.label ?? noAction, others: others.map(fullButtonLabel),
            old: old?.label ?? noAction, keep: { save(map) }, swap: { save(swapped) }
        )
    }

    private func finish(_ closes: Bool) {
        clash = nil
        if closes { close() }
    }
}

private extension EditTarget {
    var isStick: Bool { if case .stick = self { true } else { false } }
}

// MARK: - Two controls with the same action

private struct Clash {
    let name, action: String
    let others: [String]
    /// What the changed control did before.
    let old: String
    let keep, swap: () -> Void
}

private struct ClashView: View {
    let clash: Clash
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("\(clash.action) is also on \(clash.others.formatted(.list(type: .and))).", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
                .fixedSize(horizontal: false, vertical: true)
            if clash.others.count == 1 {
                Text(clash.old == noAction
                    ? "After a swap, \(clash.others[0]) does nothing."
                    : "After a swap, \(clash.others[0]) does what \(clash.name) did: \(clash.old).")
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                // With more than one there is nothing clear to swap with.
                if clash.others.count == 1 {
                    Button(action: clash.swap) { Text("Swap").capLabel(width: 104) }.buttonStyle(KeyCap(isLit: true))
                }
                Button(action: clash.keep) { Text("Keep Both").capLabel(width: 104) }.buttonStyle(KeyCap())
                Button(action: cancel) { Text("Cancel").capLabel(width: 104) }.buttonStyle(KeyCap())
            }
        }
        .font(.system(size: 13))
    }
}

// MARK: - Keyboard and mouse

/// Everything a button can press, all in view, or the next key typed.
private struct KeyEditor: View {
    let standard: String?
    let choose: (_ keys: String?, _ closes: Bool) -> Void

    private let key: String?
    private let bridge: Bridge
    @State private var held: Set<String>
    @StateObject private var recorder = KeyRecorder()

    init(
        current: String?, standard: String?, bridge: Bridge, choose: @escaping (_ keys: String?, _ closes: Bool) -> Void
    ) {
        self.standard = standard
        self.bridge = bridge
        self.choose = choose
        isStandard = current == standard
        let parts = current.map(KeyMap.parts) ?? []
        key = parts.last
        _held = State(initialValue: Set(parts.dropLast()))
    }

    private let isStandard: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Button {
                    recorder.isRecording ? recorder.stop() : recorder.start { choose($0, true) }
                } label: {
                    Label(recorder.isRecording ? "Type a key…" : "Record Key", systemImage: "record.circle")
                        .capLabel(width: 138)
                }
                .buttonStyle(KeyCap(isLit: recorder.isRecording))
                Spacer()
                Text("Hold").font(.system(size: 12)).foregroundStyle(Theme.muted)
                ForEach(KeyMap.modifiers, id: \.self) { name in
                    Button { toggle(name) } label: { Text(modifierSymbol(name)).capLabel(width: 38) }
                        .buttonStyle(KeyCap(isLit: held.contains(name)))
                        .accessibilityLabel("Hold \(name)")
                        .accessibilityAddTraits(held.contains(name) ? .isSelected : [])
                }
            }
            if recorder.isRecording || recorder.problem != nil {
                Text(recorder.problem
                    ?? "Press a key or a combination. macOS keeps some for itself, such as ⌘Tab. Choose those below.")
                    .font(.system(size: 12))
                    .foregroundStyle(recorder.problem == nil ? Theme.muted : Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NoneAndReset(isNone: key == nil, reset: isStandard ? nil : actionLabel(standard)) {
                choose($0 ? standard : nil, true)
            }
            ChoiceGrid(groups: KeyMap.keyGroups, columns: [3, 5, 5, 4, 9, 11, 6], selection: key, label: { actionLabel($0) }) {
                choose(KeyMap.combination(held, with: $0), true)
            }
        }
        .onChange(of: recorder.isRecording) { bridge.setRecording(recorder.isRecording) }
        // ⌘Tab leaves the app, and then no key would arrive here.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            recorder.stop()
        }
        .onDisappear {
            recorder.stop()
            bridge.setRecording(false)
        }
    }

    private func toggle(_ name: String) {
        held.formSymmetricDifference([name])
        if let key { choose(KeyMap.combination(held, with: key), false) }
    }
}

private struct StickEditor: View {
    let stick, standard: KeyMap.Stick
    let set: (KeyMap.Stick) -> Void
    let press: (String?, KeyMap.Direction) -> Void

    var body: some View {
        Picker("Works as", selection: Binding(get: { stick.mouse == true }, set: { isPointer in
            var changed = stick
            changed.mouse = isPointer
            set(changed)
        })) {
            Text("Pointer").tag(true)
            Text("Keys").tag(false)
        }
        .pickerStyle(.segmented)
        if stick.mouse == true {
            Text("Set the speed under Pointer.").foregroundStyle(Theme.muted)
        } else {
            menu("Up", stick.up, .up)
            menu("Left", stick.left, .left)
            menu("Down", stick.down, .down)
            menu("Right", stick.right, .right)
        }
        if stickLabel(stick) != stickLabel(standard) {
            Button { set(standard) } label: { Text("Reset to \(stickLabel(standard))").capLabel() }.buttonStyle(KeyCap())
        }
    }

    private func menu(_ title: String, _ key: String?, _ direction: KeyMap.Direction) -> some View {
        HStack {
            Text(title).frame(width: 46, alignment: .leading)
            CapMenu(title: actionLabel(key), width: 170) {
                Picker(title, selection: Binding(get: { key }, set: { press($0, direction) })) {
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

// MARK: - Gamepad

private struct GamepadEditor: View {
    let current, standard: XboxButton?
    let choose: (XboxButton?) -> Void

    private static let groups: [[XboxButton]] = [
        [.a, .b, .x, .y], [.lb, .rb, .lt, .rt], [.up, .down, .left, .right], [.view, .menu, .xbox, .share], [.ls, .rs],
    ]

    var body: some View {
        NoneAndReset(isNone: current == nil, reset: current == standard ? nil : standard?.label ?? noAction) {
            choose($0 ? standard : nil)
        }
        ChoiceGrid(groups: Self.groups, columns: [4, 4, 4, 4, 4], selection: current, label: \.label, choose: choose)
    }
}

// MARK: - Parts

private struct NoneAndReset: View {
    let isNone: Bool
    /// What this control does by default, or nil when it already does.
    let reset: String?
    let choose: (_ standard: Bool) -> Void

    var body: some View {
        HStack(spacing: 5) {
            ChoiceButton(title: noAction, isChosen: isNone) { choose(false) }
            if let reset { ChoiceButton(title: "Reset to \(reset)", isChosen: false) { choose(true) } }
        }
    }
}

private struct ChoiceGrid<Choice: Hashable>: View {
    let groups: [[Choice]]
    /// How many fit in a row of each group.
    let columns: [Int]
    let selection: Choice?
    let label: (Choice) -> String
    let choose: (Choice) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(zip(groups, columns)), id: \.0) { choices, count in
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: count), spacing: 5) {
                    ForEach(choices, id: \.self) { choice in
                        ChoiceButton(title: label(choice), isChosen: choice == selection) { choose(choice) }
                    }
                }
            }
        }
    }
}

private struct ChoiceButton: View {
    let title: String
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Text(title)
                .font(.system(size: 12))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, minHeight: 25)
        }
        .buttonStyle(KeyCap(radius: 5))
        .overlay {
            if isChosen { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.mint, lineWidth: 2) }
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
