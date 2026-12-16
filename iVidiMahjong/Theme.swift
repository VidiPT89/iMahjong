import SwiftUI

enum Theme {
    static let bg = Color(red: 0x1b / 255.0, green: 0x17 / 255.0, blue: 0x13 / 255.0)
    static let bgPanel = Color(red: 0x25 / 255.0, green: 0x20 / 255.0, blue: 0x19 / 255.0)
    static let bgPanel2 = Color(red: 0x36 / 255.0, green: 0x2e / 255.0, blue: 0x24 / 255.0)
    static let border = Color(red: 226 / 255.0, green: 232 / 255.0, blue: 240 / 255.0).opacity(0.10)
    static let borderStrong = Color(red: 226 / 255.0, green: 232 / 255.0, blue: 240 / 255.0).opacity(0.18)
    static let text = Color(red: 0xe2 / 255.0, green: 0xe8 / 255.0, blue: 0xf0 / 255.0)
    static let textDim = Color(red: 0x94 / 255.0, green: 0xa3 / 255.0, blue: 0xb8 / 255.0)
    static let textFaint = Color(red: 0x9a / 255.0, green: 0xb3 / 255.0, blue: 0xa8 / 255.0)
    static let accent = Color(red: 0xe5 / 255.0, green: 0xc4 / 255.0, blue: 0x87 / 255.0)
    static let accentLight = Color(red: 0xf0 / 255.0, green: 0xd8 / 255.0, blue: 0xac / 255.0)
    static let accentGlow = Color(red: 0xe5 / 255.0, green: 0xc4 / 255.0, blue: 0x87 / 255.0).opacity(0.35)
    static let danger = Color(red: 0xef / 255.0, green: 0x44 / 255.0, blue: 0x44 / 255.0)
    static let ok = Color(red: 0x22 / 255.0, green: 0xc5 / 255.0, blue: 0x5e / 255.0)

    static let charInk = Color(red: 0xc0 / 255.0, green: 0x39 / 255.0, blue: 0x2b / 255.0)
    static let bambooInk = Color(red: 0x2f / 255.0, green: 0x9e / 255.0, blue: 0x5c / 255.0)
    static let bambooGold = Color(red: 0xc9 / 255.0, green: 0x93 / 255.0, blue: 0x2c / 255.0)
    static let circleBlue = Color(red: 0x1d / 255.0, green: 0x5f / 255.0, blue: 0xa8 / 255.0)
    static let circleRed = Color(red: 0xc0 / 255.0, green: 0x39 / 255.0, blue: 0x2b / 255.0)
    static let circleGreen = Color(red: 0x1f / 255.0, green: 0x7a / 255.0, blue: 0x4d / 255.0)
    static let glyphDark = Color(red: 0x1a / 255.0, green: 0x22 / 255.0, blue: 0x33 / 255.0)
    static let dragonRed = Color(red: 0xc0 / 255.0, green: 0x39 / 255.0, blue: 0x2b / 255.0)
    static let dragonGreen = Color(red: 0x1f / 255.0, green: 0x7a / 255.0, blue: 0x4d / 255.0)
    static let bonusPink = Color(red: 0xd1 / 255.0, green: 0x47 / 255.0, blue: 0x7a / 255.0)
    static let bonusBlue = Color(red: 0x1d / 255.0, green: 0x5f / 255.0, blue: 0xa8 / 255.0)
    static let tileFace = Color(red: 0.996, green: 0.98, blue: 0.94)
    static let tileFaceShade = Color(red: 0.88, green: 0.85, blue: 0.78)
    static let tileEdge = Color(red: 0.55, green: 0.50, blue: 0.40)
    static let tileHighlight = Color.white.opacity(0.55)
    static let tileRiser = Color(red: 0.66, green: 0.58, blue: 0.42)

    static let radius: CGFloat = 10
    static let ease: Animation = .timingCurve(0.22, 1, 0.36, 1, duration: 0.35)
}

/// The app's rounded type at a design size, growing with the reader's text size setting.
private struct RoundedType: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: .rounded))
    }
}

extension View {
    func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(RoundedType(size: size, weight: weight))
    }
}
