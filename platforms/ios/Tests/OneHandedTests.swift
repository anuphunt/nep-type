import Foundation

func checkOneHanded() {
    for (width, space) in [(320, 0), (374, 0), (375, 55), (393, 73), (440, 120)] as [(CGFloat, CGFloat)] {
        require(OneHanded.left.space(in: width) == space && OneHanded.right.space(in: width) == space, "space beside the keys at \(width)")
        require(OneHanded.off.space(in: width) == 0, "no space when off at \(width)")
    }
    require(!OneHanded.fits(screen: CGSize(width: 568, height: 320)) && OneHanded.fits(screen: CGSize(width: 667, height: 375)), "the shorter side of the screen decides")
    let suite = "neptype-one-handed-tests", defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    require(OneHanded.saved(in: defaults) == .off, "off by default")
    OneHanded.right.save(in: defaults)
    require(OneHanded.saved(in: defaults) == .right, "the side is kept")
    OneHanded.off.save(in: defaults)
    require(defaults.object(forKey: OneHanded.key) == nil, "off leaves nothing saved")
    defaults.set("middle", forKey: OneHanded.key)
    require(OneHanded.saved(in: defaults) == .off, "an unknown value is off")
    defaults.removePersistentDomain(forName: suite)
    print("PASS: one-handed widths and saved choice")
}
