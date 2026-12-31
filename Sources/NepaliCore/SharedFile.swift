import Foundation

/// A small text file that the app writes and the keyboard reads: whole or not at all, and never in
/// a backup.
struct SharedFile {
    let folder: URL?
    let name: String
    var url: URL? { folder?.appendingPathComponent(name) }

    /// Empty when nothing was saved yet, nil when it is there but cannot be read.
    func read() -> String? {
        guard let url else { return nil }
        do { return String(decoding: try Data(contentsOf: url), as: UTF8.self) } catch {
            let code = (error as NSError).code
            return (error as NSError).domain == NSCocoaErrorDomain && [CocoaError.fileReadNoSuchFile.rawValue, CocoaError.fileNoSuchFile.rawValue].contains(code) ? "" : nil
        }
    }
    /// Makes the folder when it is not there. Neither the folder nor the file goes in a backup.
    func write(_ text: String) -> Bool {
        guard var folder, var url else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            #if !os(Linux)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            #endif
            #if os(iOS)
            // The keyboard types with it any time after the first unlock.
            try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try Data(text.utf8).write(to: url, options: .atomic)
            #endif
            #if !os(Linux)
            // An atomic write makes a new file without the mark. The folder's mark covers it meanwhile.
            try? url.setResourceValues(values)
            #endif
            return true
        } catch { return false }
    }
}
