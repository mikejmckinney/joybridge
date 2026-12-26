import Foundation

public enum OutputKind: String, Codable, CaseIterable, Sendable {
    case keyboard, gamepad
    /// Each Joy-Con is a gamepad of its own.
    case twoGamepads
}

/// Everything that changes from one game to the next.
public struct Profile: Codable, Equatable, Sendable {
    public internal(set) var name: String
    public var output: OutputKind
    public var isMouseModeOn: Bool
    public var isGyroOn: Bool
    public var keyMap: KeyMap
    /// For both Joy-Cons as one gamepad.
    public var gamepad = GamepadMap.standard
    /// For one gamepad each.
    public var twoGamepads = GamepadMap.sideways
    /// Whether the right Joy-Con is player 1.
    public var isSwapped = false
    /// Who holds which Joy-Con with a gamepad each, player 1 first.
    public var players: [Side] { isSwapped ? [.right, .left] : [.left, .right] }
    /// The apps that bring this profile with them, by bundle ID, or by path for
    /// a program without one. No two profiles share an app.
    public internal(set) var apps: [String] = []

    /// Whether what shakes right now is still in the right hand and as strong
    /// as it should be after a change from `old`.
    public func keepsRumble(of old: Profile) -> Bool {
        players == old.players && keyMap.rumbleStrength == old.keyMap.rumbleStrength
    }

    private enum CodingKeys: String, CodingKey {
        case name, output, keyMap, gamepad, twoGamepads, apps
        case isSwapped = "playersSwapped"
        case isMouseModeOn = "mouseMode"
        case isGyroOn = "gyroAiming"
    }

    public init(name: String, output: OutputKind, isMouseModeOn: Bool, isGyroOn: Bool, keyMap: KeyMap) {
        self.name = name
        self.output = output
        self.isMouseModeOn = isMouseModeOn
        self.isGyroOn = isGyroOn
        self.keyMap = keyMap
    }
}

extension Profile {
    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        name = try fields.decode(String.self, forKey: .name)
        output = try fields.decode(OutputKind.self, forKey: .output)
        isMouseModeOn = try fields.decode(Bool.self, forKey: .isMouseModeOn)
        isGyroOn = try fields.decode(Bool.self, forKey: .isGyroOn)
        keyMap = try fields.decode(KeyMap.self, forKey: .keyMap)
        // Older versions didn't have these.
        gamepad = try fields.decodeIfPresent(GamepadMap.self, forKey: .gamepad) ?? .standard
        twoGamepads = try fields.decodeIfPresent(GamepadMap.self, forKey: .twoGamepads) ?? .sideways
        isSwapped = try fields.decodeIfPresent(Bool.self, forKey: .isSwapped) ?? false
        apps = try fields.decodeIfPresent([String].self, forKey: .apps) ?? []
    }

    /// Reads one exported profile. Unlike the user's own file, which reports a
    /// wrong name once it is used, this doesn't let one in.
    public static func load(from data: Data) throws -> Profile {
        var profile = try decodeSettings(Profile.self, from: data)
        profile.keyMap = profile.keyMap.withinLimits()
        try profile.keyMap.checkNames()
        return profile
    }

    public func json() throws -> Data {
        try encodeSettings(self)
    }
}

/// The user's profiles and the one in use, as stored in `profiles.json`. There
/// is always at least one, and no two share a name.
public struct ProfileList: Codable, Equatable, Sendable {
    private static let longestName = 40

    private var profiles: [Profile]
    private var current: String

    public init(_ first: Profile) {
        profiles = [first]
        current = first.name
    }

    public var names: [String] { profiles.map(\.name) }

    /// The profile in use. Setting it can't rename it.
    public var active: Profile {
        get { profiles[activeIndex] }
        set {
            let index = activeIndex
            profiles[index] = newValue
            profiles[index].name = current
        }
    }

    public mutating func choose(_ name: String) {
        if names.contains(name) { current = name }
    }

