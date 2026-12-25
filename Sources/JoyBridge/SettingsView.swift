import JoyConKit
import SwiftUI

/// Edits the key map. Every change is saved and used at once.
struct SettingsView: View {
    @ObservedObject var bridge: Bridge
    @State private var isAskingToRestore = false

    private var map: Binding<KeyMap> { Binding(get: { bridge.keyMap }, set: bridge.use) }

    var body: some View {
        Form {
            if let problem = bridge.problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle") }
            }
            Section { LoginToggle() }
            if GamepadOutput.isEntitled { homeButton }
            gyro
            pointer
            stick("Left stick", map.leftStick)
            stick("Right stick", map.rightStick)
            buttons("Left Joy-Con", KeyMap.buttons(on: .left))
            buttons("Right Joy-Con", KeyMap.buttons(on: .right))
            Section {
                Button("Restore Defaults…") { isAskingToRestore = true }
                    .confirmationDialog("Restore all settings to their defaults?", isPresented: $isAskingToRestore) {
                        Button("Restore Defaults", role: .destructive) { bridge.use(.standard) }
                    }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .frame(minHeight: 420)
    }

    private var homeButton: some View {
        Section {
            Button("Open Game Controller Settings…", action: SettingsPage.gameControllers.open)
        } header: {
            Text("Home button in Gamepad mode")
        } footer: {
            if #available(macOS 27, *) {
                Text("""
                    Home opens Games on the Mac unless macOS gives it to the app you play in. Connect the \
                    Joy-Cons, open these settings, click the controller, and add your game or browser to \
                    Home Button Overrides.
                    """)
            } else {
                Text("""
                    Home opens Games on the Mac. To leave it to your game or browser, connect the Joy-Cons, \
                    open these settings, choose Controller Shortcuts, and turn off Enable controller shortcuts.
                    """)
            }
        }
    }

    private var gyro: some View {
        Section {
            Picker("Hold to aim", selection: map.gyroButton) {
                Text("Nothing, always aim").tag("")
                ForEach(KeyMap.buttons(on: .left) + KeyMap.buttons(on: .right), id: \.self) { name in
                    Text(buttonLabel(name)).tag(name)
                }
            }
            NumberRow("Pointer speed", map.gyroSpeed, in: KeyMap.gyroSpeeds, step: 1)
            NumberRow("Game view speed", map.gyroStickSpeed, in: KeyMap.gyroStickSpeeds, step: 0.05)
            NumberRow("Tilt the game notices", map.gyroStickStart, in: KeyMap.gyroStickStarts, step: 0.01)
            NumberRow("Game's top turning speed", map.gyroStickFullTurn, in: KeyMap.gyroStickFullTurns, step: 1)
            Button("Match Gyro to Game…", action: bridge.matchGyro)
                .disabled(!bridge.canMatchGyro)
        } header: {
            Text("Gyro aiming")
        } footer: {
            Text("""
                Matching measures the last two for your game. At a game view speed of 1, the view then turns \
                as far as the Joy-Con does.
                """)
        }
    }

    private var pointer: some View {
        Section("Pointer") {
            NumberRow("Stick speed", map.mouseSpeed, in: KeyMap.mouseSpeeds, step: 50)
            NumberRow("Mouse mode speed", map.sensorSpeed, in: KeyMap.sensorSpeeds, step: 0.05)
            NumberRow("Scrolling speed", map.scrollSpeed, in: KeyMap.scrollSpeeds, step: 50)
        }
    }

    private func stick(_ title: String, _ stick: Binding<KeyMap.Stick>) -> some View {
        let movesPointer = Binding(get: { stick.wrappedValue.mouse == true }, set: { stick.wrappedValue.mouse = $0 })
        return Section(title) {
            Picker("Works as", selection: movesPointer) {
                Text("Pointer").tag(true)
                Text("Keys").tag(false)
            }
            if !movesPointer.wrappedValue {
                KeyPicker("Up", stick.up)
                KeyPicker("Down", stick.down)
                KeyPicker("Left", stick.left)
                KeyPicker("Right", stick.right)
            }
        }
    }

    private func buttons(_ title: String, _ names: [String]) -> some View {
        Section(title) {
            ForEach(names, id: \.self) { KeyPicker(buttonLabel($0), map.buttons[$0]) }
        }
    }
}

private struct LoginToggle: View {
    @State private var isOn = LoginItem.isOn
    @State private var problem: String?

    var body: some View {
        Toggle("Start at login", isOn: Binding(get: { isOn }, set: { wanted in
            problem = LoginItem.set(wanted)
            isOn = LoginItem.isOn
        }))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // It may have changed in System Settings meanwhile.
            isOn = LoginItem.isOn
            if isOn { problem = nil }
        }
        if let problem { Label(problem, systemImage: "exclamationmark.triangle") }
    }
}

private struct KeyPicker: View {
    private let title: String
    @Binding private var key: String?

    init(_ title: String, _ key: Binding<String?>) {
        self.title = title
        _key = key
    }

    var body: some View {
        Picker(title, selection: $key) {
            Text("Nothing").tag(String?.none)
            ForEach(KeyMap.keyGroups, id: \.self) { names in
                Divider()
                ForEach(names, id: \.self) { Text(keyLabel($0)).tag(String?.some($0)) }
            }
        }
    }
}

private struct NumberRow: View {
    private let title: String
    @Binding private var value: Float
    private let range: ClosedRange<Float>
    private let step: Float

    init(_ title: String, _ value: Binding<Float>, in range: ClosedRange<Float>, step: Float) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        LabeledContent(title) {
            HStack {
                // The slider's own steps would draw a mark for each.
                Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range)
                    .labelsHidden()
                    .accessibilityLabel(title)
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...2)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 60)
            }
            .frame(width: 230)
        }
    }
}

private func buttonLabel(_ name: String) -> String {
    let labels = [
        "leftStick": "Left stick press", "rightStick": "Right stick press",
        "up": "Up", "down": "Down", "left": "Left", "right": "Right",
        "plus": "Plus", "minus": "Minus", "home": "Home", "capture": "Capture", "c": "C (chat)",
        "leftSL": "Left SL", "leftSR": "Left SR", "rightSL": "Right SL", "rightSR": "Right SR",
    ]
    return labels[name] ?? name.uppercased()
}

private func keyLabel(_ name: String) -> String {
    let labels = [
        "leftmouse": "Left click", "rightmouse": "Right click", "middlemouse": "Middle click",
        "up": "Up arrow", "down": "Down arrow", "left": "Left arrow", "right": "Right arrow",
        "rightcommand": "Right command", "rightshift": "Right shift",
        "rightoption": "Right option", "rightcontrol": "Right control",
    ]
    return labels[name] ?? name.prefix(1).uppercased() + name.dropFirst()
}
