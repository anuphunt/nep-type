import Foundation
import CNepTypeEngine

/// Resource identity only. Dictionary bytes and lookup live in the Rust library.
public final class EngineDictionaries: Sendable {
    public static let bundled = EngineDictionaries()
    private init() {}
    public init(directory: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw CocoaError(.fileNoSuchFile) }
    }
    public var identifier: String { _ = RustEngine.ready; return String(cString: neptype_dictionary_id()) }
}

enum RustEngine {
    /// Apple builds ship one copy of the dictionary pack and the transliteration model, in
    /// the app bundle, and the engine maps them from there. Folders are tried in order:
    /// NEPTYPE_DATA_DIR (development), this bundle's resources (the iPhone app, the Mac
    /// input method), the input method inside the Mac app, and, for the iPhone keyboard
    /// extension, the app that contains it. Builds that embed the data ignore the paths.
    static let ready: Void = {
        var folders: [URL] = []
        if let folder = ProcessInfo.processInfo.environment["NEPTYPE_DATA_DIR"] { folders.append(URL(fileURLWithPath: folder, isDirectory: true)) }
        if let resources = Bundle.main.resourceURL {
            folders.append(resources)
            folders.append(resources.appendingPathComponent("Input Methods/NepType Input.app/Contents/Resources", isDirectory: true))
        }
        if Bundle.main.bundleURL.pathExtension == "appex" {
            // NepTypeMobile.app/PlugIns/NepTypeKeyboard.appex reads NepTypeMobile.app's copy.
            folders.append(Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        }
        let folder = folders.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("neptype.pack").path) }
        let failure = folder.map { folder in
            folder.appendingPathComponent("neptype.pack").path.withCString { pack in
                folder.appendingPathComponent("translit.model").path.withCString { model in neptype_engine_load_data(pack, model) }
            }
        } ?? neptype_engine_load_data(nil, nil)
        if let failure {
            let message = String(cString: failure)
            neptype_string_destroy(failure)
            preconditionFailure("NepType could not load its dictionary: \(message)")
        }
    }()
    static func query(_ request: [String: Any], composer: UnsafeMutableRawPointer? = nil) -> Any {
        _ = ready
        let data = try! JSONSerialization.data(withJSONObject: request, options: [.sortedKeys, .fragmentsAllowed])
        let response = String(decoding: data, as: UTF8.self).withCString { pointer in
            if let composer { return neptype_composer_query(composer, pointer) }
            return neptype_engine_query(pointer)
        }
        guard let response else { preconditionFailure("The shared Rust engine rejected an adapter request") }
        defer { neptype_string_destroy(response) }
        return try! JSONSerialization.jsonObject(with: Data(bytes: response, count: strlen(response)), options: [.fragmentsAllowed])
    }

    /// Non-trapping query for optional features: adapter or FFI failure returns nil.
    static func queryIfAvailable(_ request: [String: Any], composer: UnsafeMutableRawPointer? = nil) -> Any? {
        _ = ready
        guard JSONSerialization.isValidJSONObject(request),
              let data = try? JSONSerialization.data(withJSONObject: request, options: [.sortedKeys, .fragmentsAllowed]) else { return nil }
        let response = String(decoding: data, as: UTF8.self).withCString { pointer in
            if let composer { return neptype_composer_query(composer, pointer) }
            return neptype_engine_query(pointer)
        }
        guard let response else { return nil }
        defer { neptype_string_destroy(response) }
        return try? JSONSerialization.jsonObject(with: Data(bytes: response, count: strlen(response)), options: [.fragmentsAllowed])
    }
    static func object(_ value: Any) -> [String: Any] { value as! [String: Any] }
    static func mode(_ language: TypingLanguage) -> Int { language == .english ? 1 : language == .allNepali ? 2 : 0 }
    static func language(_ mode: Int) -> TypingLanguage { mode == 1 ? .english : mode == 2 ? .allNepali : .nepali }
    static func encode(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) }
    static func decode(_ data: Data) -> [String: Any] { object(try! JSONSerialization.jsonObject(with: data)) }
    static func token(_ value: [String: Any]) -> WordToken {
        let start = value["start"] as! Int, end = value["end"] as! Int
        return WordToken(text: value["text"] as! String, range: NSRange(location: start, length: end-start), isLiteral: value["literal"] as! Bool)
    }
    static func token(_ value: WordToken) -> [String: Any] { ["text":value.text,"start":value.range.location,"end":NSMaxRange(value.range),"literal":value.isLiteral] }
}
