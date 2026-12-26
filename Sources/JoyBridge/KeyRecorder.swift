import AppKit
import JoyConKit

/// Takes the next key or combination typed on the keyboard, instead of letting
/// it do what it does.
final class KeyRecorder: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var problem: String?

    private var monitor: Any?
    private var recording = KeyRecording()

    func start(_ onKeys: @escaping (String) -> Void) {
        problem = nil
        recording = KeyRecording()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            let held = Self.held(event.modifierFlags)
            switch event.type {
            case .keyDown:
                if let keys = self.recording.press(event.keyCode, held: held) {
                    self.stop()
                    onKeys(keys)
                } else {
                    self.problem = "JoyBridge can't press that key."
                }
            case .flagsChanged:
                if let keys = self.recording.changeModifier(event.keyCode, held: held) {
                    self.stop()
                    onKeys(keys)
                }
            default: break
            }
            return nil
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        isRecording = false
    }

    private static func held(_ flags: NSEvent.ModifierFlags) -> Set<String> {
        let names: [(NSEvent.ModifierFlags, String)] = [
            (.control, "control"), (.option, "option"), (.shift, "shift"), (.command, "command"),
        ]
        return Set(names.filter { flags.contains($0.0) }.map(\.1))
    }
}
