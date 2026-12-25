import JoyConKit
import SwiftUI

@main
struct JoyBridgeApp: App {
    @StateObject private var bridge = Bridge()

    var body: some Scene {
        MenuBarExtra {
            JoyBridgeMenu(bridge: bridge)
        } label: {
            Image(systemName: bridge.isConnected ? "gamecontroller.fill" : "gamecontroller")
                .accessibilityLabel("JoyBridge")
        }
        Window("JoyBridge Settings", id: Self.settings) {
            SettingsView(bridge: bridge)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 500, height: 700)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }

    static let settings = "settings"
}

struct JoyBridgeMenu: View {
    @ObservedObject var bridge: Bridge
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let problem = bridge.problem { Text(problem) }
        if !bridge.isAllowed { Button("Open Accessibility Settings…", action: SettingsPage.accessibility.open) }
        ForEach(Side.allCases, id: \.self) { side in
            Text(describe(side))
        }
        Divider()
        if GamepadOutput.isEntitled {
            Picker("Joy-Cons act as", selection: Binding(get: { bridge.outputKind }, set: bridge.choose)) {
                Text("Gamepad").tag(Bridge.OutputKind.gamepad)
                Text("Two gamepads, for two players").tag(Bridge.OutputKind.twoGamepads)
                Text("Keyboard and mouse").tag(Bridge.OutputKind.keyboard)
            }
            .pickerStyle(.inline)
        }
        if bridge.outputKind == .keyboard {
            Toggle("Mouse Mode", isOn: Binding(get: { bridge.isMouseModeOn }, set: bridge.setMouseMode))
        }
        if bridge.outputKind == .twoGamepads {
            Text("Hold each Joy-Con sideways, with SL and SR on top")
        } else {
            Toggle("Gyro Aiming", isOn: Binding(get: { bridge.isGyroOn }, set: bridge.setGyro))
        }
        if bridge.outputKind == .gamepad {
            Button("Match Gyro to Game…", action: bridge.matchGyro)
                .disabled(!bridge.canMatchGyro)
        }
        Toggle("Pause", isOn: Binding(get: { bridge.isPaused }, set: bridge.setPaused))
        Divider()
        Button("Settings…") {
            openWindow(id: JoyBridgeApp.settings)
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Button("Test Rumble", action: bridge.testRumble)
            .disabled(!bridge.isConnected)
        Button("Reconnect Without SYNC…", action: bridge.rememberThisMac)
            .disabled(!bridge.isConnected)
        Button("Forget Joy-Cons", action: bridge.forgetJoyCons)
            .disabled(!bridge.hasApprovedJoyCons)
        Button("Show Log", action: bridge.showLog)
        Divider()
        if let updater = bridge.updater {
            Button("Check for Updates…", action: updater.check)
        }
        Button("Quit JoyBridge") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func describe(_ side: Side) -> String {
        let name = side == .left ? "Left Joy-Con" : "Right Joy-Con"
        switch bridge.links[side] ?? .searching {
        case .searching:
            return "\(name): hold SYNC until the lights run"
        case .connecting:
            return "\(name): connecting"
        case .connected(let id, _, _) where !bridge.isApproved(id):
            return "\(name): waiting for you to allow it"
        case .connected(_, let battery, let rate):
            return "\(name): connected\(battery.map { ", battery \($0)" } ?? ""), \(rate) updates/s"
        }
    }
}
