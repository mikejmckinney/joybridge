import Foundation
import JoyConKit

/// Keeps the profiles in `profiles.json`.
struct ProfileFile {
    static let standard = ProfileFile(folder: URL.applicationSupportDirectory.appending(path: "JoyBridge"))

    let folder: URL
    private var url: URL { folder.appending(path: "profiles.json") }
    /// Holds the settings of JoyBridge 0.1.6 and older. Only ever read.
    private var oldKeyMap: URL { folder.appending(path: "keymap.json") }

    /// - Parameter fallback: the first profile when there is no file yet. It
    ///   gets the key map of an older JoyBridge if there is one.
    /// - Returns: the profiles, and what to tell the user when their own can't
    ///   be read.
    func load(fallback: Profile) -> (list: ProfileList, problem: String?) {
        if FileManager.default.fileExists(atPath: url.path) {
            return read(url, or: ProfileList(fallback)) { try ProfileList.load(from: $0) }
        }
        guard FileManager.default.fileExists(atPath: oldKeyMap.path) else { return (ProfileList(fallback), nil) }
        return read(oldKeyMap, or: ProfileList(fallback)) {
            var first = fallback
            first.keyMap = try KeyMap.load(from: $0)
            return ProfileList(first)
        }
    }

    func save(_ list: ProfileList) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try list.json().write(to: url, options: .atomic)
    }

    private func read(
        _ file: URL, or fallback: ProfileList, _ parse: (Data) throws -> ProfileList
    ) -> (list: ProfileList, problem: String?) {
        do {
            return (try parse(Data(contentsOf: file)), nil)
        } catch {
            Log.write("\(file.lastPathComponent): \(error.localizedDescription)")
            // The next change writes over the file.
            let backup = file.appendingPathExtension("bak")
            try? FileManager.default.removeItem(at: backup)
            let isKept = (try? FileManager.default.copyItem(at: file, to: backup)) != nil
            return (fallback, "\(file.lastPathComponent): \(error.localizedDescription) Using the defaults."
                + (isKept ? " Your file is kept as \(backup.lastPathComponent)." : ""))
        }
    }
}
