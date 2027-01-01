import CoreGraphics
import Foundation

/// The keys at one side of an upright iPhone, for typing with one thumb (#421).
/// iOS does not say which side its own keyboards are on, so NepType keeps its own choice.
enum OneHanded: String, CaseIterable {
    case left, off, right

    static let key = "neptype.keyboard.oneHanded"
    /// As wide as Apple's one-handed keys, which are the same on every iPhone.
    static let keysWidth: CGFloat = 320
    /// Narrower screens have keys about this wide already, and no room for the arrow.
    static let leastScreen: CGFloat = 375
    /// A tap this far past the keys still types: no phone edge stops the thumb there.
    static let slack: CGFloat = 8

    static func saved(in defaults: UserDefaults = .standard) -> OneHanded {
        defaults.string(forKey: key).flatMap(OneHanded.init) ?? .off
    }
    func save(in defaults: UserDefaults = .standard) {
        if self == .off { defaults.removeObject(forKey: Self.key) } else { defaults.set(rawValue, forKey: Self.key) }
    }

    /// Whether a screen has room for it when the phone is upright.
    static func fits(screen: CGSize) -> Bool { min(screen.width, screen.height) >= leastScreen }

    /// The empty space beside the keys of an upright keyboard this wide.
    func space(in width: CGFloat) -> CGFloat {
        self == .off || width < Self.leastScreen ? 0 : width - Self.keysWidth
    }

    /// The margins at the ends of the longest key row, as on Apple's keyboard.
    var margins: (left: CGFloat, right: CGFloat) {
        switch self {
        case .left: (4, 4)
        case .off: (6.5, 6.5)
        case .right: (2, 4)
        }
    }

    var name: String {
        switch self {
        case .left: "Left"
        case .off: "Off"
        case .right: "Right"
        }
    }
}
