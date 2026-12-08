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
        let p = try Self.decoder().decode(PlayerProfile.self, from: Data(contentsOf: url))
        // A save from a newer build may hold fields this build would drop on the next save: do not use it.
        guard p.version <= PlayerProfile.currentVersion else { throw SaveError.newerVersion(p.version) }
        return p
    }

    public enum SaveError: Error, Equatable { case newerVersion(Int) }

    /// The last good save, kept beside the profile and refreshed on every save.
    public var backupURL: URL { url.deletingLastPathComponent().appendingPathComponent("profile.backup.json") }
    /// Where an unreadable save is moved, so it is never silently lost.
    public var unreadableURL: URL { url.deletingLastPathComponent().appendingPathComponent("profile-unreadable.json") }

    /// What `loadOrCreate` found, for logs and tests.
    public enum LoadSource: Equatable { case saved, backup, new }

    /// The saved profile, or a new one if there is none. A save that cannot be read (cut short, corrupted, or written
    /// by a newer build) is moved aside to `profile-unreadable.json`, and the last good backup is used instead; only
    /// when that fails too does the player start over. Progress is never blocked and never silently thrown away.
    public func loadOrCreate(rules: ProgressionRules) -> PlayerProfile { loadWithSource(rules: rules).profile }

    public func loadWithSource(rules: ProgressionRules) -> (profile: PlayerProfile, source: LoadSource) {
        do {
            if let p = try load() { return (p, .saved) }
        } catch {
            try? FileManager.default.removeItem(at: unreadableURL)
            try? FileManager.default.moveItem(at: url, to: unreadableURL)
        }
        if FileManager.default.fileExists(atPath: backupURL.path),
           let data = try? Data(contentsOf: backupURL),
           let p = try? Self.decoder().decode(PlayerProfile.self, from: data), p.version <= PlayerProfile.currentVersion {
            try? data.write(to: url, options: .atomic)
            return (p, .backup)
        }
        return (PlayerProfile.new(rules: rules), .new)
    }

    /// Writes the profile atomically (a crash mid-write leaves the previous file whole). The file being replaced is
    /// first copied to `profile.backup.json` if it still reads, so one bad write can cost at most one ride.
    public func save(_ profile: PlayerProfile) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let current = try? Data(contentsOf: url), (try? Self.decoder().decode(PlayerProfile.self, from: current)) != nil {
            try? current.write(to: backupURL, options: .atomic)
        }
        try Self.encoder().encode(profile).write(to: url, options: .atomic)
    }
}
