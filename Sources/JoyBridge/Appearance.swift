import SwiftUI

/// Light, dark, or whatever the Mac uses.
enum Appearance: String, CaseIterable {
    case system, light, dark

    static let key = "appearance"

    static var chosen: Appearance {
        UserDefaults.standard.string(forKey: key).flatMap(Appearance.init) ?? .system
    }

    /// For the whole app, with its menus, editors and dialogs.
    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

struct AppearancePicker: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system

    var body: some View {
        HStack {
            Text("Appearance")
            Spacer()
            Picker("Appearance", selection: $appearance) {
                ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .onChange(of: appearance) { appearance.apply() }
    }
}
