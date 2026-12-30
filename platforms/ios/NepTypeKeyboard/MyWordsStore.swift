import Foundation

extension MyWords {
    /// Opens My words in the app. It carries no spelling: any app can open or register a link like this.
    static let address = URL(string: "neptype://my-words")!

    /// The list the app and the keyboard share. A keyboard can write to it only with Full Access.
    static func shared() -> MyWords {
        let group = Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String
        let container = group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        return MyWords(folder: container?.appendingPathComponent("MyWords", isDirectory: true))
    }

    /// The five things a screen may say about a change that was not made. A taken spelling is a
    /// question on the form instead.
    static func message(_ problem: Problem) -> String {
        switch problem {
        case .spelling: return "English letters only"
        case .long: return "Too long"
        case .full: return "List full"
        case .newer: return "Update NepType"
        case .notSaved, .exists: return "Not saved"
        }
    }
}