    /// Changes one profile as if it were in use, and leaves the one in use alone.
    /// A question about a profile can still be open when an app brings another.
    public mutating func edit(_ name: String, _ change: (inout ProfileList) -> Void) {
        guard names.contains(name) else { return }
        let used = active.name
        current = name
        change(&self)
        if used != name { choose(used) }
    }

    /// Copies the profile in use and switches to the copy.
    public mutating func addCopy(named name: String) {
        var copy = active
        copy.name = name
        add(copy)
    }

    /// Adds a profile and switches to it. An app that another one has stays there.
    public mutating func add(_ profile: Profile) {
        var profile = profile
        profile.name = freeName(profile.name)
        profile.apps = unusedApps(in: profile)
        profiles.append(profile)
        current = profile.name
    }

    /// The profile that an app brings with it, if any.
    public func name(for app: String) -> String? {
        profiles.first { $0.apps.contains(app) }?.name
    }

    /// Gives an app to the profile in use, and takes it from any other.
    public mutating func add(app: String) {
        remove(app: app)
        profiles[activeIndex].apps.append(app)
    }

    public mutating func remove(app: String) {
        for index in profiles.indices { profiles[index].apps.removeAll { $0 == app } }
    }

    private func unusedApps(in profile: Profile) -> [String] {
        var seen = Set(profiles.flatMap(\.apps))
        return profile.apps.filter { seen.insert($0).inserted }
    }

    public mutating func renameActive(to name: String) {
        let index = activeIndex
        // Its own name doesn't stand in the way of a change of case.
        profiles[index].name = ""
        let new = freeName(name, instead: current)
        profiles[index].name = new
        current = new
    }

    /// The last profile stays.
    public mutating func removeActive() {
        guard profiles.count > 1 else { return }
        let index = activeIndex
        profiles.remove(at: index)
        current = profiles[max(0, index - 1)].name
    }

    public static func load(from data: Data) throws -> ProfileList {
        let stored = try decodeSettings(ProfileList.self, from: data)
        guard let first = stored.profiles.first else {
            throw KeyMapError(errorDescription: "profiles: there are none")
        }
        // The file can be edited by hand, so names may be missing or repeated.
        var list = stored
        list.profiles = []
        for var profile in stored.profiles {
            profile.name = list.freeName(profile.name)
            profile.keyMap = profile.keyMap.withinLimits()
            profile.apps = list.unusedApps(in: profile)
            list.profiles.append(profile)
        }
        if !list.names.contains(list.current) { list.current = list.profiles.first?.name ?? first.name }
        return list
    }

    public func json() throws -> Data {
        try encodeSettings(self)
    }

    private var activeIndex: Int {
        profiles.firstIndex { $0.name == current } ?? 0
    }

    /// The wanted name, with a number after it if another profile has it.
    private func freeName(_ wanted: String, instead: String = "Profile") -> String {
        let trimmed = String(wanted.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestName))
        let base = trimmed.isEmpty ? instead : trimmed
        let taken = Set(names.map { $0.lowercased() })
        guard taken.contains(base.lowercased()) else { return base }
        func numbered(_ number: Int) -> String {
            let end = " \(number)"
            return base.prefix(Self.longestName - end.count) + end
        }
        var number = 2
        while taken.contains(numbered(number).lowercased()) { number += 1 }
        return numbered(number)
    }
}

/// Decodes a settings file. An error names the setting it is about.
func decodeSettings<Settings: Decodable>(_ type: Settings.Type, from data: Data) throws -> Settings {
    do {
        return try JSONDecoder().decode(type, from: data)
    } catch let DecodingError.dataCorrupted(context), let DecodingError.typeMismatch(_, context),
            let DecodingError.keyNotFound(_, context), let DecodingError.valueNotFound(_, context) {
        let path = context.codingPath.map { $0.intValue.map { "\($0 + 1)" } ?? $0.stringValue }.joined(separator: ".")
        throw KeyMapError(errorDescription: "\(path.isEmpty ? "" : "\(path): ")\(context.debugDescription)")
    }
}

func encodeSettings(_ settings: some Encodable) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(settings)
}
