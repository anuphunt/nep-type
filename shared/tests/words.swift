// Saves a word update and uses it, as words.py checks. A third argument names the one call made
// before the folder is set: only one that needs the engine's data settles the words.
import Foundation
import NepaliCore
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let file = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
let latest = Data(#"{"revision":1}"#.utf8)
if CommandLine.arguments.count > 3 {
    switch CommandLine.arguments[3] {
    case "compatibility": _ = EngineWords.compatibility
    case "wanted": _ = EngineWords.wanted(latest, in: folder)
    case "save": _ = EngineWords.save(file, in: folder)
    case "revision": _ = EngineWords.revision
    default: break // "none": the revision below is the first engine call
    }
    EngineWords.folder = folder
    print(EngineWords.revision)
    exit(0)
}
let wanted = EngineWords.wanted(latest, in: folder)
let refused = EngineWords.save(Data(), in: folder), saved = EngineWords.save(file, in: folder)
let unreadable = EngineWords.wanted(Data(), in: folder)
print(EngineWords.compatibility, wanted ?? -1, refused.rawValue, saved.rawValue, EngineWords.wanted(latest, in: folder) ?? -1, unreadable ?? -1)
EngineWords.folder = folder
var composer = Composer()
composer.setSource("qwxqz")
print(EngineWords.revision, composer.output)
