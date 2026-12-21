import Foundation

/// Public web pages the game links to (privacy policy, support), read from data/app_links.json so the addresses live
/// in data, not code. A missing file or key hides the row.
enum AppLinks {
    private static let table: [String: String] = {
        guard let u = Bundle.main.url(forResource: "app_links", withExtension: "json"),
              let d = try? Data(contentsOf: u),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return j.compactMapValues { $0 as? String }
    }()
    static func url(_ key: String) -> URL? { table[key].flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil } }
}
