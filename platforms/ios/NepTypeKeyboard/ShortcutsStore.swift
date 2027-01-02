import Foundation

extension Shortcuts {
    /// The list the app writes and the keyboard reads. Reading needs no Full Access.
    static func shared() -> Shortcuts {
        let group = Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String
        let container = group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        return Shortcuts(folder: container?.appendingPathComponent("Shortcuts", isDirectory: true))
    }

    static func message(_ problem: Problem) -> String {
        switch problem {
        case .label: return "Add a label"
        case .text: return "Add a text"
        case .line: return "One line only"
        case .long: return "Too long"
        case .full: return "List full"
        case .notSaved: return "Not saved"
        case .newer: return "Update NepType"
        }
    }
}
