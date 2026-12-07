// Saves the profile as JSON on the device. No account and no server: progress stays on this phone.
import Foundation

public struct ProfileStore {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// Application Support/SurfExe/profile.json.
    public static func standard() throws -> ProfileStore {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return ProfileStore(url: base.appendingPathComponent("SurfExe", isDirectory: true).appendingPathComponent("profile.json"))
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// The saved profile, or nil if none has been saved yet.
    public func load() throws -> PlayerProfile? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Self.decoder().decode(PlayerProfile.self, from: Data(contentsOf: url))
    }

    /// The saved profile, or a new one if there is none (or it cannot be read: a broken save starts over rather
    /// than blocking the game, and the broken file is kept beside it).
    public func loadOrCreate(rules: ProgressionRules) -> PlayerProfile {
        do {
            if let p = try load() { return p }
        } catch {
            let aside = url.deletingLastPathComponent().appendingPathComponent("profile-unreadable.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: url, to: aside)
        }
        return PlayerProfile.new(rules: rules)
    }

    public func save(_ profile: PlayerProfile) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder().encode(profile).write(to: url, options: .atomic)
    }
}
