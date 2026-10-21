import SwiftUI
import UIKit

enum Theme {
    static let bg      = Color.dynamic(light: 0xF3F4F7, dark: 0x07080C)
    static let card    = Color.dynamic(light: 0xFFFFFF, dark: 0x15171E)
    static let card2   = Color.dynamic(light: 0xECEEF2, dark: 0x20232C)

    static let ink     = Color.dynamic(light: 0x0E1014, dark: 0xF3F4F7)
    static let ink2    = Color.dynamic(light: 0x5C616B, dark: 0x9CA1AC)
    static let ink3    = Color.dynamic(light: 0xA3A7B0, dark: 0x5E636E)

    static let line    = Color.dynamic(light: 0x0E1014, lightOpacity: 0.07, dark: 0xFFFFFF, darkOpacity: 0.07)
    static let line2   = Color.dynamic(light: 0x0E1014, lightOpacity: 0.22, dark: 0xFFFFFF, darkOpacity: 0.22)

    static let accent     = Color.dynamic(light: 0x2F5BFF, dark: 0x446CFF)
    static let accentText = Color.dynamic(light: 0x2F5BFF, dark: 0x97ADFF)
    static let accentSoft = Color.dynamic(light: 0xE6EBFF, dark: 0x2F5BFF, darkOpacity: 0.22)

    static let green     = Color.dynamic(light: 0x16884C, dark: 0x3DD68C)
    static let greenSoft = Color.dynamic(light: 0xE3F5EA, dark: 0x3DD68C, darkOpacity: 0.13)
    static let red       = Color.dynamic(light: 0xD42F33, dark: 0xD63A3F)
    static let redText   = Color.dynamic(light: 0xC2282C, dark: 0xFF7B7F)
    static let redSoft   = Color.dynamic(light: 0xFDEDED, dark: 0xFF5A5F, darkOpacity: 0.12)
    static let warn      = Color.dynamic(light: 0xB25E00, dark: 0xFFB450)
    static let warnSoft  = Color.dynamic(light: 0xFFF1DE, dark: 0xFFB450, darkOpacity: 0.14)

    static let tab     = Color.dynamic(light: 0xFFFFFF, lightOpacity: 0.82, dark: 0x1E2028, darkOpacity: 0.78)
    static let shadow  = Color.dynamic(light: 0x101828, lightOpacity: 0.07, dark: 0x000000, darkOpacity: 0)
}

extension Color {
    nonisolated static func dynamic(light: UInt32, lightOpacity: CGFloat = 1,
                                    dark: UInt32, darkOpacity: CGFloat = 1) -> Color {
        let lightColor = UIColor(hex: light, alpha: lightOpacity)
        let darkColor = UIColor(hex: dark, alpha: darkOpacity)
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkColor : lightColor
        })
    }

    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: opacity))
    }
}

extension UIColor {
    nonisolated convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

struct CardModifier: ViewModifier {
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Theme.shadow, radius: 12, x: 0, y: 6)
    }
}

extension View {
    func card(radius: CGFloat = 24) -> some View {
        modifier(CardModifier(radius: radius))
    }
}
