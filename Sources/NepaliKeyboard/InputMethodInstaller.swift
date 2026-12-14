import AppKit
import Carbon
import Foundation

enum InputMethodInstaller {
    enum Failure: LocalizedError {
        case invalidBundle, alreadyInstalled
        var errorDescription: String? {
            switch self {
            case .invalidBundle: return "The bundled NepType keyboard is missing or its signature could not be verified. Reinstall the complete NepType app."
            case .alreadyInstalled: return "A NepType keyboard is already installed. Select it in Keyboard Settings. To replace it, first switch to another input source, remove the old NepType Input app from your Library/Input Methods folder, then install again."
            }
        }
    }

    static let bundleIdentifier = "local.anup.inputmethod.NepType"

    /// What happened after asking macOS to turn the keyboard on.
    enum Activation: Equatable {
        /// Registered, enabled and selected as the current input source.
        case selected
        /// Registered and added to the input menu, but macOS did not switch to it.
        case enabled
        /// macOS found the keyboard and was asked to add it, but did not confirm
        /// in time. It usually appears in the input menu a few seconds later.
        case pending
        /// macOS has not discovered the bundle at all (usually fixed by signing out and back in).
        case needsSignIn
    }

    /// Copies our signed bundle into place. An identical installed copy is kept;
    /// an older or different copy is moved to the Trash and replaced.
    static func install(source: URL, directory: URL) throws -> URL {
        let fm = FileManager.default
        guard let bundle = Bundle(url: source),
              bundle.bundleIdentifier == bundleIdentifier,
              let executable = bundle.executableURL, fm.isExecutableFile(atPath: executable.path)
        else { throw Failure.invalidBundle }
        let staging = fm.temporaryDirectory.appendingPathComponent("neptype-install-" + UUID().uuidString + ".app")
        defer { try? fm.removeItem(at: staging) }
        try fm.copyItem(at: source, to: staging)
        // Finder may decorate an app after signing. Remove only that decoration
        // on our private copy; preserve quarantine and other security metadata.
        for attribute in ["com.apple.FinderInfo", "com.apple.ResourceFork"] {
            let cleanup = Process()
            cleanup.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            cleanup.arguments = ["-dr", attribute, staging.path]
            cleanup.standardError = FileHandle.nullDevice
            try cleanup.run(); cleanup.waitUntilExit()
        }
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        check.arguments = ["--verify", "--deep", "--strict", staging.path]
        check.standardOutput = FileHandle.nullDevice
        check.standardError = FileHandle.nullDevice
        try check.run(); check.waitUntilExit()
        guard check.terminationStatus == 0 else { throw Failure.invalidBundle }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent("NepType Input.app", isDirectory: true)
        if fm.fileExists(atPath: destination.path) {
            guard let existing = info(destination) else { throw Failure.alreadyInstalled }
            if version(existing) == version(bundle.infoDictionary ?? [:]) { return destination }
            try fm.trashItem(at: destination, resultingItemURL: nil)
        }
        try fm.moveItem(at: staging, to: destination)
        guard shareData(from: source, to: destination) else {
            try? fm.removeItem(at: destination)
            throw Failure.invalidBundle
        }
        return destination
    }

    /// Hardlink the pack and model from the bundled input method into the
    /// installed one when both are on the same volume, so installing the
    /// keyboard does not double ~290 MB of disk. Cross-volume links fail
    /// quietly and the ordinary copied files are kept. The signature is
    /// re-verified after the swap, restoring copies if anything is wrong.
    private static let sharedData = ["neptype.pack", "translit.model"]
    private static func shareData(from source: URL, to destination: URL) -> Bool {
        let fm = FileManager.default
        for name in sharedData {
            let origin = source.appendingPathComponent("Contents/Resources/\(name)")
            let installed = destination.appendingPathComponent("Contents/Resources/\(name)")
            guard fm.fileExists(atPath: origin.path), fm.fileExists(atPath: installed.path) else { continue }
            let temporary = installed.deletingLastPathComponent().appendingPathComponent(".neptype-link-\(UUID().uuidString)")
            do {
                try fm.linkItem(at: origin, to: temporary)
                _ = try fm.replaceItemAt(installed, withItemAt: temporary)
            } catch {
                try? fm.removeItem(at: temporary)
            }
        }
        if verify(destination) { return true }
        // A hardlink can be rejected by an unusual volume or a future signature
        // rule. Fall back to the ordinary copied files rather than leave it broken.
        for name in sharedData {
            let origin = source.appendingPathComponent("Contents/Resources/\(name)")
            let installed = destination.appendingPathComponent("Contents/Resources/\(name)")
            guard fm.fileExists(atPath: origin.path) else { continue }
            try? fm.removeItem(at: installed)
            try? fm.copyItem(at: origin, to: installed)
        }
        return verify(destination)
    }
    private static func verify(_ app: URL) -> Bool {
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        check.arguments = ["--verify", "--deep", "--strict", app.path]
        check.standardOutput = FileHandle.nullDevice
        check.standardError = FileHandle.nullDevice
        do { try check.run(); check.waitUntilExit() } catch { return false }
        return check.terminationStatus == 0
    }

