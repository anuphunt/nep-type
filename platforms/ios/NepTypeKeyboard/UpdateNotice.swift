import Foundation

/// The newer App Store version the app is announcing, or nothing.
///
/// The app writes it; the keyboard only reads it, to show a dot on its gear and a row in its
/// settings. A value that cannot be read counts as no update.
final class UpdateNotice {
    private static let key = "neptype.updateNotice.version"
    static let installedVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private let defaults: UserDefaults?
    private let installed: String

    init(defaults: UserDefaults? = UpdateNotice.shared, installed: String = UpdateNotice.installedVersion) {
        self.defaults = defaults
        self.installed = installed
    }

    private static let shared: UserDefaults? = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String)
        .flatMap { UserDefaults(suiteName: $0) }

    /// Nil once this build is the announced version or a later one, even before the app is opened.
    var version: String? {
        defaults?.string(forKey: Self.key).flatMap { Self.isNewer($0, than: installed) ? $0 : nil }
    }

    func save(_ version: String?) {
        if let version { defaults?.set(version, forKey: Self.key) } else { defaults?.removeObject(forKey: Self.key) }
    }

    /// Number by number, so 0.1.10 is newer than 0.1.9. A name that is not numbers and dots is never newer.
    static func isNewer(_ version: String, than other: String) -> Bool {
        guard let new = numbers(version), let old = numbers(other) else { return false }
        for index in 0..<max(new.count, old.count) {
            let a = index < new.count ? new[index] : 0, b = index < old.count ? old[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { part in
            part.allSatisfy { $0.isASCII && $0.isNumber } ? Int(part) : nil
        }
        return parts.contains(nil) ? nil : parts.compactMap { $0 }
    }
}
