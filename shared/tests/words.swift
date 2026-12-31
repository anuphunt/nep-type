// Saves a word update and uses it, as words.py checks.
import Foundation
import NepaliCore
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let file = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
let latest = Data(#"{"revision":1}"#.utf8)
let wanted = EngineWords.wanted(latest, in: folder)
let refused = EngineWords.save(Data(), in: folder), saved = EngineWords.save(file, in: folder)
let unreadable = EngineWords.wanted(Data(), in: folder)
print(EngineWords.compatibility, wanted ?? -1, refused.rawValue, saved.rawValue, EngineWords.wanted(latest, in: folder) ?? -1, unreadable ?? -1)
EngineWords.folder = folder
var composer = Composer()
composer.setSource("qwxqz")
print(EngineWords.revision, composer.output)
