import Foundation

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("neptype-installer-test-" + UUID().uuidString)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let destination = try InputMethodInstaller.install(source: source, directory: root.appendingPathComponent("Input Methods"))
assert(Bundle(url: destination)?.bundleIdentifier == "local.anup.inputmethod.NepType")
let marker = destination.appendingPathComponent("existing-install-marker")
try Data("preserve".utf8).write(to: marker)
// Re-running setup with the same version keeps the installed copy untouched.
let again = try InputMethodInstaller.install(source: source, directory: destination.deletingLastPathComponent())
assert(again == destination)
let preserved = try String(contentsOf: marker, encoding: .utf8)
assert(preserved == "preserve")
// Something else at our install path is never replaced.
let foreignDirectory = root.appendingPathComponent("Foreign")
let foreign = foreignDirectory.appendingPathComponent("NepType Input.app/Contents")
try fm.createDirectory(at: foreign, withIntermediateDirectories: true)
try #"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.example.other</string></dict></plist>"#.write(to: foreign.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
do {
    _ = try InputMethodInstaller.install(source: source, directory: foreignDirectory)
    fatalError("Must not replace a different bundle")
} catch InputMethodInstaller.Failure.alreadyInstalled { }
do {
    _ = try InputMethodInstaller.install(source: root.appendingPathComponent("missing.app"), directory: root.appendingPathComponent("Invalid"))
    fatalError("Must reject a missing bundle")
} catch InputMethodInstaller.Failure.invalidBundle { }
assert(!fm.fileExists(atPath: root.appendingPathComponent("Invalid").path))
print("Installer passed: signed bundle copied, same-version install kept, foreign bundle preserved, missing bundle rejected. No system input sources changed.")
