import CoreBluetooth
import JoyConKit
import SwiftUI

struct GeneralView: View {
    @ObservedObject var bridge: Bridge
    @State private var isAskingToForget = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 15) {
                controllers
                Rule()
                permissions
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(width: 550, alignment: .topLeading)
            .frame(maxHeight: .infinity)
            .background(Theme.panel)
            Theme.line.frame(width: 1)
            VStack(alignment: .leading, spacing: 15) {
                Heading(title: "App")
                LoginToggle()
                AppearancePicker()
                if GamepadOutput.isEntitled {
                    Rule()
                    homeButton
                }
                Rule()
                ProfileSettings(bridge: bridge)
                Rule()
                maintenance
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.bar.opacity(0.7))
        }
        .font(.system(size: 14))
    }

    @ViewBuilder private var controllers: some View {
        Heading(title: "Controllers")
        ForEach(Side.allCases, id: \.self) { side in
            HStack(spacing: 16) {
                JoyConDrawing(
                    side: side, colors: bridge.colors[side], accent: Theme.accent(side, bridge.colors), lights: 0,
                    pressed: [], motion: MotionMonitor(), scale: 0.115
                )
                VStack(alignment: .leading, spacing: 4) {
                    Text(side.name).fontWeight(.semibold)
                    Text(state(of: side)).font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if case .connected(_, let battery, _) = bridge.links[side] { BatteryLabel(battery: battery) }
            }
        }
        LowBatteryToggle(lowBattery: bridge.lowBattery, isGuessing: isGuessingBattery)
        IdleLimitPicker()
        HStack(spacing: 10) {
            Button(action: bridge.turnOff) { Text("Turn Off Now").capLabel() }
            Button(action: bridge.rememberThisMac) { Text("Reconnect Without SYNC…").capLabel() }
        }
        .buttonStyle(KeyCap())
        .disabled(!bridge.isConnected)
        .opacity(bridge.isConnected ? 1 : 0.5)
        note("""
            Pairs the connected Joy-Cons with this Mac, so a button press reconnects them. It replaces their \
            pairing with your Switch 2 until you attach them to the console again.
            """)
        Button("Forget Joy-Cons…") { isAskingToForget = true }
            .buttonStyle(.link)
            .foregroundStyle(bridge.hasApprovedJoyCons ? Theme.danger : Theme.muted)
            .disabled(!bridge.hasApprovedJoyCons)
            .confirmationDialog("Forget the Joy-Cons you allowed?", isPresented: $isAskingToForget) {
                Button("Forget", role: .destructive, action: bridge.forgetJoyCons)
            } message: {
                Text("JoyBridge disconnects them and asks again before one can control your Mac. Profiles stay.")
            }
    }

    /// Whether a connected Joy-Con gave neither its battery level nor its scale.
    private var isGuessingBattery: Bool {
        bridge.links.values.contains { if case .connected(_, let battery, _) = $0 { battery?.source == .guess } else { false } }
    }

    private func state(of side: Side) -> String {
        switch bridge.links[side] {
        case .connected(let id, _, let rate):
            bridge.isApproved(id) ? "Connected, \(rate) updates/s" : "Waiting for you to allow it"
        case .connecting: "Connecting…"
        default: "Hold SYNC until its lights run"
        }
    }

    @ViewBuilder private var permissions: some View {
        Heading(title: "Mac permissions")
        permission("Bluetooth", isAllowed: CBCentralManager.authorization == .allowedAlways, page: .bluetooth)
        permission("Accessibility", isAllowed: bridge.isAllowed, page: .accessibility)
    }

    private func permission(_ name: String, isAllowed: Bool, page: SettingsPage) -> some View {
        HStack {
            Text(name)
            Spacer()
            if isAllowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.bar, Theme.mint)
                    .labelStyle(AllowedLabel())
            } else {
                Button(action: page.open) { Text("Open Settings…").capLabel() }.buttonStyle(KeyCap())
            }
        }
        .frame(height: 28)
    }

    @ViewBuilder private var homeButton: some View {
        Heading(title: "Home button with a gamepad")
        if #available(macOS 27, *) {
            note("""
                Home opens Games on the Mac unless macOS gives it to the app you play in. Connect the Joy-Cons, \
                open these settings, click the controller, and add your game or browser to Home Button Overrides.
                """)
        } else {
            note("""
                Home opens Games on the Mac. To leave it to your game or browser, connect the Joy-Cons, open \
                these settings, choose Controller Shortcuts, and turn off Enable controller shortcuts.
                """)
        }
        Button(action: SettingsPage.gameControllers.open) { Text("Open Game Controller Settings…").capLabel() }
            .buttonStyle(KeyCap())
    }

    @ViewBuilder private var maintenance: some View {
        HStack(alignment: .firstTextBaseline) {
            Heading(title: "Maintenance")
            Text(bridge.version).font(.system(size: 13)).foregroundStyle(Theme.muted)
        }
        HStack(spacing: 10) {
            if let updater = bridge.updater {
                Button(action: updater.check) { Text("Check for Updates…").capLabel() }.buttonStyle(KeyCap())
            }
            Button(action: bridge.showLog) { Text("Show Log").capLabel() }.buttonStyle(KeyCap())
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }
}

private struct AllowedLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
            configuration.title.foregroundStyle(Theme.muted)
        }
    }
}

private struct LowBatteryToggle: View {
    @ObservedObject var lowBattery: LowBattery
    let isGuessing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Low battery notifications")
                Spacer()
                Toggle("Low battery notifications", isOn: Binding(get: { lowBattery.isOn }, set: lowBattery.turn))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
            }
            if lowBattery.isOn { note.font(.system(size: 13)) }
        }
        .onAppear(perform: lowBattery.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            lowBattery.refresh()
        }
    }

    @ViewBuilder private var note: some View {
        switch lowBattery.permission {
        case .refused:
            HStack {
                Text("macOS doesn't allow them.").foregroundStyle(Theme.warning)
                Button("Open Notification Settings…", action: SettingsPage.notifications.open).buttonStyle(.link)
            }
        case .asking:
            text("macOS asks for permission in the top right corner. Point at the question, then choose Options > Allow.")
        case .unknown, .allowed:
            if isGuessing {
                text("JoyBridge can only guess how full a connected Joy-Con is, and doesn't warn from a guess.")
            }
        }
    }

    private func text(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }
}

private struct LoginToggle: View {
    @State private var isOn = LoginItem.isOn
    @State private var problem: String?

    var body: some View {
        HStack {
            Text("Start at login")
            Spacer()
            Toggle("Start at login", isOn: Binding(get: { isOn }, set: { wanted in
                problem = LoginItem.set(wanted)
                isOn = LoginItem.isOn
            }))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // It may have changed in System Settings meanwhile.
            isOn = LoginItem.isOn
            if isOn { problem = nil }
        }
        if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warning) }
    }
}
