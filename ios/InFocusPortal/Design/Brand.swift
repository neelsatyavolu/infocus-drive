import SwiftUI
import UIKit
import os

/// InFocus Design System 2026 (DESIGN.md §2, §10, §13; same tokens as the
/// Portal, the Mac app and the public InFocus app): Ink surfaces in dark,
/// Mist 20 in light, InFocus Green fills with Soft White text, Green on Dark
/// for small marks, Record Red only for a LIVE dot, flat, 6px everyday radius.
enum Brand {
    static let radius: CGFloat = 6
    static let tagRadius: CGFloat = 4
    /// Page gutter on phones.
    static let gutter: CGFloat = 16

    // UIKit versions (web view, refresh control, bars).
    // In a season these take the Portal's seasonal colors (`SeasonPalette`, globals.css `:root.thanksgiving`,
    // `:root.christmas`, `:root.halloween`).
    static let uiFill = UIColor.seasonal(UIColor(hex: 0x0B6E3E), harvest: UIColor(hex: 0xA4471C),
                                         christmas: UIColor(hex: 0x0A6B3C), halloween: UIColor(hex: 0xB4440A))
    static let uiGreen = UIColor.seasonal(.dynamic(dark: UIColor(hex: 0x2BB36E), light: UIColor(hex: 0x0B6E3E)),
                                          harvest: .dynamic(dark: UIColor(hex: 0xF2A93B), light: UIColor(hex: 0x9A4A10)),
                                          christmas: .dynamic(dark: UIColor(hex: 0x23A05C), light: UIColor(hex: 0x0A6B3C)),
                                          halloween: .dynamic(dark: UIColor(hex: 0xFF7A1A), light: UIColor(hex: 0xB4440A)))
    static let uiBackground = UIColor.dynamic(dark: UIColor(hex: 0x0F110F), light: UIColor(hex: 0xF4F6F5))
    static let uiText = UIColor.dynamic(dark: UIColor(hex: 0xECEFEA), light: UIColor(hex: 0x0F110F))

    // Surfaces
    static let background = Color(uiBackground)
    static let card = Color.dynamic(dark: 0x1A1D1A, light: 0xFFFFFF)
    static let raised = Color.dynamic(dark: 0x252925, light: 0xE9EEEB)
    static let line = Color.dynamic(dark: 0x2B302B, light: 0xD5DCD7)
    /// Borders that show where a control is (3:1 contrast).
    static let control = Color.dynamic(dark: 0x6B726D, light: 0x7F8782)

    // Text
    static let foreground = Color(uiText)
    static let secondary = Color.dynamic(dark: 0xDCE2DE, light: 0x4B524D)
    static let muted = Color.dynamic(dark: 0xA3ABA6, light: 0x535A55)

    // Brand
    static let ink = Color(hex: 0x0F110F)
    static let onBrand = Color(hex: 0xECEFEA)
    static let fill = Color(uiFill)
    static let fillPressed = Color.seasonal(dark: 0x0E7D47, light: 0x085A32, harvestDark: 0xB55322, harvestLight: 0x8A3B14,
                                            christmasDark: 0x0D7C46, christmasLight: 0x08552F,
                                            halloweenDark: 0xC24E10, halloweenLight: 0x8F3507)
    /// Green for text, links, icons and small marks (never a large fill).
    static let green = Color(uiGreen)
    static let greenTint = Color.seasonal(dark: 0x2BB36E, light: 0x0B6E3E, harvestDark: 0xF2A93B, harvestLight: 0x9A4A10,
                                          christmasDark: 0x23A05C, christmasLight: 0x0A6B3C,
                                          halloweenDark: 0xFF7A1A, halloweenLight: 0xB4440A, alpha: 0.14)
    /// The LIVE dot. Scarlet at Christmas and Witch Purple at Halloween, like the web's `--brand-red`.
    static let recordRed = Color(uiColor: .seasonal(UIColor(hex: 0xEE3A2A), harvest: UIColor(hex: 0xEE3A2A),
                                                    christmas: .dynamic(dark: UIColor(hex: 0xD42B2B), light: UIColor(hex: 0xC42020)),
                                                    halloween: UIColor(hex: 0x9B5CFF)))

    // Status (never Record Red for errors)
    static let danger = Color.dynamic(dark: 0xFF7A8A, light: 0xC21F3A)
    static let dangerTint = Color.dynamic(dark: 0x3A1218, light: 0xFDECEE)
    static let warning = Color.dynamic(dark: 0xF2A516, light: 0xB45309)
    static let warningTint = Color.dynamic(dark: 0xF2A516, light: 0xB45309, alpha: 0.14)
}

/// The season whose colors the app wears now (Features/Seasonal: `SeasonGate` decides, each season's
/// store sets it, unless it's turned off on this device). Brand's seasonal colors read `active`
/// every time they resolve; the seasonal root redraws the app when it changes.
enum SeasonPalette {
    private static let state = OSAllocatedUnfairLock<SeasonID?>(initialState: nil)

    static var active: SeasonID? { state.withLock { $0 } }

    static func set(_ season: SeasonID?) {
        state.withLock { $0 = season }
    }
}

/// Thanksgiving's colors are showing.
enum HarvestPalette {
    static var isActive: Bool { SeasonPalette.active == .thanksgiving }
}

extension Color {
    /// Green most of the year, the season's color while `SeasonPalette` has one.
    static func seasonal(dark: UInt32, light: UInt32, harvestDark: UInt32, harvestLight: UInt32,
                         christmasDark: UInt32, christmasLight: UInt32, halloweenDark: UInt32, halloweenLight: UInt32,
                         alpha: Double = 1) -> Color {
        func pair(_ dark: UInt32, _ light: UInt32) -> UIColor {
            .dynamic(dark: UIColor(hex: dark, alpha: alpha), light: UIColor(hex: light, alpha: alpha))
        }
        return Color(uiColor: .seasonal(pair(dark, light), harvest: pair(harvestDark, harvestLight),
                                        christmas: pair(christmasDark, christmasLight),
                                        halloween: pair(halloweenDark, halloweenLight)))
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: alpha))
    }

    static func dynamic(dark: UInt32, light: UInt32, alpha: Double = 1) -> Color {
        Color(uiColor: .dynamic(dark: UIColor(hex: dark, alpha: alpha), light: UIColor(hex: light, alpha: alpha)))
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    static func dynamic(dark: UIColor, light: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    /// `normal`, or the color for the season `SeasonPalette` has now, resolved for the traits.
    static func seasonal(_ normal: UIColor, harvest: UIColor, christmas: UIColor, halloween: UIColor) -> UIColor {
        UIColor { traits in
            let color = switch SeasonPalette.active {
            case .thanksgiving?: harvest
            case .christmas?: christmas
            case .halloween?: halloween
            case nil: normal
            }
            return color.resolvedColor(with: traits)
        }
    }
}
