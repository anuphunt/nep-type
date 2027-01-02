import CoreGraphics

/// Apple's English keyboard upright, measured from simulator screenshots on 2026-12-19 (#260): the
/// middle of the Q, A, Z and space rows in points up from the bottom of the screen, and the key height.
/// To add an iPhone or iOS version, measure both keyboards on the same simulator.
private let apple: [(name: String, width: CGFloat, height: CGFloat, iOS: Int, rows: [CGFloat], key: CGFloat)] = [
    ("iPhone SE 3", 375, 667, 27, [187, 133, 79, 25], 42),
    ("iPhone 13 mini", 375, 812, 27, [262.5, 206.2, 149.8, 93.8], 45),
    ("iPhone 17e", 390, 844, 27, [254.5, 200.5, 146.5, 92.5], 43),
    ("iPhone 16", 393, 852, 27, [254.5, 200.5, 146.5, 92.5], 43),
    ("iPhone 18 Pro", 402, 874, 27, [254.5, 200.5, 146.5, 92.5], 43),
    ("iPhone Air", 420, 912, 27, [272.5, 216.5, 160.5, 104.5], 45),
    ("iPhone 14 Plus", 428, 926, 27, [272.5, 216.5, 160.5, 104.5], 45),
    ("iPhone 16 Plus", 430, 932, 27, [272.5, 216.5, 160.5, 104.5], 45),
    ("iPhone 18 Pro Max", 440, 956, 27, [272.5, 216.5, 160.5, 104.5], 45),
    ("iPhone SE 3", 375, 667, 26, [187, 133, 79, 25], 42),
    ("iPhone 13 mini", 375, 812, 26, [269.4, 213.2, 156.8, 100.7], 45),
    ("iPhone 16e", 390, 844, 26, [261.5, 207.5, 153.5, 99.5], 43),
    ("iPhone 17 Pro", 402, 874, 26, [261.5, 207.5, 153.5, 99.5], 43),
    ("iPhone 11", 414, 896, 26, [270.5, 214.5, 158.5, 102.5], 45),
    ("iPhone 17 Pro Max", 440, 956, 26, [270.5, 214.5, 158.5, 102.5], 45),
]

func checkKeyLayout() {
    for phone in apple {
        let layout = KeyLayout.portrait(screen: CGSize(width: phone.width, height: phone.height), iOS: phone.iOS)
        // iOS puts the globe and microphone below the keyboard, except with a home button.
        let strip: CGFloat = phone.height < 2 * phone.width ? 0 : 75
        let space = layout.height - layout.bar
        let rows = layout.rows(4, in: space)
        for (index, row) in rows.enumerated() {
            let middle = strip + space - row.y - row.height / 2
            // The space row may end early at the bottom edge; every letter row must match.
            let allowed: CGFloat = index == 3 ? 2 : 0.5
            require(abs(middle - phone.rows[index]) <= allowed + 0.001, "\(phone.name), iOS \(phone.iOS), row \(index + 1): middle at \(middle), Apple's at \(phone.rows[index])")
            if index < 3 { require(abs(row.height - phone.key) <= 0.5, "\(phone.name), iOS \(phone.iOS), row \(index + 1): key height") }
        }
        require(rows[0].y >= layout.underBar - 0.001 && rows[3].y + rows[3].height <= space + 0.001, "\(phone.name): rows inside the keyboard")
        let small = layout.rows(4, in: 180)
        require(small[0].y >= -0.001 && small[3].y + small[3].height <= 180.001, "\(phone.name): rows fit a smaller space")
    }
    // iPad and landscape keep the rows they had before #260, also at the heights iOS gives while turning.
    for (layout, top, gap, bottom) in [(KeyLayout.standard, 8, 11, 0), (.landscape, 6, 6, 6)] as [(KeyLayout, CGFloat, CGFloat, CGFloat)] {
        for space in [141, 182, 213, 239] as [CGFloat] {
            let height = (space - top - bottom - 3 * gap) / 4
            for (index, row) in layout.rows(4, in: space).enumerated() {
                require(abs(row.y - top - CGFloat(index) * (height + gap)) < 0.001 && abs(row.height - height) < 0.001, "unmatched layout, \(space) high, row \(index + 1)")
            }
        }
    }
    require(KeyLayout.standard.height == 253 && KeyLayout.landscape.height == 218, "iPad and landscape heights")
    // With the number row the keyboard grows by one key and one gap, and five rows keep the letter size.
    for phone in apple {
        let layout = KeyLayout.portrait(screen: CGSize(width: phone.width, height: phone.height), iOS: phone.iOS)
        require(layout.height(showingNumberRow: true) == layout.height + layout.key + layout.gap, "\(phone.name): number row adds one key row")
        let space = layout.height(showingNumberRow: true) - layout.bar
        let rows = layout.rows(5, in: space)
        // The last row may end early when `bottom` is negative, as in the four-row layout.
        require(rows.count == 5 && rows.dropLast().allSatisfy { abs($0.height - layout.key) <= 0.5 }, "\(phone.name): five rows keep the key height")
        require(rows[0].y >= layout.underBar - 0.001 && rows[4].y + rows[4].height <= space + 0.001, "\(phone.name): number-row keys stay inside the keyboard")
    }
    require(KeyLayout.standard.height(showingNumberRow: true) == KeyLayout.standard.height + KeyLayout.standard.key + KeyLayout.standard.gap, "iPad number row adds one key row")
    // iPhone Duo's outer screen: short for its width, but no home button.
    require(KeyLayout.portrait(screen: CGSize(width: 466, height: 678), iOS: 27) == KeyLayout.portrait(screen: CGSize(width: 440, height: 956), iOS: 27), "a folding iPhone has no home button")
    print("PASS: letter rows match Apple's on \(apple.count) iPhone and iOS pairs")
}
