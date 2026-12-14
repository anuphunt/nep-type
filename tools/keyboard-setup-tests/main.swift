import Foundation
import Darwin

let source = URL(fileURLWithPath: CommandLine.arguments[1])
let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("neptype-installer-test-" + UUID().uuidString)
try fm.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: root) }
let destination = try InputMethodInstaller.install(source: source, directory: root.appendingPathComponent("Input Methods"))
assert(Bundle(url: destination)?.bundleIdentifier == "local.anup.inputmethod.NepType")
// On one volume the installer must share the pack and model storage, not copy ~290 MB.
func identity(_ url: URL) -> (UInt64, UInt64, UInt16)? {
    var info = stat()
    guard stat(url.path, &info) == 0 else { return nil }
    return (UInt64(info.st_dev), info.st_ino, info.st_nlink)
}
for name in ["neptype.pack", "translit.model"] {
    if let bundled = identity(source.appendingPathComponent("Contents/Resources/\(name)")),
       let installed = identity(destination.appendingPathComponent("Contents/Resources/\(name)")),
       bundled.0 == installed.0 {
        assert(bundled.1 == installed.1, "installed \(name) should be a hardlink to the bundled file")
        assert(installed.2 >= 2, "installed \(name) should have more than one link")
    }
}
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
// After an app update: refresh only an existing install of a different version.
let installDirectory = destination.deletingLastPathComponent()
assert(!InputMethodInstaller.needsRefresh(source: source, directory: installDirectory), "Same version must not refresh")
assert(!InputMethodInstaller.needsRefresh(source: source, directory: root.appendingPathComponent("Empty")), "Never install where the user did not")
assert(!InputMethodInstaller.needsRefresh(source: source, directory: foreignDirectory), "Never replace a foreign bundle")
assert(InputMethodInstaller.isInstalled(in: installDirectory), "Our installed keyboard is detected")
assert(!InputMethodInstaller.isInstalled(in: root.appendingPathComponent("Empty")), "No keyboard on a fresh Mac")
assert(!InputMethodInstaller.isInstalled(in: foreignDirectory), "A foreign bundle is not ours")
let installedInfo = destination.appendingPathComponent("Contents/Info.plist")
let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: installedInfo), format: nil) as! NSDictionary
let older = plist.mutableCopy() as! NSMutableDictionary
older["CFBundleVersion"] = "0"
try PropertyListSerialization.data(fromPropertyList: older, format: .xml, options: 0).write(to: installedInfo)
assert(InputMethodInstaller.needsRefresh(source: source, directory: installDirectory), "An older installed keyboard must refresh")
print("Installer passed: signed bundle copied, same-version install kept, foreign bundle preserved, missing bundle rejected, refresh only for an older existing install. No system input sources changed.")
