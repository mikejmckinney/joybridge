import SwiftUI

/// How long unused Joy-Cons stay on. The same for all profiles.
enum IdleLimit {
    static let key = "minutesUntilOff"
    static let standard = 15
    /// In minutes. 0 is never.
    static let choices = [5, 10, 15, 30, 60, 0]

    static var chosen: TimeInterval? {
        let minutes = UserDefaults.standard.object(forKey: key) as? Int ?? standard
        return minutes > 0 ? TimeInterval(minutes * 60) : nil
    }

    static func label(_ minutes: Int) -> String {
        minutes > 0 ? "After \(minutes) minutes" : "Never"
    }
}

struct IdleLimitPicker: View {
    @AppStorage(IdleLimit.key) private var minutes = IdleLimit.standard

    var body: some View {
        HStack {
            Text("Turn off when not used")
            Spacer()
            CapMenu(title: IdleLimit.label(minutes), width: 150) {
                Picker("Turn off when not used", selection: $minutes) {
                    ForEach(IdleLimit.choices, id: \.self) { Text(IdleLimit.label($0)).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
        }
        .help("Buttons, sticks, aiming by gyro and moving a Joy-Con as a mouse count as use.")
    }
}
