import Foundation
import Security

/// Wrong words the person chose to report, waiting for the NepType app to open them.
///
/// The keyboard never goes online. Save report keeps the words shown on the panel in a keychain
/// group only NepType's keyboard and app can read. The next time the app opens, it shows them in
/// its report form, and only that form's Send button sends anything. iOS may refuse the save without Full Access, so `add` says if it worked.
struct ReportMailbox {
    /// Reports kept until the app is next opened, and for how long.
    static let limit = 20, days = 30.0
    private static let service = "app.neptype.word-reports"
    private let group: String

    init(group: String? = Bundle.main.object(forInfoDictionaryKey: "NepTypeKeychainGroup") as? String) { self.group = group ?? "" }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrAccessGroup: group]
    }

    func add(_ report: [String: String]) -> Bool {
        guard !group.isEmpty, let data = try? JSONEncoder().encode(report), waiting().count < Self.limit else { return false }
        var item = query
        item[kSecAttrAccount] = UUID().uuidString
        item[kSecValueData] = data
        // Stays on this phone: not in backups restored elsewhere, and not in iCloud.
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func waiting() -> [(id: String, report: [String: String])] {
        guard !group.isEmpty else { return [] }
        var search = query
        search[kSecMatchLimit] = kSecMatchLimitAll
        search[kSecReturnAttributes] = true
        search[kSecReturnData] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [] }
        return items.compactMap { item in
            guard let id = item[kSecAttrAccount] as? String else { return nil }
            let saved = item[kSecAttrCreationDate] as? Date ?? Date()
            guard let data = item[kSecValueData] as? Data, let report = try? JSONDecoder().decode([String: String].self, from: data),
                  Date().timeIntervalSince(saved) < Self.days * 86_400 else { remove(id); return nil }
            return (id, report)
        }
    }

    func remove(_ id: String) {
        var item = query
        item[kSecAttrAccount] = id
        SecItemDelete(item as CFDictionary)
    }
}
