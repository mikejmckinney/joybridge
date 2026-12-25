import Foundation

/// A plain text log at ~/Library/Logs/JoyBridge.log, replaced on each launch.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/JoyBridge.log")

    private static let file: FileHandle? = {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return FileHandle(forWritingAtPath: url.path)
    }()

    static func write(_ message: String) {
        let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(message)\n"
        FileHandle.standardError.write(Data(line.utf8))
        file?.write(Data(line.utf8))
    }
}