    /// True when the user already installed our keyboard and the copy bundled
    /// in this app is a different version (for example after an app update).
    /// Never true for a fresh Mac or a foreign bundle at our path.
    static func needsRefresh(source: URL, directory: URL) -> Bool {
        guard let bundled = info(source), let installed = info(installedURL(in: directory)) else { return false }
        return version(installed) != version(bundled)
    }

    /// True when our keyboard (not a foreign bundle) is in the Input Methods folder.
    static func isInstalled(in directory: URL) -> Bool { info(installedURL(in: directory)) != nil }

    private static func installedURL(in directory: URL) -> URL {
        directory.appendingPathComponent("NepType Input.app", isDirectory: true)
    }

    /// Reads Info.plist directly: Bundle caches it per path for the life of the process.
    private static func info(_ app: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == bundleIdentifier else { return nil }
        return plist
    }

    /// After an app update, replace the installed keyboard with the bundled one
    /// and restart its process so the next keystroke uses the new engine.
    /// Only acts when the user installed the keyboard before; never enables it.
    @discardableResult
    static func refreshAfterAppUpdate(source: URL, directory: URL) throws -> Bool {
        guard needsRefresh(source: source, directory: directory) else { return false }
        let installed = try install(source: source, directory: directory)
        for running in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
            // The old process still runs from the trashed copy. macOS relaunches
            // the input method from the new copy the next time it is used.
            if !running.terminate() { running.forceTerminate() }
        }
        TISRegisterInputSource(installed as CFURL)
        return true
    }

    private static func version(of bundle: Bundle) -> String { version(bundle.infoDictionary ?? [:]) }
    private static func version(_ info: [String: Any]) -> String {
        "\(info["CFBundleShortVersionString"] ?? "")-\(info["CFBundleVersion"] ?? "")"
    }

    /// Registers the installed bundle with macOS, adds it to the input menu and
    /// switches to it. macOS may show its own confirmation; nothing here bypasses it.
    static func activate(installed: URL) -> Activation {
        TISRegisterInputSource(installed as CFURL)
        // Registration, enable and select all land asynchronously, and a busy
        // Mac can take several seconds. A slow answer is not a missing keyboard:
        // only ask for a sign-out when macOS never sees the bundle at all.
        guard let source = waitForSource(registering: installed) else { return .needsSignIn }
        if !boolProperty(source, kTISPropertyInputSourceIsEnabled) { TISEnableInputSource(source) }
        guard waitFor(kTISPropertyInputSourceIsEnabled, seconds: 10) else {
            // One more request in case the first one raced the registration.
            if let again = findSource() { TISEnableInputSource(again) }
            return waitFor(kTISPropertyInputSourceIsEnabled, seconds: 3) ? .enabled : .pending
        }
        guard let enabled = findSource(), boolProperty(enabled, kTISPropertyInputSourceIsSelectCapable) else { return .enabled }
        TISSelectInputSource(enabled)
        return waitFor(kTISPropertyInputSourceIsSelected) ? .selected : .enabled
    }

    private static func waitForSource(registering installed: URL, seconds: TimeInterval = 6) -> TISInputSource? {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            if let source = findSource() { return source }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            TISRegisterInputSource(installed as CFURL)
        } while Date() < deadline
        return findSource()
    }

    private static func waitFor(_ key: CFString, seconds: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            if let source = findSource(), boolProperty(source, key) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        } while Date() < deadline
        return false
    }

    /// Whether NepType is already in the user's input menu.
    static var isEnabled: Bool { findSource().map { boolProperty($0, kTISPropertyInputSourceIsEnabled) } ?? false }

    private static func findSource() -> TISInputSource? {
        let filter = [kTISPropertyBundleID as String: bundleIdentifier] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else { return nil }
        return list.first
    }

    private static func boolProperty(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }
}
